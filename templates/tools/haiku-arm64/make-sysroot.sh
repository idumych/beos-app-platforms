#!/bin/sh
# make-sysroot.sh — the Renku OS arm64 cross build: tools/haiku-cross/make-sysroot.sh arm64.
#
#   sh tools/haiku-arm64/make-sysroot.sh [WORK_DIR]        (default ./.haiku-arm64)
#   . WORK_DIR/env.sh && sh packaging/build-hpkg-arm64.sh
#
# Kept for apps onboarded before the cross build also targeted x86_64; copy
# tools/haiku-cross along with it.
exec sh "$(dirname "$0")/../haiku-cross/make-sysroot.sh" arm64 "${1:-.haiku-arm64}"
