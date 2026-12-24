# Renku OS arm64 `.hpkg`

arm64 builds target **Renku OS**, not Haiku. Haiku has no arm64 release, and arm64
builds no longer use Haiku's master repository or nightlies. Renku has an arm64 system repository
(`haiku`, `haiku_devel`), an arm64 ports repository and an arm64 image for QEMU (renku.md
§ arm64). The app is cross-built on Linux against Renku's packages and tested on Renku arm64 in
QEMU. Libraries the app needs either come from Renku's arm64 ports repository (then the package
`requires` them) or are cross-built and linked in statically, so the package requires only
`haiku`. Powergram 0.2.5 (TDLib, OpenSSL, zlib) was done the second way, against Haiku's master
repository, before Renku had arm64 packages.

Renku's repositories are for Renku OS only: never add them to a Haiku system or use their
packages in a build meant for Haiku (renku.md § Renku's repositories).

## What arm64 lacks

Check `sysroot/lib` and `sysroot/add-ons` after `make-sysroot.sh`, and compare with x86_64.
Renku arm64 (hrev60072_940) **has** the Media Kit (`libmedia.so` and the media add-ons) and
`libgame`, unlike Haiku's arm64 builds (hrev60397), which had neither. Translators aren't in the
`haiku` package: they're in Renku's `haiku_datatranslators`, so an app that decodes pictures
requires that package. There's no WebPositive on arm64. Re-check the sysroot at each Renku build. Where something is missing, build stand-ins for those files on arm64
(Powergram: `src/app/NoMediaKit.cpp`, picked by `make HAIKU_CROSS=1`) and say in the release notes
what doesn't work.

RenkuOSPorts arm64 (`https://renkuos.freemyip.com/repo/renkuosports/arm64/`) has about 340 ports
(openssl3, zlib, opus, libogg, ffmpeg 6/8, libjpeg_turbo, libpng16, libwebp, SDL2…), so check
there before cross-building a library yourself.

## Build

In CI, `.github/workflows/hpkg.yml` builds this package and the x86_64 one (§ CI below).
By hand:

    sh tools/haiku-cross/make-sysroot.sh arm64 ~/.cache/haiku-arm64   # once, ~20 min; cache it
    . ~/.cache/haiku-arm64/env.sh
    sh tools/haiku-arm64/build-deps.sh                          # only if the app needs HaikuPorts libraries
    sh packaging/build-hpkg-cross.sh

`tools/haiku-arm64/make-sysroot.sh` and `packaging/build-hpkg-arm64.sh` are wrappers kept for
apps onboarded earlier.

- `make-sysroot.sh` builds the cross gcc and the host tools (`package`, `rc`, `xres`, `addattr`,
  `mimeset`, `bfs_shell`) from `RenkuOS/Source` with Haiku's buildtools, and a sysroot from Renku's arm64
  `haiku` + `haiku_devel` plus `gcc_syslibs`, `icu74` and `zlib` from Renku's arm64 ports
  repository. Rerun it when Renku's arm64 repository moves to a new build (it checks the
  version and only refreshes the sysroot otherwise). It also runs on Renku OS x86_64, with the system's own
  `package`, `rc`, `xres` and `addattr` and a patched `build_cross_tools_gcc4`, but hasn't
  been run to the end there yet: its header lists the `pkgman` prerequisites and how far it
  got. `env.sh` exports `HAIKU_CROSS_ARCH`, `HAIKU_CROSS_DIR`, `HAIKU_CROSS_SYSROOT` (and for
  arm64 the older `HAIKU_ARM64*` names), `CC`/`CXX`, `HAIKU_CROSS_CFLAGS` and
  `HAIKU_CROSS_LDFLAGS`. The Makefile's `HAIKU_CROSS` branch must add `HAIKU_CROSS_CFLAGS` to
  `CFLAGS` too if the app has C files, and must not run the host `mimeset` on the binary.
- **Header order:** kit headers with `-I`; the C library's with `-idirafter`, in the order
  **bsd, gnu, posix**. `posix/features.h` is an empty stand-in, and `bsd/features.h` must win to
  define `_DEFAULT_SOURCE`, or `NI_MAXHOST`, `h_errno` and friends are missing. They go after
  the compiler's C++ headers, or libstdc++'s `#include_next <stdlib.h>` fails.
