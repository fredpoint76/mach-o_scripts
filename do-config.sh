#!/bin/bash
# Settings and functions common to all the scripts, which read this file.
# Every value written as NAME=${NAME:-...} can be changed from the command
# line: JOBS=4 ./do-kernel-compile.sh

VERSION=macho-r1
JOBS=${JOBS:-$(nproc)}
# mach-o_kernel, mach-o_testing and what is built are next to the scripts
if [ -z "${BASE_DIR}" ]; then
	BASE_DIR=$(dirname "$(pwd -P)")
	[ -d "${BASE_DIR}/mach-o_kernel" ] || BASE_DIR=${HOME}/Documents/mach-o
fi

if [ -z "$ARCH" ]; then
	ARCH=$(echo "$0" | sed 's/^.*-\([a-z0-9_]*\).sh$/\1/')
	case "$ARCH" in
		i386|amd64|x86_64|arm64) ;;
		*) ARCH=amd64 ;;
	esac
fi

# Directories
KERNELSRC_DIR=${KERNELSRC_DIR:-${BASE_DIR}/mach-o_kernel}
TESTING_DIR=${TESTING_DIR:-${BASE_DIR}/mach-o_testing}
# What "make kernelversion" prints: three numbers. It follows the sources.
if [ -z "${KERNEL_VERSION}" ] && [ -f "${KERNELSRC_DIR}/Makefile" ]; then
	KERNEL_VERSION=$(env -u ARCH make -s -C "${KERNELSRC_DIR}" kernelversion)
fi
KERNEL_RELEASE=${KERNEL_VERSION}-${VERSION}
# One build directory for each architecture, the sources stay clean
KERNEL_BUILD_DIR=${BASE_DIR}/build/${ARCH}.${KERNEL_VERSION}
# Parameters for automatic installation
KERNEL_ARCHIVES_DIR=${BASE_DIR}/kernel_archives
KERNEL_CONFIG=${BASE_DIR}/kernel_config/config.${ARCH}.${KERNEL_VERSION}
KERNEL_SYMVER=${BASE_DIR}/kernel_config/Module.symvers.${ARCH}.${KERNEL_VERSION}
# Results of the tests
LOG_DIR=${BASE_DIR}/logs

# KARCH is the name of the architecture for the kernel, DEB_ARCH for Debian.
# Debian 13 has no i386 kernel any more: Darwin/i386 programs normally run on
# an amd64 kernel (CONFIG_IA32_EMULATION). The i386 kernel can be compiled,
# but there is no Debian disk to start it.
MODULES="fs/mach-o/binfmt_mach-o.ko kernel/darwin/mach/mach.ko"
case "$ARCH" in
	"i386")
		KARCH=i386
		DEB_ARCH=i386
		MODULES="fs/mach-o/binfmt_mach-o.ko"
		;;
	"amd64"|"x86_64")
		KARCH=x86_64
		DEB_ARCH=amd64
		KERNEL_IMAGE=arch/x86/boot/bzImage
		VM_SSH_PORT=${VM_SSH_PORT:-2211}
		QEMU=qemu-system-x86_64
		QEMU_OPTIONS="-accel kvm -accel tcg -cpu max -smp 4 -m 2048"
		;;
	"arm64")
		KARCH=arm64
		DEB_ARCH=arm64
		KERNEL_IMAGE=arch/arm64/boot/Image
		VM_SSH_PORT=${VM_SSH_PORT:-2212}
		QEMU=qemu-system-aarch64
		QEMU_OPTIONS="-M virt -cpu max -smp 4 -m 2048 -bios /usr/share/qemu-efi-aarch64/QEMU_EFI.fd"
		if [ "$(uname -m)" != "aarch64" ]; then
			CROSS_COMPILE=${CROSS_COMPILE:-aarch64-linux-gnu-}
		fi
		;;
	*)
		echo "Unknown architecture: $ARCH" >&2
		exit 1
		;;
