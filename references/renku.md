> **No VirtualBox any more** (SKILL.md § Rules): run VMs in QEMU with `scripts/qemu-vm.sh`. The VirtualBox steps below are kept only for what carries over (scancodes, guest-side setup, screenshot hygiene).

# Renku OS (and Haiku-family guests)

Renku OS (github.com/RenkuOS/Source) is a fork of Haiku that started in September 2026. For packaging it's still Haiku:

- **Package name and version.** The system package is still called `haiku`, with `HAIKU_VERSION = r1~beta6` (`build/jam/BuildSetup`). A package that `requires { haiku >= r1~beta6 }` installs on Renku, and may also install on Haiku R1/beta6. A binary built on Haiku beta6 ran unchanged on Renku nightly build00055 (hrev60072+253).
- **The only Haiku-family target.** Since 2026-12-18 the x86_64 `.hpkg` is built and tested on Renku OS x86_64 in QEMU/KVM, and the arm64 one is tested on Renku arm64. Haiku R1/beta6 is no longer a build or test target. The shared release VM is `renku-test` (release-test.md § Test VMs).
- **Nightlies:** `gh release view nightly -R RenkuOS/Source` (x86_64 and x86_gcc2h ISOs, an arm64 `.img.zst` for QEMU, and each architecture's repository as a `.tar`, each with a `.sha256`). Download into `~/Downloads` and check with `sha256sum -c`. Some nights only the x86_gcc2h ISO is attached, so there may be no x86_64 image until a later build.
- **Before filing an issue or opening a PR on RenkuOS/Source**, search the open PRs and issues
  for one that covers it (`gh pr list -R RenkuOS/Source --state open --search "<terms>"`, and by
  the files it touches); build on or comment on that instead (a maintainer asked for this after
  duplicates, Dec 2026).
- **Policy:** `AGENTS.md` in RenkuOS/Source, plus `RenkuOS/PlanAndGovernance` (CONTRIBUTING, REVIEW, DECISIONS). Machine-assisted work is allowed. Pull requests need a short human-style summary, a "How this was tested" section and a DCO `Signed-off-by`; commits carry `Assisted-by: <model>` and no `Co-Authored-By:` or session link (SKILL.md rules). Every PR is opened as a draft and reviewed with `/renkuos-pr-review <number> full` before it is taken out of draft (SKILL.md rules). Issues go to RenkuOS/Source. Renku has its own package repository ("Spritz Depot"); see its open issues for the submission process.

## Renku's repositories (Renku OS only)

Renku publishes its own package repositories, all built from one Renku build (Nov 2026:
`r1~beta6_hrev60072_940`):

| Repository | URL | Has |
|---|---|---|
| System, x86_64 | `https://renkuos.freemyip.com/repo/x86_64` | `haiku`, `haiku_devel`, `haiku_loader`, `haiku_extras`, `haiku_datatranslators`, `makefile_engine`, `netfs`, `userland_fs`, `webpositive` |
| System, arm64 | `https://renkuos.freemyip.com/repo/arm64` | the same, without WebPositive |
| System, x86_gcc2 (32-bit hybrid) | `https://renkuos.freemyip.com/repo/x86_gcc2` | the same plus `haiku_x86`, `haiku_x86_devel`, `webpositive_x86` |
| Ports (RenkuOSPorts) | `https://renkuos.freemyip.com/repo/renkuosports/<arch>` | HaikuPorts recipes built for Renku |

- **Use them only with Renku OS.** Add them (`pkgman add-repo <url>`) on Renku systems, and use
  their packages only in builds that target Renku (the arm64 sysroot). Never add them to a
  Haiku VM or mix their packages into a build meant for Haiku.
- Each repository's page lists its packages, the files are under `<url>/packages/`, and
  `<url>/repo.info` names the build. The same repositories ship as `renkuos-<arch>-repo.tar` with
  each nightly (`gh release view nightly -R RenkuOS/Source`).
- `haiku_devel` is in the system repository, so on Renku `pkgman install haiku_devel` gives the
  headers for the installed build when the image and the repository are the same build. Check
  `pkgman search -a haiku` against `uname -v` first (§ Build an hpkg, for when they differ).

## arm64

arm64 apps target **Renku OS**, not Haiku. Haiku has no R1/beta6 arm64 release, and arm64 builds
no longer use Haiku's master repository or its nightlies. Renku has all three pieces:

- **System packages:** `haiku` and `haiku_devel` in its arm64 system repository (above). The
  sysroot is made from them (haiku-arm64.md).
- **Ports:** RenkuOSPorts arm64 (`https://renkuos.freemyip.com/repo/renkuosports/arm64/`, built
  natively in QEMU from `RenkuOS/RenkuOSPorts` `renkuos/bootstrap/arm64`): about 340 ports,
  among them `gcc_syslibs`, `icu74`, `zlib`, openssl3, opus, libogg, ffmpeg 6/8, libjpeg_turbo,
  libpng16, libwebp and SDL2, but no tdlib. Check its list at each release:

      curl -s https://renkuos.freemyip.com/repo/renkuosports/arm64/ | grep -oE 'packages/[^"]+' | sed 's|packages/||'

- **A test system:** Renku's nightly has an arm64 image for QEMU's `virt` machine,
  `RenkuOS-arm64-<date>-build<NNN>.img.zst` (decompress with `zstd -d`). It's Tier 2 ("ships
  when it boots") and has no clock driver, so its clock starts in 1970. Its partition layout is
  the same as Haiku's arm64 image, so `scripts/haiku-arm64-vm.sh` installs it onto a 20 GB disk
  (haiku-arm64.md § Test). The hang on every boot after the first (RenkuOS/Source#480, from
  build00090) is fixed: build00122 boots the same image again and again.

      gh release view nightly -R RenkuOS/Source --json assets -q '.assets[].name' | grep arm64

  On 2026-12-16 the latest is build00122 (also as an arm64 `.iso`).

### Building Renku itself for arm64

For an arm64 image of your own (a kernel or driver change, or a device such as the PinePhone),
build `RenkuOS/Source` the way its CI does (checked Nov 2026; recheck `.github/` first):

1. The arm64 system repository is bootstrap-only, so the ports come from RenkuOSPorts' release:
   `gh release download arm64-packages -R RenkuOS/RenkuOSPorts -p 'renkuosports-arm64-repo.tar*'`,
   and extract its packages into `generated.arm64/download` (move old `_bootstrap` packages
   aside).
2. Fetch the firmware packages the image includes (their SHA-256 sums are in
   `build/jam/packages/*Firmwares`).
3. `.github/scripts/arm64-pins.sh download > build/jam/repositories/HaikuPorts/arm64` (local
   only; don't commit it).
4. Configure with `--distro-compatibility default --no-downloads` and the arm64 cross tools,
   then in `generated.arm64`: `jam -q -j$(nproc) @minimum-raw`, or `@nightly-raw` for the full
   desktop. `@nightly-raw` needs `SuppressOptionalHaikuImagePackages DevelopmentMin ;` in
   `generated.arm64/build/UserBuildConfig` (no mkdepend on arm64).

## Make a test VM

**Never test in the ISO itself.** A Renku (or respin) anyboot image is a few hundred MB with
little free space; testing in it runs out of room, tempts you to uninstall packages to make
space (removing a firmware or font package can take the whole `haiku` system package with
it), and skews results. **Always put the system on a large disk first (20 GB)**, for every
test VM, yours or an agent's, and check `df /boot` shows gigabytes free before testing.
With QEMU, offline: copy the ISO to a 20 GB raw file (`truncate -s 20G`), extend the BFS
partition to the end of the disk with `sfdisk` (drop a partition after it, the EFI one on
older images, since QEMU boots with BIOS), and grow the file system with `bfs_shell`'s
`resizefs <bytes>` on that partition's offsets. Or boot the image with a 20 GB second disk
and run Installer onto it (DriveSetup: initialize BFS first), as for arm64
(haiku-arm64.md § Test). A third way, from a Terminal in the booted image with a blank 20 GB
second disk: `mkfs -t bfs` on it, `copyattr -r` the image's `/boot/system` (packages, settings,
…) and `home/config` onto it, then `makebootable` it (PowerMix's Renku VM; it rebooted fine).
Create `system/{cache,var,non-packaged,packages/administrative}` on such a copy before its
first boot.

```sh
DIR=~/VMs/<name> sh scripts/qemu-vm.sh create ~/Downloads/RenkuOS-x86_64-….iso   # then grow it to 20 GB (above)
setsid nohup env DIR=~/VMs/<name> SSH_PORT=<port> AUDIO=none sh scripts/qemu-vm.sh start > ~/VMs/<name>/start.out 2>&1 < /dev/null &
```

Give each VM its own `DIR` and `SSH_PORT`; other sessions' VMs use theirs. Start it detached:
a QEMU started from a background task dies when that task is stopped, and piping `start` into
`tail` never returns (QEMU keeps the pipe open). Use `AUDIO=none` unless the test needs the
guest's sound: the `AUDIO=wav` capture keeps growing while the media server runs (one VM's
reached 41 GB). With `AUDIO=wav` QEMU captures the guest's audio output exactly (media-kit.md
§ Testing). Under QEMU's
`-vga std` the screen is 1280×800 (set `QW=1280 QH=800` for the pointer, which
qemu-vm.sh does), the usb-tablet pointer takes absolute clicks, and Renku writes kernel
output to the serial log without the boot-menu option.

