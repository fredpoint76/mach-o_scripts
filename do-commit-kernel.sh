#!/bin/bash
cd "$(dirname "$0")" || exit 1

. ./do-config.sh

git -C "${KERNELSRC_DIR}" commit -a
