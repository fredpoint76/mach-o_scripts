#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh
#set -x

start_vm

# "updates" comes before the module of the kernel package
MODULE_INSTALL_PATH=/lib/modules/${KERNEL_VERSION}-${VERSION}/updates
echo "Creating directory..."
ssh -t ${TEST_HOST_IP} sudo mkdir -p ${MODULE_INSTALL_PATH}

echo "Uploading module to test host..."
scp ${KERNEL_BUILD_DIR}/${MODULE_PATH}/${MODULE} \
	${TEST_HOST_IP}:/tmp/

echo "Installing the module..."
ssh -t ${TEST_HOST_IP} sudo mv /tmp/${MODULE} ${MODULE_INSTALL_PATH}
ssh -t ${TEST_HOST_IP} sudo depmod ${KERNEL_VERSION}-${VERSION}

exit_ok $0
