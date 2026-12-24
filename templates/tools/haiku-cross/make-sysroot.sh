#!/bin/sh
# make-sysroot.sh — builds what an app needs to be cross-compiled on Linux for Renku OS
# x86_64 or arm64: the cross toolchain (gcc 13 for <arch>-unknown-haiku), the host tools
# (package, rc, xres, addattr, mimeset, bfs_shell) and a sysroot made from Renku's packages.
#
#   sh tools/haiku-cross/make-sysroot.sh x86_64|arm64 [WORK_DIR]   (default ./.haiku-<arch>)
#   . WORK_DIR/env.sh && sh packaging/build-hpkg-cross.sh
#
# Runs on an x86_64 Linux host (CI: ubuntu-24.04, .github/workflows/hpkg.yml) with a C/C++
# toolchain, git, curl, flex, bison, texinfo (makeinfo), zlib and zstd headers, and for
# x86_64 a real nasm (Ubuntu's). Takes about 20 minutes; the result is about 1.5 GB and
# can be cached (CI) or kept between releases. Rerun it when Renku's repository moves to a
# new build: it then only refreshes the sysroot, and does nothing if it's already current.
# On Renku OS x86_64 (arm64 target only; on a disk with room, not the ISO's partition):
#   pkgman install haiku_devel gcc flex bison texinfo m4 python3.13
# Not yet run to the end there: on hrev60072+3596 the build got through binutils and
# gcc's compilers (xgcc, cc1plus); the last fix (--disable-c++-tools) wasn't run to
# completion, and the sysroot and an app build are still to try.
#
# Where the pieces come from (all Renku: these builds target Renku OS, not Haiku):
#  - Renku's system repository (repo/<arch>) has haiku and haiku_devel: libroot, libbe,
#    libtracker, libtranslation, the CRT objects, the headers and the MIME database.
#  - libbe needs libstdc++, libgcc_s, ICU and zlib: gcc_syslibs, icu74 and zlib. x86_64's
#    system repository carries them (and the other ports); arm64 has them in a separate
#    ports repository (repo/renkuosports/arm64).
#  - The toolchain and host tools are built from RenkuOS/Source with Haiku's buildtools.
# These repositories are for Renku OS only: the packages built here are tested on Renku,
# and the repositories are never added to a Haiku system.
# None of this is sent anywhere: only public downloads.
set -eu

ARCH=${1:-}
case "$ARCH" in
x86_64) TRIPLET=x86_64-unknown-haiku ;;
arm64)  TRIPLET=aarch64-unknown-haiku ;;
*) echo "usage: make-sysroot.sh x86_64|arm64 [WORK_DIR]" >&2; exit 2 ;;
esac
WORK=$(mkdir -p "${2:-.haiku-$ARCH}" && cd "${2:-.haiku-$ARCH}" && pwd)
JOBS=$(nproc 2>/dev/null || echo 4)
REPO=https://renkuos.freemyip.com/repo/$ARCH
PORTS=https://renkuos.freemyip.com/repo/renkuosports/$ARCH
say() { printf '\n== %s\n' "$*"; }
ON_RENKU=$( [ "$(uname -s)" = Haiku ] && echo 1 || : )
if [ -n "$ON_RENKU" ]; then
	[ "$ARCH" = arm64 ] || { echo "make-sysroot: on Renku, build x86_64 natively (build-hpkg.sh)" >&2; exit 1; }
	# HaikuPorts' python3.x packages have no plain python3 for configure to find, and
	# its texinfo's compiled Perl modules don't match Renku's Perl: use the pure-Perl ones
	[ -n "${HOST_PYTHON:-}" ] || HOST_PYTHON=$(ls /boot/system/bin/python3.[0-9]* 2>/dev/null \
		| grep -E 'python3\.[0-9]+$' | sort -V | tail -1)
	[ -n "$HOST_PYTHON" ] || { echo "make-sysroot: pkgman install python3.13" >&2; exit 1; }
	export HOST_PYTHON TEXINFO_XS=omit
