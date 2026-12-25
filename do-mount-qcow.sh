#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Mount the disk of the VM (first partition, as root), and wait for a key
sudo modprobe nbd max_part=8
sudo qemu-nbd --connect=/dev/nbd0 "${QEMU_HD}"
sudo partprobe /dev/nbd0
mkdir -p "${QEMU_HD_BASE}/${ARCH}"
sudo mount /dev/nbd0p1 "${QEMU_HD_BASE}/${ARCH}"

read -r -p "${QEMU_HD} is mounted on ${QEMU_HD_BASE}/${ARCH}, press Enter to unmount"

sudo umount "${QEMU_HD_BASE}/${ARCH}"
sudo qemu-nbd --disconnect /dev/nbd0
