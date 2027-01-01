#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Install the Debian packages that the scripts use, and get the sources. Can be
# run again: only what is missing is done.
PACKAGES="git make gcc gcc-14-multilib libc6-dev-i386 clang lld llvm bc bison flex
	rsync cpio kmod debhelper dpkg-dev libelf-dev libdw-dev libssl-dev
	python3 wget 7zip e2fsprogs openssh-client genisoimage busybox-static
	qemu-system-x86 qemu-system-arm qemu-system-gui qemu-utils
	qemu-efi-aarch64 parted"
# gcc-multilib and the compiler for arm64 can not be installed together, and
# gcc-14-multilib is enough here. Never remove a package without asking.
if dpkg-query -W -f '${Status}' gcc-multilib 2> /dev/null | grep -q '^install ok'; then
	echo "Warning: gcc-multilib is installed, so the compiler for arm64 is not."
	echo "To compile for arm64: sudo apt-get remove gcc-multilib, then $0"
else
	PACKAGES="${PACKAGES} gcc-aarch64-linux-gnu libc6-dev-arm64-cross"
fi
SUDO=
[ "$(id -u)" = 0 ] || SUDO=sudo

$SUDO apt-get update
# shellcheck disable=SC2086
$SUDO apt-get install --yes --no-install-recommends --no-remove ${PACKAGES}
exit_on_fail "Can not install the packages. Exiting..."

for repo in mach-o_kernel mach-o_testing; do
	if [ ! -d "${BASE_DIR}/${repo}" ]; then
		git clone "https://github.com/fredpoint76/${repo}.git" "${BASE_DIR}/${repo}"
		exit_on_fail "Can not get ${repo}. Exiting..."
	fi
done

[ -w /dev/kvm ] || echo "Warning: /dev/kvm can not be used, the VM will be slow." \
	"Add yourself to the group kvm: sudo adduser $(id -un) kvm"

exit_ok "$0"
