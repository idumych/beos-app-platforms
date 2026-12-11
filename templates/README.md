<!-- Template from the beos-app-platforms skill (references/readme.md says what each
     section must hold; PowerSnip's README is the model). Replace every <…>, delete
     sections that don't apply (Where it comes from, for an original app), and delete
     this comment. -->
# <App>

![<App>: <banner title, both lines>. Screenshots of <what each card shows>](docs/hero.png)

**<One line: what it does>**, natively on
[Renku OS](https://github.com/RenkuOS/Source) and Haiku, on
[VitruvianOS](https://v-os.dev) (V\OS), a BeOS-like OS based on Linux, and on Linux
through [Hokku](https://github.com/idumych/hokku).

<One short paragraph: what the app is, written against the BeAPI, and what a user
does with it.>

> **[Download <App> <V>](https://github.com/<owner>/<repo>/releases/tag/v<V>)** for
> Renku OS and Haiku (x86_64, plus arm64 for Renku), VitruvianOS (amd64, arm64) and Linux (x86_64, aarch64).
> Renku/Haiku: `pkgman install ./<cmd>-<V>-1-x86_64.hpkg` ·
> VitruvianOS: `sudo apt install ./<cmd>_<V>-1_amd64.deb` (or `_arm64.deb`) ·
> Linux: `chmod +x <App>-<V>-x86_64.AppImage && ./<App>-<V>-x86_64.AppImage`.
> <Any one-time step after installing.> [Status](#status) says what has been tested.

## Where it comes from

<App> follows <the original, with a link>: <what it takes from it, as a short list>.

It is a **clean-room reimplementation**: written from scratch, in C++, from
<the original>'s documented behaviour and screenshots, with none of its code or
artwork. <App> is **not affiliated with or endorsed by <the original's project or
vendor>**. It looks and behaves like a Haiku app, following the
[Haiku Human Interface Guidelines](https://www.haiku-os.org/community/getting-involved/designing/).

## Features

**<Group>**
- **<Feature>:** <what it does, in the user's words>.

## Screenshots

Taken on <system and version> in a VM<, and … on …>.

| | |
|---|---|
| ![<alt text>](docs/screenshots/<platform>-<what>.png) | ![<alt text>](docs/screenshots/<platform>-<what>.png) |
| **<Caption>**: <one line> | **<Caption>**: <one line> |

## Status

| Part | State |
|---|---|
| Portable core (`src/core/`) | <n> unit tests pass on the host (`make test`) |
| <Part> | <Works on Renku: what was tested / Builds; not yet tested on … / Not yet> |
| `.hpkg` package | <…> |
| `.deb` packages for VitruvianOS | <…> |
| AppImage for Linux | <…> |

**Known limits:** <…>.

## Platforms

| Platform | State |
|---|---|
| Renku OS x86_64 | <…> |
| Renku OS arm64 | <…> |
| Haiku R1/beta6 x86_64 | <…> |
| VitruvianOS 0.6, amd64 and arm64 | <…> |
| Linux (through Hokku), x86_64 and aarch64 | <…> |

## Using it

- <How to start it, the main commands.>

| Keys | Action |
|---|---|
| <Alt+…> | <…> |

### On VitruvianOS

<Install line, and what differs there (Ctrl is the command key), with issue links
for platform bugs.>

## Building

On Haiku or Renku, with `gcc`, `make` and `haiku_devel` installed:

    make            # ./<App>
    make test       # unit tests of the portable core (any OS)
    make hpkg       # <cmd>-<version>-<revision>-x86_64.hpkg

On a Linux host, `make test` runs the core tests, and
`sh tools/haiku-typecheck.sh` checks the BeAPI sources against Haiku's headers.

## How it's built

[docs/design.md](docs/design.md) describes the parts and how they talk to each
other. In short:

- `src/core/` is plain C++ with no BeAPI headers, unit-tested on any host.
- <…>

## Licence

<MIT>, see [LICENSE](LICENSE). Copyright <year>, <author>.
