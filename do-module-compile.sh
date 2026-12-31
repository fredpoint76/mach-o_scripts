#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh


# After do-kernel-compile.sh, the build directory is ready. If not, prepare it
# with the symbols saved from the last full compilation.
if [ ! -f "${KERNEL_BUILD_DIR}/Module.symvers" ]; then
	need "${KERNEL_SYMVER}" "Run ./do-kernel-compile-${ARCH}.sh first."
	prep_config
	exit_on_fail "Error in configuration. Exiting..."
	cp "${KERNEL_SYMVER}" "${KERNEL_BUILD_DIR}/Module.symvers"
	kmake modules_prepare
	exit_on_fail "Error in preparation. Exiting..."
fi

# Now compiling the modules
# shellcheck disable=SC2086
kmake ${MODULES}
exit_on_fail "Error in compiling. Exiting..."

exit_ok "$0"
