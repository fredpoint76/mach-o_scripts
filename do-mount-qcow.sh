#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Mount the disk of the VM, and wait for a key. With a command, run it in the
# directory of the disk in place of waiting: do-mount-qcow.sh ls var/log
need "${QEMU_HD}" "Run ./do-prep-vm-${ARCH}.sh first."
vm_running && exit_nok "The VM is running: ./do-vm-${ARCH}.sh stop"

NBD=${NBD:-/dev/nbd0}
dir=${QEMU_DIR}/mnt-${DEB_ARCH}

unmount() {
	mountpoint -q "${dir}" && sudo umount "${dir}"
	sudo qemu-nbd --disconnect "${NBD}" > /dev/null
}

sudo modprobe nbd max_part=16
[ "$(cat "/sys/block/${NBD##*/}/size")" = 0 ] ||
	exit_nok "${NBD} is in use: choose another one, such as NBD=/dev/nbd1 $0"
sudo qemu-nbd --connect="${NBD}" "${QEMU_HD}"
exit_on_fail "Can not open the disk. Exiting..."
trap unmount EXIT
sudo partprobe "${NBD}"
sudo udevadm settle 2> /dev/null
mkdir -p "${dir}"
# The first partition is the root of Debian
sudo mount "${NBD}p1" "${dir}"
exit_on_fail "Can not mount the disk. Exiting..."

if [ $# -gt 0 ]; then
	(cd "${dir}" && sudo "$@")
else
	read -r -p "${QEMU_HD} is mounted on ${dir}, press Enter to unmount"
fi
