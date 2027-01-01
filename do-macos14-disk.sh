#!/bin/bash
cd "$(dirname "$0")" || exit 1

ARCH=arm64
. ./do-config.sh

# Make the disk of do-macos14-app.sh from the file that Apple gives to restore a Mac.
#	do-macos14-disk.sh FILE.ipsw	use this file, which is not changed
#	do-macos14-disk.sh --download	get it from Apple first (14.8 GB)
#	--new				before these: replace the disk
# These files belong to Apple: keep them, and the disk, on this machine.
MACOS_BUILD=23G93
IPSW_NAME=UniversalMac_14.6.1_${MACOS_BUILD}_Restore.ipsw
IPSW_URL=https://updates.cdn-apple.com/2024SummerFCS/fullrestores/062-52859/932E0A8F-6644-4759-82DA-F8FA8DEA806A/${IPSW_NAME}
IPSW_SHA256=e387251e63387150ba76cf784bdb97d2016e5d43c6f809c90a115eb067a097b8

new=
if [ "$1" = --new ]; then
	new=1
	shift
fi
[ -n "${new}" ] || [ ! -f "${MACOS14_HD}" ] ||
	exit_ok "${MACOS14_HD} is already there. To replace it: $0 --new FILE.ipsw"
[ $# = 1 ] || exit_nok "Use: $0 FILE.ipsw, or $0 --download"
PATH=${PATH}:/usr/sbin
for tool in 7z clang llvm-nm mke2fs debugfs; do
	command -v "${tool}" > /dev/null || exit_nok "${tool} is missing. Run ./do-setup.sh first."
done
need "${KERNEL_BUILD_DIR}/${KERNEL_IMAGE}" "Run ./do-kernel-compile-arm64.sh first."

mkdir -p "${QEMU_DIR}" "${LOG_DIR}"
if [ "$1" = --download ]; then
	ipsw=${QEMU_DIR}/${IPSW_NAME}
	if [ ! -f "${ipsw}" ]; then
		wget --continue -O "${ipsw}.part" "${IPSW_URL}"
		exit_on_fail "Can not get ${IPSW_URL}. Run again to go on. Exiting..."
		echo "Checking the file"
		echo "${IPSW_SHA256}  ${ipsw}.part" | sha256sum --check --quiet ||
			exit_nok "${ipsw}.part is not the file of Apple. Remove it."
		mv "${ipsw}.part" "${ipsw}"
	fi
else
	need "$1" "Give the path of a file .ipsw."
	ipsw=$(realpath "$1")
fi

# All that follows is in macos14.tmp, which is there only during the work
log=${LOG_DIR}/macos14-disk.txt
macos14=${TESTING_DIR}/macos14
: > "${log}"
cd "${QEMU_DIR}" || exit 1
rm -rf macos14.tmp
mkdir -p macos14.tmp/root || exit 1

# 7z ends with an error for the links that links.py makes: check the files instead
extract() {
	7z x -y -snld "-omacos14.tmp/$1" "${@:2}" >> "${log}" 2>&1
}

extract . "${ipsw}" BuildManifest.plist
mapfile -t images < <(python3 "${macos14}/images.py" macos14.tmp/BuildManifest.plist)
[ "${#images[@]}" = 3 ] || exit_nok "${ipsw} is not a file to restore a Mac. See ${log}."
# stubs.c has addresses of this version
[ "${images[0]}" = "${MACOS_BUILD}" ] ||
	exit_nok "This is macOS ${images[0]}, and only 14.6.1 (${MACOS_BUILD}) works."

echo "1/4 Taking the system out of the image"
extract . "${ipsw}" "${images[1]}"
mv "macos14.tmp/${images[1]}" macos14.tmp/system.dmg
exit_on_fail "No system in ${ipsw}. See ${log}. Exiting..."
extract . macos14.tmp/system.dmg 4.apfs
need macos14.tmp/4.apfs "See ${log}."
rm macos14.tmp/system.dmg
paths=(bin sbin usr private/etc System/Applications)
for dir in CoreServices Fonts ColorSync "Keyboard Layouts" Frameworks PrivateFrameworks \
	LaunchDaemons LaunchAgents Sounds Components Sandbox; do
	paths+=("System/Library/${dir}")
done
extract root macos14.tmp/4.apfs "${paths[@]}"
python3 "${macos14}/links.py" macos14.tmp/4.apfs macos14.tmp/root "${paths[@]}"
rm macos14.tmp/4.apfs

echo "2/4 Taking its shared libraries"
libraries=System/Library/dyld/dyld_shared_cache_arm64e
cryptex=root/System/Volumes/Preboot/Cryptexes/OS
tools=${BASE_DIR}/build/macos14
make -s -C "${macos14}" OUT="${tools}" CROSS_COMPILE="${CROSS_COMPILE}"
exit_on_fail "Can not compile ${macos14}. Exiting..."
extract . "${ipsw}" "${images[2]}"
mv "macos14.tmp/${images[2]}" macos14.tmp/libraries.dmg
exit_on_fail "No libraries in ${ipsw}. See ${log}. Exiting..."
extract "${cryptex}" macos14.tmp/libraries.dmg "${libraries}" "${libraries}.01" "${libraries}.map"
need "macos14.tmp/${cryptex}/${libraries}.01" "See ${log}."
for file in "${libraries}" "${libraries}.01" "${libraries}.map"; do
	# It is there compressed if 7z could not do better
	if [ ! -s "macos14.tmp/${cryptex}/${file}" ]; then
		"${tools}/zbitmap" "macos14.tmp/${cryptex}/${file}"
		exit_on_fail "Can not decompress ${file}. Exiting..."
	fi
done
mkdir -p macos14.tmp/root/System/Cryptexes
ln -s ../Volumes/Preboot/Cryptexes/OS macos14.tmp/root/System/Cryptexes/OS
rm macos14.tmp/libraries.dmg

echo "3/4 Making the disk"
(
	cd macos14.tmp/root &&
		mkdir -p dev proc sys t Users Library Applications System/Volumes/Data \
			private/tmp private/etc private/var/{run,tmp,db,log} &&
		ln -sfn private/tmp tmp && ln -sfn private/var var && ln -sfn private/etc etc
) && truncate -s 24G macos14.tmp/disk &&
	# In this name space, the files that belong to us belong to root
	unshare --map-root-user mke2fs -q -F -t ext4 -O ^has_journal -b 4096 -N 600000 \
		-d macos14.tmp/root macos14.tmp/disk >> "${log}" 2>&1
exit_on_fail "Can not make the disk. See ${log}. Exiting..."
rm -rf macos14.tmp/root

echo "4/4 First start: macOS makes its list of applications (about 5 minutes)"
macos14_start "${QEMU_DIR}/macos14.tmp/disk" off TextEdit \
	"wait	1200	/private/tmp/display/power" -display none
# It saves the list several times: what counts is that TextEdit has all it needs
python3 "${macos14}/screen.py" "${MACOS14_QMP}" window:900 wait:60 power
ret=$?
[ "${ret}" = 0 ] || kill "${MACOS14_PID}"
wait "${MACOS14_PID}"
[ "${ret}" = 0 ] || exit_nok "macOS has not made its list. See ${MACOS14_CONSOLE}."
macos14_ls macos14.tmp/disk "${MACOS14_APPLICATIONS%/*}" | grep -q -x "${MACOS14_APPLICATIONS##*/}"
exit_on_fail "The disk does not have the list. See ${MACOS14_CONSOLE}. Exiting..."

mv macos14.tmp/disk "${MACOS14_HD}"
rm -rf macos14.tmp
echo "Now, for example: ./do-macos14-app.sh TextEdit"
exit_ok "$0"