- configure insists on an ELF-capable `nasm` even for arm64; the script uses a stub.
- **flex 2.6.10 (CachyOS, Nov 2026) breaks the cross gcc**: gcc 13's generated `gengtype-lex.cc`
  fails with "variable or field 'yy_start' declared void". The compiler doesn't depend on which
  system's packages the sysroot comes from, so copy a `generated/cross-tools-arm64` built
  earlier into the work folder (the script then configures the tree around it), or build with
  flex 2.6.4.
- **`build-deps.sh`** cross-builds zlib and OpenSSL 3.5.9 (HaikuPorts' version and patchset)
  into `$HAIKU_ARM64/deps`, with `cmake_lib` / `autotools_lib` helpers and a CMake toolchain
  file for the app's own libraries. Use HaikuPorts' versions, checksums and patchsets (fetched
  from haikuports/haikuports). The Makefile's cross mode adds `-I`/`-L $(HAIKU_ARM64)/deps`.
  Then set `HPKG_REQUIRES_ARM64=""` in `haiku-app.env`.
- **OpenSSL on arm64:**
  - Haiku's OpenSSL targets cover x86 only. `build-deps.sh` adds a `haiku-aarch64` target
    (BASE_unix, `asm_arch aarch64`, `perlasm_scheme linux64`). It can't inherit `haiku-common`:
    that adds `-include os-dep/haiku.h` to every compile, and the aarch64 `.S` files are
    preprocessed too, so the assembler gets C. Use a header guarded by `__ASSEMBLER__`, and
    write `cflags` with `add_before(…, threads(…))`: `threads()` returns code, not a string.
  - **Kernel panic:** at load time `OPENSSL_cpuid_setup` probes CPU features by catching
    SIGILL. Haiku arm64's kernel panics on the SVE probe ("PANIC: unhandled exception: 25",
    stack `_armv8_sve_probe` / `OPENSSL_cpuid_setup` / `runtime_loader`) instead of signalling
    the process. `openssl-haiku-arm64.patch` skips probing on `__HAIKU__` and uses NEON.
    `OPENSSL_armcap` in the environment can't help: setup runs as a constructor, before `main`.
- **TDLib** (Powergram's `tools/haiku-arm64/build-deps.sh`):
  - Generate its sources first with a native build (`-DTD_GENERATE_SOURCE_FILES=ON`, target
    `prepare_cross_compiling`; it needs `gperf`, built on the host if missing).
  - Then cross-build twice, as the recipe does: `TD_E2E_ONLY=OFF`, then `ON`.
  - The toolchain file needs `CMAKE_SHARED_LINKER_FLAGS_INIT` as well as the EXE one, or
    `libtdjson.so` can't find `crti.o`.
- **The host `mimeset` needs `--mimedb`:** without it it can't tell an executable and writes
  `BEOS:TYPE` = `application/octet-stream` (or fails, "Operation not supported").
  `build-hpkg-cross.sh` runs `mimeset -f --mimedb $HAIKU_CROSS_SYSROOT/data/mime_db`, as Haiku's
  own build does, which writes the same attributes as on Renku: `BEOS:TYPE`, `BEOS:APP_SIG`,
  `BEOS:APP_FLAGS`, `BEOS:APP_VERSION`, `BEOS:FILE_TYPES` and the icons (`package list -a`
  shows them). It runs `make clean` at the end: cross-built objects left in `obj/` break a
  later `make test`.
- **The host tools keep attributes outside the files:** each file gets an ID in an xattr and
  its attributes live under `generated/attributes`. Copying the sysroot with a tool that drops
  xattrs (`actions/cache`'s tar) loses the MIME database's types, so CI caches the toolchain,
  not the sysroot. `package create` checks licences against `haiku/data/system/data/licenses`
  in the source tree (a path compiled in); without the sources `make-sysroot.sh` links the
  sysroot's list there.
- Check the binaries are aarch64 (ELF byte 18 = `b7`) and `readelf -d` lists only Haiku
  libraries (libbe, libtracker, libtranslation, libnetwork, libstdc++.so.6, libroot).
- With `/tmp` full, gcc fails with "error writing to /tmp/cc….s": export `TMPDIR`.

### Big apps: UXP browsers (Basilisk, PowerNet)

Basilisk 52.9.0-2 (Dec 2026) and PowerNet 0.1.0 were cross-built this way; their notes are in
`tools/haiku-arm64/README.md` (basilisk-haiku) and `packaging/haiku/arm64/README.md` (PowerNet).
What carries over to any large autoconf/mach build:

- **Libraries Renku arm64 doesn't package** (NSPR, NSS and libevent for UXP): cross-build them
  from HaikuPorts' sources and patchsets (plus aarch64 fixes for NSPR's and NSS's Haiku
  configuration) and ship them **inside the package**, in `apps/<App>/lib`, which the app's
  runtime path finds. Everything Renku's arm64 ports do have (libffi, fontconfig, freetype,
  zlib, libiconv, libjpeg_turbo, sqlite…) goes in the sysroot from those ports and in
  `HPKG_REQUIRES_ARM64`, not in the bundle.
