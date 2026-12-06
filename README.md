# RCN OS

This directory contains the operating system build scripts to create a
Raspberry Pi (`aarch64`) operating system image based on Alpine Linux
(`v3.24`) using the
[raspi-alpine builder](https://gitlab.com/raspi-alpine/builder)
container image (`ghcr.io/raspi-alpine/builder`).

Both rootless **Podman** and **Docker** are supported on Linux hosts with
`qemu-aarch64` `binfmt_misc` registered (with `F` / fix-binary flag for
rootless containers).

## Building Locally

From inside the `retrocompnet` monorepo, build everything in one command:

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

### Optional Build Inputs & Overrides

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
  mDNS `:5353`, DNS `:53`, and `wg0 <-> eth0` forwarding), installs
  `/usr/bin/endpoint`, optional `/etc/rcn/coord-v1.pub.json`,
  `/etc/init.d/endpoint`, and `/etc/conf.d/endpoint`, and enables both
  `nftables` and `endpoint` OpenRC services.
- `60-tmpfs-logs.sh`: mounts `/var/log` on a 32 MiB `tmpfs` in `/etc/fstab`
  to avoid SD card wear on the immutable rootfs.
- `90-dropbear.sh` / `99-clean.sh`: removes `dropbear` and cleans the APK
  package cache.

## Releases

Builds are made using a Github actions script to generate the OS image
automatically when a change is pushed. Official releases will then be
made manually through the normal Github method of attaching artifacts
built for a specific tag.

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
