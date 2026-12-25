#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Install the kernel on this machine
cd "${KERNEL_ARCHIVES_DIR}" || exit 1
sudo apt-get purge --yes "${IMAGE}" "${HEADER}"
sudo apt-get install --yes "./${HEADER_DEB}" "./${IMAGE_DEB}"
