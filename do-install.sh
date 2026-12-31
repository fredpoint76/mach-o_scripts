#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Install the kernel on this machine. The kernel of Debian stays: choose it in
# GRUB if the new one does not start.
need "${KERNEL_ARCHIVES_DIR}/${IMAGE_DEB}" "Run ./do-kernel-compile-${ARCH}.sh first."
grep -qi microsoft /proc/version &&
	exit_nok "This is WSL, which does not start the kernel of Debian: use the VM."
cd "${KERNEL_ARCHIVES_DIR}" || exit 1
sudo apt-get install --yes --reinstall "${DEBS[@]/#/./}"
exit_on_fail "Can not install the kernel. Exiting..."
