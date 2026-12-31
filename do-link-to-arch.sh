#!/bin/bash
cd "$(dirname "$0")" || exit 1

find . -maxdepth 1 -type l -name \*.sh -exec rm {} \;

SCRIPTS="do-prep-vm.sh do-vm.sh do-kernel-compile.sh do-kernel-install.sh
	do-module-compile.sh do-module-install.sh do-selftest.sh do-test.sh do-all.sh
	do-mount-qcow.sh"
ARCHS="i386 x86_64 amd64 arm64"

for script in $SCRIPTS
do
	for arch in $ARCHS
	do
		ln -s "$script" "${script%%.sh}-${arch}.sh"
	done
done
