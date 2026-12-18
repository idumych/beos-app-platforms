# VitruvianOS (V\OS)

VitruvianOS (V\OS) is a BeOS-like OS based on Linux: it runs the BeAPI on a Linux kernel, with a Debian trixie userland. Apps ship as `.deb` packages installing to `/system/apps`.

## Compile and link

There are two ways to get headers and libraries:

- **On V\OS itself:** `sudo apt install vos-dev vos-buildtools` gives `pkg-config vos` (headers in `/usr/include/vos`) and `rc`/`xres`/`resattr` in `/usr/lib/vos/buildtools`. Link `$(pkg-config --libs vos) -ltracker -ltranslation`, with `-fPIC`; `templates/Makefile` does this.
- **Elsewhere: the link-time SDK** `templates/tools/vos-sdk/make-sdk.sh` downloads V\OS's own `vos`, `vos-dev` and `vos-buildtools` debs from repo.v-os.dev, checks them against pinned SHA-256s and unpacks them into `sdk/{include,lib,bin}` with a relocated `vos.pc` and `env.sh`. Nothing is compiled; it needs `curl` and `dpkg-deb` and runs on any amd64/arm64 Linux, but build release `.debs` in **Debian trixie** (V\OS's userland, glibc 2.41). Its libraries only prove the link: the app uses the ones installed on V\OS at runtime.
  - **Whichever 0.7 build the repo has:** the repo has only nightly suites (`stable-nightly` for trixie, `testing-nightly`) and keeps one build of each package, pruning the old one within days (0.7.0's own git250, then git262, went in December 2026). So `make-sdk.sh` reads `dists/stable-nightly/main/binary-<arch>/Packages.gz` and takes its current `0.7.*` build of `vos`, `vos-dev` and `vos-buildtools`, checked against the index's SHA-256, instead of pinning one. For a new release, change `VOS_VERSION`.
  - **Never let that build reach `Depends`.** PowerPlay 0.3.0 required `vos (>= 0.7.0+git262)` because its SDK was pinned to git262, and it wouldn't install on 0.7.0's own image (apt: "Depends: vos (>= 0.7.0+git262) but 0.7.0+git250… is to be installed"). The `.deb` requires the release, `vos (>= 0.7.0)`; `check-artifact.sh deb` fails a `+git` floor. Testing on the 0.7.0 release image (Test VMs below), not a newer nightly, is what proves no newer-only symbol slipped in.
  - **libbe needs libnm, libre, libvpx and ICU 76,** which a build container lacks, so `env.sh` links with `-Wl,--unresolved-symbols=ignore-in-shared-libs`: undefined symbols inside V\OS's libraries are left to the running system, the app's own still fail the link. Expect "not found (try using -rpath or -rpath-link)" warnings.
  - `vos-dev` also ships the private headers (`/system/develop/headers/private`: `interface/AboutWindow.h`, `WindowInfo.h`, `DeskbarPrivate.h`, `tracker/`, `shared/`…). The SDK copies them to `sdk/include/private` and `env.sh` exports `VOS_PRIVATE`; a Makefile uses `VOS_PRIVATE ?= /system/develop/headers/private` so the same line works on V\OS itself (PowerDesk does). Older apps that carry copies in `src/vos/` keep working.
- **In CI (release packages, amd64 and arm64):** `templates/.github/workflows/deb.yml` builds natively, not cross: GitHub's free `ubuntu-24.04` and `ubuntu-24.04-arm` runners, each in a `debian:trixie` container, unpack the SDK and build the `.deb`. Only `build-essential pkg-config dpkg-dev attr python3 curl` are needed (`build-deb.sh` sets `BEOS:TYPE` with python3), plus the app's own `-dev` packages in `DEB_APT_EXTRA`.
  - **0.7.0's arm64 `vos-buildtools` holds x86-64 binaries** (VitruvianOS/Vitruvian#351; `rc: 1: Syntax error: ")" unexpected` on an arm64 runner). On arm64, `make-sdk.sh` builds `rc`/`xres`/`resattr` from the tag's source (`BUILDTOOLS_MODE=1`), which needs `git cmake ninja-build bison flex libfl-dev zlib1g-dev`; `deb.yml` installs them on arm64 only. Drop that once V\OS ships native arm64 buildtools. Use `fail-fast: false` so one arch's failure doesn't cancel the other.
  - Until 0.6.3 the SDK was compiled from V\OS's source with a link-only patch (git history of `tools/vos-sdk/`); 0.7 ships `vos-dev`, so that's gone.
  - Both `.deb`s are tested on V\OS in QEMU (Test VMs below); `check-artifact.sh deb` also checks each statically (ELF machine byte at offset 18 = `b7` for arm64, glibc). Releasing: release.md.

Resources: `rc` → `xres -o <bin>` → `resattr -O -o <bin>`. V\OS keeps the app signature both as resources and as attributes. The host-built `xres`/`resattr` need **absolute paths**.

- **`rc` appends `.rsrc` to an output name that lacks it.** `rc x.rdef -o "$(mktemp)"` writes `/tmp/tmp.XXXX.rsrc`, so `xres`/`resattr` then read the empty mktemp file, apply nothing, and still exit 0. Use `mktemp --suffix=.rsrc`. A pile of `/tmp/tmp.*.rsrc` files is the giveaway.
- `xres`/`resattr` on a binary that's **currently running** also fail without an error. Quit the app before re-running a postinst by hand.

## About window: V\OS's own BAboutWindow

Use V\OS's `BAboutWindow` for About on V\OS, not a `BAlert` (the user's choice; PowerPaint
0.1.0 does it). It shows the app icon, name, the version from the app's resources, copyright
lines and a description, as Haiku's apps do. `libbe.so` exports the class, but V\OS keeps
its header in `headers/private/interface`, and the link-time SDK (`make-sdk.sh`) leaves
`headers/private` out, so `#include <AboutWindow.h>` fails in CI.

