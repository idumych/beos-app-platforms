# Porting an app to the native BeAPI (from Qt, GTK, SDL, …)

How to turn an app that runs on Haiku through another toolkit (or not at all)
into a BeOS-style app. Worked example: EasyPaint, a Qt 5 paint program ported
in Oct 2026 (github.com/idumych/EasyPaint, branch `haiku-native`; a GitHub
fork of the source it came from, with the port on top of upstream history).

## 0. Check that nobody has ported it already — before anything else

Do this before evaluating, planning or writing code (JamesDSP's port was evaluated and
half-built before anyone looked). `N` is the app's name, plus any short name or package
name it goes by (`jdsp`, `jamesdsp`); `OWNER/REPO` is the upstream repository.

```sh
# HaikuPorts recipes (13k-entry tree, not truncated): a recipe means a package exists or did
gh api 'repos/haikuports/haikuports/git/trees/master?recursive=1' -q '.tree[].path' | grep -i "$N"
# the packages a Haiku/Renku guest can install (HaikuPorts + Renku's own repository);
# `pkgman search N`, not `search -a`, which lists everything
ssh <guest> "pkgman search $N"
# forum posts (read-only; the JSON's hits are under "posts", "topics" may be empty)
curl -s "https://discuss.haiku-os.org/search.json?q=$N" | python3 -c \
  'import json,sys; [print(p["topic_id"], p["blurb"][:100]) for p in json.load(sys.stdin).get("posts",[])]'
# GitHub: repositories, and upstream issues/PRs that mention Haiku
gh search repos "$N haiku" ; gh search repos "$N beos"
gh search issues haiku --repo OWNER/REPO ; gh search prs haiku --repo OWNER/REPO
# forks of upstream with a haiku/beos/renku branch (a port usually lives on a branch
# of a fork with the original name, e.g. idumych/EasyPaint haiku-native); scan the
# source repo's forks (gh api repos/X -q .source.full_name if you start from a fork)
gh api "repos/OWNER/REPO/forks?per_page=100" --paginate -q '.[].full_name' | while read f; do
  gh api "repos/$f/branches?per_page=100" -q '.[].name' 2>/dev/null \
    | grep -iE 'haiku|beos|renku' | sed "s|^|$f: |"; done
```

Also look at HaikuDepot's web page (depot.haiku-os.org) and the Renku package repository
issues, and ask the user whether they know of one.

Then report what you found **before starting**, with links, and let the user decide:

- **A native port exists:** use or improve it (on its fork, or as a fork of it), rather
  than starting over.
- **The app already runs through Qt/GTK** (a HaikuPorts package of the original): say so;
  a native port is then a choice of look, size and arm64 support, not a necessity.
- **A dependency is the real gap** (e.g. no Haiku backend for the audio system it needs):
  that shapes the plan (the risky part first, see media-kit.md for audio).
- **Nothing found:** say which searches came back empty, and go on.

## 0b. Clean-room work and licences

Many of these apps follow a program whose code can't be used: GPL code in an MIT app (Greenshot
for PowerSnip, Compiz for the desktop cube, Sun's Looking Glass), a commercial app (PDF-XChange
Editor for PowerPage), or a repository with no licence (a loudness-equaliser whose README was
the only thing read). Then:

