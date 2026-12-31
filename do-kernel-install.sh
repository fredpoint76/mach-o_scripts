#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

need "${KERNEL_ARCHIVES_DIR}/${IMAGE_DEB}" "Run ./do-kernel-compile-${ARCH}.sh first."

start_vm

echo "Upload the new kernel..."
vm_put "${DEBS[@]/#/${KERNEL_ARCHIVES_DIR}/}" /tmp/
exit_on_fail "Can not upload the kernel. Exiting..."

echo "Install the new kernel..."
# The modules of do-module-install.sh were for the previous kernel. The package
# makes the initrd and updates GRUB.
vm_ssh "sudo rm -rf /lib/modules/${KERNEL_RELEASE}/updates &&
	sudo dpkg -i ${DEBS[*]/#//tmp/} &&
	rm -f ${DEBS[*]/#//tmp/}"
exit_on_fail "Can not install the kernel. Exiting..."

# Try the new kernel once. The VM keeps it only if it answers: when it does not,
# the next start is with the kernel of Debian.
menu="Advanced options for Debian GNU/Linux>Debian GNU/Linux, with Linux"
entry="${menu} ${KERNEL_RELEASE}"
vm_ssh "debian=\$(ls /boot | sed -n 's/^vmlinuz-\(.*+deb.*\)/\1/p' | sort -V | tail -n 1) &&
	[ -n \"\${debian}\" ] &&
	sudo grub-set-default \"${menu} \${debian}\" &&
	sudo grub-reboot '${entry}'"
exit_on_fail "Can not choose the kernel. Exiting..."
stop_vm
(start_vm)
if [ $? -ne 0 ]; then
	kill_vm
	exit_nok "The new kernel does not start. The VM will use the one of Debian."
fi
running=$(vm_ssh uname -r)
[ "${running}" = "${KERNEL_RELEASE}" ] ||
	exit_nok "The VM runs ${running} in place of ${KERNEL_RELEASE}."
vm_ssh "sudo grub-set-default '${entry}'"
exit_on_fail "Can not keep the kernel. Exiting..."

echo "The VM runs ${running}"
exit_ok "$0"
