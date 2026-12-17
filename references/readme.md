# The app's README

Every app published with this skill has a README of the same shape, modelled on
PowerSnip's (github.com/idumych/PowerSnip, `README.md`; PowerPage's is a second
example). `templates/README.md` is the fill-in skeleton. Onboarding creates it
(onboard.md §6), and every release brings it up to date (release.md phases 5 and 10).

The README is what users read first, so it states only what was tested, in plain
words, and follows the same wording rules as the release notes: VitruvianOS is
"a BeOS-like OS based on Linux", the API is "the BeAPI".

## Sections, in this order

1. **`# <App>`, then the banner** right under the title:
   `![<App>: <banner title>. Screenshots of <what each card shows>](docs/hero.png)`.
   The alt text says what the screenshots show. How to draw it: § The banner.
2. **A one-line pitch** in bold, naming the platforms with links (Renku OS,
   Haiku, VitruvianOS, Linux through Hokku), then one short paragraph on what
   the app does, in the user's terms.
3. **The download box**, a blockquote pointing at the **latest release**:
   `> **[Download <App> <V>](https://github.com/<owner>/<repo>/releases/tag/v<V>)** for …`,
   one install line per package that the release ships (`pkgman install ./<cmd>-<V>-1-x86_64.hpkg`,
   `sudo apt install ./<cmd>_<V>-1_amd64.deb`, the AppImage's `chmod +x`), any one-time
   step (PowerSnip: restart input_server once so the Print Screen keys work), and a
   link to Status. Before the first release it says plainly that nothing is
   released yet.
4. **Where it comes from**, for a port or a clean-room reimplementation: what it
   follows (the original app, with a link), what it takes from it (workflow, layout),
   that it is written from scratch with none of the original's code or artwork (when
   clean-room), "**not affiliated with or endorsed by** <the original's project or
   vendor>", and that it follows the Haiku HIG. The licence goes here too when it's
   not plain MIT (PowerPage: MIT sources, AGPL binary because it links MuPDF).
5. **Features**: what this version does, grouped under bold sub-heads, one bullet
   per feature, in the user's words. Nothing that isn't built yet.
6. **Screenshots**: a two-column table, each image with a one-line bold caption in
   the row under it, and a sentence above saying where they were taken ("Taken on
   Renku OS in a VM, and the last two on VitruvianOS 0.6.3"). Real screenshots of
   this version, from `docs/screenshots/`, cropped to the window, nothing private.
7. **Status**: a table, one row per part, with what was tested where ("Works on
   Renku: … tested, saved files checked pixel by pixel"; "Builds; not yet tested on
   Haiku R1/beta6"). Then **Known limits** and, for a port, **where it differs from
   the original**. Keep it in step with the release notes' "Tested" section.
8. **Platforms**: a table, one row per platform, with its state, including the
   ones not done yet and why ("Linux: later; capturing needs its own code there").
9. **Using it**: how to start it, keys (a table for shortcuts), command-line
   options, and a sub-section per platform where it differs ("On VitruvianOS":
   install line, the differences and the bugs behind them, with issue links).
10. **Building**: the commands per platform (`make`, `make test`, `make hpkg`,
    `sh tools/haiku-typecheck.sh`), and what `make install` puts where.
11. **How it's built**: a link to `docs/design.md` and two or three bullets on the
    structure (the portable core, what runs in which process and why).
12. **Licence**: the licence with a link to `LICENSE`, and the copyright line.

A small app may fold sections together (Using it into Features), but keep the
banner, the pitch, the download box, Screenshots, Status, Platforms and Licence.

## The banner
`docs/hero.png`, drawn from `docs/hero/hero.json` with real screenshots. Drawing it
is the separate **readme-banner** skill (`~/.claude/skills/readme-banner`); if it
isn't installed, ask the user for the banner instead of making one up.

## At each release

- **Download box**: the new version, its tag URL and the exact file names of
  this release's packages; a platform dropped from this release is dropped from
  the box too.
- **Status and Platforms**: what this version's evidence shows, no more.
- **Screenshots**: of this version (release.md phase 5); redraw the banner (readme-banner skill)
  when the screenshots behind it changed.
- Commit all of it **before the final build** (the gate takes artifacts only from
  HEAD). After publishing, check the box's link opens the release and fix anything
  that changed.

`release-gate.sh` prints `WARN readme …` lines (not counted as failures) when the
README has no `docs/hero.png` banner or doesn't mention the version being released.
