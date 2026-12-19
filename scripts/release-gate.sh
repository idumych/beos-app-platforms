#!/bin/sh
# release-gate.sh   decide whether dist/<VERSION> is ready to publish.
#
# Run from the app's project root (reads haiku-app.env). Looks only at raw
# evidence — the artifacts, the app's logs, OCR text, fixture logs, the CI
# run — never at a summary, and prints one line per check, then
# "GATE PASSED" or "GATE FAILED n of m". Exit status 1 on failure.
#
# A PASS means "ask the human", not "publish". Tagging, pushing a tag and
# `gh release create` need their explicit go-ahead.
set -u
[ -f haiku-app.env ] || { echo "release-gate: run from the project root (no haiku-app.env)" >&2; exit 2; }
. ./haiku-app.env
V=$VERSION
D=dist/$V
E=$D/evidence
DEB=${APP_CMD}_${V}-${REVISION}_amd64.deb          # VitruvianOS amd64, tested in QEMU/KVM
DEB_ARM64=${APP_CMD}_${V}-${REVISION}_arm64.deb    # VitruvianOS arm64, tested in QEMU (emulated)
HPKG=${APP_CMD}-${V}-${REVISION}-x86_64.hpkg
APPIMG=${APP_NAME}-${V}-x86_64.AppImage
APPIMG_ARM64=${APP_NAME}-${V}-aarch64.AppImage  # started in CI on arm64 hardware (X11 + Wayland)
PLATFORMS=${PLATFORMS:-haiku linux vos}   # haiku-app.env: drop a platform only for an app that can't run there
has() { case " $PLATFORMS " in *" $1 "*) return 0 ;; esac; return 1; }
REQUIRED="install attrs launch $FEATURE_CHECKS log-clean quit"
pass=0 fail=0
ok()  { echo "PASS $1"; pass=$((pass + 1)); }
bad() { echo "FAIL $1: $2"; fail=$((fail + 1)); }
field() { sed -n "s/^$2: *//p" "$1" 2>/dev/null | head -1; }
# a .deb's control field, with ar and tar where the host has no dpkg-deb (Arch, Fedora)
deb_field() {
	if command -v dpkg-deb >/dev/null; then dpkg-deb -f "$1" "$2" 2>/dev/null; return; fi
	local t f; t=$(mktemp -d); f=$(realpath "$1"); (cd "$t" && ar x "$f" 2>/dev/null && tar -xOf control.tar.* ./control 2>/dev/null) \
		| sed -n "s/^$2: *//p"; rm -rf "$t"
}
art() { case $1 in haiku) echo $HPKG ;; vos) echo $DEB ;; linux) echo $APPIMG ;; esac; }

HEAD=$(git rev-parse HEAD)
# In a fork with an "upstream" remote, gh picks the upstream repo by default
# and can't find this repo's CI runs; name the repo explicitly.
GHR=${GITHUB_REPO:+-R $GITHUB_REPO}
echo "platforms checked: $PLATFORMS"
for p in $PLATFORMS; do
	case $p in haiku|linux|vos) ;; *) bad platforms "unknown platform '$p' in PLATFORMS (haiku, linux, vos)" ;; esac
done
has haiku || has linux || has vos || bad platforms "PLATFORMS names no platform"
if git diff --quiet HEAD -- 2>/dev/null; then ok tree-clean; else bad tree-clean "tracked files changed since HEAD; commit, push and rebuild"; fi
if git branch -r --contains "$HEAD" 2>/dev/null | grep -q origin/; then ok head-pushed; else bad head-pushed "HEAD $HEAD is not on origin"; fi
if git check-ignore -q "$D/x" 2>/dev/null; then ok dist-ignored; else bad dist-ignored "dist/ is not in .gitignore"; fi

# version everywhere it lives
if has vos; then
	if head -1 packaging/debian/changelog 2>/dev/null | grep -q "($V-$REVISION)"; then ok "version changelog"; else bad "version changelog" "top entry is not $V-$REVISION"; fi
