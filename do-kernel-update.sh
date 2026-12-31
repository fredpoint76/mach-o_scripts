#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

# Bring the sources to another version of Linux:
#	--check		only say if there is a newer stable version
#	VERSION		such as 7.4.1; without it, the last stable one
# Each version of Linux is a commit "Import Linux VERSION" on top of the previous
# one, and is merged with our work. Nothing is sent to GitHub.
LINUX_GIT=${LINUX_GIT:-https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git}
need "${KERNELSRC_DIR}/.git" "Run ./do-setup.sh first."
git() { command git -C "${KERNELSRC_DIR}" "$@"; }

# 7.4.0 for "make kernelversion" is v7.4 for git
current=${KERNEL_VERSION%.0}
target=$1
if [ -z "${target}" ] || [ "${target}" = --check ]; then
	target=$(wget -q -O - https://www.kernel.org/releases.json |
		python3 -c 'import json, sys; print(json.load(sys.stdin)["latest_stable"]["version"])')
	[ -n "${target}" ] || exit_nok "Can not read the versions on kernel.org."
	echo "Our sources: ${current}. Last stable version: ${target}."
fi
[ "$1" != --check ] || exit 0
[ "${target}" != "${current}" ] || exit_ok "Nothing to do."
[ "$(printf '%s\n' "${current}" "${target}" | sort -V | tail -n 1)" = "${target}" ] ||
	exit_nok "${target} is older than ${current}."

# git wants a name for the commits
if ! git var GIT_COMMITTER_IDENT > /dev/null 2>&1; then
	export GIT_AUTHOR_NAME=mach-o_scripts GIT_AUTHOR_EMAIL=mach-o_scripts@localhost
	export GIT_COMMITTER_NAME=mach-o_scripts GIT_COMMITTER_EMAIL=mach-o_scripts@localhost
fi

[ -z "$(git status --porcelain --untracked-files=no)" ] ||
	exit_nok "There are changes that are not committed in ${KERNELSRC_DIR}."
last=$(git log -1 --format=%H --grep='^Import Linux ')
[ -n "${last}" ] || exit_nok "No commit \"Import Linux\" in ${KERNELSRC_DIR}."

echo "Getting Linux ${target}..."
git fetch --depth 1 "${LINUX_GIT}" "refs/tags/v${target}"
exit_on_fail "Can not get v${target}. Exiting..."
new=$(git commit-tree "FETCH_HEAD^{tree}" -p "${last}" -m "Import Linux ${target}")
exit_on_fail "Can not make the commit. Exiting..."

git merge -m "Merge Linux ${target}" "${new}"
if [ $? -ne 0 ]; then
	git diff --name-only --diff-filter=U
	exit_nok "The files above were changed by Linux and by us. Edit them, then:
	git -C ${KERNELSRC_DIR} commit -a
To give up: git -C ${KERNELSRC_DIR} merge --abort"
fi

echo "Now compile and test: ./do-all.sh, then ./do-all.sh for arm64: ARCH=arm64 ./do-all.sh"
echo "If all is good, send it: git -C ${KERNELSRC_DIR} push origin HEAD:main"
echo "If not, go back: git -C ${KERNELSRC_DIR} reset --hard ORIG_HEAD"
exit_ok "$0"
