# Installation

> **There is no installable build of OpenClipy yet.** No release has been
> published, no signed build exists and no package manager formula is planned or
> approved. Nothing on this page lets you use OpenClipy as an application today.

This document records requirements and the intended installation paths so that
expectations are explicit. It will be updated when a real build exists.

## Requirements (target, not yet validated)

| Requirement | Detail | Status |
|---|---|---|
| Operating system | macOS 10.13 High Sierra or later | Engineering target; **not validated** |
| Architecture | Intel Macs (primary goal), Apple Silicon | Not validated |
| Xcode (build from source) | A toolchain that can still target macOS 10.13 | **Undetermined** |
| Disk space | Not yet specified | Pending |
| Permissions | Accessibility is only needed for optional automatic paste | Design intent |

Installing OpenClipy will not require an account, a subscription or a network
connection. The application is designed to work entirely offline.

## Current status: build from source (incomplete)

The repository contains an Xcode project with a menu-bar application scaffold, but
**no clipboard functionality and no released build**. Building from source requires
Xcode; the current development machine has Command Line Tools only, so the Xcode
build has not yet been verified locally.

```bash
git clone <this repository>
cd OpenClipy
./scripts/build.sh
```

Expected result without Xcode installed:

```
error: xcodebuild is not available.
```

With Xcode installed (15.2+ locally, 16.4 on CI), the script detects the shared
scheme and builds into `build/DerivedData`.

## Planned installation methods

None of these are approved or scheduled. They are listed only to be explicit about
what does not exist yet:

- **Direct download of a signed and notarized app bundle.** Requires signing
  identity, notarization and a distribution decision (all pending).
- **Homebrew cask.** Not planned, not created, no formula exists.
- **Mac App Store.** Not evaluated; sandboxing and clipboard-monitoring access
  would need review.
- **Automatic updates.** Update mechanism is undecided.

Do not trust any third-party download claiming to be OpenClipy. When official
builds exist, this file and the README will be updated.

## Where OpenClipy will store data

Planned location, resolved through Foundation's application-support API rather
than a hard-coded path:

```text
~/Library/Application Support/OpenClipy/
├── OpenClipy.sqlite
├── Attachments/
├── Thumbnails/
└── Exports/
```

What this means once the app exists:

- Clipboard history never leaves the Mac.
- Database encryption is **not** implemented or promised. Backups of that folder
  may contain clipboard contents, including sensitive text.
- Deleting the folder removes local history. There is no cloud copy to restore.
- Export/import and backup behavior are undecided.

## Uninstalling

No uninstaller exists. When a build exists, removing the app bundle and the
application-support folder above will remove OpenClipy and its data. This section
will be revised once storage behavior is implemented and tested.

## Verifying what you downloaded

No checksums or signatures are published because no build exists. Ignore any
website or file that publishes such values today.

## Related documents

- [`Architecture.md`](Architecture.md) — storage, compatibility and privacy design.
- [`Development.md`](Development.md) — building from source.
- [`Troubleshooting.md`](Troubleshooting.md) — common problems.
- [`../SECURITY.md`](../SECURITY.md) — reporting vulnerabilities.
