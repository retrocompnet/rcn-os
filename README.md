# RCN OS

This is the operating system build scripts to create a Raspberry Pi
operating system image based upon Alpine using the
[raspi-alpine builder](https://gitlab.com/raspi-alpine/builder)
docker image.

To run these scripts locally, you really need to have docker
installed, not podman. There are specifics relating to the `aarch64`
target that requires running `aarch64` binaries, and attempting to do
so in podman will unfortunately result in errors.

## Building Locally

1. Cross-compile the `endpoint` daemon for `linux/arm64` and place the
   binary at `rcn-os/endpoint` (mounted into the builder container as
   `/input/endpoint`):

   ```sh
   cd ../endpoint
   CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -o ../rcn-os/endpoint .
   ```

2. On an Alpine Linux host (or any Docker host with `aarch64` QEMU
   `binfmt_misc` registered), build the Raspberry Pi OS image:

   ```sh
   cd ../rcn-os
   ./build_image.sh
   ```

   This produces `rcn_os.img.gz` and `rcn_os_update.img.gz` (plus `.sha256`
   checksums) in the current directory.

### Stage 60 Provisioning

The image build runs the scripts in `stages/60/` in order:

- `00-user.sh`: creates the `user` account and moves `/data/user` onto the
  persistent data partition.
- `30-avahi.sh`: installs and enables `avahi-daemon` with hostname `rcn`.
- `40-wireguard.sh`: installs `wireguard-tools`, loads the `wireguard` kernel
  module, and declares the `wg0` interface.
- `50-endpoint.sh`: installs `nftables`, copies `/input/endpoint` to
  `/usr/bin/endpoint`, installs `/etc/init.d/endpoint` from `init.sh`, and
  enables both `nftables` and `endpoint` OpenRC services.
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