fi
MA=$(echo "$V" | cut -d. -f1) MI=$(echo "$V" | cut -d. -f2) MN=$(echo "$V" | cut -d. -f3)
MN=${MN:-0}    # a two-part version such as 0.4 has minor 0 in the .rdef
if tr -d ' \t\n' < "$RDEF" | grep -q "major=$MA,middle=$MI,minor=$MN,"; then ok "version rdef"; else bad "version rdef" "$RDEF app_version is not $V"; fi
if grep -qF "\"$APP_SIG\"" "$RDEF"; then ok "signature rdef"; else bad "signature rdef" "$RDEF app_signature is not $APP_SIG"; fi
if [ -s "$D/release-notes.md" ] && grep -q '^### Tested' "$D/release-notes.md"; then ok release-notes; else bad release-notes "$D/release-notes.md missing or has no '### Tested' section"; fi
# README screenshots (release.md phase 5): images under docs/screenshots/ that exist
shots=0
for img in $(grep -oE '\]\(docs/screenshots/[^)]+\.(png|jpg)\)' README.md 2>/dev/null | sed 's/^](//; s/)$//'); do
	[ -s "$img" ] && git ls-files --error-unmatch "$img" >/dev/null 2>&1 && shots=$((shots + 1))
done
NSHOTS=$(echo $PLATFORMS | wc -w)
[ $shots -ge $NSHOTS ] && ok "readme screenshots ($shots)" \
	|| bad "readme screenshots" "README.md shows $shots committed docs/screenshots/ images; need one per platform ($NSHOTS+)"
# README standard (references/readme.md): warnings only, never counted as failures
grep -qF "$V" README.md 2>/dev/null \
	|| echo "WARN readme version: README.md doesn't mention $V (update its download box, references/readme.md)"

for p in $PLATFORMS; do
	a=$(art $p); f=$E/$p.txt
	if [ ! -s "$D/$a" ]; then bad "$p artifact" "$D/$a missing"; continue; fi
	if [ ! -s "$f" ]; then bad "$p evidence" "$f missing"; continue; fi
	sum=$(sha256sum "$D/$a" | cut -d' ' -f1)
	[ "$(field "$f" sha256)" = "$sum" ] && ok "$p sha256" || bad "$p sha256" "evidence is for a different file than $D/$a"
	[ "$(field "$f" commit)" = "$HEAD" ] && ok "$p commit" || bad "$p commit" "tested build is from '$(field "$f" commit)', HEAD is $HEAD"
	req=$REQUIRED
	[ "$p" = linux ] && req="$req wayland"    # the AppImage under Wayland as well as X11
	for c in $req; do
		grep -qE "^CHECK $c PASS" "$f" && ok "$p $c" || bad "$p $c" "no 'CHECK $c PASS' line in $f"
	done
	grep -qx 'RESULT: PASS' "$f" && ok "$p result" || bad "$p result" "no 'RESULT: PASS' line"
	# the app's own output while it was used
	l=$E/$p-app.log
	if [ ! -e "$l" ]; then bad "$p app-log" "$l missing"
	elif grep -qiE 'error|assert|crash|segment|abort|debugger|terminate|exception' "$l"; then
		bad "$p app-log" "$(grep -iE 'error|assert|crash|segment|abort|debugger|terminate|exception' "$l" | head -1)"
	else ok "$p app-log"; fi
	# app-specific raw evidence from haiku-app.env
	i=1
	while :; do
		eval "rule=\${EVIDENCE_$i:-}"
		[ -n "$rule" ] || break
		rf=$(echo "${rule%%|*}" | sed "s/{p}/$p/g"); rx=$(echo "${rule#*|}" | sed "s/{p}/$p/g")
		grep -qE "$rx" "$E/$rf" 2>/dev/null && ok "$p evidence $i" || bad "$p evidence $i" "/$rx/ not found in $E/$rf"
		i=$((i + 1))
	done
	[ $i -gt 1 ] || bad "$p evidence" "haiku-app.env defines no EVIDENCE_1"
done

if has haiku; then
	# The x86_64 .hpkg is tested on Renku OS x86_64 (Haiku R1/beta6 is no longer a target,
	# 2026-12-18). os: is the VM's `uname -a`, e.g. "Haiku shredder R1~beta6+development
	# hrev60107+570 Nov  5 2026 19:01 x86_64 x86_64 Haiku". Renku still calls itself Haiku
	# R1~beta6, so tell it by its revision: Renku's hrev numbers are 60000 or more (Haiku
	# R1/beta6 is hrev59866), and the line must name x86_64.
	os=$(field "$E/haiku.txt" os)
	hrev=$(echo "$os" | sed -n 's/.*hrev\([0-9][0-9]*\).*/\1/p')
	if [ "${hrev:-0}" -ge 60000 ] && echo "$os" | grep -qw x86_64; then ok "haiku os"
	else bad "haiku os" "os: line does not show Renku OS x86_64 (hrev 60000 or later, x86_64): '$os'"; fi
