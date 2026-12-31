#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Run Darwin programs in the Debian of the VM, and check what they do.
# A test is: exit status, text to find, program.
case "$ARCH" in
	"amd64"|"x86_64")
		dir=${TESTING_DIR}/bin-arch
		TESTS="12:world:hello-static-Darwin-i386
			12:world:hello-static-sysenter-Darwin-i386
			0:argc:args-Darwin-i386
			4:World:func-Darwin-i386
			12:world:hello-static-64-Darwin-i386
			12:world:hello-static-sysenter-64-Darwin-i386"
		;;
	"arm64")
		make -s -C "${TESTING_DIR}/loader" out/arm64/dyn-arm64 \
			out/arm64/dyn-arm64e out/arm64/dyld
		exit_on_fail "Can not compile the test programs. Exiting..."
		dir=${TESTING_DIR}/loader/out/arm64
		TESTS="42:argv:dyn-arm64 42:argv:dyn-arm64e"
		;;
	*)
		exit_nok "No VM for $ARCH: use amd64, which runs i386 programs"
		;;
esac
mkdir -p "${LOG_DIR}"
LOG=${LOG_DIR}/test-${ARCH}.txt

start_vm

files=()
for t in ${TESTS}; do
	files+=("${dir}/${t##*:}")
done
[ "${ARCH}" != arm64 ] || files+=("${dir}/dyld")
vm_ssh "rm -rf ${VM_TEST_DIR} && mkdir -p ${VM_TEST_DIR}" &&
	vm_put "${files[@]}" "${VM_TEST_DIR}/"
exit_on_fail "Can not copy the test programs. Exiting..."

vm_ssh "sudo dmesg --clear
	sudo modprobe -a binfmt_mach-o mach
	[ ! -e ${VM_TEST_DIR}/dyld ] || sudo install -D ${VM_TEST_DIR}/dyld /usr/lib/dyld"
exit_on_fail "Can not load the modules: run ./do-kernel-install-${ARCH}.sh. Exiting..."

failed=0
echo "$(date '+%F %T') $(vm_ssh uname -r)" > "${LOG}"
for t in ${TESTS}; do
	IFS=: read -r status text prog <<< "${t}"
	out=$(vm_ssh "cd ${VM_TEST_DIR} && timeout 60 ./${prog} one" 2>&1 | tr -d '\0'; exit "${PIPESTATUS[0]}")
	got=$?
	printf '== %s: exit status %s\n%s\n' "${prog}" "${got}" "${out}" >> "${LOG}"
	if [ "${got}" = "${status}" ] && [[ "${out}" == *"${text}"* ]]; then
		echo "ok      ${prog}"
	else
		echo "FAILED  ${prog}: exit status ${got}, not ${status}, or no \"${text}\""
		failed=$((failed + 1))
	fi
done
vm_ssh sudo dmesg >> "${LOG}"
if grep -E 'BUG:|WARNING:|Oops' "${LOG}"; then
	echo "FAILED  the kernel complains"
	failed=$((failed + 1))
fi

echo "Details: ${LOG}"
[ "${failed}" = 0 ] || exit_nok "${failed} failures"
exit_ok "$0"