The ISO is an *anyboot* hybrid image, so converted to VDI it boots as a writable hard disk with BIOS firmware. The screen is 1024×768. The same applies to Haiku's own anyboot images.

- **First screen:** "Welcome!", with **Try it out** at about (778,566). It leads to the desktop, logged in, with the Deskbar top-right.
- **Terminal:** click the Deskbar logo at (955,12), hover Applications (785,226), move left (640,226), go down to Terminal at about (625,707), then click. Screenshot first; positions shift as the menu changes.
- **Free space:** only a few hundred MB on the image's own partition, so grow the disk first (above). Renku nightlies lack `haiku_devel`; install it before building (§ Build an hpkg).
- **Clock:** the VM clock runs in local time while the host assumes UTC, so tar and make warn "time stamp in the future". Fix with `find . -exec touch {} +`, or rely on `make clean`.
- **Screen blanker:** if a screenshot is black, move the mouse (`m:move,…`) and take it again.

### When it hangs on the boot splash

Symptom: the splash with all icons lit (or a black screen) forever; the kernel debugger's
`teams` shows no `app_server` and `media_server` with a team ID in the tens of thousands,
restarting in a loop inside `runtime_loader` (page fault, `bt` ends in `load_program`).

- **Renku hrev60072+355 (build00064), Oct 2026: a freshly copied image boots; every later
  boot of the same disk hangs**, in VirtualBox and in QEMU alike (6 of 6 reboots). So copy
  the ISO again for each boot (`qemu-vm.sh create`, or a new VDI), and redo SSH and
  toolchain setup, or keep the VM running between sessions. The cause isn't known yet;
  if it's still there on a newer nightly, it's worth a RenkuOS/Source issue (ask the user).
