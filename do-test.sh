#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh
#set -x

# Darwin programs of mach-o_testing which can run on this architecture
case "$ARCH" in
	"i386")
		TESTS="hello-static-Darwin-i386 func-Darwin-i386 args-Darwin-i386"
		;;
	"amd64"|"x86_64")
		TESTS="hello-static-Darwin-i386 func-Darwin-i386 args-Darwin-i386
			hello-static-64-Darwin-i386"
		;;
	*)
		exit_nok "No Darwin test program for $ARCH yet"
		;;
esac
LOG=/tmp/log-test.${ARCH}.txt

start_vm

# The text segment of Darwin/i386 programs is at 0x1000, which only root can
# map unless mmap_min_addr is lowered
ssh -t "${TEST_HOST_IP}" "
	sudo modprobe -r binfmt_mach-o
	sudo modprobe binfmt_mach-o debug=1
	sudo sysctl vm.mmap_min_addr=4096
	cd ${TEST_DIR} || exit 1
	rm -f ${LOG}
	for i in $(echo ${TESTS}); do
		./\$i >> ${LOG} 2>&1
		echo \"\$i: exit status \$?\" | tee -a ${LOG}
	done
	sudo dmesg >> ${LOG}
	"

scp "${TEST_HOST_IP}:${LOG}" .

exit_ok "$0"
