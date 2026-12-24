#!/bin/sh
# build-hpkg-cross.sh — builds <cmd>-<version>-<revision>-<arch>.hpkg on Linux for Renku OS
# x86_64 or arm64, with Haiku's cross toolchain and a sysroot of Renku's packages (CI:
# .github/workflows/hpkg.yml). Generic beos-app-platforms template: everything
# app-specific comes from haiku-app.env.
#
#   sh tools/haiku-cross/make-sysroot.sh x86_64 ~/.cache/haiku-x86_64   (once, ~20 min)
#   . ~/.cache/haiku-x86_64/env.sh         (sets HAIKU_CROSS_ARCH: the package's architecture)
#   sh tools/haiku-arm64/build-deps.sh     (arm64, only if the app needs libraries Renku's
#                                           arm64 ports don't have)
#   sh packaging/build-hpkg-cross.sh
#
# The same package as build-hpkg.sh makes on Renku: the same tree, .PackageInfo and
# attributes. The host mimeset sets them from the binary's resources (BEOS:TYPE,
# BEOS:APP_SIG, BEOS:APP_FLAGS, BEOS:APP_VERSION, BEOS:ICON...), reading the types from the
# sysroot's MIME database; without --mimedb it can't tell an executable and writes
# application/octet-stream.
# Requires: x86_64 HPKG_REQUIRES_EXTRA (as build-hpkg.sh); arm64 HPKG_REQUIRES_ARM64, which
# lists what the arm64 package requires besides haiku (Renku arm64 ports, or "" when
# build-deps.sh links the libraries in statically).
set -eu
cd "$(dirname "$0")/.."
ROOT=$(pwd)
. ./haiku-app.env

ARCH=${HAIKU_CROSS_ARCH:-}
case "$ARCH" in
x86_64) EM=3e REQUIRES=${HPKG_REQUIRES_EXTRA:-} ;;
arm64)  EM=b7 REQUIRES=${HPKG_REQUIRES_ARM64:-}
	if [ -n "${HPKG_REQUIRES_EXTRA:-}" ] && [ -z "${HPKG_REQUIRES_ARM64+set}" ]; then
		echo "build-hpkg-cross: HPKG_REQUIRES_EXTRA is set ($HPKG_REQUIRES_EXTRA): say what the" \
			"arm64 package requires in HPKG_REQUIRES_ARM64 (Renku arm64 ports), or link the" \
			"libraries in (tools/haiku-arm64/build-deps.sh) and set it to \"\"" >&2
		exit 1
	fi ;;
*) echo "build-hpkg-cross: source the env.sh from tools/haiku-cross/make-sysroot.sh first" >&2; exit 1 ;;
esac
APP_PATH=${APP_PATH:-apps/$APP_NAME}
OUT="$ROOT/${APP_CMD}-${VERSION}-${REVISION}-${ARCH}.hpkg"
for tool in "$CXX" rc xres package mimeset; do
	command -v "$tool" >/dev/null 2>&1 || { echo "build-hpkg-cross: '$tool' not found" >&2; exit 1; }
done
MIMEDB="$HAIKU_CROSS_SYSROOT/data/mime_db"
[ -d "$MIMEDB" ] || { echo "build-hpkg-cross: no $MIMEDB (rerun make-sysroot.sh)" >&2; exit 1; }

# 1. Build, stripped at link time (xres appends the resources after the ELF data)
make clean >/dev/null
make HAIKU_CROSS=1 LDFLAGS="${LDFLAGS:-} -s"
BINS="$APP_NAME"
for pair in ${HPKG_EXTRA_FILES:-}; do BINS="$BINS ${pair%%:*}"; done
for bin in $BINS; do
	[ "$(head -c4 "$bin" | od -An -c | tr -d ' ')" = '177ELF' ] || continue
	[ "$(od -An -tx1 -j18 -N1 "$bin" | tr -d ' ')" = "$EM" ] || {
		echo "build-hpkg-cross: $bin is not an $ARCH binary" >&2; exit 1; }
done

# 2. Package tree, relative to the install location (/boot/system)
PKG="$ROOT/obj/hpkg-$ARCH"
rm -rf "$PKG"
mkdir -p "$PKG/$(dirname "$APP_PATH")" "$PKG/bin" "$PKG/data/deskbar/menu/Applications" \
	"$PKG/documentation/packages/$APP_CMD"
cp "$APP_NAME" "$PKG/$APP_PATH"
mimeset -f --mimedb "$MIMEDB" "$PKG/$APP_PATH"
ln -s "../$APP_PATH" "$PKG/bin/$APP_CMD"
ln -s "../../../../$APP_PATH" \
	"$PKG/data/deskbar/menu/Applications/${DESKBAR_NAME:-$APP_NAME}"
for f in README.md LICENSE COPYING; do
	[ ! -f "$f" ] || cp "$f" "$PKG/documentation/packages/$APP_CMD/"
done
for pair in ${HPKG_EXTRA_FILES:-}; do
	from=${pair%%:*}; to=${pair#*:}
	mkdir -p "$PKG/$(dirname "$to")"
	cp "$from" "$PKG/$to"
done

# 3. .PackageInfo: haiku >= r1~beta6 is satisfied by Renku's builds (r1~beta6_hrevNNNNN)
DESC=$(sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e '2,$s/^/\t/' "$DESCRIPTION_FILE")
REQ=""
for r in $REQUIRES; do REQ="$REQ
	$r"; done
REPLACES=""
if [ -n "${HPKG_REPLACES:-}" ]; then
	REPLACES="replaces		{"
	for r in $HPKG_REPLACES; do REPLACES="$REPLACES
	$r"; done
	REPLACES="$REPLACES
}"
fi
cat > "$PKG/.PackageInfo" <<INFO
name			$APP_CMD
version			$VERSION-$REVISION
architecture	$ARCH
summary			"$SUMMARY"
description		"$DESC"
packager		"$PACKAGER"
vendor			"$APP_NAME"
copyrights		{
	"$COPYRIGHT"
}
licenses		{
	"$LICENSE_NAME"
}
urls			{
	"$HOMEPAGE"
}
provides		{
	$APP_CMD = $VERSION
	app:$APP_NAME = $VERSION
	cmd:$APP_CMD
}
requires		{
	haiku >= r1~beta6$REQ
}
$REPLACES
INFO

# 4. Package. The licence must be one Haiku knows (the sysroot's data/licenses) or one
#    shipped in the package.
[ -f "$HAIKU_CROSS_SYSROOT/data/licenses/$LICENSE_NAME" ] || echo "build-hpkg-cross:" \
	"warning: '$LICENSE_NAME' is not in data/licenses; ship the licence in the package" >&2
rm -f "$OUT"
package create -C "$PKG" "$OUT"
package list -i "$OUT" >/dev/null
# Cross-built objects would otherwise be picked up by a native build or `make test`
make clean >/dev/null
echo "Built $OUT"
