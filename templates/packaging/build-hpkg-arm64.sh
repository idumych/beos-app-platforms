#!/bin/sh
# build-hpkg-arm64.sh — builds <cmd>-<version>-<revision>-arm64.hpkg on Linux:
# packaging/build-hpkg-cross.sh with the arm64 env.sh sourced.
#
#   sh tools/haiku-arm64/make-sysroot.sh ~/.cache/haiku-arm64     (once, ~20 min)
#   . ~/.cache/haiku-arm64/env.sh
#   sh packaging/build-hpkg-arm64.sh
#
# Kept for apps onboarded before the cross build also targeted x86_64.
set -eu
[ "${HAIKU_CROSS_ARCH:-}" = arm64 ] || {
	echo "build-hpkg-arm64: source the arm64 env.sh from tools/haiku-cross/make-sysroot.sh first" >&2; exit 1; }
exec sh "$(dirname "$0")/build-hpkg-cross.sh"
