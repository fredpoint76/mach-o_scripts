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
for deb in "${DEBS[@]}"; do
	mv "${KERNEL_BUILD_DIR}/../${deb}" "${KERNEL_ARCHIVES_DIR}"
	exit_on_fail "Packages not found. Exiting..."
done
# Save the Module.symvers (Helpfull for module compilation)
cp "${KERNEL_BUILD_DIR}/Module.symvers" "${KERNEL_SYMVER}"

echo "The packages are in ${KERNEL_ARCHIVES_DIR}"
exit_ok "$0"