fi

# 1. Which Renku build the repository is at (its page lists the packages)
say "Renku $ARCH repository"
LISTING=$(curl -fsSL "$REPO/")
VERSION=$(echo "$LISTING" | grep -oE "haiku-r1~[a-z0-9]+_hrev[0-9]+_[0-9]+-1-$ARCH\.hpkg" | head -1 \
	| sed -E "s/^haiku-(.*)-1-$ARCH\.hpkg\$/\1/")
[ -n "$VERSION" ] || { echo "make-sysroot: can't read the package list at $REPO/" >&2; exit 1; }
echo "$VERSION"
if [ -f "$WORK/sysroot/.version" ] && [ "$(cat "$WORK/sysroot/.version")" = "$VERSION" ] \
	&& [ -f "$WORK/env.sh" ]; then
	echo "sysroot for $VERSION is already there"; exit 0
fi

CROSS="$WORK/generated/cross-tools-$ARCH/bin/$TRIPLET-g++"
HOST_TOOLS="package rc xres addattr mimeset bfs_shell"
[ -n "$ON_RENKU" ] && HOST_TOOLS="package rc xres addattr mimeset"
NEED_BUILD=""
[ -x "$CROSS" ] || NEED_BUILD=1
for t in $HOST_TOOLS; do [ -x "$WORK/bin/$t" ] || NEED_BUILD=1; done

if [ -n "$NEED_BUILD" ]; then
# 2. Sources: RenkuOS/Source (the system the packages come from) and Haiku's buildtools
say "Sources"
[ -d "$WORK/haiku/.git" ] || git clone -q --depth 1 https://github.com/RenkuOS/Source "$WORK/haiku"
[ -d "$WORK/buildtools/.git" ] || git clone -q --depth 1 \
	https://review.haiku-os.org/buildtools "$WORK/buildtools"

# 3. Cross toolchain. configure insists on an ELF-capable nasm even for arm64, where it is
#    never used; a stand-in answers its format query. x86_64 needs the real one.
mkdir -p "$WORK/bin" "$WORK/generated"
if [ "$ARCH" = x86_64 ]; then
	NASM=$(command -v nasm) || { echo "make-sysroot: x86_64 needs nasm (apt install nasm)" >&2; exit 1; }
else
	NASM="$WORK/bin/nasm-stub"
	cat > "$NASM" <<'EOF'
#!/bin/sh
# configure only asks nasm for its ELF formats; arm64 builds never run it
printf '  elf32 \n  elf64 \n'
EOF
	chmod +x "$NASM"
fi
# On a Renku host, build_cross_tools_gcc4 builds gcc's tools for a made-up host triplet
# (x86_64-unknown-haiku_buildhost). gcc doesn't know it links executables as shared
# objects and compiles them with -fno-PIE, so the links fail: -fPIC fixes binutils,
# --enable-host-shared gcc's own -fno-PIE. gcc's C++ modules server doesn't link
# libnetwork there, so it is left out (apps don't use modules).
# shortcut: patched here until RenkuOS/Source carries the fix.
F="$WORK/haiku/build/scripts/build_cross_tools_gcc4"
if [ -n "$ON_RENKU" ] && ! grep -q 'disable-c++-tools' "$F"; then
	git -C "$WORK/haiku" checkout -q -- build/scripts/build_cross_tools_gcc4
	sed -i 's|^\tbuildHostSpec="--build=$buildhostMachine --host=$buildhostMachine"$|&\n\tccFlags="$ccFlags -fPIC"\n\tcxxFlags="$cxxFlags -fPIC"\n\tgccConfigureArgs="$gccConfigureArgs --enable-host-shared --disable-c++-tools"|' "$F"
	grep -q 'disable-c++-tools' "$F" || { echo "make-sysroot: couldn't patch $F" >&2; exit 1; }
