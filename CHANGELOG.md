# Changelog

All notable changes to OpenClipy are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
No public release has been published yet; version labels below describe the
pre-release state, not published downloads.

## [Unreleased]

### Added

- Native AppKit menu-bar application with Quick Popup (`⌥⌘V`) and Full Manager
  (`⌥⌘M`).
- Clipboard capture for plain text, RTF, HTML, URLs, images, files/folders and
  colors, including multiple representations and deduplication.
- SQLite history with migrations, content-addressed attachments, a 500-item
  default cap, 7-day retention and pinned-item exemptions.
- Instant/fuzzy search with content-type, date, application, category,
  collection and tag filters.
- Automatic categories, pins, collections and tags.
- Clipboard restoration, explicit Accessibility-gated paste into the previous
  app, text editing, code-language detection, color utilities and quick actions.
- Settings window for monitoring, history, exclusions, popup behavior and
  customizable global shortcuts.
- Privacy controls: concealed/transient type ignoring, application and
  content-type exclusions, best-effort secret filtering, pause/resume, owner-only
  storage permissions and payload-free logging.
- Accessibility labels/identifiers, keyboard navigation and programmatic
  accessibility checks.
- Documentation: README with screenshots, installation, development,
  troubleshooting, privacy, QA, compatibility, security audit and release guides.
- GitHub Actions workflows pinned to `macos-15-intel` with Xcode 16.4 for build,
  test and unsigned packaging.
- Packaging script that builds an ad-hoc-signed Intel DMG with the Swift runtime
  embedded and verifies installation/launch locally.
- Draft static landing and release-status pages under `docs/`, plus a maintenance
  and community strategy covering triage, reviews, security, releases and roadmap.
- Per-item notes, persisted image/file metadata (dimensions, folder/file kind,
  extension, size), per-item paste shortcuts, and local screenshot-folder history
  (schema v2).
- Linkhiv-style Library categories backed by real data: Screenshots, Text, Links,
  Colors, Email, Phone, Images, Videos, Snippets, Folders, Files, Shortcuts,
  Notes and Pinned.
- Drag clips out of the Library or Island into other apps, and drop files, images
  or text onto either surface to add them to history.

### Changed

- Search loads lightweight rows and hydrates only matched results.
- Retention cleanup no longer loads representations or organization rows.
- Popup previews use two lines in a compact 72 pt block.
- Manager grid cards and separators follow light/dark appearance at draw time.
- Settings exclusions show an explicit empty state.
- The Full Manager follows Linkhiv's actual Clipboard Library: a soft neutral /
  layered charcoal three-column layout with type-colored sidebar, metadata-rich
  rows, tag pills, notes, per-item shortcuts and a floating preview card.
- The Quick Popup is now a top-centered Clipboard Island: a compact horizontal
  rail of clip cards with tag/type filter pills, search, selected preview,
  keyboard navigation and an Open Library action. The surfaces remain separate.

### Fixed

- The Quick Popup no longer shows a rectangular outline or square window
  corners: the borderless window frame is clipped to the popup radius, the
  visual-effect backdrop is shaped with a rounded mask, and content/selection
  are clipped to the rounded bounds while native shadow and vibrancy remain.
- Search candidates now include collection and tag membership, so filtered
  searches can display and evaluate organization data.
- Date strings such as `2024-01-01` are no longer classified as phone numbers.
- High-entropy tokens without symbols (long mixed letter/digit strings) are
  detected by the best-effort secret filter.
- Corrected internally inconsistent unit/integration test fixtures (duplicate
  pasteboard representations, duplicate tag normalization, retention timing,
  cleanup expectations and date round-trip equality); the full suite passes.

### Security

- Added MIT License, selected by the product owner.
- Removed token-shaped test fixtures from history before publishing the
  repository; no secret-scanning bypass was used.
- Added a repository security audit and release-signing documentation; no
  certificates, keys or credentials are tracked.

### Notes

- No signed or notarized build and no public release.
- XCTest has been executed locally (310 unit + 115 integration tests passing);
  CI, macOS 10.13 and VoiceOver remain unvalidated.
- Database encryption and secure erase are not implemented.

## [0.1.0] — pre-release

Current bundle version (`CFBundleShortVersionString` 0.1.0, build 1). The unsigned
local DMG is for verification only and is not a published release.
