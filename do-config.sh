#!/bin/bash


# General parameters
# KERNEL_VERSION is what "make kernelversion" prints: three numbers
KERNEL_VERSION=${KERNEL_VERSION:-7.4.0}
VERSION=macho-r1
JOBS=${JOBS:-$(nproc)}
BASE_DIR=${BASE_DIR:-${HOME}/Documents/mach-o}
QEMU_HD_BASE=${BASE_DIR}/qemu/harddisks.clean

if [ -z "$ARCH" ]; then
	ARCH=`echo $0 | sed 's/^.*-\([a-z0-9_]*\).sh$/\1/'`
	case "$ARCH" in
		i386|amd64|x86_64|arm64) ;;
		*) ARCH=amd64 ;;
	esac
fi

TEST_USER=${TEST_USER:-$(id -un)}
# Directories
KERNELSRC_DIR=${KERNELSRC_DIR:-${BASE_DIR}/mach-o_kernel}
# One build directory for each architecture, the sources stay clean
KERNEL_BUILD_DIR=${BASE_DIR}/build/${ARCH}.${KERNEL_VERSION}
# Parameters for automatic installation
KERNEL_ARCHIVES_DIR=${BASE_DIR}/kernel_archives
# Parameters for automatic tests
TEST_DIR=${BASE_DIR}/mach-o_testing/bin-arch

KERNEL_CONFIG=${BASE_DIR}/kernel_config/config.${ARCH}.${KERNEL_VERSION}
KERNEL_SYMVER=${BASE_DIR}/kernel_config/Module.symvers.${ARCH}.${KERNEL_VERSION}

KERNEL_VMLINUZ=vmlinuz-${KERNEL_VERSION}-${VERSION}
KERNEL_INITRD=initrd.img-${KERNEL_VERSION}-${VERSION}




# KARCH is the name of the architecture for the kernel, DEB_ARCH for Debian.
# Debian 13 has no i386 kernel any more: Darwin/i386 programs normally run on
# an amd64 kernel (CONFIG_IA32_EMULATION). The i386 kernel is for tests only.
case "$ARCH" in
	"i386")
		KARCH=i386
		DEB_ARCH=i386
		TEST_HOST_NB=10
		QEMU=/usr/bin/qemu-system-i386
		QEMU_OPTIONS='-m 2048'
		;;
	"amd64"|"x86_64")
		KARCH=x86_64
		DEB_ARCH=amd64
		TEST_HOST_NB=11
		QEMU=/usr/bin/qemu-system-x86_64
		QEMU_OPTIONS='-m 2048'
		;;
	"arm64")
		KARCH=arm64
		DEB_ARCH=arm64
		TEST_HOST_NB=12
		QEMU=/usr/bin/qemu-system-aarch64
		QEMU_OPTIONS='-M virt -cpu max -m 2048 -bios /usr/share/qemu-efi-aarch64/QEMU_EFI.fd'
		if [ "$(uname -m)" != "aarch64" ]; then
			CROSS_COMPILE=aarch64-linux-gnu-
		fi
		;;
	*)
		echo "Unknown architecture: $ARCH" >&2
		exit 1
		;;
esac
export CROSS_COMPILE
TEST_HOST_MAC=52:54:00:12:34:${TEST_HOST_NB}
TEST_HOST_IP=192.168.0.${TEST_HOST_NB}
QEMU_HD=${QEMU_HD_BASE}/debian-${DEB_ARCH}.qcow2


REVISION=1
HEADER=linux-headers-${KERNEL_VERSION}-${VERSION}
IMAGE=linux-image-${KERNEL_VERSION}-${VERSION}
HEADER_DEB=${HEADER}_${KERNEL_VERSION}-${REVISION}_${DEB_ARCH}.deb
IMAGE_DEB=${IMAGE}_${KERNEL_VERSION}-${REVISION}_${DEB_ARCH}.deb
MODULE=binfmt_mach-o.ko
MODULE_PATH=fs/mach-o

# Every call to the kernel makefile goes through this function
kmake() {
	make -C "${KERNELSRC_DIR}" O="${KERNEL_BUILD_DIR}" ARCH="${KARCH}" \
		LOCALVERSION="-${VERSION}" KDEB_PKGVERSION="${KERNEL_VERSION}-${REVISION}" \
		-j"${JOBS}" "$@"
}

# Use the saved config if there is one, or the default one of the kernel
prep_config() {
	mkdir -p "${KERNEL_BUILD_DIR}"
	if [ -f "${KERNEL_CONFIG}" ]; then
		cp "${KERNEL_CONFIG}" "${KERNEL_BUILD_DIR}/.config"
	else
		echo "No ${KERNEL_CONFIG}: using defconfig"
		kmake defconfig || return 1
	fi
	"${KERNELSRC_DIR}"/scripts/config --file "${KERNEL_BUILD_DIR}/.config" \
		--module BINFMT_MACHO --enable DARWIN_SYSCALLS \
		--disable LOCALVERSION_AUTO
	if [ "${KARCH}" = "x86_64" ]; then
		"${KERNELSRC_DIR}"/scripts/config \
			--file "${KERNEL_BUILD_DIR}/.config" --enable IA32_EMULATION
	fi
	kmake olddefconfig
}

