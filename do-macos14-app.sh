#!/bin/bash
cd "$(dirname "$0")" || exit 1

ARCH=arm64
. ./do-config.sh

# Run an application of macOS 14 for arm64, in a window.
#	do-macos14-app.sh TextEdit		open it
#	do-macos14-app.sh --list		the applications of the disk
#	do-macos14-app.sh --check [NAME]	only see if it opens, without a window here
# The disk never changes: what you save there is lost when the window closes.
need "${MACOS14_HD}" "Run ./do-macos14-disk.sh first."

case "$1" in
	--list)
		for dir in "" /Utilities; do
			macos14_ls "${MACOS14_HD}" "/System/Applications${dir}" | sed -n 's/\.app$//p'
		done | sort
		exit
		;;
	--check)
		name=${2:-TextEdit}
		picture=${LOG_DIR}/macos14-${name// /-}.png
		macos14_start "${MACOS14_HD}" on "${name}" "" -display none
		python3 "${TESTING_DIR}/macos14/screen.py" "${MACOS14_QMP}" \
			window:"${TIMEOUT:-300}" wait:10 picture:"${picture}" quit
		ret=$?
		kill "${MACOS14_PID}" 2> /dev/null
		wait "${MACOS14_PID}"
		[ "${ret}" = 0 ] || exit_nok "${name} has no window. See ${MACOS14_CONSOLE}."
		exit_ok "${name} has a window: see ${picture}"
		;;
	""|-*)
		exit_nok "Use: $0 NAME, $0 --list or $0 --check [NAME]"
		;;
esac

[ -n "${DISPLAY}${WAYLAND_DISPLAY}" ] || exit_nok "No screen here. Try $0 --check \"$1\""
echo "$1 opens in about a minute. Close the window to stop."
macos14_start "${MACOS14_HD}" on "$1" "" -display gtk
wait "${MACOS14_PID}"
exit_ok "$0"