- Copy `templates/vos/AboutWindow.h` (V\OS's own header, MIT, Haiku, Inc.) into the app,
  e.g. `src/vos/AboutWindow.h`, and set `VOS_INCLUDES := src/vos` in the Makefile. The
  template's V\OS branch adds it and defines `APP_VOS`; Haiku and Cosmoe never see it.
  Only the class layout matters (vtable, 20 reserved slots, `_reserved[20]`): it's the
  0.6.2 header, unchanged through 0.7.0. Re-copy it from V\OS's source if a release changes it.
- In the app, behind the define:

      #ifdef APP_VOS
      #include <AboutWindow.h>
      #endif
      …
      void App::AboutRequested()
      {
      #ifdef APP_VOS
          BAboutWindow* about = new BAboutWindow(B_TRANSLATE_SYSTEM_NAME("MyApp"), kAppSig);
          about->AddDescription(B_TRANSLATE("One sentence on what it does."));
          const char* extra[] = { "2022 Original Author (Original App)", NULL };
          about->AddCopyright(2026, "the MyApp contributors", extra);
          about->AddExtraInfo(B_TRANSLATE("Distributed under the terms of the MIT License."));
          about->Show();
      #else
          … the alert, or Haiku's BAboutWindow (renku.md § Header differences)
      #endif
      }

- The menu item must reach `be_app` (`item->SetTarget(be_app)` or
  `be_app->PostMessage(B_ABOUT_REQUESTED)`), or About does nothing (Test checklist below).
- **`AddCopyright(year, holder)` runs `year` up to the current year** ("© 2022-2026"). For a
  port, make the port's contributors the holder and put the original author's fixed years
  in `extraCopyrights`, or the window credits them with years they didn't work on it. It
  also appends "All Rights Reserved." itself, as on Haiku.
- **The version line comes from the .rdef's `app_version`:** "Version 0.1" for 0.1.0 (a
  zero third number is left out), followed by "-development", "-beta" … unless `variety`
  is `B_APPV_FINAL`. Set it to final before a release.
- Test it on V\OS: the window must show "Version …" without a variety, which an alert never
  does; OCR the screenshot for it.