fi

if has linux; then
# the AppImage must be a CI build of HEAD (appimage.yml)
RUN=$(field "$E/linux.txt" ci-run)
got=$(gh run view $GHR "$RUN" --json headSha,conclusion,workflowName -q '.headSha+" "+.conclusion+" "+.workflowName' 2>/dev/null)
if [ -n "$RUN" ] && echo "$got" | grep -qx "$HEAD success appimage"; then
	ok "linux from CI run $RUN (appimage)"
else bad "linux ci" "ci-run '$RUN' is not a successful appimage run of HEAD (got: $got)"; fi

# the aarch64 AppImage: no arm64 desktop here, so appimage.yml starts it on GitHub's arm64
# runner under X11 and Wayland; the evidence cites those smoke results
f=$E/linux-arm64.txt
if [ ! -s "$D/$APPIMG_ARM64" ]; then bad "linux-arm64 artifact" "$D/$APPIMG_ARM64 missing (appimage.yml builds x86_64 and aarch64)"
elif [ ! -s "$f" ]; then bad "linux-arm64 evidence" "$f missing"
else
	ok "linux-arm64 artifact"
	[ "$(field "$f" sha256)" = "$(sha256sum "$D/$APPIMG_ARM64" | cut -d' ' -f1)" ] && ok "linux-arm64 sha256" \
		|| bad "linux-arm64 sha256" "evidence is for a different file than $D/$APPIMG_ARM64"
	[ "$(field "$f" commit)" = "$HEAD" ] && ok "linux-arm64 commit" || bad "linux-arm64 commit" "tested build is from '$(field "$f" commit)', HEAD is $HEAD"
	RUN=$(field "$f" ci-run)
	got=$(gh run view $GHR "$RUN" --json headSha,conclusion,workflowName -q '.headSha+" "+.conclusion+" "+.workflowName' 2>/dev/null)
	echo "$got" | grep -qx "$HEAD success appimage" && ok "linux-arm64 from CI run $RUN" \
		|| bad "linux-arm64 ci" "ci-run '$RUN' is not a successful appimage run of HEAD (got: $got)"
	for c in install x11 wayland; do
		grep -qE "^CHECK $c PASS" "$f" && ok "linux-arm64 $c" || bad "linux-arm64 $c" "no 'CHECK $c PASS' line in $f"
	done
	grep -qx 'RESULT: PASS' "$f" && ok "linux-arm64 result" || bad "linux-arm64 result" "no 'RESULT: PASS' line"
	for l in $E/linux-arm64-x11.log $E/linux-arm64-wayland.log; do
		if [ ! -e "$l" ]; then bad "linux-arm64 log" "$l missing"
		elif grep -qiE 'error|assert|crash|segment|abort|debugger|terminate|exception' "$l"; then bad "linux-arm64 log" "$(grep -iE 'error|assert|crash|segment|abort|exception' "$l" | head -1)"
		else ok "linux-arm64 log $(basename "$l")"; fi
	done
	grep -q " $APPIMG_ARM64\$" "$D/SHA256SUMS" 2>/dev/null && ok "linux-arm64 in SHA256SUMS" || bad "linux-arm64 in SHA256SUMS" "$APPIMG_ARM64 is not listed"
fi
fi	# has linux

# An arm64 package (the Renku .hpkg, the V\OS .deb), tested in QEMU's emulated virt machine:
# install, launch and quit must pass; a feature check that can't run there may be
# "CHECK <name> N/A <why>" (say why: haiku-arm64.md, vitruvianos.md).
arm64_checks() {	# NAME EVIDENCE-FILE
	for c in install launch quit; do
		grep -qE "^CHECK $c PASS" "$2" 2>/dev/null && ok "$1 $c" || bad "$1 $c" "no 'CHECK $c PASS' line in $2"
	done
	for c in $FEATURE_CHECKS; do
		if grep -qE "^CHECK $c PASS" "$2" 2>/dev/null; then ok "$1 $c"
		elif grep -qE "^CHECK $c N/A .{10,}" "$2" 2>/dev/null; then
			ok "$1 $c N/A: $(grep -m1 -E "^CHECK $c N/A" "$2" | cut -d' ' -f4- | cut -c1-60)"
		else bad "$1 $c" "no 'CHECK $c PASS' (or 'N/A <why>') line in $2"; fi
	done
	grep -qE "^CHECK [^ ]+ FAIL" "$2" 2>/dev/null && bad "$1 fail" "$(grep -m1 -E '^CHECK [^ ]+ FAIL' "$2")"
	grep -qx 'RESULT: PASS' "$2" 2>/dev/null && ok "$1 result" || bad "$1 result" "no 'RESULT: PASS' line"
}

