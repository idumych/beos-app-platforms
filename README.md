# beos-app-platforms

![beos-app-platforms: BeOS-style apps, everywhere. Screenshots of Power Theme on Renku OS, Powergram on Haiku, Gobe Productive on Linux, Folio on VitruvianOS and PowerNet on Renku arm64](docs/hero.png)

A [Claude Code](https://claude.com/claude-code) skill (also usable from opencode) for **BeOS-style apps**: C++ written against the BeAPI (BApplication, BWindow, BView, and the storage, interface and media kits). It covers the whole life of such an app:

- porting it to the native BeAPI, from another toolkit or from a decompiled BeOS binary;
- building one source tree for Haiku, Renku OS, VitruvianOS and Linux;
- testing every package on the system it's for;
- theming the system itself;
- releasing, with a human sign-off before anything is published;
- a README of the same shape for every app, with a banner like the one above.

It's written as instructions an agent follows, with scripts and templates beside them, so a model (a local one included) can do this work largely unsupervised, and stop where it should.

## What it's for

| Job | What the skill provides |
|---|---|
| **Porting** from Qt, GTK, SDL, a web app or a Linux-only stack | First a check that nobody has ported it already. Then screenshots of the original before any UI code, measured and compared after every change. Also: a portable core with no BeAPI headers, the API traps, a vector icon encoder, and tests driven through `hey` or the app's own script hooks |
| **Porting a BeOS app** from its decompiled binary | The original running on BeOS 5 in a VM as the reference, and Ghidra's quirks. Also: strings and missing data files recovered from the binary, round-trip tests, and a README progress table. Big ports are split across several agents, each in its own worktree |
| **Building** one tree for several systems | Makefile platform detection, one `-DAPP_COSMOE`-style switch for the few real differences, and each system's traps. arm64 packages are cross-built on Linux against Renku's arm64 packages |
| **Testing** every package where it will run | Headless QEMU/KVM VMs installed onto a 20 GB disk, driven by keyboard, mouse, screenshots, OCR and SSH. Also: Linux builds under Xvfb, X11 and Wayland smoke tests in CI on x86_64 and aarch64, and audio checked from a capture of the guest's sound card |
| **Theming** the system: window decorators, control looks, colours and fonts | How app_server decorator add-ons and control looks are built, and what they can't do. Add-ons ship as source and are built on the user's own system against that build's exact headers. Also: a theme tool that saves and restores the previous look, and BeOS-style tabs in every decorator |
| **Releasing** | Onboarding templates for any app, and every package built from one commit. Each package is tested and writes an evidence file. A release gate reads only that raw evidence, then stops for a human |

Claude loads it when a task involves building, porting, packaging, releasing, theming or VM-testing a BeAPI app. For example: "is it worth porting X to Renku?", "port this to the native BeAPI", "check it against the original", "test it on Renku", "test it on V\OS", "make a release", "make a window decorator" or "check the AppImage".

## Platforms

Every release ships six packages, each tested where it runs:

| Platform | Package | Built | Tested |
|---|---|---|---|
| [Haiku](https://www.haiku-os.org) R1/beta6 and [Renku OS](https://github.com/RenkuOS/Source) (a Haiku fork), x86_64 | `.hpkg`. One package installs on both: Renku still calls its system package `haiku r1~beta6` | In a Haiku R1/beta6 VM, or on a GitHub runner | In a QEMU VM: installed, the installed file's checksum compared with the artifact's, launched, driven, read back from disk |
| Renku OS, arm64 | `.hpkg`. Libraries Renku arm64 lacks are cross-built and linked in statically, or bundled with the app | Cross-built on Linux against a sysroot made from Renku's arm64 packages. Haiku has no R1/beta6 arm64 release | On Renku's arm64 nightly in QEMU, installed onto a 20 GB disk |
| Linux, through [Hokku](https://github.com/idumych/hokku) (a fork of [Cosmoe](https://github.com/haydentech/cosmoe)) | AppImage, x86_64 and aarch64, with both the X11 and the Wayland backend | Natively per architecture in GitHub CI, on the oldest supported distro | Full test under Xvfb. Started under X11 and headless Wayland (sway) on both architectures in CI |
| [VitruvianOS](https://v-os.dev) (V\OS, a BeOS-like OS based on Linux) | `.deb`, amd64 and arm64 | Natively per architecture in GitHub CI, in `debian:trixie`, against a link-time V\OS SDK | On V\OS in QEMU, installed onto a 20 GB disk: amd64 under KVM, arm64 emulated |

An app that can't run on a platform leaves it out, and its README and release notes say why.

## Ground rules it enforces

- **Look for an existing port before starting a new one**, and let the user decide what to do with what turns up.
- **Check a BeOS app's port against the original running on BeOS 5**, not against Haiku's rendering or the decompiled code alone.
- **Never contact the Haiku project or HaikuPorts**, nor draft reports for them; they don't accept AI-assisted contributions.
  - Platform bugs go to Renku OS, and only after the bug is reproduced in the platform's own code.
  - Cosmoe bugs are fixed in Hokku.
- **Renku's package repositories are for Renku only**, never for a Haiku VM or a build meant for Haiku.
- **QEMU/KVM only, never VirtualBox.** Never test in an ISO's own small partition: install onto a 20 GB disk first.
- **Test the exact files that will be published**, built from one commit, and publish only after the gate passes and a human says so. Then re-test from the release URLs.
- **Report honestly**: "type-checked" isn't "ran", a headless X11 run isn't a Wayland run, and a QEMU sound card isn't real hardware.
- **Follow the [Haiku Human Interface Guidelines](https://www.haiku-os.org/community/getting-involved/designing/)** in every app, on Linux too: standard menus and shortcuts, sentence case, action-labelled alerts, remembered windows, and icons to the Icon Guidelines. A port keeps the original's layout but takes these conventions. (Idea from Astra.)
- **Describe VitruvianOS as "a BeOS-like OS based on Linux"** wherever an app introduces it.
- **Never type or capture the user's secrets** in a VM, and redact screenshots that could show them.

## What it has learned

Each of these cost real time once, and is now a paragraph, a check or a script.

**Porting**
- **Native ports drifted from the original's look,** for example a tool box half again too wide or the wrong button style. Now screenshots of the original come first, measured with PIL and compared side by side after every UI build.
- **Decompiled code isn't the whole picture.** In Gobe Productive every coordinate in the decompiled layout code matched the port, yet BeOS showed the toolbar was wrong.
  - Element sizes came from subclass constructors, and colours were packed little-endian constants.
  - Ghidra mistypes indexes.
  - Missing system data files had to be rebuilt from free data.
  - The BeOS 5 reference VM is what caught these.
- **API traps that compile but misbehave:**
  - views added to a layout with no owner never exist;
  - `BTextControl` sends its change message for programmatic `SetText`;
  - `BShape` keeps the pen position, and there are no dashed strokes;
  - file-panel replies, and several windows on one document;
  - beta6 has `BAboutWindow` only behind a private header;
  - a `BBitmap` without a `BApplication` hangs.
- **Mouse-less testing:** an app's own `--do` / script hooks test it more reliably than synthetic clicks.
- **Cosmoe differences break apps quietly.** `entry_ref::name` and node-monitor names are full paths, attributes become `user.*` xattrs, and the Trash is the freedesktop one. These were fixed in Hokku rather than worked around in each app:
  - queries (`BQuery`) and large attributes;
  - `watch_volume`, and node-monitor loops;
  - pop-up menu stacking;
  - Deskbar items shown in the desktop's tray;
  - underline faces.
- **Clean-room ports** (Greenshot → PowerSnip, PDF-XChange Editor → PowerPage): written from behaviour, docs and screenshots only, "not affiliated", and the binary takes the strongest licence it links (PowerPage: MIT sources, AGPL binary because of MuPDF). Names are checked first: PowerShot and PowerPDF were already products.
- **System bugs apps had to work around:**
  - Renku's compositing app_server put the pointer into `BScreen::GetBitmap()` screenshots, and `SetLook()` on a shown window left it undrawn;
  - every `BWindow` takes Print Screen, so a global hotkey needs an input_server filter;
  - on V\OS, any message over 40 KB to another app crashed the receiver, the registrar included (VitruvianOS#344), dpkg's renamed files kept an input_server filter from loading, and Linux's SysRq ate Alt+PrtScr;
  - installing one GCC 15-built port on Renku replaced or removed the system compiler (RenkuOS/Source#1200).
- **There's no PipeWire on Haiku,** so a system-wide audio effect has to be a Media Kit node spliced between the system mixer and the sound card. The mixer only auto-starts the node it feeds, so a filter there must start the output itself. Otherwise the result is silence, with no error.

**Building and packaging**
- **AppImages built on an Arch/CachyOS host** crashed on older CPUs (x86-64-v3 code) and wouldn't start on Ubuntu 24.04 (newer glibc). Releases are built in CI on the oldest supported distro.
- **arm64 targets Renku, not Haiku.** Haiku's arm64 builds had no Media Kit, translators or browser, and its kernel panicked on OpenSSL's SVE probe.
  - Renku's arm64 sysroot is made from its own packages.
  - zlib, OpenSSL and TDLib are cross-built statically.
  - Big UXP browsers (Basilisk, PowerNet) bundle the libraries arm64 lacks. They also need kit headers via `-isystem` inside `CC`/`CXX`, `--disable-gold`, and Python 3.12.
- **V\OS packaging:**
  - `dpkg` drops BFS-style attributes, so the package sets them at install time.
  - The link-time SDK leaves out private headers, so apps carry V\OS's `AboutWindow.h`.
  - `B_TRANSLATE` needs `liblocalestub.a`.
  - The package depends on one V\OS minor version, because the BeAPI is C++.
- **Hokku apps on Linux** link with `--export-dynamic` so replicants can be instantiated, and bundle Hokku's TrayExport for Deskbar items.
- **Installing the same version again does nothing.** `pkgman install` of the same version silently left the old build in place, so screenshots showed it. The test now compares the installed package's checksum with the artifact's.
- **Small things with outsized cost:**
  - resources stripped off binaries (`xres` appends after the ELF data);
  - `.PackageInfo` details that make one package install on both Haiku and Renku;
  - a two-part version like `0.4` that the gate couldn't match.

**Testing**
- **The tiny ISO partition.** Testing inside an ISO's own small partition filled it up, and an agent then uninstalled packages to make room, which removed the whole system. Every test VM now goes onto a 20 GB disk, with BFS grown to fill it offline (`sfdisk` and `bfs_shell resizefs`) or through Installer.
- **VirtualBox** hung on power-off on a PipeWire host, and KVM fails while any VirtualBox VM runs. Every VM now runs in QEMU/KVM.
- **Guests hung on the boot splash.** It looked like a VM bug, but it was the guest: a freshly copied image boots, and every later boot hangs (Renku build00064; arm64, RenkuOS/Source#480). The skill says how to tell, from the serial log and the kernel debugger, and how to work around it.
- **Renku arm64 boots with its clock in 1970,** so HTTPS fails until the clock is set. It also ignores QEMU's ACPI power-off, so shut it down from the Deskbar.
- **Mice and keyboards:**
  - PS/2 pointers ignore absolute clicks, so BeOS 5's pointer is steered by finding it in screenshots;
  - menus need a hover before the click;
  - the screen blanker ate the first typed letter;
  - OCR misses small window titles.
- **Headless Weston has no seat,** so Cosmoe apps quit there. The Wayland test uses headless sway with `grim` screenshots, and fails on a blank screen or a window that never appears.
- **Audio checks from QEMU's capture of the sound card:** the rate conversion leaves single-sample kinks. The checker counts only real dropouts (phase jumps, silence), and judges a node only against runs without it on the same host.
- **Agents used each other's VMs.** Script defaults named another session's VM (`check-artifact.sh`'s host, the arm64 script's folder). Every call now names its own VM, and VMs start detached so a stopped task can't kill one mid-write.
- **Renku arm64 nightlies began powering themselves off,** which broke the helper's clean-shutdown check and, once forced, lost the files it wrote. Packages now go in over HTTP from the host.
- **Small things with outsized cost:**
  - an SSH session with no `LIBRARY_PATH`, and pkgman prompts looping forever on a closed stdin;
  - V\OS 0.6.3 reading SSH keys from `~/config/settings/ssh`, not `~/.ssh`;
  - a QEMU sound capture that grew to 41 GB;
  - `pkill -f` matching its own command line;
  - `gh` in a fork looking at the upstream repository's CI;
  - an OpenSSH lockout ("Not allowed at this time");
  - several agents sharing one test VM.

**Theming**
- **A window decorator runs inside app_server and links against its binary,** so it's tied to that build's private ABI, and a crash takes the desktop down. Control looks are tied to the build in the same way.
  - Add-ons ship as source in the package and are built on the user's system, against that build's exact headers. Those come from RenkuOS/Source, or for Haiku from its tags, with a binary search for `hrevN+M`.
  - Safe mode's "Disable user add-ons" turned out **not** to skip a decorator, so every add-on refuses to run on a build it wasn't made for, and a login job rebuilds after an update.
  - Renku has since merged a stable decorator style interface and a control-look factory (#357–#361), so there add-ons are built once; the build-on-the-target way stays for Haiku and older builds.
- **Overwriting an add-on that apps have mapped crashed them.** Installs now copy to `.new` and rename.
- **Drawing traps:**
  - app_server's `Window.h` shadows the kit's, so use `-iquote`;
  - `TabDecorator` moves custom tab buttons back;
  - no `ConstrainClippingRegion` in decorators;
  - highlighted menu labels drawn invisibly without `PushState`/`PopState`;
  - layouts shifting when a control look changes the frame insets.
- **Every decorator with a title bar** also draws a narrow BeOS-style tab when Power Theme asks for one, in each of its modes.
- **ZETA's looks are recreated, not extracted.** ZETA 1.21 runs in a VM as the reference.

**Releasing**
- **A bug found in release testing was shipped as "known".** The agent decided a rebuild cost too much; the user wanted to choose. Now the pipeline stops and asks.
- **Tag-triggered workflows attached their own untested files** to a release. Push the tag only right before publishing the tested files, cancel runs for platforms left out, and compare the assets with `SHA256SUMS`.
- **Releases claimed more than was tested.** Now every package writes an evidence file, and the gate script reads only raw evidence. The release notes' "Tested" section must match it. The pipeline stops for a human before publishing, then re-tests from the release URLs.
- **What breaks a release:** no code changes mid-release, files other workflows attach on a tag, `chmod` on downloaded AppImages, and first-launch dialogs in tests.

## Apps it has been used on

| App | What it is |
|---|---|
| [Gobe Productive](https://github.com/idumych/gobe-productive) | The BeOS office suite, ported from its decompiled binary to Haiku, Renku and Linux, checked against the original on BeOS 5 |
| [Power Theme](https://github.com/idumych/power-theme) | A theme manager with window decorators and control looks built on the user's system |
| [Gonx](https://github.com/idumych/gonx) | A full system look from a 2001 BeOS concept |
| [Basilisk](https://github.com/idumych/basilisk-haiku), [PowerNet](https://github.com/idumych/powernet), [Envoi](https://github.com/idumych/envoi) | UXP web browsers with native interfaces, including arm64 cross builds |
| [Powergram](https://github.com/idumych/Powergram) | A Telegram client on TDLib, with static arm64 dependencies |
| [VLC Reborn](https://github.com/idumych/vlc-reborn) | VLC with its native BeOS-style interface back |
| [PowerPaint](https://github.com/idumych/PowerPaint) | A native port of JS Paint; the first app on the V\OS About-window path |
| [EasyPaint](https://github.com/idumych/EasyPaint) (branch `haiku-native`) | A Qt 5 paint program ported to the native API |
| [Folio](https://github.com/idumych/folio) | A notebook app, the worked example for the templates |
| [Sheath](https://github.com/idumych/sheath) | A Bible reader; its `.hpkg` is built and tested in GitHub CI with no local VM |
| [PowerSnip](https://github.com/idumych/PowerSnip) | A screenshot tool and image editor, clean-room after Greenshot, with an input_server filter for Print Screen; released for Renku/Haiku and VitruvianOS. Its README is the model for every app's |
| [PowerPage](https://github.com/idumych/PowerPage) | A PDF editor with OCR and automatic straightening, on MuPDF and Tesseract 5, clean-room after PDF-XChange Editor; built for Renku, V\OS and Linux |
| [PowerTorrent](https://github.com/idumych/powertorrent) | A BitTorrent client after qBittorrent, on libtorrent; all six packages |
| [Power Depot](https://github.com/idumych/PowerDepot) | Finds, installs and updates apps on Haiku and Renku: repositories, HaikuDepotServer data and forge releases |
| [PowerDesk](https://github.com/idumych/PowerDesk) | Renku's Deskbar with a new look; Renku only |
| [PowerMix](https://github.com/idumych/powermix) | A 3D sound mixer after BeOS 5's 3dmiX, from its decompiled binary, with recording |
| [PowerVM](https://github.com/idumych/PowerVM) | A QEMU front end for Renku and Haiku, with NVMM acceleration |
| [PowerSnitch](https://github.com/idumych/PowerSnitch) | An application firewall for Renku |
| [xine for Haiku](https://github.com/idumych/xine-haiku) | xine-lib ported, with a native player drawn from xine-ui's own skins |
| [Hedgewars](https://github.com/idumych/hedgewars-haiku) | The game, ported natively without SDL |

Also JamesDSP for Linux: its DSP engine runs as a Media Kit node in a Renku VM. That's a proof of concept, not a release.

## Install

Clone it into your personal skills folder, and Claude Code picks it up in every project:

```sh
git clone https://github.com/idumych/beos-app-platforms.git ~/.claude/skills/beos-app-platforms
```

Or, to share it with one project's collaborators, put it in that project's `.claude/skills/beos-app-platforms/`.

## Contents

| File | What |
|---|---|
| `SKILL.md` | Overview, ground rules, Makefile platform detection, platform cheat sheet, where to start |
| `references/release.md` | The release procedure: phases, building, release notes, publishing |
| `references/onboard.md` | Setting an app up for releases: `haiku-app.env`, the Makefile contract, templates, the app's test plan |
| `references/release-test.md` | Testing each package on its platform and writing the evidence; the test VMs |
| `references/porting.md` | Porting to the native BeAPI: the existing-port check, reference screenshots, API traps, porting from a decompiled BeOS binary, icons, tests through `hey` and script hooks |
| `references/beos.md` | BeOS 5 as the reference for a BeOS app's port: installing it, the video mode, files in on a CD image, driving it without SSH, measuring the port against it; ZETA 1.21 as a reference for its looks |
| `references/hig.md` | The Haiku Human Interface Guidelines as a checklist: menus, shortcuts, wording, alerts, windows, settings, controls, icons |
| `references/renku.md` | Renku OS and Haiku guests: Renku's repositories (Renku only), QEMU VMs on a 20 GB disk, the boot hang, SSH, building on Renku, the `.hpkg`, CI builds, building Renku itself for arm64, bug reports |
| `references/haiku-arm64.md` | The Renku arm64 `.hpkg`: cross toolchain, sysroot, static and bundled libraries, big UXP apps, what arm64 lacks, the QEMU test machine |
| `references/vitruvianos.md` | VitruvianOS: amd64/arm64 SDK and CI, `.deb` packaging and attributes, the About window, Deskbar tray items, QEMU test VMs, traps |
| `references/cosmoe-linux.md` | Hokku/Cosmoe: using and fixing Hokku, porting traps, the AppImage, CI, headless X11 and Wayland tests |
| `references/media-kit.md` | Audio apps: a filter node between the mixer and the sound card, its traps, end-to-end audio tests |
| `references/theming.md` | Window decorators, control looks, colours and fonts; add-ons built on the target; BeOS-style tabs; recreating old looks |
| `references/readme.md` | The README every published app has (PowerSnip's is the model) and its banner: sections, drawing it, what to update at each release |
| `references/folio.md` | Worked example: an app set up with the templates |
| `references/virtualbox.md` | Legacy (VirtualBox is no longer used): kept for what carries over to QEMU, such as scancodes, screenshot cropping and the VM lock |
| `scripts/qemu-vm.sh`, `scripts/qmp-input.py` | QEMU/KVM x86_64 VM: create, start, stop, keys, pointer, screenshots, the guest's audio to a WAV file (`QMEM`, `QACCEL`, `QEXTRA`) |
| `scripts/haiku-arm64-vm.sh` | Renku OS arm64 in QEMU: a 20 GB disk to install onto, start, clean shutdown, screenshots, pointer, files in |
| `scripts/serve-ssh-setup.sh` | One-time key-only SSH setup for a Haiku-family guest |
| `scripts/hey-ui.sh` | Mouse messages and commands to an app's views with `hey`, for when clicks don't work |
| `scripts/xtest.sh`, `scripts/wayland-input/` | Drive a Cosmoe app under Xvfb, away from your real desktop; a virtual pointer and touch for headless Wayland |
| `scripts/tone.cpp`, `scripts/sine-check.py` | Play a test tone through the system mixer; measure its level and dropouts in the capture |
| `scripts/make-hvif-icon.py` | Encode a vector app icon (HVIF) as an `.rdef` resource, with an SVG preview |
| `scripts/ocr-find.sh`, `scripts/redactshot.py` | A screenshot as text with click positions; screenshots with private areas blacked out (`redactshot.py` still reads the screen through VirtualBox's SDK and needs porting to QEMU) |
| `scripts/check-artifact.sh`, `scripts/release-gate.sh` | Static package checks (`.hpkg`, `.deb`, AppImage); the final yes/no for a release |
| `scripts/make-banner.py`, `examples/beos-app-platforms.json` | The 1280×640 README banner from a small JSON file (screenshot cards, BeOS-style tabs, before/after arrows); the config of this README's own banner |
| `scripts/make-vm.sh`, `scripts/vm.sh`, `scripts/mouse.py`, `scripts/beos-mouse.py`, `scripts/beos-terminal.sh`, `prompts/haiku-virtualbox-build-and-test.md` | Legacy, VirtualBox only: don't use. Kept until the BeOS 5 parts (the PS/2 pointer steered from screenshots, a Terminal through the Be menu) are moved to QEMU |
| `templates/` | Copied into an app by onboarding: `haiku-app.env`, `README.md`, `Makefile`, `packaging/` (hpkg, arm64 hpkg, deb, AppImage), `vos/`, `tools/` (type check, arm64 sysroot and static libraries, V\OS SDK), `.github/workflows/` |

**Requirements** for the scripts:
- QEMU with KVM, plus `socat`;
- ImageMagick, and Python 3 with PIL and NumPy;
- Noto Sans and Noto Sans Mono (found through `fc-match`) for `make-banner.py`;
- `xorg-server-xvfb`, `openbox` and `xdotool` for headless Cosmoe tests;
- `tesseract` for `ocr-find.sh`;
- `dpkg` for the `.deb` checks;
- `qemu-user` or `squashfs-tools` to unpack an aarch64 AppImage on an x86 host;
- `gh` for releases and CI.

The Wayland tests and the aarch64 and arm64 `.deb` builds run on GitHub's runners, so the host needs none of that. The scripts are used on Arch-based hosts (CachyOS) with QEMU 11 and KVM.

## Known open issues

- Renku's arm64 image hangs on every boot after its first in QEMU (RenkuOS/Source#480, still open at build00116). Test on a fresh copy each time (haiku-arm64.md § Test).
- Installing a GCC 15-built x86_64 port on Renku replaces gcc 13 with HaikuPorts' gcc 15 when online and removes it offline (RenkuOS/Source#1200; the recipe fix is RenkuOSPorts#57). Apps that depend on such ports say so in their notes.
- On VitruvianOS 0.6.3, any message over 40 KB sent to another app crashes the receiver, the registrar included (VitruvianOS/Vitruvian#344). Apps keep such messages small there (PowerSnip caps its clipboard at 38 KB).
- pkgman can hang forever on a reset or silent download until RenkuOS/Source#1173 and #1174 are merged.
- Renku arm64 has no browser, and its translators are in a separate package. Each build checks the sysroot, and apps say what they leave out.
- The BeOS 5 helpers, the old build-and-test prompt and `redactshot.py` still use VirtualBox, and need moving to QEMU.
- The JamesDSP node showed occasional dropouts in QEMU when the host was busy. Whether the node is the cause hasn't been settled.

## Credits

- Astra, for the idea of holding every app to the Haiku Human Interface Guidelines (`references/hig.md`).

## Licence

MIT. See [LICENSE](LICENSE).