- Seen with it: `B_TRANSLATE` links `BLocaleRoster::GetCatalog()` from `liblocalestub.a`, which
  older SDKs didn't ship (the 0.7 SDK takes it from `vos-dev`). On a host with Hokku installed, `-llocalestub`
  silently finds `/usr/lib/liblocalestub.a` instead and the link fails or links the wrong
  one: check with `-Wl,--trace`. And `RecentItems.h` (`BRecentFilesList`, in libtracker)
  lives in `os/be_apps/Tracker`, which the template's V\OS branches now search.


`templates/packaging/build-deb.sh` and `postinst.in` do this. What they rely on:

- **Strip at link time** (`LDFLAGS=-s`). `xres` appends the resources, so a later strip would remove them.
- **dpkg drops extended attributes,** and V\OS keeps BEOS attributes as `user.beos.*` xattrs. Ship them in a tarball (`/usr/share/<pkg>/apps_attrs.tar`) and restore them in `postinst` with `getfattr`/`setfattr`; that's how V\OS's own package does it. Add `BEOS:TYPE` = `application/x-vnd.Be-elfexecutable`, stored as `MIMS` + the NUL-terminated string.
- **Layout:** `/system/apps/<App>`, a Deskbar link at `/system/data/deskbar/menu/Applications/<App>`, and `/usr/bin/<cmd>` as a link.
- **Pin the OS version:** `Depends: vos (>= 0.7.0), vos (<< 0.8~)`, the release, never a nightly such as `0.7.0+git262` (§ Compile and link). The BeAPI is C++, so class layouts may change between releases.
- **Check glibc** against trixie: `objdump -T <bin> | grep -oE 'GLIBC[XX]*_[0-9.]+' | sort -Vu`. GLIBC ≤ 2.41 is fine.
- **Tools:** `dpkg-deb` comes from the `dpkg` package (Arch: `pacman -S dpkg`). Build with `dpkg-deb --root-owner-group -Zxz --build`.
- **Verify the result:**
  - `dpkg-deb -I` / `-c` for the control fields and file list.
  - The signature is still in the binary: `dpkg-deb --fsys-tarfile x.deb | tar -xO ./system/apps/<App> | strings -a | grep -c <signature>`.
  - Extract the attributes tarball **into a scratch dir**; extracting it next to the binary overwrites the binary with the empty placeholder.

## Deskbar tray items

A tray item (status icon) is a view that Deskbar loads from an add-on. On Linux, glibc won't `dlopen` a PIE executable, so either link the app as a "runnable add-on" (VitruvianOS's `RunnableAddOn` CMake macro: `-shared` plus a `.interp` section and `Scrt1.o`, the way NetworkStatus does it) or, simpler, ship a **separate add-on library**:

- Build it from `-fPIC` objects: `g++ -shared -o Item.so *.o -Wl,--no-undefined -lbe -lroot`. `--no-undefined` turns a missing symbol into a build error instead of a Deskbar crash. Install it somewhere like `/system/add-ons/<pkg>/`.
- Export `extern "C" _EXPORT BView* instantiate_deskbar_item(float maxWidth, float maxHeight)`.
- **The view must be archivable.** Deskbar's `TReplicantTray::LoadAddOn()` calls your function, then archives the view and rebuilds it through `BShelf::AddReplicant()` → `instantiate_object()`. Give the view a `BView(BMessage*)` constructor, a `static BArchivable* Instantiate(BMessage*)` (with `validate_instantiation`), and `Archive()`. Without them nothing appears, and the journal shows `Deskbar[pid]: instantiate_object failed: No signature specified in archive, looking for class "…"`.
- **Use a unique class name** (`MyAppDeskbarView`): every tray add-on lives in the Deskbar process, and `instantiate_object` looks classes up by name.
- `LoadAddOn()` **ignores** `AddIcon()`'s failure, so `BDeskbar::AddItem(&ref)` returns `B_OK` even when nothing appeared. Check the tray, and `journalctl -b | grep -i deskbar`.
- **A failed add-on stays loaded** in Deskbar, and glibc hands back the cached image for the same path, so a fixed build isn't picked up until Deskbar restarts: `quit application/x-vnd.Be-TSKB`, then, because the session manager doesn't relaunch it, `setsid /system/Deskbar >/dev/null 2>&1 &`. Each failed attempt also adds the path to `~/config/settings/deskbar/replicants`; duplicates are skipped later.
- There is no `desklink` on VitruvianOS; add the item from the app (`BDeskbar().AddItem(&ref)`, `HasItem(name)`, `RemoveItem(name)`).
- **Upgrading the package removes the item** from the Deskbar (dpkg replaces the add-on file), and it stays gone after a Deskbar restart. So don't add it "once on first run": at every launch, add it unless the user removed it. Record a removal as a marker file in the app's settings folder, written both by the app's own toggle and by the item's "Remove from Deskbar" (the item runs in the Deskbar process, so it can't tell the app directly).
- Give the item its own connection to whatever it monitors, so it works while the app is closed. Ask the app to act through `be_roster->Launch(signature, &message)`: it reaches a running app, or starts it with that message, which may arrive before `ReadyToRun()`, so queue it.
- Draw with `AdoptParentColors()` in `AttachedToWindow()`, and use `SetToolTip()` for the status text.

ivpn-vitruvian's `src/deskbar/` is a worked example.

## Test VMs (QEMU; amd64 and arm64)

Both architectures are tested, in QEMU (no VirtualBox): amd64 under KVM, arm64 in QEMU's
emulated `virt` machine, which is slow (allow minutes to boot, seconds per action). Use the
current release's UEFI images from github.com/VitruvianOS/Vitruvian/releases (0.7.0:
`vos-0.7.0-trixie-amd64-uefi.raw.zst` and `vos-0.7.0-trixie-arm64-uefi.raw.zst`, the trixie
builds the SDK matches, not `-testing-`; check them against `SHA256SUMS`, then `zstd -d`). **Install onto its own 20 GB+ disk** and test there, never in a live session on a
copy of the image: boot the image as installer media with an empty 20 GB raw disk beside it
and run V\OS's installer. If a release has no installer, ask the user before testing any other
way.

Working setup (Nov–Dec 2026: Hedgewars, PowerTorrent, Gobe Productive, PowerSnip). amd64 runs
through `qemu-vm.sh` with UEFI firmware added:

    truncate -s 20G $DIR/disk.img                      # the empty disk to install onto
    cp /usr/share/edk2/x64/OVMF_VARS.4m.fd $DIR/vars.fd
    setsid nohup env DIR=$DIR SSH_PORT=<port> AUDIO=none QEXTRA="-machine q35 \
      -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd \
      -drive if=pflash,format=raw,file=$DIR/vars.fd \
      -drive file=vos-0.7.0-trixie-amd64-uefi.raw,format=raw,if=virtio,snapshot=on" sh scripts/qemu-vm.sh start > $DIR/start.out 2>&1 < /dev/null &

**Installing 0.7.0** (Powergram, Dec 2026, about 1 minute under KVM): the welcome screen has
Install, Setup and Try it now; Install → Continue → **Guided partitioning…** offers `/dev/sda`
(the empty AHCI disk; the image is `vda`) → **Use this plan**; fill Hostname, Full name, User
and a throwaway password (keep it in a file in the VM folder, never one of the user's), tick
**Log in automatically**, then Install and confirm. Power off with QEMU's `system_powerdown`
and boot `disk.img` alone. **"Keep SSH enabled" doesn't enable sshd** (VitruvianOS/Vitruvian#353):
open a Terminal (below) and run a served script that adds the key and runs
`sudo systemctl enable --now ssh` (type the throwaway password at the sudo prompt), then add
`vos ALL=(ALL) NOPASSWD:ALL` in `/etc/sudoers.d/` so the tests run unattended.

Run V\OS's installer onto the 20 GB disk, then drop the image's `-drive` and boot the
installed disk (the Gobe Productive and PowerPaint VMs were made so; the Hedgewars VMs ran the
release image itself, grown to 12 GB, which is the live session the rule above rules out). arm64 is the same idea with `qemu-system-aarch64 -M virt -cpu
cortex-a72`, edk2's aarch64 firmware and `-device virtio-gpu` or `ramfb`, emulated (no KVM:
see SKILL.md on emulated arm64); keep a small `start.sh` beside its disk. Drive both through
the monitor and QMP the way `qemu-vm.sh` and `qmp-input.py` do, and judge boots by screenshots.

