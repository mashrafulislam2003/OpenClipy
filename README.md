# OpenClipy

**A fast, local-first clipboard manager for macOS, built with native AppKit.**

OpenClipy keeps a searchable clipboard history on your Mac. Open a compact popup
with a global shortcut to reuse something you just copied, or open the full
manager to search, organize, pin and clean up your history.

There is no account, no sync and no network code. Clipboard data stays in local
storage.

> **Status: pre-release (0.1.0).** The application is implemented and exercised on
> macOS 13.7.8 on Intel. **No signed or notarized public build exists.** The
> macOS 10.13 target is configured but has **not** been validated on 10.13
> hardware or a VM. The current build is Intel-only (`x86_64`); Apple Silicon is
> not a supported target yet. See [Requirements](#requirements) and
> [Compatibility](#compatibility).

## Screenshots

| Quick popup | Full manager |
|---|---|
| ![Quick popup](docs/images/popup.png) | ![Clipboard manager](docs/images/manager.png) |

| Grid view | Settings |
|---|---|
| ![Grid view](docs/images/manager-grid.png) | ![Settings](docs/images/settings.png) |

Dark appearance is supported through standard AppKit semantic colors. Screenshots
use synthetic sample data.

## Features

### Capture

- Plain text, rich text (RTF), HTML, URLs, images, files/folders and colors.
- Multiple pasteboard representations stored for a single entry.
- Deduplication with predictable newest-first ordering.
- Images and large binary representations stored as content-addressed attachments.
- Default history limit of 500 items and 7-day retention; pinned items are exempt
  and do not count toward the limit.

### Access

- **Quick Popup** (`⌥⌘V`) with search, two-line preview, image/color previews and
  keyboard-first navigation.
- **Full Manager** (`⌥⌘M`) with list and grid modes, sidebar categories,
  collections, tags, multi-select bulk actions and a detail preview pane.
- Restore to the clipboard by default; optional **Paste into Previous App** with
  `⌥↩` requires Accessibility permission and is only performed on explicit action.
- Pause/resume monitoring from the menu bar or Settings.

### Search and organization

- Instant search with exact, prefix, word-boundary, substring and subsequence-fuzzy
  ranking.
- Filters for content type, date range, application, category, collection and tag.
- Automatic content categories with manual re-categorization.
- Pinned items, named collections and custom tags.
- Text editing, code language detection, color utilities and local quick actions.

### Privacy

- Concealed/transient/auto-generated pasteboard types are always ignored.
- Best-effort secret filtering (private keys, cloud keys, password assignments,
  bearer/provider tokens, JWTs, high-entropy tokens) — heuristic, not a guarantee.
- Application and content-type exclusions.
- Owner-only storage permissions: `0700` directories, `0600` database and
  attachments; no payload logging.
- No analytics, telemetry, sync or outbound network requests.

OCR, code-aware search, cloud sync, accounts and automatic uploads are **not**
implemented.

## Requirements

| Requirement | Detail |
|---|---|
| macOS | Deployment target 10.13; **tested only on macOS 13.7.8** |
| Architecture | Intel `x86_64`; Apple Silicon not supported by the current build |
| Build tools | Xcode 16.4 or older to target 10.13; the command-line toolchain can type-check but does not produce the Xcode app build |
| Permissions | Accessibility only if you use automatic paste |

Compatibility is a target, not a validated claim. See
[`docs/COMPATIBILITY_MATRIX.md`](docs/COMPATIBILITY_MATRIX.md) §8.

## Installation

### No public download yet

No signed, notarized or published build exists. Do not trust third-party
downloads claiming to be OpenClipy.

### Build an unsigned local DMG

On a Mac with the Command Line Tools installed, this produces an ad-hoc-signed,
**non-notarized** Intel build for local testing:

```bash
git clone https://github.com/mashrafulislam2003/OpenClipy.git
cd OpenClipy
./scripts/package.sh --unsigned
```

The disk image is written to `build/dist/`. Mount it and drag `OpenClipy.app` to
`Applications`. Because the build is not signed with a Developer ID and not
notarized, Gatekeeper will block a normal double-click; use Finder’s
**Open** context-menu action, or clear the quarantine attribute yourself:

```bash
xattr -dr com.apple.quarantine /Applications/OpenClipy.app
```

Only do this for a build you produced or verified yourself. See
[`docs/Installation.md`](docs/Installation.md) for details.

### Build with Xcode

```bash
# With Xcode selected, this builds the shared OpenClipy scheme.
./scripts/build.sh --configuration Release

# Build and run the XCTest suites.
./scripts/test.sh
```

The project targets macOS 10.13 and is Intel-only. Xcode 16.4 is the newest
release that can still target 10.13; CI is configured for `macos-15-intel` with
Xcode 16.4 but those workflows have not been run in this environment.

## Usage

OpenClipy runs as a menu-bar agent (`LSUIElement`), with no Dock icon.

| Action | Shortcut |
|---|---|
| Show quick popup | `⌥⌘V` |
| Show full manager | `⌥⌘M` |
| Move selection | `↑` `↓` `Page Up` `Page Down` `Home` `End` |
| Copy selected item | `↩` |
| Paste into previous app | `⌥↩` (Accessibility required) |
| Search | `⌘F` |
| Pin/unpin | `⌘P` |
| Delete | `⌘⌫` |
| Close popup | `Esc` |

Shortcuts can be changed in Settings → Shortcuts. Settings also cover monitoring,
history limits, exclusions, popup behavior and secret filtering.

## Where data lives

```text
~/Library/Application Support/org.openclipy.OpenClipy/
├── OpenClipy.sqlite
├── Attachments/
├── Thumbnails/
└── Exports/
```

Deleting an entry removes its database row and any attachments no longer
referenced by another entry. Clear History removes all entries and attachment
files. Deletion is logical, not a secure-erase guarantee. Database encryption is
not implemented, so backups and snapshots may contain clipboard history in
plaintext.

Details: [`docs/PRIVACY.md`](docs/PRIVACY.md).

## Development

```bash
./scripts/check-compatibility.sh   # 10.13 target, banned APIs, type-check
./scripts/build.sh                 # xcodebuild (requires Xcode)
./scripts/test.sh                  # XCTest (requires Xcode)
./scripts/package.sh --unsigned    # local unsigned DMG
```

- **Architecture:** [`docs/Architecture.md`](docs/Architecture.md)
- **Design:** [`docs/Design.md`](docs/Design.md)
- **Development setup:** [`docs/Development.md`](docs/Development.md)
- **Troubleshooting:** [`docs/Troubleshooting.md`](docs/Troubleshooting.md)
- **QA results:** [`docs/QA_REPORT.md`](docs/QA_REPORT.md)
- **Security audit:** [`docs/SECURITY_AUDIT.md`](docs/SECURITY_AUDIT.md)
- **Release process:** [`docs/Release.md`](docs/Release.md)
- **Maintenance strategy:** [`docs/MAINTENANCE.md`](docs/MAINTENANCE.md)
- **Landing page draft:** [`docs/index.html`](docs/index.html)
- **Release status page:** [`docs/release-notes.html`](docs/release-notes.html)
- **Decisions:** [`docs/decisions/`](docs/decisions/)

The local QA harness, privacy harness and performance harness pass, but XCTest
has not been executed here because Xcode is absent. VoiceOver and macOS 10.13
runtime testing are still outstanding; see the QA report for the exact gaps.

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

## Contributing

See [`CONTRIBUTING.md`](CONTRIBUTING.md), [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md)
and the pull-request template. Bug and feature templates are available under
[`.github/ISSUE_TEMPLATE/`](.github/ISSUE_TEMPLATE/).

Engineering rules: AppKit-first, macOS 10.13-compatible APIs, no unnecessary
dependencies, local-only data, no clipboard payloads in logs, and no silent
product decisions.

## License

OpenClipy is released under the [MIT License](LICENSE).

## Acknowledgements

- Apple’s AppKit, `NSPasteboard`, Carbon hot-key and SQLite documentation.
- [Contributor Covenant](https://www.contributor-covenant.org/) for the code of conduct.
- [Keep a Changelog](https://keepachangelog.com/) and
  [Semantic Versioning](https://semver.org/).