fi
if [ ! -x "$CROSS" ]; then
	say "Cross toolchain (about 15 minutes)"
	( cd "$WORK/generated" && HAIKU_NASM="$NASM" ../haiku/configure \
		--cross-tools-source ../buildtools --build-cross-tools "$ARCH" -j"$JOBS" )
elif [ ! -f "$WORK/generated/build/BuildConfig" ]; then
	# A compiler copied in from an earlier build (haiku-arm64.md: flex): configure around it
	say "Configuring with the existing cross toolchain"
	( cd "$WORK/generated" && HAIKU_NASM="$NASM" ../haiku/configure \
		--cross-tools-prefix "$WORK/generated/cross-tools-$ARCH/bin/$TRIPLET-" )
fi

# 4. jam, then Haiku's host tools (on Renku, the system's own: bfs_shell isn't needed there)
say "Host tools"
if [ -n "$ON_RENKU" ]; then
	for t in $HOST_TOOLS; do ln -sf "/boot/system/bin/$t" "$WORK/bin/$t"; done
else
JAM=$(ls "$WORK"/buildtools/jam/bin.*/jam 2>/dev/null | head -1)
if [ -z "$JAM" ]; then
	make -C "$WORK/buildtools/jam" -j"$JOBS" > /dev/null
	JAM=$(ls "$WORK"/buildtools/jam/bin.*/jam | head -1)
fi
( cd "$WORK/generated" && "$JAM" -q -j"$JOBS" '<build>package' '<build>rc' '<build>xres' \
	'<build>addattr' '<build>mimeset' '<build>bfs_shell' > "$WORK/host-tools.log" 2>&1 ) \
	|| { tail -20 "$WORK/host-tools.log"; exit 1; }
T=$(find "$WORK/generated/objects" -type d -path '*/release/tools' | head -1)
for t in $HOST_TOOLS; do
	f=$(find "$T" -type f -name "$t" -perm -u+x | head -1)
	[ -n "$f" ] || { echo "make-sysroot: host tool $t wasn't built" >&2; exit 1; }
	ln -sf "$f" "$WORK/bin/$t"
done
fi
fi

# 5. Packages: haiku and haiku_devel from Renku's system repository, the runtime libraries
#    libbe links against (and the app's own) from it or from the ports repository
say "Packages"
P="$WORK/packages"
mkdir -p "$P"
for pkg in haiku haiku_devel; do
	f="$pkg-$VERSION-1-$ARCH.hpkg"
	[ -s "$P/$f" ] || curl -fsSL -o "$P/$f" "$REPO/packages/$f"
done
PORTLIST=$(curl -fsSL "$PORTS/" 2>/dev/null || :)
# Ports the app links against besides those, so they're in the sysroot too
# (haiku-app.env: HPKG_ARM64_PORTS, e.g. "curl curl_devel"; for x86_64 HPKG_X86_64_PORTS,
# by default HPKG_BUILD_DEPS and the runtime package of each _devel in it)
APP_PORTS=$( [ -f ./haiku-app.env ] && . ./haiku-app.env && if [ "$ARCH" = arm64 ]; then
	echo "${HPKG_ARM64_PORTS:-}"
elif [ -n "${HPKG_X86_64_PORTS+set}" ]; then
	echo "$HPKG_X86_64_PORTS"
else
	for d in ${HPKG_BUILD_DEPS:-}; do echo "$d ${d%_devel}"; done
fi || : )
LIST=""
for name in gcc_syslibs 'icu[0-9]+' zlib $APP_PORTS; do
	f="" url=""
	for src in "$REPO" "$PORTS"; do
		[ "$src" = "$REPO" ] && l=$LISTING || l=$PORTLIST
		f=$(echo "$l" | grep -oE "packages/$name-[0-9][^-/\"]*-[0-9]+-$ARCH\.hpkg" \
			| sed 's|packages/||' | sort -uV | tail -1)
		[ -z "$f" ] || { url="$src/packages/$f"; break; }
	done
	[ -n "$f" ] || { echo "make-sysroot: no $name package in $REPO/ or $PORTS/" >&2; exit 1; }
	[ -s "$P/$f" ] || curl -fsSL -o "$P/$f" "$url"
	LIST="$LIST $f"