esac
export CROSS_COMPILE

REVISION=1
HEADER=linux-headers-${KERNEL_RELEASE}
IMAGE=linux-image-${KERNEL_RELEASE}
HEADER_DEB=${HEADER}_${KERNEL_VERSION}-${REVISION}_${DEB_ARCH}.deb
IMAGE_DEB=${IMAGE}_${KERNEL_VERSION}-${REVISION}_${DEB_ARCH}.deb
DEBS=("${IMAGE_DEB}" "${HEADER_DEB}")
if [ -n "${CROSS_COMPILE}" ]; then
	# The package of headers has programs for the other architecture, which
	# need its libraries here: do without it
	export DEB_BUILD_PROFILES=pkg.linux-upstream.nokernelheaders
	DEBS=("${IMAGE_DEB}")
fi

# The VM: a Debian disk, reached by ssh on a port of this machine only. The
# network of this machine is not changed, and nothing here needs root.
DEBIAN_IMAGE=debian-13-generic-${DEB_ARCH}.qcow2
DEBIAN_URL=${DEBIAN_URL:-https://cloud.debian.org/images/cloud/trixie/latest}
QEMU_DIR=${BASE_DIR}/qemu
QEMU_HD=${QEMU_DIR}/debian-${DEB_ARCH}.qcow2
QEMU_PID=${QEMU_DIR}/debian-${DEB_ARCH}.pid
QEMU_CONSOLE=${LOG_DIR}/console-${DEB_ARCH}.txt
VM_USER=macho
VM_KEY=${QEMU_DIR}/id_ed25519
VM_TEST_DIR=/home/${VM_USER}/bin-arch
# Seconds to wait for the VM: an emulated one is slow
VM_TIMEOUT=${VM_TIMEOUT:-600}

# Some usefull functions

exit_ok() {
	echo "$*"
	echo "!!!!!!!!!!!!!!! OK !!!!!!!!!!!!!!!"
	exit 0
}

exit_nok() {
	echo "$*" >&2
	echo "-------------- FAIL --------------" >&2
	exit 1
}

exit_on_fail() {
	(($?)) && { echo; exit_nok "$*"; }
}

# need FILE MESSAGE: stop with a clear message when a file is missing
need() {
	[ -e "$1" ] || exit_nok "$1 is missing. $2"
}

# Every call to the kernel makefile goes through this function
kmake() {
	make -C "${KERNELSRC_DIR}" O="${KERNEL_BUILD_DIR}" ARCH="${KARCH}" \
		LOCALVERSION="-${VERSION}" KDEB_PKGVERSION="${KERNEL_VERSION}-${REVISION}" \
		-j"${JOBS}" "$@"
}

# Use the saved config if there is one, or the default one of the kernel
prep_config() {
	need "${KERNELSRC_DIR}/Makefile" "Run ./do-setup.sh first."
	mkdir -p "${KERNEL_BUILD_DIR}"
	if [ -f "${KERNEL_CONFIG}" ]; then
		cp "${KERNEL_CONFIG}" "${KERNEL_BUILD_DIR}/.config"
	else
		echo "No ${KERNEL_CONFIG}: using defconfig"
		# kvm_guest.config has the disk and the network of the VM
		kmake defconfig && kmake kvm_guest.config || return 1
	fi
	set -- --module BINFMT_MACHO --enable DARWIN_SYSCALLS --module DARWIN_MACH \
		--enable TMPFS_XATTR --disable LOCALVERSION_AUTO
	case "${KARCH}" in
		x86_64)	set -- "$@" --enable IA32_EMULATION ;;
		# Programs of macOS for arm64 have pages of 16 KB
		# The screen of do-macos14-app.sh has to work without modules.
		arm64)	set -- "$@" --disable ARM64_4K_PAGES --enable ARM64_16K_PAGES \
				--enable DRM --enable DRM_VIRTIO_GPU --enable VIRTIO_INPUT \
				--enable INPUT_EVDEV ;;
	esac
	"${KERNELSRC_DIR}"/scripts/config --file "${KERNEL_BUILD_DIR}/.config" "$@"
	kmake olddefconfig
}