# the arm64 .hpkg (haiku-arm64.md): built for Renku OS arm64, tested on Renku's arm64 nightly
# in QEMU
HPKG_ARM64=${APP_CMD}-${V}-${REVISION}-arm64.hpkg
N=0; WHAT=""
has linux && { N=$((N + 2)); WHAT="2 AppImages"; }
if has haiku; then
	N=$((N + 2)); WHAT="${WHAT:+$WHAT, }2 hpkgs"; f=$E/haiku-arm64.txt
	if [ ! -s "$D/$HPKG_ARM64" ]; then bad "haiku-arm64 artifact" "$D/$HPKG_ARM64 missing (every release ships the Renku arm64 .hpkg)"; fi
	[ "$(field "$f" sha256)" = "$(sha256sum "$D/$HPKG_ARM64" | cut -d' ' -f1)" ] && ok "haiku-arm64 sha256" \
		|| bad "haiku-arm64 sha256" "$f missing or for a different file than $D/$HPKG_ARM64"
	[ "$(field "$f" commit)" = "$HEAD" ] && ok "haiku-arm64 commit" || bad "haiku-arm64 commit" "tested build is from '$(field "$f" commit)', HEAD is $HEAD"
	arm64_checks haiku-arm64 "$f"
fi

if has vos; then
	field "$E/vos.txt" os | grep -qE 'VitruvianOS 0\.[6-9]' && ok "vos os" || bad "vos os" "os: line does not show VitruvianOS 0.6+"
	# both .debs must come from a CI run of HEAD (deb.yml: native amd64 and arm64 jobs)
	for pf in vos:vos.txt vos-arm64:vos-arm64.txt; do
		p=${pf%%:*} f=$E/${pf#*:}
		RUN=$(field "$f" ci-run)
		got=$(gh run view $GHR "$RUN" --json headSha,conclusion,workflowName -q '.headSha+" "+.conclusion+" "+.workflowName' 2>/dev/null)
		if [ -n "$RUN" ] && echo "$got" | grep -qx "$HEAD success deb"; then ok "$p from CI run $RUN (deb)"
		else bad "$p ci" "ci-run '$RUN' is not a successful deb run of HEAD (got: $got)"; fi
	done
	N=$((N + 2)); WHAT="${WHAT:+$WHAT, }2 debs"; f=$E/vos-arm64.txt
	if [ ! -s "$D/$DEB_ARM64" ]; then bad "vos-arm64 artifact" "$D/$DEB_ARM64 missing (deb.yml builds amd64 and arm64)"
	else
		ok "vos-arm64 artifact"
		[ "$(deb_field "$D/$DEB_ARM64" Architecture)" = arm64 ] && ok "vos-arm64 architecture" \
			|| bad "vos-arm64 architecture" "control file does not say arm64"
		[ "$(field "$f" sha256)" = "$(sha256sum "$D/$DEB_ARM64" | cut -d' ' -f1)" ] && ok "vos-arm64 sha256" \
			|| bad "vos-arm64 sha256" "$f missing or for a different file than $D/$DEB_ARM64"
		[ "$(field "$f" commit)" = "$HEAD" ] && ok "vos-arm64 commit" || bad "vos-arm64 commit" "tested build is from '$(field "$f" commit)', HEAD is $HEAD"
		arm64_checks vos-arm64 "$f"
	fi
fi

if [ -s "$D/SHA256SUMS" ] && (cd "$D" && sha256sum -c --quiet SHA256SUMS) >/dev/null 2>&1 \
	&& [ "$(grep -c . "$D/SHA256SUMS")" = $N ]; then ok SHA256SUMS
else bad SHA256SUMS "$D/SHA256SUMS missing, wrong, or not exactly the $N artifacts ($WHAT)"; fi

echo
if [ $fail = 0 ]; then
	echo "GATE PASSED ($pass checks). STOP: show this output to the human and wait for their go-ahead before tagging or publishing."
	exit 0
fi
echo "GATE FAILED $fail of $((pass + fail))"
exit 1