- **Every boot shows the live "Welcome" window**: click **Try It Now** (about (902,582) at
  1280×800) before launching anything, or the launch check fails. An installed system can log in
  by itself through `/etc/vos/autologin`.
- **0.6.3's sshd reads `~/config/settings/ssh/authorized_keys`**, not `~/.ssh` (§ SSH).
- **GUI apps started over SSH** have no session (no app_server connection, no sound server) and
  die with the session: start them from the desktop's Terminal, or over SSH with the desktop's
  environment (§ Traps seen in 0.6.2) and stdin/stdout redirected
  (`nohup App > /tmp/app.log 2>&1 < /dev/null &`), or the SSH session hangs.
- **Fonts a package installs** are seen by V\OS's app_server only in a new session: reboot
  before testing documents that use them.

The desktop (coordinates measured at 1280×800 in 0.6.2; check them with `ocr-find.sh`):

- **Boot:** a "Welcome" screen. With VM audio off, an "Installing AudioMixer in Deskbar failed" alert appears; press Enter.
- **User:** the live session's `vos-live` is logged in automatically, with passwordless `sudo`; on the installed system use the account made during installation.
- **Don't** use the text consoles (Ctrl+Alt+F2) and **don't** read the image's `/etc/shadow`: auto mode blocks it as credential exploration. Use the desktop session.
- **Terminal:** click the Deskbar "VitruvianOS" title at (1210,11), then Applications (1040,226), move left (880,226), down to Terminal at about (885,607), and click. Installed apps appear in the same menu.
- **Command key is Ctrl.** Alt+key types the letter instead; undo it with Backspace. Ctrl+Tab doesn't switch windows: quit the app or click the other window.
- **Tools:** no `wget` or `file`; use `curl`. No SSH out of the box; set it up once (below).
- **The browser is NetPlus** (`/system/apps/NetPlus`; 0.7), the counterpart of WebPositive:
  check "opens the browser" with `ps -eo args | grep NetPlus`. NetPlus inherits the stdout of
  the app that launched it and fills its log with `[vos:INF]` and WPEWebProcess lines: judge
  the app's log without them.
