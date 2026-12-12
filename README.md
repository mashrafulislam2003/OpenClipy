<!--
  Logo placeholder.
  Add the approved OpenClipy icon to docs/ and replace this comment with a
  markdown image once branding is finalized. No image path is referenced here
  to avoid shipping a broken link.
-->

# OpenClipy

**A fast, lightweight, privacy-focused clipboard manager for macOS.**

> **Status: pre-alpha — application scaffold only.**
> An AppKit Xcode project with a menu-bar agent, a placeholder manager window and
> two hosted test targets exists. No clipboard functionality is implemented and no
> release exists. Every feature described below is planned, not implemented.

---

## Vision

Clipboard history should be as convenient on macOS as it is on Windows, without
giving up speed, native feel, or privacy.

OpenClipy aims to provide two complementary surfaces backed by the same local
history:

- **Quick Popup** — a compact floating window opened with a global shortcut,
  built for keyboard-first retrieval of something copied moments ago.
- **Full Manager** — a separate window for searching, organizing, reviewing and
  maintaining a larger history.

Everything is stored on the user's Mac. No account, no sync, no telemetry. See
[Privacy principles](#privacy-principles).

## Planned features

All items below are **planned** unless explicitly marked otherwise. Nothing here
is implemented and nothing here should be read as a release promise.

**Capture**
- Plain text, rich text (RTF) and HTML representations
- Images, links/URLs, files and folders, code snippets and colors
- Preservation of multiple pasteboard representations for a single entry
- Deduplication and predictable history ordering
- Visible pause/resume control for clipboard monitoring

**Access**
- Quick Popup via a configurable global shortcut *(default shortcut undecided)*
- Restore-to-clipboard, with optional paste-into-previous-app *(behavior undecided)*
- Full Manager with sidebar, searchable list and detail preview

**Organization**
- Automatic content categories
- Pinned items, collections and tags
- Retention with a 500-item and 7-day default *(cleanup precedence undecided)*

**Search**
- Text search and filters — **scope and indexing strategy are undecided**

**Platform**
- Native AppKit interface, no SwiftUI dependency for core functionality
- Local SQLite storage with attachments kept outside the database *(planned)*

## Supported macOS versions

- **Deployment target:** macOS 10.13 High Sierra
- **Compatibility status:** not validated. The target is an engineering
  requirement, not a measured result. Older Intel hardware and macOS 10.13 have
  not yet been tested, and the toolchain able to target 10.13 still needs to be
  confirmed. See [`docs/Development.md`](docs/Development.md) and
  [`docs/Troubleshooting.md`](docs/Troubleshooting.md).
- Apple Silicon is intended to be supported once architecture validation is done.

## Technology stack

| Area | Choice | Status |
|---|---|---|
| Language | Swift | Planned |
| UI | AppKit | Planned |
| Storage | System SQLite + application-support directory | Planned |
| Global shortcut | Carbon `RegisterEventHotKey` behind a protocol | Candidate, unvalidated |
| Tests | XCTest (two hosted bundles) | Configured; not yet run |
| Linting | SwiftLint | Configured (`.swiftlint.yml`) |
| CI | GitHub Actions on a macOS runner | Configured; runner pin needs updating (TDR-013) |
| Build | `OpenClipy.xcodeproj`, deployment target 10.13 | Configured |

## Screenshots

Screenshots will be added when the first UI prototype exists. No mockups are
published here to avoid presenting design concepts as shipped reality.

## Installation

There is no downloadable build yet. See
[`docs/Installation.md`](docs/Installation.md) for requirements, the current
build-from-source status, and where data will live once the app exists.

## Development setup

The project builds with Xcode (15.2 or newer locally; 16.4 on CI). The app is a
menu-bar agent with no clipboard behaviour yet. Prerequisites and the workflow are
documented in [`docs/Development.md`](docs/Development.md).

```bash
git clone <this repository>
cd OpenClipy

# Requires Xcode; without it both scripts exit with code 6 and install guidance.
./scripts/build.sh
./scripts/test.sh
```

The development machine used so far has Command Line Tools but no Xcode, so the
Xcode build and tests have not yet run locally.

Contributions are welcome once the license is confirmed. Start with
[`CONTRIBUTING.md`](CONTRIBUTING.md).

## Project structure

```text
OpenClipy/
├── .github/                 GitHub community files and workflows
├── OpenClipy.xcodeproj/     Xcode project and shared scheme
├── OpenClipy/               Application sources
│   ├── App/                 Entry point, delegate, coordinator, menu bar
│   ├── Clipboard/           Pasteboard adapters, monitoring, type detection
│   ├── History/             History service, retention, deduplication
│   ├── Organization/        Categories, pins, collections, tags
│   ├── Search/              Search service and indexing
│   ├── Storage/             SQLite layer, migrations, attachment store
│   ├── Hotkeys/             Global shortcut registration
│   ├── UI/                  Popup, Manager, Settings, shared Components
│   ├── Support/             Logging, preferences, availability helpers
│   └── Resources/           Info.plist and non-code resources
├── OpenClipyTests/          UnitTests/ and IntegrationTests/
├── docs/                    Architecture, design, roadmap, guides, decisions
├── scripts/                 build.sh and test.sh
└── ...                      Community and configuration files
```

Folders without code yet hold a `.gitkeep` placeholder. No source files are
fabricated to fill them.

## Roadmap

Development is sequenced in 27 planned phases across six milestones, from
toolchain validation to a hardened release. See
[`docs/Roadmap.md`](docs/Roadmap.md) for the full breakdown and the dependencies
between phases.

1. **Validation** — toolchain check for macOS 10.13, minimal AppKit menu-bar app,
   pasteboard detection prototype.
2. **Core capture & storage** — capture model, SQLite persistence, text/URL
   capture, dedupe, attachments, retention framework.
3. **Primary experience** — global hotkey, Quick Popup, restore, Full Manager,
   keyboard and accessibility baseline.
4. **Organization** — categories, pins, collections, tags, settings shell.
5. **Format breadth** — RTF/HTML, file references, colors, image previews.
6. **Search, hardening & release** — search specification, privacy controls,
   performance and compatibility validation, packaging.

## Contributing

See [`CONTRIBUTING.md`](CONTRIBUTING.md) for the workflow, branch and commit
conventions, and review expectations. All participants are expected to follow
the [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md).

Key engineering rules, summarised:

- Check API availability against macOS 10.13 for every production symbol.
- Keep AppKit-first; do not make SwiftUI a dependency for core functionality.
- Never log clipboard payloads, and never transmit clipboard content.
- Do not silently settle an open product decision — raise it instead.

Open product decisions are tracked in [`Agents.md`](Agents.md) (§12) and
[`docs/Architecture.md`](docs/Architecture.md) (§17).

## Privacy principles

OpenClipy handles some of the most sensitive data on a Mac. The intended
guarantees are:

- Clipboard history stays on the device; no network service is required for
  capture, history, search or organization.
- No clipboard content in logs, crash reports or diagnostics.
- Clipboard monitoring is visible and can be paused (planned).
- App exclusions and sensitive-content handling are planned — and no claim will
  be made that heuristic filtering catches every password or secret.
- Users can see what is stored, where it lives, and how to clear it.
- Cloud sync, analytics and automatic uploads are out of scope unless the
  product direction explicitly changes.

Details: [`docs/Architecture.md`](docs/Architecture.md) §14 and
[`SECURITY.md`](SECURITY.md).

## License

**Pending.** No license has been selected or approved. Until one is added, default
copyright applies (all rights reserved) and the code may not be redistributed or
reused. See [`LICENSE`](LICENSE).

## Acknowledgements

- Apple's AppKit and `NSPasteboard` documentation for the platform fundamentals.
- The [Contributor Covenant](https://www.contributor-covenant.org/) for the code
  of conduct.
- [Keep a Changelog](https://keepachangelog.com/) and
  [Semantic Versioning](https://semver.org/) for changelog and versioning
  conventions.
- Everyone who contributes review time, testing on older Macs and hardware
  compatibility reports.
