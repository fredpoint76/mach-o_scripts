#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# From the sources to the results: compile the kernel, test it alone, then
# install it in the VM and test it there. Stops at the first failure.
export ARCH
[ -f "${QEMU_HD}" ] || steps=do-prep-vm.sh
steps="do-kernel-compile.sh do-selftest.sh ${steps} do-kernel-install.sh do-test.sh"
mkdir -p "${LOG_DIR}"
for step in ${steps}; do
	log=${LOG_DIR}/${step%.sh}-${ARCH}.log
	echo "$(date '+%T') ${step}..."
	if ! ./"${step}" > "${log}" 2>&1 < /dev/null; then
		tail -n 20 "${log}"
		exit_nok "${step} has failed, all its messages are in ${log}"
	fi
done
grep -h -E '^(ok|FAILED) ' "${LOG_DIR}/do-selftest-${ARCH}.log" "${LOG_DIR}/do-test-${ARCH}.log"
stop_vm

exit_ok "Linux ${KERNEL_RELEASE} for ${ARCH}: packages in ${KERNEL_ARCHIVES_DIR}"