done
echo "$LIST"

# 6. Sysroot: the packages extracted as they'd be under /boot/system
say "Sysroot"
rm -rf "$WORK/sysroot"
mkdir -p "$WORK/sysroot" "$WORK/generated/attributes"
for f in "$P"/haiku-"$VERSION"-1-"$ARCH".hpkg "$P"/haiku_devel-"$VERSION"-1-"$ARCH".hpkg; do
	"$WORK/bin/package" extract -C "$WORK/sysroot" "$f"
done
for f in $LIST; do "$WORK/bin/package" extract -C "$WORK/sysroot" "$P/$f"; done
echo "$VERSION" > "$WORK/sysroot/.version"
# The host `package create` checks licences against haiku/data/system/data/licenses (a path
# compiled in). When the sources are gone (the CI cache keeps only the built tools), the
# sysroot's own list stands in.
if [ -z "$ON_RENKU" ] && [ ! -d "$WORK/haiku/data/system/data/licenses" ]; then
	mkdir -p "$WORK/haiku/data/system/data"
	ln -sfn "$WORK/sysroot/data/licenses" "$WORK/haiku/data/system/data/licenses"
fi

# 7. env.sh. Kit headers go first (-I); the C library headers come after the compiler's own
#    C++ headers (-idirafter), as Haiku's native compiler orders them, or libstdc++'s
#    #include_next <stdlib.h> fails. bsd and gnu go before posix: posix/features.h is an
#    empty stand-in, and bsd/features.h must win to define _DEFAULT_SOURCE (NI_MAXHOST,
#    h_errno...).
COMPAT=""
[ "$ARCH" = arm64 ] && COMPAT='# the names build-deps.sh and older Makefiles use
export HAIKU_ARM64="$HAIKU_CROSS_DIR" HAIKU_ARM64_SYSROOT="$HAIKU_CROSS_SYSROOT"
export HAIKU_ARM64_VERSION="$HAIKU_CROSS_VERSION"'
cat > "$WORK/env.sh" <<EOF
# source me: . $WORK/env.sh   — Renku OS $ARCH cross build ($VERSION)
export HAIKU_CROSS_ARCH=$ARCH
export HAIKU_CROSS_DIR="$WORK"
export PATH="\$HAIKU_CROSS_DIR/generated/cross-tools-$ARCH/bin:\$HAIKU_CROSS_DIR/bin:\$PATH"
export HAIKU_CROSS_SYSROOT="\$HAIKU_CROSS_DIR/sysroot"
export HAIKU_CROSS_VERSION="$VERSION"
$COMPAT
_s=\$HAIKU_CROSS_SYSROOT/develop/headers
_inc=""
for _d in \$(find \$_s/os -mindepth 1 -type d) \$_s/os \$_s/be_apps/Tracker; do _inc="\$_inc -I\$_d"; done
for _d in \$_s/bsd \$_s/gnu \$_s/posix \$_s; do _inc="\$_inc -idirafter \$_d"; done
export CC=$TRIPLET-gcc CXX=$TRIPLET-g++
export HAIKU_CROSS_CFLAGS="--sysroot=\$HAIKU_CROSS_SYSROOT\$_inc"
export HAIKU_CROSS_LDFLAGS="--sysroot=\$HAIKU_CROSS_SYSROOT -B\$HAIKU_CROSS_SYSROOT/develop/lib -L\$HAIKU_CROSS_SYSROOT/develop/lib -L\$HAIKU_CROSS_SYSROOT/lib -Wl,-rpath-link=\$HAIKU_CROSS_SYSROOT/lib"
unset _s _inc _d
EOF
say "done: $ARCH $VERSION"
echo "Use it with:   . $WORK/env.sh && sh packaging/build-hpkg-cross.sh"