SSH_OPTIONS=(-i "${VM_KEY}" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
	-o LogLevel=ERROR -o BatchMode=yes -o ConnectTimeout=5)

# vm_ssh COMMAND: run a command in the VM. The user is root with sudo.
vm_ssh() {
	ssh "${SSH_OPTIONS[@]}" -p "${VM_SSH_PORT}" "${VM_USER}@127.0.0.1" "$@"
}

# vm_put FILE... DIRECTORY: copy files to the VM
vm_put() {
	local dir=${*: -1}
	scp -q "${SSH_OPTIONS[@]}" -P "${VM_SSH_PORT}" "${@:1:$#-1}" \
		"${VM_USER}@127.0.0.1:${dir}"
}

vm_running() {
	[ -f "${QEMU_PID}" ] && kill -0 "$(cat "${QEMU_PID}")" 2> /dev/null
}

# start_vm [QEMU OPTION...]
start_vm() {
	need "${QEMU_HD}" "Run ./do-prep-vm-${ARCH}.sh first."
	if ! vm_running; then
		mkdir -p "${LOG_DIR}"
		echo "Starting the VM, its console is in ${QEMU_CONSOLE}"
		# The VM starts the kernel chosen in its own GRUB
		# shellcheck disable=SC2086
		${QEMU} ${QEMU_OPTIONS} \
			-drive file="${QEMU_HD}",format=qcow2,if=virtio \
			-nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"${VM_SSH_PORT}"-:22 \
			-device virtio-rng-pci -display none -serial file:"${QEMU_CONSOLE}" \
			-daemonize -pidfile "${QEMU_PID}" "$@"
		exit_on_fail "Can not launch the VM. Exiting..."
	fi
	wait_vm || exit_nok "Can not reach the VM: see the end of ${QEMU_CONSOLE}. Exiting..."
}

# Wait until the VM answers, or has stopped
wait_vm() {
	local end=$((SECONDS + VM_TIMEOUT))
	echo -n "Waiting for the VM"
	until vm_ssh true 2> /dev/null; do
		echo -n "."
		if ! vm_running || [ "${SECONDS}" -ge "${end}" ]; then
			echo
			return 1
		fi
		sleep 2
	done
	echo
}

stop_vm() {
	local end=$((SECONDS + 120))
	vm_running || return 0
	echo "Stopping the VM"
	vm_ssh sudo poweroff 2> /dev/null
	while vm_running && [ "${SECONDS}" -lt "${end}" ]; do
		sleep 1
	done
	kill_vm
}

# As if the power was cut: only for a VM that does not answer
kill_vm() {
	if vm_running; then
		kill "$(cat "${QEMU_PID}")"
		sleep 2
	fi
	rm -f "${QEMU_PID}"
}

# The applications of macOS 14, for arm64 only. See do-macos14-disk.sh.
MACOS14_HD=${QEMU_DIR}/macos14-arm64.ext4
MACOS14_CONSOLE=${LOG_DIR}/console-macos14.txt
MACOS14_QMP=${QEMU_DIR}/macos14.qmp
MACOS14_APPLICATIONS=/private/var/folders/zz/zyxvpxvq6csfxvn_n0000000000000/0/com.apple.LaunchServices.dv/com.apple.LaunchServices-5028-v2.csstore
# The window here tells its own size to Linux: this is the one of the screen of macOS
MACOS14_VIDEO=video=1920x1080
# The services that applications ask for, as macOS names them
MACOS14_JOBS="coreservices.launchservicesd coreservicesd lsd bsd.dirhelper
	distnoted.xpc.agent distnoted.xpc.daemon pboard notifyd"

