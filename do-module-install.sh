#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

files=()
for module in ${MODULES}; do
	need "${KERNEL_BUILD_DIR}/${module}" "Run ./do-module-compile-${ARCH}.sh first."
	files+=("${KERNEL_BUILD_DIR}/${module}")
done

start_vm

# "updates" comes before the modules of the kernel package
dir=/lib/modules/${KERNEL_RELEASE}/updates
vm_ssh "test -d /lib/modules/${KERNEL_RELEASE}"
exit_on_fail "Run ./do-kernel-install-${ARCH}.sh first. Exiting..."

echo "Installing the modules..."
vm_ssh "rm -rf /tmp/modules && mkdir /tmp/modules" &&
	vm_put "${files[@]}" /tmp/modules/ &&
	vm_ssh "sudo mkdir -p ${dir} && sudo cp /tmp/modules/*.ko ${dir} &&
		sudo depmod ${KERNEL_RELEASE}"
exit_on_fail "Can not install the modules. Exiting..."

# Use them now, unless a Darwin program is running
vm_ssh "for module in mach binfmt_mach-o; do
		sudo modprobe -r \$module; sudo modprobe \$module; done"
exit_on_fail "Can not load the modules. Restart the VM: ./do-vm.sh restart"

exit_ok "$0"
