# RCN OS

This directory contains the operating system build scripts to create a
Raspberry Pi (`aarch64`) operating system image based on Alpine Linux
(`v3.24`) using the
[raspi-alpine builder](https://gitlab.com/raspi-alpine/builder)
container image (`ghcr.io/raspi-alpine/builder`).

Both rootless **Podman** and **Docker** are supported on Linux hosts with
`qemu-aarch64` `binfmt_misc` registered (with `F` / fix-binary flag for
rootless containers).

## Releases & Signed A/B OTA Updates (Canonical Workflow)

Official RCN OS releases are built repeatably by GitHub Actions
(`.github/workflows/build.yaml`) on every `v*` tag push using `./build_image.sh`
as the single build entrypoint—with no manual `endpoint` binary upload step.

See [OPERATIONS_MANUAL.md — Section 8.5](../docs/OPERATIONS_MANUAL.md#85-cutting-signing-and-publishing-an-rcn-os-release) for the full NOC release runbook.

### 1. Tag `retrocompnet` and `rcn-os`

Tag the monorepo **first** so the tagged `rcn-os` CI build resolves a pinned,
repeatable `retrocompnet/retrocompnet` snapshot (tagged builds fail fast if the
matching tag does not exist in `retrocompnet/retrocompnet`, preventing drift
against `main`):

```sh
# 1. Tag and push the retrocompnet monorepo (with updated submodule pointers):
git tag -a v0.1.0 -m "Release v0.1.0"
git push origin v0.1.0

# 2. Tag and push rcn-os with the exact same tag:
cd rcn-os
git tag -a v0.1.0 -m "Release v0.1.0"
git push origin v0.1.0
```

### 2. Automated CI Build & Draft Release (`.github/workflows/build.yaml`)

Pushing a `v*` tag to `retrocompnet/rcn-os` automatically runs `.github/workflows/build.yaml`:

- Verifies that `refs/tags/vX.Y.Z` exists in `retrocompnet/retrocompnet`, checks out `retrocompnet@vX.Y.Z` (with recursive submodules over HTTPS), and overlays the tagged `rcn-os` commit at `monorepo/rcn-os`.
- Sets up Go (`1.27.4`), `bazelisk` (Bazel `9.3.3`), and `arm64` QEMU emulation (`docker/setup-qemu-action@v4`), plus optional `coord-v1.pub.json` from `vars.COORD_PUB_URL`.
- Runs `./build_image.sh` with `RCN_OS_VERSION` set to the release tag, which cross-compiles `//endpoint:endpoint` (`linux/arm64`) via Bazel and builds the Alpine images.
- Verifies `.sha256` checksums, records `rcn_os_update.img.gz` byte size and SHA-384 digest, and enforces the `256 MiB` (`268435456` bytes `MaxArtifactBytes`) OTA artifact limit.
- Creates a **draft** GitHub Release (`draft: true`) on `retrocompnet/rcn-os` with full provenance commit SHAs (`retrocompnet`, `endpoint`, `librcn-api`, `rcn-os`) and four files:
  - `rcn_os.img.gz` and `rcn_os.img.gz.sha256` (full SD card image)
  - `rcn_os_update.img.gz` and `rcn_os_update.img.gz.sha256` (A/B rootfs update image; must stay within `256 MiB` compressed / `512 MiB` decompressed)
- Because the release starts as a draft, endpoints polling `/releases/latest` never see an unsigned release. The `CRYPTO_SUITE_VERSION_V1` authority private key stays offline and is never stored in GitHub Actions secrets.

Manual test builds can also be triggered via `workflow_dispatch` with optional inputs:
`monorepo_ref` (defaults to `main`), `os_version`, `coord_pub_url` (falls back to `vars.COORD_PUB_URL`), and advanced `endpoint_url` / `endpoint_sha256` overrides to skip the Bazel `endpoint` build.

### 3. Offline Signing, Verification & Publishing

Download `rcn_os_update.img.gz` and `rcn_os_update.img.gz.sha256` from the draft release onto an air-gapped signing workstation, verify checksums against the draft release notes, sign offline, and publish:

```sh
# 1. Download from the draft release and verify SHA-256 and SHA-384:
gh release download v0.1.0 \
  --repo retrocompnet/rcn-os \
  -p 'rcn_os_update.img.gz' \
  -p 'rcn_os_update.img.gz.sha256'
sha256sum -c rcn_os_update.img.gz.sha256
sha384sum rcn_os_update.img.gz

# 2. Sign offline with the CRYPTO_SUITE_VERSION_V1 authority private key:
rcn-noc sign-ota \
  --key-file /secure/offline/coord-v1.key \
  --version v0.1.0 \
  --artifact rcn_os_update.img.gz \
  --out release-manifest.json

# 3. Verify locally against the pinned public key bundle:
rcn-noc verify-ota \
  --pub-file coord-v1.pub.json \
  --manifest release-manifest.json \
  --artifact rcn_os_update.img.gz

# 4. Attach release-manifest.json to the draft release and publish atomically:
gh release upload v0.1.0 release-manifest.json --repo retrocompnet/rcn-os
gh release edit v0.1.0 --draft=false --repo retrocompnet/rcn-os
```

### 4. Endpoint Signed A/B OTA Behavior & Configuration

When a `CRYPTO_SUITE_VERSION_V1` public key is configured (`--ota-pub-file`, falling back to `--coord-pub-file`), `/usr/bin/endpoint` polls `--update-url` (default `https://api.github.com/repos/retrocompnet/rcn-os/releases/latest`) every `--ota-check-interval` (default `1h`):

- Downloads and parses `release-manifest.json` first (`<= 64 KiB`) and verifies **both** ECDSA-P384 and ML-DSA-65 signatures over domain `"rcn-ota-v1"` before downloading the update image.
- Compares `manifest.version` against `/etc/rcn/version` (`--ota-os-version-file`) to skip already-installed versions.
- Selects the exact asset matching `manifest.artifact_name` (`--ota-artifact-name`, default `rcn_os_update.img.gz`), enforcing the `256 MiB` (`MaxArtifactBytes`) cap, exact `size_bytes`, and SHA-384 digest.
- In `/etc/conf.d/endpoint`:
  - `OTA_PUB_FILE` (`--ota-pub-file`): optional override for the OTA verification key (defaults to `COORD_PUB_FILE`).
  - `OTA_OS_VERSION_FILE` (`--ota-os-version-file`): path to the running OS version file (defaults to `/etc/rcn/version`).
  - `OTA_AUTO_APPLY="true"` (`--ota-auto-apply`, default `"false"`): streams the verified decompressed ext4 rootfs (`<= 512 MiB`, `DefaultMaxRootfsBytes`) to the inactive A/B partition (`/dev/mmcblk0p2` or `/dev/mmcblk0p3`), performs full read-back SHA-384 verification, and atomically flips `/uboot/uboot.dat` (`BootCounter=0`, `ActiveSlot=<inactive>`). When `"false"`, verified artifacts are only staged at `/data/user/ota-staging/endpoint.staged`.
  - `OTA_AUTO_REBOOT="true"` (`--ota-auto-reboot`, default `"false"`): triggers `/sbin/reboot` after `--ota-auto-apply` succeeds.
  - `CONFIRM_BOOT="true"` (`--confirm-boot`) + `UBOOT_DAT="/uboot/uboot.dat"` (`--uboot-dat`): after reboot (where U-Boot increments `BootCounter` from `0` to `1`), `endpoint` resets `BootCounter` (`1` to `0`) once startup checks and HTTP bind succeed. If boot fails twice (`BootCounter >= 2`), U-Boot automatically rolls back to the previous rootfs slot.

## Local Development & Testing

For local image iteration and testing inside a `retrocompnet` monorepo checkout,
run the exact same entrypoint script that GitHub Actions invokes:

```sh
cd rcn-os
./build_image.sh
```

`build_image.sh` automatically:

1. Detects `podman` or `docker` (override with `CONTAINER_RT=podman` or
   `CONTAINER_RT=docker`).
2. Cross-compiles `//endpoint:endpoint` for `linux/arm64` via
   `bazelisk build --platforms=@rules_go//go/toolchain:linux_arm64 //endpoint:endpoint`,
   stages the static `aarch64` ELF binary at `rcn-os/endpoint` (gitignored),
   and verifies it with `file`.
3. Invokes `ghcr.io/raspi-alpine/builder` with `rcn_os.env`, producing
   `rcn_os.img.gz`, `rcn_os_update.img.gz`, and their `.sha256` checksums
   in `rcn-os/`.

### Optional Local Build Inputs & Overrides

- **OS version metadata**: `build_image.sh` bakes `RCN_OS_VERSION` into
  `/etc/rcn/version` inside the immutable rootfs (defaulting to
  `git describe --tags --always --dirty`, or `dev` outside Git) so the
  `endpoint` OTA updater knows the installed RCN OS version.
- **Pinned coordination authority key**: place `coord-v1.pub.json` in
  `rcn-os/` before running `./build_image.sh` to bake it into the
  immutable rootfs at `/etc/rcn/coord-v1.pub.json` and wire
  `COORD_PUB_FILE` in `/etc/conf.d/endpoint`.
- **Pre-staged binary**: set `SKIP_ENDPOINT_BUILD=1` to use an already
  staged `rcn-os/endpoint` without invoking Bazel.
- **Image-only smoke test**: set `ALLOW_MISSING_ENDPOINT=1` to permit
  building an image without `rcn-os/endpoint` (by default, the build fails
  hard if `/input/endpoint` is missing).

### Stage 60 Provisioning

The image build runs the scripts in `stages/60/` in order:

- `00-user.sh`: creates the `user` account and moves `/data/user` onto the
  persistent data partition.
- `02-hardware.sh`: configures Raspberry Pi UART console and `ftdi_sio`.
- `20-chrony.sh`: installs `chrony` and `ca-certificates`, replaces BusyBox
  `ntpd` with `chronyd`, and configures `makestep 1.0 -1` with
  `driftfile /run/chrony.drift` for RTC-less Raspberry Pis on an immutable
  rootfs.
- `30-avahi.sh`: installs and enables `avahi-daemon` with hostname `rcn`.
- `40-wireguard.sh`: installs `wireguard-tools`, loads the `wireguard`
  kernel module, appends the `wg0` manual stanza to `/etc/network/interfaces`
  (preserving `lo` and `eth0` DHCP under `OVERLAY=true`), and enables
  `net.ipv4.ip_forward = 1` in `/etc/sysctl.d/99-rcn-forward.conf`.
- `50-endpoint.sh`: installs `nftables`, ships the RCN `/etc/nftables.nft`
  firewall policy (allowing HTTP `:80`, WireGuard `:51820`, PQ PSK `:51821`,
  mDNS `:5353`, DNS `:53`, and `wg0 <-> eth0` forwarding), bakes
  `/etc/rcn/version`, installs `/usr/bin/endpoint`, optional
  `/etc/rcn/coord-v1.pub.json`, `/etc/init.d/endpoint`, and
  `/etc/conf.d/endpoint`, and enables both `nftables` and `endpoint` OpenRC
  services.
- `60-tmpfs-logs.sh`: mounts `/var/log` on a 32 MiB `tmpfs` in `/etc/fstab`
  to avoid SD card wear on the immutable rootfs.
- `90-dropbear.sh` / `99-clean.sh`: removes `dropbear` and cleans the APK
  package cache.

## Age Verification and California Law

This is an operating system, and Retrocomp Networks Foundation,
Inc. is an "operating system provider" under [California's
AB-1043](https://leginfo.legislature.ca.gov/faces/billTextClient.xhtml?bill_id=202520260AB1043),
despite being headquartered in Texas. In this case, RCN OS is an
embedded operating system with no user serviceable user accounts
associated with it, and no way to create a user account without
modifying the software, so it is unclear if California law will apply.

Therefore, the GNU GPLv3 license is hereby modified with the following
condition: if you are a resident of California, you do **not** have
the license to use, modify, or distribute this software in any way,
shape or form.

Retrocomp Networks Foundation, Inc. does not distribute this software
to residents of California.
