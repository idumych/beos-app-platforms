# Linux via Hokku/Cosmoe (AppImage)

**Use Hokku** (github.com/idumych/hokku, branch `hokku`), the user's fork of Cosmoe (github.com/haydentech/cosmoe, MIT licence). Cosmoe is the BeAPI as a C++ library on X11, Wayland, macOS and Windows; Hokku follows it and adds fixes for freestanding Haiku/Renku app ports. Upstream doesn't accept AI contributions, so:

- **Fix Cosmoe bugs in Hokku, not with workarounds in the app.** Commit the fix to the `hokku` branch (a new commit; don't rewrite it), list it under "Changes from Cosmoe" in Hokku's README, and rebuild the app. Never open issues or pull requests upstream.
- The templates (`templates/`) build against Hokku by default (`COSMOE_REPO`/`COSMOE_TAG` in `haiku-app.env` override it). CI caches the build by the commit the branch points at, so a new Hokku commit rebuilds it (about 15 minutes).

What it is like:

- **No servers.** Wayland and X11 backends are plugins (`libcosmoe-x11.so`, `libcosmoe-wayland.so`), chosen at runtime. Override with `COSMOE_BACKEND=x11|wayland`.
- **Relocatable.** It finds its add-ons (`<libdir>/addons`) and data relative to wherever `libbe.so` is loaded (`dladdr`), which is what makes an AppImage possible.
- **Merged kits.** The translation kit, network kit and others are folded into `libbe`, so link `-lbe -ltracker`. `B_TRANSLATE` still needs `-llocalestub`, which Hokku installs as on Haiku.
- **Build from source** (Hokku's `hokku` branch). Cosmoe's prebuilt `.deb`s target Ubuntu 26.04 only.

## Porting traps (check these first)

Rows marked **Fixed in Hokku** need nothing in the app. The others are still open: fix them in Hokku when an app needs it, or work around them.

| Haiku behaviour your code may rely on | On Cosmoe | Do this |
|---|---|---|
| `watch_node(&node_ref, …)` | Upstream: stub, returns `B_NOT_SUPPORTED`; silently no messages | **Fixed in Hokku** (it finds a path for the node from an existing watch or an open `BNode`/`BEntry`). Either way, re-watch folders that move to another directory |
| Node-monitor `device`/`node` are int32/int64 | Upstream: `B_DEVICE_TYPE`/`B_INODE_TYPE` fields | **Fixed in Hokku** (int32/int64, and `FindInt32()`/`FindDevice()` etc. accept either) |
| Node-monitor `name` is a leaf | It's the **full path** | If `name` starts with `/`, use it directly |
| `entry_ref::name` is a leaf | **Full path** (by design: Linux can't find a directory from its node) | Use `BPath(&ref).Leaf()` or `BEntry::GetName()`. Hokku's file panels, Save panel and Open With already show the leaf |
| `B_UNDERSCORE_FACE`, `B_STRIKEOUT_FACE` | Upstream: not drawn, and they select a different (e.g. Light) style | **Fixed in Hokku** (drawn, at the right weight) |
| `be_roster->Launch(&ref)` for folders, files, URLs | Upstream: fails (only Cosmoe apps launch) | **Fixed in Hokku** (no Cosmoe app for it → `xdg-open`, detached; also `application/x-vnd.Be.URL.*`/`text/x-email` with the URL as argument, and `be:url`/refs launch messages). Open a folder with `Launch(&dirRef)`, not a message to `application/x-vnd.Be-TRAK` |
| Zero-length clicks | Upstream: freeze the window for good (a `BMessageRunner` deadlock hit by `BTextView`) | **Fixed in Hokku**. `xtest.sh` still holds clicks for 150 ms |
| Image translators on a first run from a mounted AppImage | With Cosmoe v0.9.0 none loaded, so `GetBitmapFile()` returned NULL all session. Not reproduced since, with Hokku or v0.9.0 | Keep AppRun setting `TRANSLATORS=<bundle>/usr/lib/addons/Translators`. Hokku fixed its colon-splitting off-by-one and prints the directories searched when none load |
| Font faces: `SetFamilyAndFace(family, B_REGULAR_FACE / B_ITALIC_FACE)` | Upstream: every weight below Bold counted as regular, so Regular could come out Thin | **Fixed in Hokku** (Haiku's light/heavy/condensed faces; canonical style names win ties) |
| `SetEventMask(B_POINTER_EVENTS)`, tooltips | Upstream: views in other windows never got pointer events, so tooltips never hid | **Fixed in Hokku** (pointer events delivered app-wide, as on Haiku) |
| `find_directory` | Settings → `~/.config/cosmoe`; Trash → `~/.local/share/Trash/files`; `B_USER_DIRECTORY` → `$HOME`. Cosmoe also creates `~/cosmoe/` | Write `.trashinfo` records (the XDG layout matches V\OS's) |
| Attributes | `user.*` xattrs (plus `user.COSMOE:ATTR_TYPES`) | — |
| `BQuery` | Upstream: every call fails, and `KnowsQuery()`/`KnowsAttr()` are false | **Added in Hokku** (Haiku's parser). A predicate that needs an attribute goes by a list of the files with attributes in `~/.cache/cosmoe/query-index`: fast (0.17 s for 4.5 million files), values always current, but it can lack a file that got its attributes outside Hokku (`setfattr`, `cp -a`) or moved, for up to 10 minutes; `B_QUERY_NON_INDEXED` looks at every file. `name`/`size`/`last_modified` alone always walk the home folder, which takes seconds on a big one, so not on a window's thread. Live queries work: changes in 4096 watched folders come at once, others within a minute or after the next walk, and `B_QUERY_WATCH_ALL` adds nothing. Don't rely on a `KnowsQuery()` check to skip it. `fs_stat_index()` always succeeds on such a volume and `fs_create_index()` says `B_FILE_EXISTS`; `BRoster` doesn't query. |
| A large attribute (a flattened `BMessage` of relations, say) | btrfs refuses one value over about 10 KB (`ENOSPC`); ext4 limits all of a file's attributes to about a block | **Fixed in Hokku** on btrfs and the like (hidden continuation attributes, all the API treats them as one). What won't fit on the file at all, as on ext4 without `ea_inode`, goes to a store in `~/.local/share/cosmoe/attr-overflow`, which stays with the file through renames and moves but not through `cp -a` or to another user. Failed writes say why. Keep values small if other programs are to read them |
| A background server with a Deskbar item, on a desktop with no Deskbar | `BDeskbar::IsRunning()` is false and `AddItem(entry_ref*)` isn't handled, so it silently has no item and no UI at all | Use `AddItem(BView*)`, which starts TrayExport by itself, and bundle TrayExport (built even with `-Denable_apps=false`). The view's class is found in the program, so link with `-Wl,--export-dynamic` or it fails with `B_BAD_TYPE`. Test with a private `dbus-run-session` and a fake `StatusNotifierWatcher`, as sen-core's `tray-check.py` does; a menu is only valid until the next `ContextMenu` |
| `watch_volume()` | Upstream: declared, no implementation (link error) | **Added in Hokku**, for the query's start folders and up to 4096 nearest as they are at the call: not folders made later, not all of a home folder |
| Node monitor and query messages | Upstream: reply address is the app, so a handler that answers every message loops on its own answers | **Fixed in Hokku** (no reply address, as from the kernel) |
| `BMenuField` pop-ups and context menus on Wayland | Upstream: `BMenu` fitted them into `BScreen::Frame()`, which on Wayland covers one output in mixed logical/physical units, so on a second monitor they opened off screen | **Fixed in Hokku** (the compositor places menus). `BScreen::Frame()` is still wrong with several monitors or fractional scaling: don't position windows from it on Wayland |
| `BGLView` (OpenGL kit) | Upstream: none | **Added in Hokku** (`libopengl.so`, `<opengl/GLView.h>`, EGL off-screen, any thread). Build Hokku with `libegl-dev libgl-dev`; link `-lopengl`; bundle `libopengl.so` but not `libEGL`/`libGL` (the host's driver renders) |
| `BNetworkRoute` (default gateway, for UPnP/NAT-PMP) | Upstream: header doesn't compile on glibc, class not built | **Fixed in Hokku** (`/proc/net/route`, `/proc/net/ipv6_route`). `BNetworkInterface`/`BNetworkRoster` still missing |
| `BScreen::GetBitmap()`/`ReadBitmap()` | Upstream: missing | **Fixed in Hokku** on X11; Wayland returns `B_UNSUPPORTED`. `Frame()` now ends on the last pixel, as on Haiku |
| `BDirectory(const node_ref*)`; `FindInt64("node", &ref.node)`, `FindInt32("device", &ref.device)` | Upstream: missing; don't compile (`ino_t`/`dev_t` are `unsigned long`) | **Fixed in Hokku** (node found as `watch_node()` does; `BMessage` overloads) |
| `debugger()`, `ASSERT`'s `_debuggerAssert()`, `_debugPrintf()` | Upstream: `debugger()` silent; the helpers missing | **Fixed in Hokku**: stderr plus a backtrace. The release gate fails on `debugger` in the app log, so each one is a real bug to fix |
| `BNotification::Send()` | Upstream: `system("notify-send \"…\"")`, so quotes or `$(…)` in the text run commands; blocks the caller | **Fixed in Hokku**: to Hokku's `notification_server` when it runs (the Deskbar starts it), as on Haiku, else a detached `notify-send` with no shell. Hokku extension: `AddAction(label, message[, target])` buttons; guard it with `#ifdef APP_COSMOE` as Haiku lacks it |
| `BShelf`, replicants dropped on a shelf | Upstream: empty stubs, `AddReplicant()` always fails | **Fixed in Hokku** (Haiku's implementation) |
| `BRoster::GetAppInfo()`/`IsRunning()` for an app with no window; `BMessenger::IsValid()` for another app | Upstream: not found / false | **Fixed in Hokku** |
| `BDeskbar::Frame()`, `AddItem()` | Upstream: empty frame; `B_NAME_NOT_FOUND` for any error | **Fixed in Hokku** (500 ms timeout if no Deskbar runs) |
| Touch screens on Wayland | Upstream: a finger does nothing in an app | **Fixed in Hokku** (tap = click, drag = held button, 0.6 s hold = right click; `HOKKU_TOUCH_DEBUG=1`) |
| Dragging from a menu into a submenu the compositor flipped or slid; first click after the pointer enters a window | Upstream: the submenu never highlights; the click lands at a stale position | **Fixed in Hokku** |
| Window frames on Wayland from an AppImage or a staged install | Upstream: frame images looked for only at the configured prefix (or `COSMOE_DATA_DIR`), so no client-side frame where the compositor draws none (GNOME, the Gonx frame) | **Fixed in Hokku** (found next to `libbe.so`). With an older Hokku, set `COSMOE_DATA_DIR=<prefix>/share/cosmoe` |
| Opening any menu from a `BMenuBar` | Upstream: the tracking thread reads the menu bar unlocked (a Windows deadlock workaround), with `debugger("Looper must be locked")` each time | **Fixed in Hokku** (brief lock for the geometry reads). The release test should open a menu, since nothing else exercises this |
| Writing pixels through `Bits()` of a `B_BITMAP_ACCEPTS_VIEWS` bitmap (a canvas the app fills, blits or clears itself) | Upstream: lost. Its views draw into a separate surface; `DrawBitmap()` draws that surface, and the next `Bits()` copied it back over the writes, so a canvas cleared to white showed as transparent | **Fixed in Hokku** (the bitmap tracks which copy changed; test `src/tests/kits/interface/bbitmap/BitmapBitsSyncTest`) |
| Alpha of a `B_BITMAP_ACCEPTS_VIEWS` bitmap after its views drew | Copying the surface back to `Bits()` makes every pixel opaque | Open: keep translucent pixels in a bitmap without views, or fix it in Hokku when an app needs it |
| `AddLine()` colours with alpha in `B_OP_ALPHA` (fine streaks, an LCD pixel grid) | Drawn opaque: a skin's brushed-metal and LCD panels came out covered in dark stripes (Space Trader, Dec 2026) | **Fixed in Hokku** 844d6d6e (branch `st-linearray-alpha` until merged into `hokku`) |
| Drawing from a thread that isn't the window's (e.g. a video thread calling `DrawBitmap` under `LockLooper`) | Not shown | Store the bitmap and `Invalidate()`; draw it in `Draw()` |
| A `BPopUpMenu::Go()` opened from a button's `MouseDown()` (a toolbar/ribbon pop-up) on X11 | Opened **behind** the window, or **closed at once**; then Escape and clicks elsewhere didn't close it, and `Go()` blocked the window until an item was chosen. Three causes: `window_activate(false)` lowered every deactivated window, menus included (fd43d374); since e662e121 a sticky menu took the press that opened it as its click, so the release closed it (meant for submenus only); and closing on an outside press or Escape ran in the clicked window's `DispatchMessage()`, which `Go()` on that window's own thread blocks (77621842) | **Fixed in Hokku** (77621842 and fd43d374). A font menu still opened because it took long enough to build that it was mapped after the click's raise; quick menus (sizes, styles) didn't. The release test should open a *short* pop-up menu, choose an item, and close one with Escape |
| A tooltip on a text field | Took the keyboard focus from the field (PowerTorrent 0.1.0, with the CI's Hokku; not seen with an older local one) | Open: keep tooltips off text fields until it's fixed in Hokku |
| `B_SINGLE_LAUNCH`: a second launch hands its documents to the running app | Not forwarded (PowerPage, Dec 2026) | Open: fix in Hokku when an app needs it; test opening a file while the app runs |
| `BAlert` placement | Alerts appear at the top left under Openbox (PowerPage) | Open; cosmetic under a real desktop's window manager, check there |

When a trap is fixed in Hokku, remove the app's workaround and mark the row here.

## Makefile branch

```make
else ifneq ($(wildcard $(COSMOE_ROOT)/include/os/app/Application.h),)
  COSMOE_DIRS := config os os/add-ons/graphics os/app os/game os/interface os/kernel os/locale os/media \
                 os/net os/storage os/support os/translation os/be_apps/Tracker \
                 private/interface private/shared private/support posix
  override CXXFLAGS += -I$(COSMOE_ROOT)/include $(addprefix -I$(COSMOE_ROOT)/include/,$(COSMOE_DIRS)) \
                 -DAPP_COSMOE -fPIC
  COSMOE_RPATH ?= $$ORIGIN/../lib
  LIBS := -L$(COSMOE_ROOT)/lib -lbe -ltracker -Wl,-rpath,'$(COSMOE_RPATH)'
  EXTRA_OBJS := obj/App.rsrc.o          # resources are a linked-in section, not xres
```

Resources go in an ELF section named `.cosmoe_rsrc`:

```make
obj/App.rsrc.o: App.rdef
	LD_LIBRARY_PATH=$(COSMOE_ROOT)/lib $(COSMOE_ROOT)/bin/rc -o obj/App.rsrc App.rdef
	cd obj && ld -r -b binary App.rsrc -o App.rsrc.o
	objcopy --rename-section .data=.cosmoe_rsrc --add-section .note.GNU-stack=/dev/null \
		--set-section-flags .note.GNU-stack=noload,readonly obj/App.rsrc.o
```

Cosmoe's own `data/develop/makefile-engine` is the reference for flags. It also links cairo/pango, which a typical app doesn't need. The include root itself must be on the path (`<config/HaikuConfig.h>`, `<private/app/…>`).

Testing a locally patched Hokku inside an AppImage: copy the new `libbe.so`/backends into an
extracted AppImage and give each `$ORIGIN` as RUNPATH (`patchelf --set-rpath '$ORIGIN'`), as
CI does. Without it libbe can't `dlopen` its display backend ("Failed to load any backend")
and the app opens no window; a run with no GUI (`--intf dummy`) won't show this. Repack with
`appimagetool` so the user can run it.

For an app whose build you don't control (autotools, a HaikuPorts port), add the compiled rdef to
the finished executable instead: `objcopy --add-section .cosmoe_rsrc=App.rsrc
--set-section-flags .cosmoe_rsrc=readonly,data <exe>`, after linuxdeploy (so nothing strips it).
Cosmoe finds the section by its `RS` magic; it needn't be loaded.

## Build Hokku locally (porting and debugging)

```sh
git clone --depth 1 --branch hokku https://github.com/idumych/hokku.git cosmoe-src
cd cosmoe-src && meson setup builddir --prefix=/usr --libdir=lib -Denable_unit_test_compile=false
ninja -C builddir && DESTDIR=<stage> meson install -C builddir --no-rebuild
make COSMOE_ROOT=<stage>/usr && LD_LIBRARY_PATH=<stage>/usr/lib ./App
```

- **Installing.** Upstream Cosmoe hard-codes `/usr/share/wayland-sessions` (a plain `--prefix=$HOME/x` install fails) and its DESTDIR install deletes `libbe.so*` from the host's `/usr/local/lib`. Both are fixed in Hokku; DESTDIR installs work either way.
- **Debug by default.** The default build is a debug build (`libbe` is 27 MB); use `--buildtype=release` for packaging.
- **Arch prerequisites:** `meson` (plus optional `libicns`).
- **Ubuntu prerequisites:** see the apt list in `templates/.github/workflows/appimage.yml`.

## Package an AppImage

`templates/packaging/appimage/build-appimage.sh` (plus `AppRun.in` and `fonts.conf`; it writes the `.desktop` file from `haiku-app.env`) does all of this. What it does, if you debug it:

1. **Build Cosmoe** (release) into a stage, with Hokku's `-Denable_apps=false` so its own apps, preferences and their catalogs aren't built. Build the app with `LDFLAGS=-s`; stripping is safe because `.cosmoe_rsrc` is an allocated section.
2. **Assemble the AppDir with only what the app uses:** `usr/bin/<App>`, then `libbe.so`, both backend plugins and `libtracker.so` only if the binary `NEEDED`s it, in `usr/lib`. Add `usr/lib/addons/control_look`, the translators named in `APPIMAGE_TRANSLATORS` (each drags in its codec: RAW → libraw + libgomp, TIFF → libtiff + jbig + lcms2, ICNS → libicns + jasper), `usr/share/cosmoe/{mime_db,artwork}`, the catalogs of just those libraries and translators under `locale/catalogs`, the Noto fonts the app uses (Regular, Bold, Italic, BoldItalic, Mono), `etc/fonts/fonts.conf`, and the licences (yours plus Cosmoe's `License.md`).
3. **Reset RUNPATHs before linuxdeploy:** `$ORIGIN` for `usr/lib/*.so`, `$ORIGIN/../..` for add-ons. Cosmoe v0.9.0 bakes in `/usr/lib` (newer Cosmoe and Hokku set no RUNPATH on Linux) and linuxdeploy only *appends*, so otherwise the host's ICU, pango and cairo win. linuxdeploy contains a `patchelf`: extract it with `--appimage-extract`.
4. **Run linuxdeploy** with `--executable`, `--deploy-deps-only=` for every add-on and backend, `--desktop-file`, `--icon-file` and `--custom-apprun`. Set `NO_STRIP=1`: its bundled `strip` can't read `.relr.dyn` sections from newer distros.
5. **AppRun:** set `FONTCONFIG_FILE` (a conf that `<include>`s `/etc/fonts/fonts.conf` and adds `<dir prefix="relative">../../usr/share/fonts</dir>`) and `TRANSLATORS`, then `exec` the binary.
6. **Pack:** `appimagetool --no-appstream`. Pin both tools' release tags (e.g. linuxdeploy `1-alpha-20251107-1`, appimagetool `1.9.1`). Set `APPIMAGE_EXTRACT_AND_RUN=1` for the build tools (linuxdeploy, appimagetool) in CI. **Test the app mounted, as users run it:** the smoke tests run it mounted when `/dev/fuse` and `fusermount3` are there (the workflow installs `fuse3`), extracted otherwise, and say which in `run-mode.txt`. Titan's first AppImage passed extracted and crashed mounted for every user: its app folder lookup (`BRoster::GetRunningAppInfo(team)`) came back empty in the read-only mount; `be_app->GetAppInfo()` works.

**Check the output:**

- `readelf -d squashfs-root/usr/lib/libbe.so | grep RUNPATH` must show only `$ORIGIN`.
- `objdump -T` over all the ELF files gives the minimum glibc/libstdc++. On Ubuntu 24.04 that's GLIBC_2.38 / GLIBCXX_3.4.32, so Ubuntu 24.04, Fedora 39 or Debian 13 and newer.
- `usr/share/doc/` gets the bundled libraries' Debian copyright files automatically on Ubuntu.

**CI:** `templates/.github/workflows/appimage.yml` builds natively on `ubuntu-24.04` (x86_64) and `ubuntu-24.04-arm` (aarch64); `build-appimage.sh` picks linuxdeploy/appimagetool for `uname -m`. Each job caches its Hokku stage (keyed on the commit the branch points at and the arch), starts the AppImage under X11 (`x11-smoke.sh`: Xvfb + Openbox) and Wayland (`wayland-smoke.sh`), uploads `AppImage-<arch>` and `smoke-<arch>`, and on `v*` tags attaches each AppImage only if that file isn't attached yet.

**The AppImage runtime's squashfuse aborts on some attribute misses.** The type2-runtime (through
at least `fedfad5`, its newest) is built with squashfuse 0.5.2, whose `sqfs_xattr_lookup` compares
names with `&&` instead of `||`: asking a node for a `user.*` attribute it doesn't have, when it
has a longer one, overflows a heap buffer, and the runtime's hardened allocator aborts. The mount
dies ("Transport endpoint is not connected") and the app dies with SIGBUS shortly after. Hokku's
bundled MIME database has such nodes (every entry has `COSMOE:ATTR_TYPES`), so opening a folder or
link crashed every Hokku AppImage until Hokku `0f5fd3c0` (reads an attribute only when
`listxattr` names it). Fixed upstream in squashfuse 0.6.2 (vasi/squashfuse#149); no runtime ships
it yet. Reproduce with `getfattr -n user.META:PREF_APP <mount>/usr/share/cosmoe/mime_db/application`
on an `--appimage-mount`. A crash only in the mounted AppImage, never extracted, points here.

## Headless testing (no VM needed)

The host needs `xorg-server-xvfb`, `openbox`, `xdotool` and ImageMagick.

```sh
Xvfb :99 -screen 0 1280x800x24 -nolisten tcp &   # keep running
DISPLAY=:99 openbox &                            # without a WM, Cosmoe windows get no focus or input
until DISPLAY=:99 xdotool get_desktop >/dev/null 2>&1; do sleep 0.25; done   # WM ready; earlier maps can be lost
APP=./App APP_NAME=App LIBDIR=<stage>/usr/lib sh scripts/xtest.sh start c:600,400 k:ctrl+r shot:a
APP=/path/App-x86_64.AppImage APP_NAME=App sh scripts/xtest.sh start shot:b    # AppImage: no LIBDIR
```

`xtest.sh` keeps the app off the user's desktop: no `WAYLAND_DISPLAY`, `COSMOE_BACKEND=x11`, a throwaway HOME, and a fake `xdg-open` that logs to `$SCRATCH/xdg-open.log`. It also holds clicks for 150 ms. Crop screenshots to the window for READMEs: `import -window root -crop WxH+X+Y +repage`.

**Debugging:**

- **Backtraces:** Yama blocks `gdb -p`, so launch under gdb: `gdb -batch -ex run -ex "thread apply all bt 20" --args ./App`, reproduce, then `pkill -INT -x App`.
- **Library loading:** `LD_DEBUG=files` shows which libraries and add-ons load. `/proc/<pid>/maps` shows whether a library came from `/tmp/.mount_*` (bundled) or `/usr/lib` (host).
- **Timing:** `LD_DEBUG` and gdb slow startup and can hide timing problems, so confirm without them.
- **A window that "doesn't open":** list what's mapped before assuming it wasn't created: `for w in $(xdotool search --onlyvisible --name '.*'); do echo "$w $(xdotool getwindowgeometry $w | tr '\n' ' ')"; done`, then `xdotool windowraise <id>` and a screenshot. A pop-up menu at exactly the expected position and size, hidden behind the document, is a stacking bug, not a menu bug. Hokku's popups are override-redirect (`xprop` shows no window type); Openbox raises a window on every click, so stacking races with the click.
- **Bisecting Hokku:** build only `libbe.so` and the backend (`ninja -C bd libbe.so src/backends/X11/libcosmoe-x11.so`, a few minutes per step), copy them into a copy of the app's library folder, run the app with `LIBDIR` pointing there, and decide each step from a log line or screenshot a script checks. 85 commits took six steps. Fix in a worktree of the `hokku` branch, not in a checkout that's on someone else's branch.
- **First run:** test both a **fresh HOME** and a reused one, and both the **mounted** and the extracted AppImage. The v0.9.0 translator failure only showed on a fresh HOME with the mounted image.

Wayland is testable headlessly with **sway** on wlroots' headless backend (`WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 sway -c <conf>`) and `grim` for screenshots: `templates/packaging/appimage/wayland-smoke.sh`, run by `appimage.yml`. Headless **Weston** doesn't work: it offers no `wl_seat`, and a Cosmoe app opens its window and then exits with status 127. Still not testable headlessly: drag-and-drop from a Linux file manager (XDND). Use a desktop Linux VM (see virtualbox.md) or ask the user to try on their own session.

**Input on headless Wayland.** Headless sway has a seat with no pointer (`swaymsg -t get_seats` shows capabilities 0), so `swaymsg … cursor` does nothing and apps get no clicks. `scripts/wayland-input/build.sh OUTDIR` builds two small clients (usage in its header):

- `vptr`: a wlroots virtual pointer for sway. Start it *before* the app, so the seat has a pointer when the app connects. Keep `XDG_RUNTIME_DIR` short: socket paths must fit in 108 bytes.
- `ftouch`: KWin's fake input, for **touch**, which sway can't fake. Run a nested headless KWin (`kwin_wayland --virtual --socket NAME --width 1280 --height 800 --no-lockscreen`, on a private `dbus-daemon --session`) and authorize `ftouch` with a `.desktop` file on `XDG_DATA_DIRS` (see the header). Screenshot it with `spectacle -b -n -f -o FILE`. Its fake *pointer* didn't open Cosmoe menus, so test mouse behaviour under sway.

Hokku's desktop apps in a test session:

- **Run Hokku's own apps from a staged install** (`meson install --destdir`), with `HOME` a throwaway folder so the user's settings stay untouched.
- **Only one Deskbar runs at a time, across displays too.** Stop the user's Deskbar before starting one in a nested session, and start it again afterwards.
- **Stop test processes by saved PID**, not `pkill -f PATTERN`: in zsh the pattern matches the shell's own command line and kills it (exit 144).
- **Menus in a nested session**: if submenus don't respond to hover there, confirm in the user's real session before calling it a Hokku bug.

## Static libraries that bundle font libraries

A static library that carries its own HarfBuzz or FreeType (MuPDF's `libmupdf-third` when built with its bundled third-party code) crashes a Hokku app at startup: Pango's `hb_blob_create_from_file` binds to the bundled copy and dies in its allocator. Build such libraries against the system's freetype/harfbuzz/libjpeg/openjpeg/zlib, and link every static library with `-Wl,--exclude-libs,libX.a:…` so none of its symbols reach the dynamic symbol table. Ubuntu 24.04's static `libmupdf.a` takes those from the system, but `pkg-config --static --libs mupdf` then needs their `-dev` packages (mujs, gumbo, openjp2, jbig2dec, jpeg, freetype) in CI.
