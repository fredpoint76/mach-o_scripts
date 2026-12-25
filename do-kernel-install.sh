#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

#set -x

start_vm

echo "Do some cleanup..."
echo "Remove all previously upload deb files..."
ssh -t ${TEST_HOST_IP} sudo "rm -f ${KERNEL_ARCHIVES_DIR}/*.deb"

echo "Remove the module installed by do-module-install.sh..."
ssh -t ${TEST_HOST_IP} sudo "rm -f /lib/modules/${KERNEL_VERSION}-${VERSION}/updates/${MODULE}"

echo "Upload the new kernel..."
ssh -t ${TEST_HOST_IP} mkdir -p ${KERNEL_ARCHIVES_DIR}
scp ${KERNEL_ARCHIVES_DIR}/${HEADER_DEB} \
	${KERNEL_ARCHIVES_DIR}/${IMAGE_DEB}  \
	${TEST_HOST_IP}:${KERNEL_ARCHIVES_DIR}

echo "Install the new kernel..."
ssh -t ${TEST_HOST_IP} sudo "dpkg -i ${KERNEL_ARCHIVES_DIR}/${HEADER_DEB}"
ssh -t ${TEST_HOST_IP} sudo "dpkg -i ${KERNEL_ARCHIVES_DIR}/${IMAGE_DEB}"

echo "Remove the deb files..."
ssh -t ${TEST_HOST_IP} sudo "rm -f ${KERNEL_ARCHIVES_DIR}/${HEADER_DEB} ${KERNEL_ARCHIVES_DIR}/${IMAGE_DEB}"


# The package has made the initrd and updated GRUB: choose the new kernel
ssh -t ${TEST_HOST_IP} "sudo grub-set-default \"Advanced options for Debian GNU/Linux>Debian GNU/Linux, with Linux ${KERNEL_VERSION}-${VERSION}\""

stop_vm

exit_ok $0
