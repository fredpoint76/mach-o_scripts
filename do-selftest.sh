#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Start the compiled kernel alone in QEMU, without the Debian disk, and run the
# tests of the kernel and of the loader. do-kernel-compile.sh has to be done.
[ "${ARCH}" != i386 ] || exit_nok "Use amd64, which tests the i386 programs too."
need "${KERNEL_BUILD_DIR}/${KERNEL_IMAGE}" "Run ./do-kernel-compile-${ARCH}.sh first."

mkdir -p "${LOG_DIR}"

# check NAME TEXT COMMAND...: the command has to succeed, and print the text
check() {
	local name=$1 text=$2 log=${LOG_DIR}/$1-${ARCH}.txt
	shift 2
	if "$@" > "${log}" 2>&1 < /dev/null && grep -a -q "${text}" "${log}" &&
		! grep -a -E '^(FAIL|not ok)|: [1-9][0-9]* (failures|problems)' "${log}"; then
		echo "ok      ${name}"
	else
		echo "FAILED  ${name}: see ${log}"
		return 1
	fi
}

selftests=${KERNELSRC_DIR}/tools/testing/selftests/darwin
loader=${TESTING_DIR}/loader
case "${ARCH}" in
	arm64)
		export TIMEOUT=${TIMEOUT:-600}
		check syscalls "tests done" env ARCH=arm64 "${selftests}/run-qemu.sh" "${KERNEL_BUILD_DIR}" &
		check mach "tests done" env ARCH=arm64 "${selftests}/mach/run-qemu.sh" "${KERNEL_BUILD_DIR}" &
		;;
	*)
		check syscalls "tests done" env -u ARCH "${selftests}/run-qemu.sh" "${KERNEL_BUILD_DIR}" &
		check mach "tests done" env -u ARCH "${selftests}/mach/run-qemu.sh" "${KERNEL_BUILD_DIR}" &
		check loader "== end" "${loader}/vm-test.sh" "${KERNEL_BUILD_DIR}/${KERNEL_IMAGE}" \
			"${KERNEL_BUILD_DIR}/fs/mach-o/binfmt_mach-o.ko" &
		;;
esac

# They do not depend on each other: all at the same time
failed=0
for job in $(jobs -p); do
	wait "${job}" || failed=$((failed + 1))
done
[ "${failed}" = 0 ] || exit_nok "${failed} failures"
exit_ok "$0"