# Some usefull functions

exit_ok() {
	echo "$*"
	echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
	echo "!!!!!!!!!!!!!!! OK !!!!!!!!!!!!!!!"
	echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
	if [ "$0" == "bash" ]; then
		return 0
	else
		exit 0
	fi
}

exit_nok() {
	echo "$*"
	echo "-------------- FAIL --------------"
	if [ "$0" == "bash" ]; then
		return 1
	else
		exit 1
	fi
}

exit_on_success() {
	(($?)) || { echo; exit_nok "$*"; }
}
exit_on_fail() {
	(($?)) && { echo; exit_nok "$*"; }
}

alias do_ssh='ssh -t -o StrictHostKeyChecking=no'

link_to_kernel() {
	rm -f kernel
	ln -s linux-${KERNEL_VERSION} ${KERNEL_SRC}
}

extract_kernel_from_deb() {
	 dpkg --fsys-tarfile "$1" | tar xOf - "$2" > "$3"
}

start_vm() {
	start_vm_qemu
}

# Network interface of the host to put in the bridge
HOST_IF=${HOST_IF:-$(ip -o route show default 2>/dev/null | sed 's/.* dev \([^ ]*\).*/\1/;q')}

create_bridge() {
	if ! ip link show br0 > /dev/null 2>&1; then
		sudo ip link add br0 type bridge
		sudo ip link set "${HOST_IF}" master br0
		sudo ip addr flush dev "${HOST_IF}"
		sudo ip link set br0 up
		sudo dhclient br0
	fi
}

destroy_bridge() {
	sudo ip link set "${HOST_IF}" nomaster
	sudo ip link del br0
	sudo dhclient "${HOST_IF}"
}

start_qemu() {
	# The VM starts the kernel chosen in its own GRUB
	set -x
	sudo ${QEMU} \
		-drive file=${QEMU_HD},format=qcow2,if=virtio \
		-nic tap,model=virtio-net-pci,mac=${TEST_HOST_MAC},ifname=tap${TEST_HOST_NB},script=/etc/qemu-ifup \
		${QEMU_OPTIONS} &
	{ set +x; } 2>/dev/null
}

start_vm_qemu() {
	# Start VM if it have not been started yet
	ssh -o ConnectTimeout=1 ${TEST_HOST_IP} "echo"

	if [ $? -ne 0 ]; then
		# Setup for Qemu
		create_bridge

		start_qemu
		sleep 1

		pidof ${QEMU}
		exit_on_fail "Can not launch VM. Exiting..."


		retry=120
		ssh -o ConnectTimeout=1 ${TEST_HOST_IP} "echo" > /dev/null 2>&1
		while [ $? -ne 0 -a $retry -ne 0 ] ; do  
			retry=$((retry-1))
			echo -n "."
			ssh -o ConnectTimeout=1 ${TEST_HOST_IP} "echo" > /dev/null 2>&1
		done
		echo
		if [ $retry -eq 0 ]; then
			echo
			echo "Can not reach VM. Exiting..."
			exit_nok
		fi
	fi

}

stop_vm() {
	ssh -t ${TEST_HOST_IP} sudo poweroff
	stop_vm_qemu
}

stop_vm_qemu() {
	retry=60
	sleep 20
	#destroy_bridge

	if [ -n "`pidof ${QEMU}`" ]; then
		sudo kill `pidof ${QEMU}`
		pidof ${QEMU}
		while [ $? -eq 0 -a $retry -ne 0 ] ; do  
			retry=$((retry-1))
			sleep 1
			echo -n "."
			pidof ${QEMU}
		done
		exit_on_success "Can't stop the VM. Exiting..."
	fi
}

prep_vm_sudo() {
	ssh -t ${TEST_HOST_IP} "echo '${TEST_USER} ALL=(ALL) NOPASSWD: ALL' | sudo tee /etc/sudoers.d/macho-test"
}

prep_vm_bin() {
	# !!! FIXME !!!: Copy binaries to the test host
	ssh -t ${TEST_HOST_IP} "mkdir -p ${TEST_DIR}"
	scp ${TEST_DIR}/* ${TEST_HOST_IP}:${TEST_DIR}/
}

prep_vm_grub() {
	ssh -t ${TEST_HOST_IP} "sudo sed -i '/GRUB_DEFAULT=saved/!s/^GRUB_DEFAULT=.*$/GRUB_DEFAULT=saved\nGRUB_SAVEDEFAULT=true/' /etc/default/grub"
}