- **Kit headers with `-isystem`, inside `CC`/`CXX`:** with `-I` they come before the app's own
  include paths and kit headers with common names (`String.h`, `List.h`…) shadow its headers;
  outside `CC`, some configure checks don't see them.
- **`--disable-gold`:** the host's gold linker can't link aarch64.
- **Python:** UXP's build needs Python 3.12 (not 3.14). A standalone Python (uv's) must be on
  `PATH` by its real folder, not a symlink elsewhere, or the build's virtualenv can't find its
  standard library.
- **Packaging can't run target binaries:** skip the startup-cache precompilation
  (`make … package MOZ_DISABLE_PRECOMPILED_STARTUPCACHE=1`), and set the attributes with the
  host `mimeset --mimedb` (above) or write `BEOS:TYPE`/`BEOS:APP_SIG` with the host `addattr`.
- `unset CC CXX` after sourcing `env.sh` when the build's own configuration sets them.

## Test (QEMU; VirtualBox can't run arm64 guests on x86)

Test on Renku's arm64 image (renku.md § arm64), not a Haiku nightly. Download it next to its
`.sha256`, check it, `zstd -d` it, then install it onto a properly sized disk, as for every test
VM:

    DIR=~/VMs/<app>-arm64 sh scripts/haiku-arm64-vm.sh create RenkuOS-arm64-<date>-build<NNN>.img
    DIR=… sh scripts/haiku-arm64-vm.sh start install

Keep `DIR` short: QEMU's monitor and QMP sockets live there, and a Unix socket path over 108
characters is cut off, so `start` never sees the VM come up and `shot` fails.

`create` makes a 20 GB `disk.img` with the image's EFI partition copied over and an empty BFS
partition (Renku's arm64 image has the same layout as Haiku's: EFI at sector 8192, BFS after it).
In the booted image:

1. DriveSetup: `virtio_block/0/1` (the 20 GB disk's "Unknown (Be File System)"), Partition >
   Format > Be File System, named e.g. "Test" (not the image's own volume name).
2. Installer: from the image's volume onto Test, Begin. Then "Boot sector has been written".
3. Click the Installer's **Restart** and `stop` QEMU once the boot loader shows (the serial log
   prints it again). Restart writes the disk; `shutdown` refuses in install mode, since there's no
   Deskbar to click: it used to pull the plug, and the new volume came back empty (PowerPlay
   0.3.0). Check from the host before booting: `bfs_shell` on a copy of partition 2 lists
   `system/packages`.
4. `start` (without `install`) boots the installed disk on its own.

**Don't boot an image twice for installing.** build00123 (17 Dec 2026) crashed on its second
`start install` with "Synchronous Exception" before the boot loader. `create` again from the
downloaded `.img` (fresh `nightly.img` and blank disk), and that boot worked.

**Fixed: later boots of the same image hung (RenkuOS/Source#480).** From build00090 until
early December, only the first boot of a fresh image worked; every later boot hung on the
RENKUOS splash, with the serial log ending at `register_domain(4, link)`. On build00122
(16 Dec 2026) 7 of 7 boots of one image reached the desktop: after QEMU was killed, after a
clean shutdown and with `virtio-net-device` added. If an older image still has to be used,
decompress a fresh copy for every boot and install the package in that first boot. Renku
arm64 ignores QEMU's ACPI power-off, so shut down from the Deskbar; since build00122 the
guest then powers itself off.

**Set the clock first.** The image has no clock driver and starts at 1970-01-01, so HTTPS
fails (certificates aren't valid yet), and with it anything the app downloads. In Terminal:
`date -u MMDDhhmmYYYY` before testing network features.

Then for each package:

    sh scripts/haiku-arm64-vm.sh put <app>-<V>-1-arm64.hpkg /myfs/home/config/packages/<app>-<V>-1-arm64.hpkg
    sh scripts/haiku-arm64-vm.sh start
    …drive it…
    sh scripts/haiku-arm64-vm.sh shutdown

- **Shut down only with `shutdown`** (Deskbar > Shutdown > Power off). Older images stopped at
  "safe to turn off" and the script quit QEMU there; **nightlies from late Nov 2026
  (hrev60072+1366) power themselves off**, so QEMU exits before the script's screenshot, it
  fails (socat: `monitor.sock` missing) and never writes `.state=clean`, and `put` then refuses.
  Writing `clean` into `$DIR/.state` by hand worked once (the file's sha256 was checked in the
  guest) and lost the file another time (journal replay). Prefer getting packages in over HTTP
  instead (below). After `stop`, a panic or a hang, BFS's
  journal is dirty, and the next boot replays it over anything `put` wrote, so the old package
  silently comes back. `put` refuses until a clean `start` + `shutdown`. If it already
  happened, `checkfs -c /boot` in the guest shows whether the disk is consistent.
- **Files in without `put`:** serve them from the host (`python3 -I -m http.server 8799 --bind
  127.0.0.1`) and in the guest's Terminal `curl -O http://10.0.2.2:8799/<file>`, then `pkgman
  install ./<file>` (drop the HaikuPorts repository first if the guest can't reach it, or pkgman
  stalls refreshing it). Results go back through a small HTTP PUT receiver on the host
  (`curl -T log http://10.0.2.2:8798/`). If DHCP didn't configure the network:
  `ifconfig /dev/net/virtio/0 10.0.2.15 255.255.255.0 up` and
  `route add /dev/net/virtio/0 default gw 10.0.2.2`.
- **Always set `DIR`** for every call: without it the script boots `~/VMs/haiku-arm64`, which
  may be another session's VM. Start it detached (`setsid nohup … start > $DIR/start.out 2>&1
  < /dev/null &`), never piped into `tail`.
- **Judge the boot by screenshots** (OCR "Tracker"; a black screen may be the screen saver, so
  move the pointer): `start` waits for a `screen_saver` or `first login` line in `serial.log`,
  which an installed disk may never print (one wait ran six hours with the desktop up). Watch long
  waits with a monitor that takes screenshots and reports stalls.
- **`haiku-arm64-vm.sh type` drops `:` and `|`** (and other shifted symbols): send them with
  `key shift-semicolon` and `key shift-backslash`, or serve a script and type only
  `curl -s http…/s.sh | sh` built that way. Check a crop of the line before pressing Enter.
- **Uploads from the guest need `curl -H 'Expect:' -T file http://10.0.2.2:<port>/name`:**
  without it, a plain Python PUT receiver never gets the file (no `100 Continue`), and curl
  says nothing.
- There's no SSH server. Drive the guest with `click X Y`, `key`, `type` and `shot`, and read
  screens with `ocr-find.sh`. Start the app from Terminal (Deskbar > Applications > Terminal,
  type the command name), so its output stays on screen. `type` handles letters, digits, space
  and `. / - _`; for others use `key`, e.g. `key shift-equal` for `+`.
- It's emulated (TCG): Haiku's nightly booted in about a minute (`start` waits for the
  input_server's screen_saver line), and each action takes a few seconds.
- Copy logs out with `bfs_shell` after `shutdown` (partition 2 starts at sector 73728).
- **In a guest script, `ps | grep /boot/system/apps/App` finds itself:** Haiku's `ps` lists
  grep with its arguments. Use `grep '[/]boot/system/apps/App'`, or check the Deskbar's team list
  in a screenshot.

Run the same feature checks as on x86_64, or say why one can't run (e.g. no browser). Write
`dist/V/evidence/haiku-arm64.txt`. The release notes say it ran on Renku's arm64 image in QEMU,
not on hardware, and list what arm64 lacks there (§ What arm64 lacks).