- **Write it from behaviour, documentation and screenshots only.** Never translate the
  original's source or reuse its icons, artwork or strings beyond menu-level labels. When the
  original has no licence, read only its description (a README's algorithm), not its code. Say so
  in a provenance note in the commit and the source, and in the README's "Where it comes from".
- **Say "not affiliated with or endorsed by"** the original's project or vendor, and keep its
  name out of yours (readme.md).
- **Your files keep your licence; the binary takes the strongest one it links.** PowerPage's
  sources are MIT, but it links MuPDF, so the built app is AGPL-3.0: say so in `LICENSING.md`
  and the README, and ship the AGPL text and MuPDF's licence in every package. A bundled font
  travels with its licence files (xine's Nimbus Sans: AGPL with the font exception).
- Art the user explicitly chooses to ship without a licence (an old skin's bitmaps, an icon set)
  is credited plainly in the README; keep it in a `third_party/` folder.

## 1. Get reference screenshots of the original — before writing any UI

The native version must look and feel like the original, at the original's
dimensions. Write that down from pictures, not from memory or the source
code: in EasyPaint the first native build had a tool box half again too
wide, 22 px icons on flat buttons and a labelled pop-up menu, where the Qt
version had a 71 px tool box, 28 px bevelled buttons with 16 px icons and a
compact spin field. The user caught it from a screenshot.

Look and layout come from the original; conventions come from the Haiku
HIG (hig.md): menu names and order, shortcuts, sentence case, `…`, alert
buttons, settings and About windows. Note every such change in your
report.

1. **Collect** every screenshot of the original you can find, and keep the
   URLs:
   - the project's README (GitHub/GitLab), and the README of any fork that
     packaged it for Haiku;
   - the package's own readme on SourceForge or HaikuPorts (the SourceForge
     `readme.md` for EasyPaint linked a screenshot on postimg.cc);
   - HaikuDepot (depot.haiku-os.org), forum posts (forum.desktoponfire.com,
     discuss.haiku-os.org), the BeBits/Haikuware mirrors for old apps;
   - **ask the user** if they have one: they may post the one they care about.
   Put them in the scratchpad (`<scratch>/ref/`), not in the repo, unless the
   licence allows republishing them.
2. **If there are none, make them:** install the original in the test VM
   (`pkgman install` the old .hpkg, or build it), open a typical document and
   screenshot the window, its dialogs and its menus. **A BeOS original runs
   on BeOS 5, not Haiku** (a 64-bit Haiku can't load gcc2 binaries, and
   Haiku would draw it differently anyway): set up the BeOS VM in
   `beos.md` and take the reference shots there.
3. **Measure** with PIL rather than by eye: scan a row or column for border
   pixels and write the numbers down. Example, from the EasyPaint reference:

   ```python
   im = Image.open("ref.png").convert("RGB")
   # dark button borders along one row -> left/right edges of each button
   print([x for x in range(0, 80) if sum(im.getpixel((x, 69))) < 450])
   # runs of non-background pixels -> palette swatch size and pitch
   ```

   Record: panel widths, button size and gap, icon size, insets, swatch size
   and pitch, which separators exist, label texts and number formats in the
   status bar ("671 x 391", "8,290"), and which menus exist.
4. **Compare after every UI build:** screenshot the native window, crop the
   same region of both, paste them side by side at 3× (`Image.NEAREST`) and
   rerun the same pixel scans. Aim for ±1–2 px. Remember the window border:
   a Haiku window's content starts 5 px inside its frame, and a crop taken at
   `frame.left - 6` is 1 px off one taken at the border.
5. Differences you keep on purpose (one window per document instead of tabs,
   Haiku menu names, Alt shortcuts) go in the README's "What's different"
   section.

## 2. Read the whole original first

For an app whose hard part isn't the UI (audio routing, system services, drivers),
prototype that part first, headless, and test it end to end before porting any UI
(JamesDSP: the Media Kit filter node, media-kit.md).

List every menu item, tool, dialog, setting and command-line option, and
map each to its native counterpart. Note the original's bugs as you go and
decide per bug: keep (fidelity) or fix (say so in the README). EasyPaint's
fixes: binarization inverted, blur intensity a no-op, all-zero custom
kernel, recursive flood fill overflowing the stack, zoom that rescaled the
pixels.

## 3. Structure

- **Portable core** (`src/core/`, no Haiku headers) for anything that is
  plain computation: pixel effects, fills, parsers, sync logic. Give it
  `make test` on the host. Keep pixel buffers as `uint32 0xAARRGGBB`, which
  is B_RGBA32's memory layout on little-endian machines.
- **One window per document** with its own menu bar; the BApplication keeps
  shared state (current tool, colours) and broadcasts a "state changed"
  message to the windows. `B_SINGLE_LAUNCH` so Tracker and the command line
  open documents in the running app (`RefsReceived`, `ArgvReceived` with the
  `cwd` field).
- **Dialogs are asynchronous windows** that send a reply message to a
  `BMessenger`; `B_MODAL_SUBSET_WINDOW_FEEL` + `AddToSubset(parent)` when they
  must block their document window. Use a synchronous `BAlert::Go()` only for
  the save-changes question in `QuitRequested()`.
- **When a window changes shared state and acts on it at once** (Paste
  switching to the selection tool), update the state locally first and then
  tell the app. Otherwise the app's broadcast arrives after the action and
  undoes it (the "tool changed" handler finished the selection that Paste had
  just made).
- Files through the Translation Kit (`BTranslationUtils::GetBitmap`, a
  `BBitmapStream` + `BTranslatorRoster::Translate` to the translator whose
  output MIME type matches), and set `BNodeInfo::SetType`. Pick the format
  from the existing file's type first, then the extension, so extensionless
  Haiku files keep their format.
- Clipboard images as ShowImage does: an archived BBitmap under
  `"image/bitmap"`; also accept raw `image/*` data.
- Strings through `B_TRANSLATE` (link `-llocalestub` on Haiku) even without
  catalogs yet.

## 4. API traps met while porting

- **`BSpinner` / `BDecimalSpinner` are private** (`headers/private`): not
  in the public headers, so the type-check fails. Use a `BTextControl` that
  allows only digits (`TextView()->DisallowChar` for everything else) plus,
  if the original had a spin box, a small `BView` stepper drawn with
  `be_control_look->DrawButtonFrame/DrawButtonBackground`.
- **Views added to a layout that has no owner view never become child
  views.** `new BGridLayout` → `AddView(button…)` → add the grid to a group
  later: the space is reserved but the buttons don't exist (`hey … get View
  N of View toolbox` doesn't find them). Create the grid inside its parent
  first: `BLayoutBuilder::Group<>(this).AddGrid(6, 6).GetLayout(&grid)`, then
  add views.
- **A `BTextControl` sends its modification message when the program calls
  `SetText()`**, and the message arrives later. A boolean "updating" guard
  around `SetText` therefore does nothing; two linked fields (width/height
  with "keep aspect") ping-pong. Act only when the value differs from the one
  you stored.
- **`BButton` as a toolbar button:** `SetIcon(bitmap)`, `SetBehavior(
  B_TOGGLE_BEHAVIOR)`, `SetExplicitSize(BSize(n - 1, n - 1))` (BSize is the
  width minus one). Flat (`SetFlat(true)`) only if the original's buttons
  were flat.
- `BCursor(const BBitmap*, BPoint hotspot)` works for tool pointers;
  `BCursor(B_CURSOR_ID_…)` for system ones. A cursor can be deleted after
  `SetViewCursor`.
- **A `BBitmap` needs a `BApplication`**: a throwaway test program that makes
  one without an app hangs forever.
- **`BTextView` inserts Tab characters**; Tab doesn't move focus out of it.
- **Synchronous alerts block scripting:** with unsaved changes,
  `hey <App> quit` waits on the save prompt forever. Test scripts kill the
  team instead.
- **Never show or build paths from `entry_ref::name`:** on Cosmoe it is the
  full path. Write a `LeafName(ref)` helper (`BEntry::GetName`) on day one and
  use it for titles, save panels and messages, so the Linux build needs no
  changes later (cosmoe-linux.md § Porting traps).
- **`BShape` is drawn from the pen's location**, not from the view's
  origin: `MovePenTo(B_ORIGIN)` (inside `PushState`/`PopState`) before
  `StrokeShape`/`FillShape`, or every shape lands offset by wherever the
  last `DrawString` left the pen.
- **Haiku has no dashed or dotted strokes** (only 8x8 `pattern`s, which
  don't follow a line). Dashed, dotted and hashed pens have to be drawn by
  hand: walk the outline (flatten curves first) and `StrokeLine` the dashes.
- **`BMessage::GetInfo(type, index, char** name, …)`** takes a `char**`
  on Haiku and a `const char**` on Dano/Zeta; guard it with
  `#ifdef B_BEOS_VERSION_DANO` when the code has to build on both.
- **A view the dialog builder made without a layout can't take layout
  children:** `GetLayout() == NULL`, so `AddView` does nothing useful. Give it
  one first (`view->SetLayout(new BGroupLayout(B_VERTICAL, 0))`), then
  `GetLayout()->AddView(child)`.
- **`BFilePanel` replies** add `"directory"` (entry_ref) and `"name"` to a
  save panel's message, and `"refs"` to an open panel's. Reuse one panel per
  kind (`SetPanelDirectory`, `SetMessage`, `SetTarget` before each `Show`).
- **A `BMenuField` in a file panel can't be reached with Tab**, so keyboard-only
  VM tests can't choose a file format there; test the save path through a
  script command instead (§6).
- **Several windows on one document:** each `BWindow` has its own thread, so
  the shared document needs one lock taken in each window's `DispatchMessage`
  (skip `B_QUIT_REQUESTED`: `Quit()` never returns). Undo history and the
  modified flag belong to the document, not the view. A modal `BAlert` keeps
  the lock, so the other windows wait while it's up.
- **C++: `std::vector<uint8_t> bytes(size_t(size));` declares a function**
  (the most vexing parse); it compiles until the variable is used. Write
  `bytes(static_cast<size_t>(size))`.
- **`B_COLORS_UPDATED` reaches only the window's target view** (usually the focus view); the
  others just get `Invalidate()`. A view that follows system colours picks them up in `Draw()`,
  not in a `MessageReceived()` case, or unfocused views keep the old colours.
- **`BView::IsHidden()` is true for every view while its window is hidden**, so sizing code
  that runs before `Show()` and skips "hidden" views skips them all. Use `IsHidden(view)` (hidden
  relative to that view) there (Gobe Productive).
- **`BWindow::AddShortcut()` targets must live in that window's looper**; to send a shortcut to
  `be_app`, target a handler in the window that forwards it (xine).
- **`BFont::LoadFont()` needs an absolute path** for a font bundled with the app (find it from
  the app's own location).
- **A safe save by writing a temporary file and renaming it drops the attributes** unless they
  are copied across: on Linux (Hokku) the xattrs vanished (Gobe Productive 1.0.2, caught by the
  release test). Copy the attributes to the new file before the rename, and test that a saved
  file keeps them.
- The renku.md notes still apply: no `BAboutWindow` in beta6 headers (use a
  `BAlert`).

## 4b. Porting from a decompiled original (no source)

When the original exists only as a binary (BeOS apps decompiled with
Ghidra), it is the reference for every behaviour, string and file format:

- **Read the decompiled function before writing the port's**, and say in
  the port's comment which function it follows (`TStyleManager::
  DoExportStyles`). Keep a findings file (NOTES.md) per area: formats,
  message codes, string ids, what was left out and why. Never copy the
  decompiled code or the original's files into the public tree.
- **Ghidra mistypes small integer arguments as addresses** in the ELF
  header: `GetIndString(&s, 0x5e2, (BResources *)&Elf32_Ehdr.e_ident_data)`
  means string index 5 (the field's offset: `e_ident_class` 4, `_data` 5,
  `_version` 6). Check such indexes against the resource's strings.
- **Strings and tables behind `PTR_DAT_…`:** map the virtual address to a
  file offset with the ELF program headers (`p_vaddr`, `p_offset`, LOAD
  segments), read the pointer there, and map it again to read the string.
  That's how a `strtok` delimiter (`":,\n"`) or a table is recovered
  exactly.
- **Data files the original found on the system** (BeOS's
  `/boot/optional/goodies/thesaurus` and `dictionary`) usually can't be had
  any more. Recover the file format from the reader, then generate files
  in that format from free data (WordNet: one source for both, licence must
  travel with the files) with a converter in the app's `tools/`, and look for
  them in the app's settings folder after the original's paths. Ask before
  downloading the data; don't commit tens of megabytes of generated files.
- **The layout function isn't the whole layout.** It places each element
  at a point; the element's *size* is often set in its subclass's
  constructor (`TToolBarElement`: `(x + 28) - 1` wide and tall), and
  where a bar sits relative to the others is in the window's code. A port
  whose coordinates match the layout function to the pixel can still be
  visibly wrong: compare it with the original running on BeOS
  (`beos.md` §6).
- **Packed colours in gcc2 code:** an `rgb_color` passed by value shows up
  as one 32-bit constant, little-endian on x86: `SetHighColor(0xffff0000)`
  is bytes 00 00 ff ff = red 0, green 0, **blue 255**, alpha 255, not
  red. Greys (`0xffd8d8d8`) are the same either way, so the mistake hides
  until an asymmetric one: grep the decompiled code for `0xff[0-9a-f]{6}`
  arguments whose three colour bytes differ and check each. (Byte-by-byte
  stores into an `rgb_color` local are unambiguous.)
- **Ghidra's `ROUND()` in gcc2 code is a truncating cast.** gcc2 converts floats with
  `fnstcw; mov ah,0xc; fldcw; fistp`, i.e. round toward zero, a plain C `(int)`. All 389
  conversions in 3dmiX were like that; porting them with `lrint` put lines a pixel off and broke a
  table fit (PowerMix). Check a whole binary with `objdump -d -M intel | grep -c 'mov    [a-d]h,0xc'`
  against `grep -c fistp`.
- **"Shrink the font until it fits"** in the original measures with
  `GetHeight()` (ascent + descent). Don't approximate it with
  `size * 1.2` (BeOS's Bitstream fonts' proportion): Haiku's and Linux's
  fonts are taller and the text overflows its box.
- **Round-trip tests are the oracle** when nothing can open the output:
  every sample document's records written back byte for byte, every
  translator's output read back by the port's own reader, and an
  independent reader where one exists (antiword for .doc, xlrd for .xls,
  ImageMagick for PNG).
- **A README Status table as the progress record:** one row per feature
  with its state (released / next / in progress / not yet), split rows
  honestly when only part is done, and a progress bar generated from the
  table. Name the bar's image after its counts (`progress-48-51-3.svg`,
  old one deleted): GitHub serves README images through a cache that keeps
  a path for minutes and ignores `?v=` query strings, so a fixed name shows
  stale numbers after a push.

## 5. A vector icon without Icon-O-Matic

`scripts/make-hvif-icon.py` encodes HVIF directly (styles, closed polygon
paths, shapes; solid colours and linear gradients) and writes an SVG preview
from the same geometry. Copy it into the app's `tools/`, change `build()`,
and paste the generated `resource vector_icon { … }` into the .rdef. Format
facts that matter (Haiku `src/libs/icon/flat_icon/FlatIconFormat.h`): magic
`ncif`, style types solid = 1, **gradient = 2**, solid-no-alpha = 3;
gradients span −64…64 along x before their 6-float24 matrix (sx, shy, shx,
sy, tx, ty); path flags closed = 1<<1, no-curves = 1<<3; shape type 10.

Check the icon on Haiku, not only in the SVG: `listattr` should show
`BEOS:ICON`, Tracker should draw it (a generic "blocks" icon means the data
didn't parse), and `BIconUtils::GetVectorIcon` in a test program (with a
`BApplication`) should return `B_OK`.

## 6. Exercising the UI when clicks don't work

When the VM's pointer is PS/2 (absolute clicks fail, see virtualbox.md),
deliver mouse messages straight to a view with `hey`; they go through
`BWindow::DispatchMessage` into the view's `MouseDown/Moved/Up`, so the app
code under test is the real one:

```sh
C='View canvas of View scroller of Window "Untitled"'
hey MyApp let $C do _MDN with be:view_where="BPoint(20,20)" and buttons="int32(1)" and clicks="int32(1)"
hey MyApp let $C do _MMV with be:view_where="BPoint(150,120)" and buttons="int32(1)"
hey MyApp let $C do _MUP with be:view_where="BPoint(150,120)" and buttons="int32(0)"
hey MyApp let Window "Untitled" do COPY          # any message: 'efct', B_COPY, …
hey MyApp tool with tool="int32(5)"              # to the app itself
hey MyApp set Frame of Window 0 to "BRect(150,110,646,512)"
hey MyApp set Active of Window "Text" to true
```

**Better still, build a test entry point into the app**: a `--do
'<command>; <command>'` option run once the first window is up, and the same
commands as a message (`'Grun'` with a `"script"` string) so a running app
can be driven after a modal dialog blocked the first script:
`hey MyApp "Grun" of Window 0 with script="selectall; send sf0R value=50"`.
Commands like `click x y`, `drag x1 y1 x2 y2`, `key text{enter}`, `send ABCD
field=value` (the window's command with fields), `window ABCD`, `save path`
and state dumps (`selection`, `shapes`, `lines`, `caret`) make every feature
testable without a mouse and checkable from the log. The app's stdout/stderr
go to a log file: read the whole file, not just its tail.

`scripts/hey-ui.sh` has these as shell functions (`down`, `move`, `up`,
`drag`, `click`) to source in the guest. Name views (`BView("canvas", …)`)
so specifiers can find them, and address windows by title: `Window 0`
changes as windows open and close. Typing still goes through
`VBoxManage keyboardputstring`. Say in reports that input was scripted.

## 7. Screenshots for the README

Take them after the UI matches the reference (§1), at the platform's own
resolution:

1. Close everything else: minimize Terminal (`hey Terminal set Minimize of
   Window 0 to true`), close Tracker windows you opened (`hey Tracker let
   Window "<title>" do _QRQ`), and close crash dialogs from test programs
   with `hey debug_server let Window "Crashed program" do _QRQ` (repeat while
   `hey debug_server count Window` is above 0).
2. Draw or open a document that shows the app at work, through the app's own
   tools (§6).
3. Size the window to fit it (`set Frame`), move the pointer off the window
   (a relative `putMouseEvent`, virtualbox.md), and screenshot.
4. Crop to the window: `(frame.left - 6, frame.top - 29, frame.right + 7,
   frame.bottom + 8)` includes the border and the yellow tab. Paint any other
   app showing inside the crop (the Deskbar corner) with the desktop colour.
5. **Nothing private in a shot:** take it only after the test window is really up, crop to the
   window's content `Frame()` (not `DecoratorFrame()`, whose tab row spans the width and shows
   what's behind, and not a guessed region), and delete the uncropped capture at once. Crops in
   a VM logged into the user's real account caught their chats three times. Check what's behind
   the window too.
6. Check each image before committing, and save them as
   `docs/screenshots/<platform>-<what>.png` (PIL `optimize=True`), the
   layout release.md expects. (EasyPaint predates that and uses
   `screenshots/`.) They feed the README's gallery and its banner (readme.md).
7. **An animation (a GIF for a README or a PR)**: run QEMU with `-display sdl,show-cursor=off`
   on a private Xvfb (pick a free display: check `/tmp/.X11-unix` and `pgrep -a Xvfb`), and start
   it with `env -u WAYLAND_DISPLAY -u XDG_SESSION_TYPE SDL_VIDEODRIVER=x11 DISPLAY=:<n>`, or SDL
   opens the window on the user's own Wayland desktop. Record with `ffmpeg -f x11grab` at 30 fps,
   not a QMP screendump loop (it starves QEMU). Make the GIF with palettegen/paletteuse at about
   960 px wide.