- **OCR misses red text** (an app's error line); read the screenshot itself.

## SSH (first time, or when it refuses after a boot)

Open a Terminal on the desktop (above), then type each line and press Enter:

    mkdir -p ~/config/settings/ssh
    echo '<your public key line>' >> ~/config/settings/ssh/authorized_keys
    sudo systemctl enable --now ssh || sudo service ssh start || sudo /usr/sbin/sshd

That's where 0.6.3's sshd looks (0.6.2 used `~/.ssh/authorized_keys`). Typing through
`qemu-vm.sh type` can't send `~ $ +` (US-International dead keys): type paths relative to
`cd`, or serve a script over `http://10.0.2.2` and type `curl … | sh`. The keymap is
US-International, so check what you typed with `ocr-find.sh shot.png --text`
before pressing Enter. The port forward is QEMU's `hostfwd` above; give each VM its own port.
The emulated arm64 VM can use SSH the same way, just slowly.

## Test checklist

The standard release checks (install, attributes, binary checksum, launch, log, quit) are in release-test.md. Also check `ls /tmp/*.rsrc`: it should not exist (see the rc trap above).

To check which build is installed, hash a file the postinst doesn't touch (the Deskbar add-on, a data file) against the one in the release `.deb` (`ar x x.deb && tar -xf data.tar.*`). The app binary's hash changes on every install, because the postinst writes resources into it with `xres`.

If attributes are missing, reproduce through dpkg itself: `sudo dpkg --unpack x.deb`, add `set -x; exec 2>>/tmp/pi.log` to `/var/lib/dpkg/info/<pkg>.postinst` (and change its `>/dev/null` to the log), then `sudo dpkg --configure <pkg>`. Manual runs from a shell can pass for unrelated reasons (cwd, file names you happened to choose).

Open every menu's items, About included: an item that sends `B_ABOUT_REQUESTED` from a window does nothing unless it's targeted at `be_app` (`item->SetTarget(be_app)`), because `AboutRequested()` lives on the application.

**Apps that need an account** (VPN clients, sync tools): a logged-out test stops at the login screen. Never ask the user for credentials or type them into a VM. Test install, launch, signature and the screens reachable without logging in; list the rest under "Not tested" in the release notes, and offer that the user can log in themselves in the VM.

V\OS specifics (Ctrl+key = `k:1d,<code>,<code|80>,9d`):

- **Node-monitor messages** carry `virtual:node` (node_ref) and `virtual:directory` / `virtual:from directory` / `virtual:to directory` (entry_refs), not Haiku's ints. Handle both, with a path fallback.
- **Trash:** `find_directory(B_TRASH_DIRECTORY)` gives `~/config/data/Trash/files`. Write a freedesktop `.trashinfo` (URL-encoded `Path=`, `DeletionDate=`) into the sibling `info/`, and Tracker's Restore works. GNOME and KDE don't look there, though.
- **No queries yet** (checked 0.7.0: `_kern_open_query` returns `B_NOT_SUPPORTED`; `fs_create_index` works through the nexus driver). Attributes are still readable with `getfattr`.
- **File panel quirk:** it shows "0 bytes" for every file. That's a V\OS display quirk, not your app.

## Traps seen in 0.6.2

- **`BWindow::Quit()` from another thread, and `wait_for_thread()`, can return before the
  window's thread is gone.** A plugin or add-on unloaded right after (dlclose) crashes in that
  thread. Keep a `BMessenger` to the window and wait until `IsValid()` is false; don't unload
  code that windows run.
- **The SDK's libroot needs Nexus** ("Can't open Nexus IPC"): binaries built in the CI container
  can't run there. Do anything that must run the app (plugin caches, generated data) in
  `postinst` on the real system.
- **BView calls from another thread abort the app** ("Looper must be locked", even
  `Bounds()`), where Haiku lets reads through. Keep what a non-window thread needs (sizes)
  in your own fields.
- **OpenGL: `BGLView::GetGLProcAddress()` only knows extensions,** not `glBindTexture` and
  other core functions; fall back to `dlsym` on `libOpenGL.so.0`/`libGL.so.1`. BGLView is in
  `/system/lib/libopengl.so` (link `-lopengl`; the 0.7 SDK has it).
- **Over SSH an app has no session environment**, so it can't reach the sound server
  (PipeWire refuses it). For tests, start it with the desktop's environment:
  `env $(tr '\0' '\n' < /proc/$(pgrep -f Deskbar | head -1)/environ | grep -E '^(XDG_|WAYLAND|DBUS)')`.

## Traps seen in 0.6.3 (PowerSnip, PowerPage)

- **A BMessage over 40 KB sent to another team crashes the receiver** (VitruvianOS/Vitruvian#344). Big messages go by area; in the receiving team `get_area_info()` reports a NULL address, and `BMessage::Unflatten()` then `free()`s non-heap pointers. When the receiver is the registrar (every clipboard commit), the registrar dies, and after janus's restarts the session can't launch apps until a reboot. Until it's fixed, keep anything sent to another app (clipboard data especially) under 40 KB on V\OS and offer "Save as…" instead (PowerSnip caps the clipboard at 38 KB behind `APP_VOS`).
- **Alt+PrtScr never reaches userspace**: Linux's magic SysRq handler takes it (check on `/dev/input`). Use another combination on V\OS (PowerSnip: Super+PrtScr) and label menus accordingly.
- **input_server filter add-ons** exist and load as soon as the file appears, but only if it's **created in place**: dpkg writes files under a temporary name and renames them, so a packaged filter isn't loaded. Have the postinst rewrite the filter in place. Restarting input_server on V\OS strands the pointer, so don't offer a "restart input_server" button there.
- `BScreen::GetBitmap()` and the private window-info calls (`get_window_order`, `get_window_info`, `do_window_action`) work and are exported by libbe; their private headers (`WindowInfo.h`) aren't in the link-time SDK, so copy them into the app (`src/vos/`) like `AboutWindow.h`.
- **`setxattr` fails with ENOSPC** in `build-deb.sh` when every resource (e.g. a big toolbar-icon rdef) is written as xattrs on the attribute placeholder: they don't fit in one ext4 inode. Put only the app's own rdef (signature, file types, icon) on the placeholder; the binary keeps all its resources.
- **Clicking the menu bar and then pressing Ctrl+Q deadlocks the quit** (BWindow's destructor
  waits for menu tracking; PowerTorrent). In tests, activate a window by clicking its status bar
  or content, not its menu bar.
- **0.6.2's `BSoundPlayer` never calls its buffer callback** (silence); 0.6.3 works. Test sound
  on 0.6.3 (Hedgewars).
- **The session restarts a Deskbar only after a crash or an error exit.** janus_session treats
  exit 0 as the logout sequence (`supervision_rules.h`, `exit_warrants_restart()`), so a Deskbar
  that quits cleanly (`hey … quit`) stays gone until the next login. In a quit test, start it again
  yourself (`setsid /system/apps/Deskbar` with the session's environment).
- **Replacing a session server:** janus_session starts each one by name from `/system/servers`,
  then `/system/apps`, then `/system`, so a package that ships `/system/apps/Deskbar` (a link to
  its own binary) takes over from the next login, and removing the package brings V\OS's own back.
  No dpkg diversion needed (PowerDesk 0.2.0).
- **Power Theme's add-ons on V\OS** are built against app_server headers fetched from
  VitruvianOS/Vitruvian at the installed `vos` package's commit, as on Renku (theming.md), and
  V\OS has no per-user login items, so anything Power Theme schedules at login lasts one session.

## Traps seen in 0.7.0 (moving nine apps from 0.6, December 2026)

- **"This application needs the X Window System" at every launch** means something in the
  app opened an X connection (V\OS sets `DISPLAY=:0` and catches it). In VLC it was
  libpulse, which looks for a sound server on the X display; V\OS has no PulseAudio server
  (`pipewire-alsa` sends ALSA to PipeWire), so build without PulseAudio output. Find the
  culprit with the app's verbose log (the line before `xcb_connection_has_error()`), not by
  guessing from `ldd`: many plugins link libX11 without ever connecting.
- **Add-ons that rely on their host's symbols** (an input_server filter needs
  `BInputServerFilter`) fail to link with the SDK's `env.sh`: its
  `--unresolved-symbols=ignore-in-shared-libs` also reports the add-on's own undefined
  symbols. Link the add-on with `-Wl,--unresolved-symbols=ignore-all`; only the last
  `--unresolved-symbols` counts, so `ignore-in-object-files` brings libbe's system symbols
  back as errors. Check on V\OS that the host maps it (`grep Filter /proc/<pid>/maps`).
- **`GLView.h` includes `GL/gl.h`**, which the 0.7 SDK doesn't carry: an app using BGLView
  needs `libgl-dev libegl-dev` in `DEB_APT_EXTRA` (the patched 0.6 SDK supplied them).
- On 0.7 `BInputServerFilter` is also exported by `libtracker.so`, not only input_server.

## Traps seen in 0.7.0 (PowerPlay)

- **Upgrading `vos` in a running VM stops the desktop** partway through, and the screen goes to a
  text cursor while dpkg is still configuring (initramfs triggers take minutes emulated). Wait
  until `apt-get` has exited, reboot, and test only after the desktop is back (`pgrep -x Deskbar`)
  and has settled: one arm64 run a minute after boot shot the splash instead of the app's window.
