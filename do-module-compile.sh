#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh


# After do-kernel-compile.sh, the build directory is ready. If not, prepare it
# with the symbols saved from the last full compilation.
if [ ! -f "${KERNEL_BUILD_DIR}/Module.symvers" ]; then
	prep_config
	exit_on_fail "Error in configuration. Exiting..."
	cp "${KERNEL_SYMVER}" "${KERNEL_BUILD_DIR}/Module.symvers"
	exit_on_fail "Run do-kernel-compile.sh first. Exiting..."
	kmake modules_prepare
	exit_on_fail "Error in preparation. Exiting..."
fi

# Now compiling the module
kmake "${MODULE_PATH}/${MODULE}"
exit_on_fail "Error in compiling. Exiting..."

exit_ok "$0"
