#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# The sources are never written: only the build directories have to go
for i in i386 x86_64 amd64 arm64; do
	rm -rf "${BASE_DIR}/build/${i}.${KERNEL_VERSION}"
done
