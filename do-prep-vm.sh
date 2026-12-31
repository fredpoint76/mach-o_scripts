#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Make the Debian disk of the VM, from the official image.
#	--new	throw the disk away and make a new one
[ "${ARCH}" != i386 ] || exit_nok "Debian 13 has no i386 image: use amd64."

if [ "$1" = --new ]; then
	stop_vm
	rm -f "${QEMU_HD}"
fi
if [ -f "${QEMU_HD}" ]; then
	start_vm
	exit_ok "${QEMU_HD} is already there. To make a new one: $0 --new"
fi

mkdir -p "${QEMU_DIR}"
cd "${QEMU_DIR}" || exit 1
[ -f "${VM_KEY}" ] || ssh-keygen -q -t ed25519 -N "" -C mach-o-vm -f "${VM_KEY}"

if [ ! -f "${DEBIAN_IMAGE}" ]; then
	wget -O "${DEBIAN_IMAGE}.part" "${DEBIAN_URL}/${DEBIAN_IMAGE}" &&
		wget -q -O SHA512SUMS "${DEBIAN_URL}/SHA512SUMS"
	exit_on_fail "Can not download the Debian image. Exiting..."
	sum=$(awk -v name="${DEBIAN_IMAGE}" '$2 == name { print $1 }' SHA512SUMS)
	echo "${sum}  ${DEBIAN_IMAGE}.part" | sha512sum --check
	exit_on_fail "The Debian image is damaged: run this again. Exiting..."
	mv "${DEBIAN_IMAGE}.part" "${DEBIAN_IMAGE}"
fi

# The image itself is never written: the disk only has the differences
echo "Making the disk..."
qemu-img create -q -f qcow2 -F qcow2 -b "${DEBIAN_IMAGE}" "${QEMU_HD}" 16G
exit_on_fail "Can not make the disk. Exiting..."

# cloud-init reads this at the first start
seed=$(mktemp -d)
trap 'rm -rf "${seed}"' EXIT
echo "instance-id: mach-o-$(date +%s)" > "${seed}/meta-data"
cat > "${seed}/user-data" <<END
#cloud-config
hostname: mach-o-${DEB_ARCH}
users:
  - name: ${VM_USER}
    shell: /bin/bash
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys:
      - $(cat "${VM_KEY}.pub")
write_files:
  # The kernel is chosen by do-kernel-install.sh
  - path: /etc/default/grub.d/90_mach-o.cfg
    content: |
      GRUB_DEFAULT=saved
      GRUB_TIMEOUT=1
  # The text segment of Darwin/i386 programs is at 0x1000
  - path: /etc/sysctl.d/90-mach-o.conf
    content: |
      vm.mmap_min_addr=4096
runcmd:
  - [update-grub]
END
genisoimage -quiet -volid cidata -joliet -rock -o "${seed}/seed.iso" \
	"${seed}/user-data" "${seed}/meta-data"
exit_on_fail "Can not make the first start disk. Exiting..."

start_vm -drive file="${seed}/seed.iso",format=raw,if=virtio,readonly=on
vm_ssh sudo cloud-init status --wait
# 2 only means that there are warnings
[ $? -ne 1 ]
ok=$?
stop_vm
if [ ${ok} -ne 0 ]; then
	rm -f "${QEMU_HD}"
	exit_nok "The first start of Debian has failed. Exiting..."
fi

exit_ok "$0"
