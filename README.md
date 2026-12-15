# OpenClipy

**A fast, local-first clipboard manager for macOS, built with native AppKit.**

OpenClipy keeps a searchable clipboard history on your Mac. Open a compact popup
with a global shortcut to reuse something you just copied, or open the full
manager to search, organize, pin and clean up your history. Everything is stored
locally: no account, no sync, and no network code.

<p align="center">
  <img src="docs/images/popup.png" width="44%" alt="OpenClipy quick popup showing clipboard history">
  &nbsp;&nbsp;
  <img src="docs/images/manager.png" width="52%" alt="OpenClipy manager window in list view">
</p>
<p align="center"><sub>Quick popup (left) and full manager (right). Screenshots use synthetic sample data.</sub></p>

> **Status: pre-release (0.1.0).** The application is implemented and has passed
> local QA harnesses on **macOS 13.7.8 Intel**. There is **no signed, notarized or
> published build**, the **v1.0.0 release is intentionally held**, and the
> **macOS 10.13 target has not been validated** on 10.13 hardware or a VM. The
> current build is Intel-only (`x86_64`); Apple Silicon is not supported yet.
> Do not download OpenClipy from third-party sites.

| At a glance | |
|---|---|
| **Status** | Pre-release, 0.1.0 (build 1) |
| **Platform** | macOS 10.13 target; tested only on macOS 13.7.8 Intel |
| **Architecture** | Intel `x86_64` |
| **UI** | Native AppKit |
| **Storage** | Local SQLite + content-addressed attachments |
| **License** | MIT |
| **Download** | None — [build locally](#installation) |

## Contents

- [Why OpenClipy](#why-openclipy)
- [Screenshots](#screenshots)
- [Features](#features)
- [Requirements and compatibility](#requirements-and-compatibility)
- [Installation](#installation)
- [First launch and shortcuts](#first-launch-and-shortcuts)
- [Where data lives](#where-data-lives)
- [Development](#development)
- [Project structure](#project-structure)
- [Documentation](#documentation)
- [Contributing](#contributing)
- [License](#license)

## Why OpenClipy

- **Fast retrieval, powerful management.** A compact keyboard popup for the item
  you copied moments ago, plus a full window for searching and organizing a large
  history.
- **Native and compatible by design.** AppKit-first, no SwiftUI dependency, and a
  codebase built around the macOS 10.13 deployment target.
- **Private by default.** Local storage with owner-only permissions, no telemetry
  or sync, always-ignored concealed pasteboard types and best-effort secret
  filtering.

## Screenshots

| Manager — list view | Manager — grid view |
|---|---|
| ![Manager list view](docs/images/manager.png) | ![Manager grid view](docs/images/manager-grid.png) |

| Settings | Quick popup — dark appearance |
|---|---|
| ![Settings window](docs/images/settings.png) | ![Popup in dark appearance](docs/images/popup-dark.png) |

Light and dark appearance use standard AppKit semantic colors. The interface uses
native AppKit controls throughout: an `NSSplitViewController` manager with a
source-list sidebar and toolbar, a compact popup with hover and selection states,
and a six-pane Settings window. Icons are AppKit-drawn templates instead of SF
Symbols, keeping the UI compatible with the macOS 10.13 deployment target.
Accessibility labels, keyboard navigation and the system Reduce Motion preference
are respected.

> The screenshots above show an earlier build; the current interface uses the
> native split-view manager and redesigned Settings window.

## Features

### Capture

- Plain text, rich text (RTF), HTML, URLs, images, files/folders and colors.
- Multiple pasteboard representations preserved for a single entry.
- Deduplication with newest-first ordering.
- Images and binary representations stored as content-addressed attachments.
- Optional local screenshot-folder history (new macOS screenshots only).
- Default limits: 500 items and 7-day retention. Pinned items are exempt from both
  and do not count toward the item limit.

### Access

- **Clipboard Island** (`⌃V`): a top-centered horizontal rail of recent clips with
  search, tag/type filter pills, content previews, keyboard navigation and direct
  paste. `⌘O` opens the Library.
- **Full Manager** (`⌥⌘M`): the Linkhiv-inspired Library with type sidebar,
  searchable history, image/file metadata, notes, tags/collections, a floating
  preview card and a prominent paste action.
- Press `↩` or `⌘V` to paste the selected item straight into the previous app
  (Accessibility permission required); `⌘C` copies it to the clipboard instead.
- Drag clips out into other apps, or drop files/images/text onto the Library or
  Island to add them to history.
- Pause or resume monitoring from the menu bar or Settings.

### Search and organization

- Instant exact, prefix, word-boundary, substring and subsequence-fuzzy matching,
  including per-item notes.
- Filters for content type, date range, application, category, collection and tag.
- Linkhiv-style categories backed by real data: Screenshots, Text, Links, Colors,
  Email, Phone, Images, Videos, Snippets, Folders, Files, Shortcuts, Notes and
  Pinned.
- Per-item notes, custom tags, named collections, pins and per-item paste
  shortcuts.
- Text editing, rich-text/HTML previews, file/folder metadata, code language
  labels, color utilities and local quick actions.

### Privacy

- Concealed, transient and auto-generated pasteboard types are always ignored.
- Application and content-type exclusions are enforced before capture.
- Best-effort secret filtering for private keys, cloud keys, password
  assignments, bearer/provider tokens, JWTs and high-entropy tokens. It is
  heuristic and **not a guarantee**.
- Owner-only storage permissions: `0700` directories, `0600` database, WAL/SHM
  sidecars and attachments.
- Payload-free logging and no analytics, telemetry, sync or outbound requests.

**Not implemented:** OCR, code-aware search, cloud sync, accounts, automatic
uploads, database encryption, secure erase, auto-update, Apple Silicon builds and
signed distribution.

## Requirements and compatibility

| Requirement | Detail |
|---|---|
| macOS | Deployment target 10.13; tested only on macOS 13.7.8 |
| Architecture | Intel `x86_64`; Apple Silicon is not supported by the current build |
| Build tools (Xcode path) | Xcode 16.4 or older; 16.4 is the newest release that can target 10.13 |
| Build tools (local DMG) | Xcode Command Line Tools |
| Permissions | Accessibility only for optional automatic paste |

| Environment | Status |
|---|---|
| macOS 13.7.8, Intel | **Verified locally** |
| macOS 10.13 High Sierra | **Target only — unvalidated** |
| macOS 14 / 15 | Not tested |
| Apple Silicon | Not targeted by the current build |
| Developer ID signed / notarized | **Not available** |

Compatibility is a target, not a validated claim. See
[`docs/COMPATIBILITY_MATRIX.md`](docs/COMPATIBILITY_MATRIX.md) §8 and
[`docs/QA_REPORT.md`](docs/QA_REPORT.md) for the exact gaps.

## Installation

### There is no public download yet

No signed, notarized or published build exists. Do not trust third-party
downloads claiming to be OpenClipy. The v1.0.0 gates are listed on the
[release-status page](docs/release-notes.html).

### Build an unsigned local DMG

With the Xcode Command Line Tools installed, this produces an ad-hoc-signed,
**non-notarized Intel** build for local testing:

```bash
git clone https://github.com/mashrafulislam2003/OpenClipy.git
cd OpenClipy
./scripts/package.sh --unsigned
```

The disk image is written to `build/dist/`. Mount it and drag `OpenClipy.app` to
`Applications`. Gatekeeper blocks a normal double-click because the build is not
signed with a Developer ID and not notarized. For a build you produced yourself,
use Finder → right-click **Open**, or remove quarantine only from that app:

```bash
xattr -dr com.apple.quarantine /Applications/OpenClipy.app
```

Do not disable Gatekeeper system-wide. See
[`docs/Installation.md`](docs/Installation.md) for details.

### Build with Xcode

```bash
./scripts/build.sh --configuration Release
./scripts/test.sh
```

The project targets macOS 10.13 and is Intel-only. CI is configured for
`macos-15-intel` with Xcode 16.4, but those workflows have not been executed in
this environment.

## First launch and shortcuts

OpenClipy is a menu-bar agent (`LSUIElement`) with no Dock icon. Launch it and use
the “OC” status item to open the manager, settings or quit.

| Action | Shortcut |
|---|---|
| Show quick popup | `⌃V` |
| Show full manager | `⌥⌘M` |
| Move selection | `↑` `↓` `Page Up` `Page Down` `Home` `End` |
| Paste into previous app | `↩` / `⌥↩` / `⌘V` (Accessibility required) |
| Copy selected item | `⌘C` |
| Search | `⌘F` |
| Pin / unpin | `⌘P` |
| Open Library from popup | `⌘O` |
| Delete | `⌘⌫` |
| Close popup | `Esc` |

Shortcuts are editable in **Settings → Keyboard Shortcuts**. Settings panes also
cover General, Appearance, Clipboard History, Privacy & Security and read-only
Advanced diagnostics. A standard application menu provides Settings (`⌘,`) and
standard text-editing shortcuts.

## Where data lives

```text
~/Library/Application Support/org.openclipy.OpenClipy/
├── OpenClipy.sqlite
├── Attachments/
├── Thumbnails/
└── Exports/
```

- Deleting an entry removes its row and any attachments no longer referenced by
  another entry. Clear History removes all entries and attachment files.
- Deletion is logical, not a secure-erase guarantee.
- Database encryption is not implemented, so backups and snapshots may contain
  clipboard history in plaintext.
- The app has no cloud copy.

Details: [`docs/PRIVACY.md`](docs/PRIVACY.md).

## Development

```bash
./scripts/check-compatibility.sh   # 10.13 target, banned APIs, type-check
./scripts/build.sh                 # xcodebuild (requires Xcode)
./scripts/test.sh                  # XCTest (requires Xcode)
./scripts/package.sh --unsigned    # local unsigned DMG
```

- XCTest requires Xcode and has not been executed here. The local QA, privacy and
  performance harnesses pass; results are in
  [`docs/QA_REPORT.md`](docs/QA_REPORT.md).
- CI workflows are configured but unrun. No green-CI badge is shown because there
  is no executed CI result.
- The Xcode project is hand-maintained; `plutil -lint` and the compatibility
  script are required checks after project-file changes.

## Project structure

```text
OpenClipy/
├── .github/                    Workflows and community templates
├── OpenClipy.xcodeproj/        Xcode project and shared scheme
├── OpenClipy/                  Application sources
│   ├── App/                    Entry point, coordinator, menu bar, environment
│   ├── Clipboard/              Pasteboard adapters, monitoring, processing, paste
│   ├── History/                Capture pipeline, history service, retention
│   ├── Organization/           Categories, collections, tags, pins
│   ├── Search/                 Matcher, filters, search service
│   ├── Storage/                SQLite, migrations, attachments, maintenance
│   ├── Hotkeys/                Carbon global shortcuts and recorder
│   ├── UI/                     Popup, Manager, Settings, shared components
│   ├── Support/                Logging, preferences, settings, errors
│   └── Resources/              Info.plist
├── OpenClipyTests/             Unit and integration test sources
├── docs/                       Architecture, design, guides, decisions, images
├── scripts/                    Build, test, compatibility and packaging scripts
└── ...                         Community and configuration files
```

## Documentation

| Document | Contents |
|---|---|
| [`docs/Architecture.md`](docs/Architecture.md) | System design and implementation records |
| [`docs/Design.md`](docs/Design.md) | UI design specification and states |
| [`docs/Development.md`](docs/Development.md) | Toolchain, build settings, workflow |
| [`docs/Installation.md`](docs/Installation.md) | Install, uninstall, data locations |
| [`docs/Troubleshooting.md`](docs/Troubleshooting.md) | Packaging, Gatekeeper, CI and build issues |
| [`docs/PRIVACY.md`](docs/PRIVACY.md) | Storage, permissions, exclusions, residual risks |
| [`docs/QA_REPORT.md`](docs/QA_REPORT.md) | Executed checks, fixes and gaps |
| [`docs/PERFORMANCE_REPORT.md`](docs/PERFORMANCE_REPORT.md) | Local benchmark results and method |
| [`docs/COMPATIBILITY_MATRIX.md`](docs/COMPATIBILITY_MATRIX.md) | Platform/API verification status |
| [`docs/SECURITY_AUDIT.md`](docs/SECURITY_AUDIT.md) | Repository and release security review |
| [`docs/Release.md`](docs/Release.md) | Signing, notarization, DMG and release checklist |
| [`docs/MAINTENANCE.md`](docs/MAINTENANCE.md) | Triage, reviews, support and release cadence |
| [`docs/Roadmap.md`](docs/Roadmap.md) | Planned phases and current status |
| [`docs/decisions/`](docs/decisions/) | Numbered architecture/product decisions |
| [`docs/index.html`](docs/index.html) | Draft landing page |
| [`docs/release-notes.html`](docs/release-notes.html) | Release-status page |
| [`CHANGELOG.md`](CHANGELOG.md) | Change history |

## Contributing

Contributions are welcome under the MIT License. Read
[`CONTRIBUTING.md`](CONTRIBUTING.md), follow the
[`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md), and use the bug/feature templates in
[`.github/ISSUE_TEMPLATE/`](.github/ISSUE_TEMPLATE/). Security reports must use
the private channel in [`SECURITY.md`](SECURITY.md).

Engineering rules: AppKit-first, macOS 10.13-compatible APIs, no unnecessary
dependencies, local-only data, no clipboard payloads in logs, and no silent
product decisions.

## License

OpenClipy is released under the [MIT License](LICENSE).

Copyright © 2026 Md. Ashraful Islam.

## Acknowledgements

- Apple’s AppKit, `NSPasteboard`, Carbon hot-key, ImageIO and SQLite documentation.
- [Contributor Covenant](https://www.contributor-covenant.org/) for the code of conduct.
- [Keep a Changelog](https://keepachangelog.com/) and
  [Semantic Versioning](https://semver.org/).
