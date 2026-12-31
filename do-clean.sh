#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# The sources are never written: only the build directories have to go. The
# packages, the saved configurations and the disks of the VM are kept.
for i in i386 x86_64 amd64 arm64; do
	rm -rf "${BASE_DIR:?}/build/${i}".*
done
