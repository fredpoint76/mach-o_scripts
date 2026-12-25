#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh


prep_config
exit_on_fail "Error in configuration. Exiting..."

# Now compiling a brand new kernel, as Debian packages. They are written in
# the parent of the build directory.
kmake bindeb-pkg
exit_on_fail "Error in compiling. Exiting..."

# Save the debian packages
mkdir -p "${KERNEL_ARCHIVES_DIR}" "$(dirname "${KERNEL_SYMVER}")"
mv "${KERNEL_BUILD_DIR}/../${HEADER_DEB}" "${KERNEL_BUILD_DIR}/../${IMAGE_DEB}" \
	"${KERNEL_ARCHIVES_DIR}"
exit_on_fail "Packages not found. Exiting..."
# Save the Module.symvers (Helpfull for module compilation)
cp "${KERNEL_BUILD_DIR}/Module.symvers" "${KERNEL_SYMVER}"

exit_ok "$0"