- Haiku R1/beta6 (hrev59866+79) showed the same hang on most boots in VirtualBox 7.2.22,
  whatever the disk controller, graphics, CPU count, audio or second disk; nightly
  hrev59741 booted every time. It's not a VirtualBox bug, and the audio driver setting
  doesn't change it.

To look inside:

1. **Serial log:** VirtualBox: with the VM off, `VBoxManage modifyvm <vm> --uart1 0x3F8 4 --uartmode1 file <path>`. Haiku beta6 doesn't log to serial by default: press Space repeatedly right after starting (`k:39,b9`) to get the boot menu, then **Select debug options → Enable serial debug output** → Return → **Continue booting** (lasts one boot). QEMU: qemu-vm.sh always writes `$DIR/serial.log`.
2. **Kernel debugger:** Alt+SysRq+D = `k:38,54,20,a0,d4,b8` in vm.sh, `key alt-sysrq-d` in qemu-vm.sh. Type commands and Enter; output goes to the serial log. Useful ones: `teams`, `threads <team>`, `bt <thread>`, `syslog | grep <word>`, `syslog | tail 30`.

## Get files in and out

- **Published files:** `curl -fsSLO <release URL>` inside the guest (curl ships; wget may not).
- **Everything else:** set up SSH once (below), then use `ssh`/`scp`/`tar | ssh`.
- **Without SSH** (a fresh nightly, arm64): serve a folder from the host
  (`python3 -I -m http.server 8799 --bind 127.0.0.1`; the guest reaches it at
  `http://10.0.2.2:8799`) and type one short line into a Terminal, such as `sh go`, where `go`
  fetches `step.sh` and runs it. Get results back with a small HTTP PUT receiver on the host and
  `curl -T log http://10.0.2.2:8798/` in the guest, or write lines to `/dev/dprintf`, which end
  up in `serial.log`. Keep typed text short: `qemu-vm.sh type` handles letters, digits and
  `. / - _ | ' " : & ; > < =`, not `~ $ + ? %` (send those with `key`, e.g. `key shift-slash`
  for `?`), and the keymap may be US-International, where quotes are dead keys.
