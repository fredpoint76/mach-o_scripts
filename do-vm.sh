#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Use the VM by hand
case "$1" in
	start)		start_vm ;;
	stop)		stop_vm ;;
	restart)	stop_vm; start_vm ;;
	kill)		kill_vm ;;
	status)
		if vm_running; then
			echo "The ${ARCH} VM is on: $(vm_ssh uname -r)"
		else
			echo "The ${ARCH} VM is off"
		fi
		;;
	ssh)
		start_vm
		shift
		vm_ssh "$@"
		;;
	*)
		echo "usage: $0 start|stop|restart|status|kill|ssh [COMMAND]" >&2
		exit 1
		;;
esac