# macos14_ls DISK DIRECTORY: the names in a directory of the disk
macos14_ls() {
	PATH=${PATH}:/usr/sbin debugfs -R "ls -p \"$2\"" "$1" 2> /dev/null |
		awk -F/ 'NF > 5 && $6 !~ /^\./ { print $6 }'
}

# macos14_start DISK SNAPSHOT NAME LAST [QEMU OPTION...]: start an application of this
# disk. With a last command, the VM stops after it, and not with the application.
# The VM goes on alone: its process is in MACOS14_PID.
macos14_start() {
	local disk=$1 snapshot=$2 name=$3 last=$4 dir program file tools
	shift 4
	need "${KERNEL_BUILD_DIR}/${KERNEL_IMAGE}" "Run ./do-kernel-compile-arm64.sh first."
	for dir in /System/Applications /System/Applications/Utilities; do
		dir="${dir}/${name}.app/Contents/MacOS"
		program=$(macos14_ls "${disk}" "${dir}" | head -n 1)
		[ -z "${program}" ] || break
	done
	[ -n "${program}" ] || exit_nok "No application ${name}. See ./do-macos14-app.sh --list"

	mkdir -p "${LOG_DIR}" "${QEMU_DIR}"
	tools=${BASE_DIR}/build/macos14
	make -s -C "${TESTING_DIR}/macos14" OUT="${tools}" CROSS_COMPILE="${CROSS_COMPILE}"
	exit_on_fail "Can not compile ${TESTING_DIR}/macos14. Exiting..."

	# All that the VM needs is in its first files, but for the disk of macOS
	(
		cd "${QEMU_DIR}" && rm -rf macos14.root && mkdir -p macos14.root/t || exit 1
		cp "${tools}/init" macos14.root
		cp "${tools}"/{mini-launchd,session,with-stubs,window-server,display} \
			"${tools}"/{display-linux,stubs.dylib,stubs-arm64e.dylib} macos14.root/t
		for file in ${MODULES}; do
			cp "${KERNEL_BUILD_DIR}/${file}" macos14.root
		done
		{
			printf '&\t/t/display-linux\n'
			[ -z "${last}" ] || printf '&\t'
			printf '/t/session\t/t/mini-launchd\t'
			for file in ${MACOS14_JOBS}; do
				printf -- '-j\tcom.apple.%s\t' "${file}"
			done
			printf '/t/with-stubs\t/t/window-server\t-virtualonly\t--\t/t/with-stubs\t'
			printf '/t/display\t/t/with-stubs\tSTUBS=/t/stubs-arm64e.dylib\t'
			printf '%s\n%s\n' "${dir}/${program}" "${last}"
		} > macos14.root/cmd
		cd macos14.root && find . | cpio --quiet -o -H newc > ../macos14.cpio
	)
	exit_on_fail "Can not prepare the VM. Exiting..."

	echo "Starting ${name}, the console is in ${MACOS14_CONSOLE}"
	${QEMU} -M virt,gic-version=3 -cpu max -accel tcg,thread=multi -smp 4 -m 6G \
		-no-reboot -monitor none -serial file:"${MACOS14_CONSOLE}" \
		-kernel "${KERNEL_BUILD_DIR}/${KERNEL_IMAGE}" -initrd "${QEMU_DIR}/macos14.cpio" \
		-append "console=ttyAMA0 loglevel=4 arm64.nomops panic=-1 rdinit=/init ${MACOS14_VIDEO}" \
		-drive file="${disk}",format=raw,if=virtio,snapshot="${snapshot}" \
		-device virtio-gpu-pci,edid=on,xres=1920,yres=1080 \
		-device virtio-keyboard-pci -device virtio-tablet-pci -nic none \
		-qmp unix:"${MACOS14_QMP}",server=on,wait=off "$@" > /dev/null &
	MACOS14_PID=$!
}