- When transfers into a guest hang (scp, ssh stdin, even a 100 KB curl) while short ssh
  commands still work, power the VM off and start it again; have the guest fetch packages over
  HTTP and check their sha256 there.

## SSH into a Haiku-family guest (once per VM)

Ask the user before doing this: it installs a key and keeps sshd enabled at boot, which auto mode flags as persistence. Steps:

1. Start the VM with its own `SSH_PORT` (qemu-vm.sh forwards `127.0.0.1:$SSH_PORT` to the guest's port 22).
2. Key: `ssh-keygen -t ed25519 -N '' -f ~/.ssh/<name>_ed25519`. Add a host alias in `~/.ssh/config`: `HostName 127.0.0.1`, `Port 2222`, `User user`, `IdentityFile …`, `IdentitiesOnly yes`, `StrictHostKeyChecking accept-new`, and a separate `UserKnownHostsFile`.
3. Run `sh scripts/serve-ssh-setup.sh ~/.ssh/<name>_ed25519.pub` in the background. It serves on the host's **LAN IP**; from a QEMU guest the host is also `10.0.2.2`.
4. Type the printed `curl … | sh` line into the guest Terminal, then stop the server.

What makes Haiku's sshd different (the script handles all of it):

- Keys are read from **`~/config/settings/ssh/authorized_keys`**, not `~/.ssh/`.
- The user is uid 0, so `PermitRootLogin prohibit-password` is needed (key only).
- launch_daemon starts sshd at boot, so no startup script is needed. A sshd that's already running keeps its old config: kill it and run `/bin/sshd` (absolute path required).
- `ps` prints `name [args] team threads gid uid`, so the team ID is field `NF-3`.

## Build an hpkg in GitHub CI

`.github/workflows/hpkg.yml` (templates) cross-builds both `.hpkg`s, x86_64 and arm64, on
`ubuntu-24.04` against Renku's own packages: `tools/haiku-cross/make-sysroot.sh <arch>` builds
gcc 13 for `<arch>-unknown-haiku` and Haiku's host tools from RenkuOS/Source, and a sysroot
from Renku's `haiku`, `haiku_devel`, `gcc_syslibs`, `icu74` and `zlib` (x86_64's system
repository carries the ports too; arm64's are in `renkuosports/arm64`), and
`packaging/build-hpkg-cross.sh` makes the same package `build-hpkg.sh` makes on Renku (tree,
`.PackageInfo`, attributes and icon from the host `mimeset --mimedb`). x86_64 needs a real
`nasm` (Ubuntu's). The toolchain is cached by Renku's build version; a first run takes about
20 minutes per architecture. The packages are artifacts named after their files
(`gh run download <run> -n <cmd>-<V>-<R>-x86_64.hpkg`); test those in a Renku VM like a
VM-built one (`check-artifact.sh`, release-test.md). Traps: haiku-arm64.md § Build.

Checked against `build-hpkg.sh` on Renku x86_64 (Space Trader 0.1.0, Dec 2026): the same
file list and `.PackageInfo`, and the same `BEOS:TYPE`, `BEOS:APP_SIG`, `BEOS:APP_FLAGS`,
`BEOS:FILE_TYPES` and `BEOS:ICON` values. The host `mimeset` also writes `BEOS:APP_VERSION`
and empty legacy bitmap icons (`BEOS:M:STD_ICON`, `BEOS:L:STD_ICON`), as on Haiku's own
build; and the cross-linked binary doesn't list `libgcc_s.so.1` (the native one does). The
package installed and ran on Renku x86_64.

A new workflow can't be dispatched until it's on the default branch: push it on a branch
the file's `push:` trigger names first. Libraries the app links against go in
`HPKG_X86_64_PORTS` (default: `HPKG_BUILD_DEPS` and the runtime package of each `_devel`)
and `HPKG_ARM64_PORTS` in `haiku-app.env`.

GitHub's own Haiku runner (`cross-platform-actions/action`) runs Haiku R1/beta6, has no Renku
image and is no longer used: Haiku R1/beta6 isn't a build target (2026-12-18).

**Header differences:** `tools/haiku-typecheck.sh` checks against Haiku's *current* headers,
so it misses things Renku (like Haiku beta6) doesn't have: `AboutWindow.h` (BAboutWindow) is
not in its public headers, but the class is in libbe and `haiku_devel` ships its private header, so
use it with a fallback (PowerPlay does):

    #if __has_include(<AboutWindow.h>)
    #	include <AboutWindow.h>
    #else
    #	include <private/interface/AboutWindow.h>
    #endif

Renku is making the header public (RenkuOS/Source branch `public-about-window`). The build in
the Renku VM is the real check.

**pkgman on Renku** may say "A reboot is necessary to complete the installation process"
when a dependency updates system packages (e.g. ICU); `shutdown -r` and reconnect.

## Build an hpkg

Releases cross-build it in CI (§ Build an hpkg in GitHub CI). Inside a Renku OS x86_64 VM
(`renku-test`), `templates/packaging/build-hpkg.sh` makes the same package natively
(release.md § Build the .hpkg). What that script relies on, if you write or debug one:

- **Strip at link time** (`LDFLAGS=-s`): `xres` appends resources after the ELF data, so stripping afterwards removes them.
- **Tree** relative to `/boot/system`: `apps/<App>`, `bin/<cmd>` → `../apps/<App>`, `data/deskbar/menu/Applications/<App>` → `../../../../apps/<App>`, `documentation/packages/<pkg>/`. Run `mimeset -f` on the binary; `package create` keeps attributes.
- **`.PackageInfo`:** `provides { <pkg> = <v>  app:<App> = <v>  cmd:<cmd> }` takes no revision; `requires { haiku >= r1~beta6 }` matches Renku's system package (and lets it install on Haiku, untested). `licenses` must name a file in `/boot/system/data/licenses`.
- **Apps that are HaikuPorts ports** (VLC and other autotools apps with a recipe) are built
  with `haikuporter` from the app's recipe instead. It reuses an old `work-*` directory and then
  skips the patchset: delete it first. After killing a build, its chroot mounts stay: `unmount
  work-*/dev` and `work-*/boot/system` before `rm -rf`. `haikuporter -C` (no chroot) doesn't
  work on Haiku.
- `finddir B_USER_NONPACKAGED_DIRECTORY` exists, but there's **no** `B_USER_NONPACKAGED_APPS_DIRECTORY` constant. For a `make install`, append `/apps` yourself.

Until December 2026 packages were **built** on Haiku beta6 and **tested** on Renku. Now they are built on Renku too, which works (JamesDSP's media add-on, Oct 2026) with one catch:

**`haiku_devel` can lag the nightly.** The Renku image has no system headers or startup
objects. Install `haiku_devel` from Renku's system repository (§ Renku's repositories) when it
is the image's build. It once was older (hrev60072_341 against the image's …_355), and then
`pkgman install haiku_devel` only offers to downgrade the system package, which needs a reboot
(and reboots hung, above). Don't. Download the package and extract it next to the toolchain
instead:

```sh
pkgman install -y gcc make
mkdir -p ~/devel/sys && cd ~/devel
curl -fsSLO https://renkuos.freemyip.com/repo/x86_64/packages/haiku_devel-<version>-x86_64.hpkg
package extract -C sys haiku_devel-*.hpkg
D=~/devel/sys/develop
INC="-idirafter $D/headers/posix -idirafter $D/headers -idirafter $D/headers/os"
for d in $D/headers/os/*/; do INC="$INC -idirafter $d"; done
make CPPFLAGS="-B$D/lib/ $INC" LDFLAGS="-B$D/lib/ -L/boot/system/lib"
```

`-B` finds `crti.o`/`crtn.o`/`init_term_dyn.o`; the libraries link from `/boot/system/lib`
(the package's `develop/lib` symlinks point outside the extracted tree). Use `-idirafter`,
not `-isystem`: libstdc++'s `<cstdlib>` does `#include_next <stdlib.h>`, which fails
when the system headers come before gcc's own.

## Test checklist (Alt is the command key)

```sh
pkgman install -y ./<pkg>.hpkg               # the dependency check happens here
listattr /boot/system/apps/<App> | grep BEOS # APP_SIG, APP_FLAGS, APP_VERSION, FILE_TYPES, TYPE
(<cmd> > /tmp/app.log 2>&1 &)                # launch with a log
```

The standard release checks are in release-test.md. Platform specifics, for whichever of these the app uses:

- **Shortcuts:** Alt+key = `k:38,<code>,<code|80>,b8` (e.g. Alt+R = `k:38,13,93,b8`).
- **Quit:** `hey <App> quit`. It may print "Error when sending message"; that's harmless.
- **Node monitoring:** with the app running, `mv` a watched file in the Terminal and check that the app noticed.
- **Trash:** `ls $(finddir B_TRASH_DIRECTORY)`, and `catattr _trk/original_path <file>` is what Tracker's Restore uses.
- **Queries:** `lsindex`, then `query '<ATTR>=*value*'`. The app must create its indices (`fs_create_index`) for queries to find anything.
- **File panel:** type-ahead the file name, then Enter.

## Traps seen in December 2026 (build00109–00115)

- **Installing a GCC 15-built x86_64 port changes the compiler.** Renku's gcc 13.3 and gcc_syslibs_devel 13.3 require `gcc_syslibs == 13.3` exactly, and every current x86_64 port (HaikuPorts' GCC 15 toolchain) needs libstdc++ 6.0.34 from gcc_syslibs 15.3. With the HaikuPorts repo enabled, pkgman upgrades the whole toolchain to HaikuPorts' gcc 15.3 (it builds apps fine); offline it removes gcc. See RenkuOS/Source#1200 and RenkuOSPorts#57. In test VMs, keep the HaikuPorts repo enabled when installing such ports, or install gcc 15 with them; say so in release notes of apps that depend on such ports.
- **pkgman logs mislead when stdout isn't a terminal**: the step lines ("Fetching …") are block-buffered and the "100%" lines aren't, so a log ending in "repochecksum-1 100%" was really stuck (or slow) in the next download. Downloads that were reset or went silent hang forever until RenkuOS/Source#1173/#1174 are merged (both open on 2026-12-10; #1175 flushes the step lines). The HaikuPorts mirror is slow (about 1 MB/min); for test VMs install toolchains offline from local hpkgs (the Renku build tree's `generated.<arch>/download` cache has gcc, haiku_devel etc.) with all repos dropped.
- **`BScreen::GetBitmap(…, drawCursor = false)` still includes the pointer** on the compositing app_server. Hide the cursor for ~60 ms around the grab (PowerSnip does).
- **Print Screen is handled by every BWindow** (`BWindow::_HandleKeyDown` launches Haiku's Screenshot), so there's no global-hotkey API for apps. An app that wants system-wide keys ships an **input_server filter add-on** (`add-ons/input_server/filters`) that catches the key, tells the app with `be_roster->Launch(signature, &message)` from a short-lived thread, and swallows the key down, repeats and up. input_server needs one restart after installing.
- HaikuPorts' **tesseract is 3.05** (no LSTM engine); OCR apps need Tesseract 5 (being added to RenkuOSPorts) and `pkgconfig` installed, or a fallback that reads Tesseract's `version.h`.

## Traps for apps and tests (Nov–Dec 2026)

- **Never start a BApplication through a shell from launch_daemon** (a `user_launch` or
  `launch` file running `/bin/sh -c …`): the team registers as bash, so `AppResources()` loads
  bash's resources (PowerDesk lost its logo) and shutdown waits on "bash". Launch the app's
  binary directly; PowerDesk's post-install script writes
  `/boot/system/settings/user_launch/powerdesk` and its pre-uninstall script removes it. The same
  goes for app_server: wrapping its launch line in a shell loses its port on exec.
- **On the composited desktop, `SetLook()` on a window that is already shown leaves it undrawn**
  (hrev60072+1305). Set the look and `B_TRANSPARENT_WINDOW` before the first `Show()`, and draw
  changing edges yourself (PowerDesk). Test apps with the compositor both on and off (Appearance).
- **An SSH session has no `LIBRARY_PATH`** (Terminal and Deskbar get it from
  `SetupEnvironment`). A test that sets `LIBRARY_PATH=/my/lib:$LIBRARY_PATH` over SSH hides the
  system's libbe; give the whole path:
  `LIBRARY_PATH=/my/lib:%A/lib:/boot/user/non-packaged/lib:/boot/user/lib:/boot/system/non-packaged/lib:/boot/system/lib`.
  A HaikuPorter recipe that appends to it fails the same way over SSH (llvm: "Cannot open file
  libnghttp2.so"). Don't set it globally on a test system (bash then loses libreadline). The
  loader looks in `%A/lib` beside an app first, so a test library there is picked up even with
  no `LIBRARY_PATH`: keep test libraries out of an app's own `lib/`.
- **GUI apps started over SSH**: run them as `timeout 8 ssh -n <vm> 'nohup /path/App > /tmp/app.log 2>&1 < /dev/null &'`,
  or ssh waits for the app forever.
- **pkgman over a pipe or with no terminal**: its prompts ("Continue?", add-repo's
  "overwrite?", a choice of solutions) loop forever on a closed stdin, so cap the output
  (`| head -c 20000`) and answer explicitly (`echo no | pkgman full-sync` shows the plan;
  `yes | pkgman drop-repo NAME`, which has no `-y`). `pkgman uninstall -y X` can remove more
  than X (Power Depot's test lost 8 dependents): read the plan without `-y` first, and never
  uninstall packages to free space.
- **Offline installs:** `pkgman install` stalls refreshing the image's repositories. Copy
  local `.hpkg`s into `/boot/system/packages` (they activate live or at the next boot), or drop
  the unreachable repositories first. Never overwrite a package file that is active (in
  `~/config/packages` or `/boot/system/packages`): packagefs then reads "Bad data". Uninstall or
  use pkgman.
- **Concurrent reads of `.hpkg` files and frees panicked the kernel** on Haiku beta6 and Renku
  (Power Depot 0.1.0; analysis in RenkuOS/Source#836, fixed by #837, merged Dec 2026). Power Depot
  serialises its package reads and big frees for older builds.
- **APIs newer than beta6:** `ui_is_dark()` needs Renku hrev60072+1305 or later (PowerDesk);
  guard such calls or require that build, and say so in the release notes.
- **A window's colour change (`B_COLORS_UPDATED`) only reaches its target view**, usually the
  focus view; other views only get `Invalidate()`. Views that follow system colours read them
  in `Draw()`, not in `MessageReceived()` (porting.md § 4).
