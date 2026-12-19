#!/bin/sh
# haiku-typecheck.sh — type-checks the app's BeAPI sources against
# Haiku's real system headers on a Linux host (g++ -fsyntax-only). Catches
# wrong API names, signatures and types in seconds, before a VM build; it
# does not link or run anything. Files and include dirs come from
# TYPECHECK_SRCS / TYPECHECK_INCLUDES in haiku-app.env, extra compiler flags
# (the app's -D defines; -D__HAIKU__, which Haiku's compiler predefines) from
# TYPECHECK_CXXFLAGS.
#
#   sh tools/haiku-typecheck.sh [CACHE_DIR]     (default: ./.haiku-headers)
# Prints "ok  <file>" or the compiler errors (fatal ones too, e.g. a missing
# header); exit 1 on any error. Run it with sh, not zsh: by hand in zsh,
# an unquoted $INC is one argument and every include fails.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/haiku-app.env"
CACHE=$(mkdir -p "${1:-$ROOT/.haiku-headers}" && cd "${1:-$ROOT/.haiku-headers}" && pwd)

if [ ! -d "$CACHE/haiku/headers/os" ]; then
	git clone -q --depth 1 --filter=blob:none --sparse \
		https://github.com/haiku/haiku.git "$CACHE/haiku"
	git -C "$CACHE/haiku" sparse-checkout set headers/os headers/posix \
		headers/config headers/build/config_headers headers/libs \
		headers/private/interface
fi
# headers/private/interface: Renku OS (like Haiku R1/beta6) has some
# public-to-be classes there (BAboutWindow), so apps include
# <private/interface/...> for it.
if [ ! -d "$CACHE/haiku/headers/private/interface" ]; then
	git -C "$CACHE/haiku" sparse-checkout add headers/private/interface
fi
H=$CACHE/haiku/headers

# Haiku's headers expect Haiku's libc; these few types are all that's missing
# when they sit on top of glibc.
cat > "$CACHE/shim.h" <<'EOF'
#include <config/types.h>
#include <stddef.h>
typedef unsigned long addr_t;
EOF

INC="-I$H"
for d in "$H"/os "$H"/os/*/; do INC="$INC -I$d"; done
for d in ${TYPECHECK_INCLUDES:-}; do INC="$INC -I$ROOT/$d"; done

[ -n "${TYPECHECK_SRCS:-}" ] || { echo "haiku-typecheck: TYPECHECK_SRCS is empty" >&2; exit 1; }
# from the app's root, so a glob ("src/ui/*.cpp") expands to every file:
# a hand-kept list silently misses new files
cd "$ROOT"
# shellcheck disable=SC2086
LISTED=$(ls -d $TYPECHECK_SRCS 2>/dev/null)
for d in $(echo "$LISTED" | xargs -n1 dirname | sort -u); do
	for c in "$d"/*.cpp; do
		echo "$LISTED" | grep -qxF "$c" \
			|| echo "haiku-typecheck: warning: $c is not in TYPECHECK_SRCS" >&2
	done
done
status=0 n=0
for f in $LISTED; do
	n=$((n + 1))
	# shellcheck disable=SC2086
	out=$(g++ -std=c++17 -Wall -Wno-cpp -Wno-multichar -fsyntax-only $INC \
		${TYPECHECK_CXXFLAGS:-} \
		-include "$CACHE/shim.h" "$ROOT/$f" 2>&1 \
		| grep -E "^[^ ].*: (fatal error|error|warning): " | grep -v "^$H/" | grep -v "redefined" || true)
	if [ -n "$out" ]; then echo "$out"; status=1; else echo "ok  $f"; fi
done
echo "typecheck: $n files, $( [ $status = 0 ] && echo PASS || echo FAIL )"
exit $status
