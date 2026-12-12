# Installation

> **There is no public signed release yet.** The repository can produce an
> unsigned, ad-hoc-signed Intel build for local verification. That artifact is
> not notarized, Gatekeeper blocks it on other Macs, and it has only been tested
> on macOS 13.7.8 Intel. macOS 10.13 support remains unvalidated.

## Requirements

| Requirement | Detail | Status |
|---|---|---|
| macOS | 10.13 deployment target | **Not validated on 10.13** |
| Tested OS | macOS 13.7.8 (Ventura), Intel | Verified locally |
| Architecture | Intel `x86_64` | Current artifact |
| Apple Silicon | Not supported by the current build | — |
| Permissions | Accessibility only for optional “Paste into Previous App” | Optional |
| Network | Not required | No network code |

## Option 1 — Build an unsigned local DMG

Requires the Xcode Command Line Tools (not the full Xcode app):

```bash
git clone https://github.com/mashrafulislam2003/OpenClipy.git
cd OpenClipy
./scripts/package.sh --unsigned
```

The script builds the app, embeds the Swift runtime, ad-hoc signs it, creates
`build/dist/OpenClipy-0.1.0-unsigned.dmg`, mounts the image, copies the app out,
re-verifies the signature and launches it once.

Install:

1. Double-click the DMG.
2. Drag `OpenClipy.app` to `Applications`.
3. Because the build is not signed with a Developer ID and not notarized,
   Gatekeeper blocks a normal double-click. Use Finder → right-click **Open**, or
   remove the quarantine attribute for this locally built app:

   ```bash
   xattr -dr com.apple.quarantine /Applications/OpenClipy.app
   ```

4. Launch OpenClipy. It appears in the menu bar (no Dock icon).

Only clear quarantine on an artifact you built or independently verified. Do not
disable Gatekeeper system-wide.

## Option 2 — Build with Xcode

Requires Xcode 16.4 or older (10.13 target support) and Command Line Tools:

```bash
./scripts/build.sh --configuration Release
./scripts/test.sh
```

Open `OpenClipy.xcodeproj` in Xcode to run from the IDE. The app is a menu-bar
agent (`LSUIElement`); access the manager and settings from the “OC” status item.

## First launch

- The app starts monitoring the clipboard and appears in the menu bar.
- Open the quick popup with `⌥⌘V` or the manager with `⌥⌘M`.
- Restoring an item writes it to the clipboard. “Paste into Previous App”
  (`⌥↩`) prompts for Accessibility permission and is only performed on explicit
  user action.
- Pause monitoring from the menu bar or Settings → General.

No account, sign-in or network connection is required.

## Where data is stored

The bundle identifier is `org.openclipy.OpenClipy`:

```text
~/Library/Application Support/org.openclipy.OpenClipy/
├── OpenClipy.sqlite
├── Attachments/
├── Thumbnails/
└── Exports/
```

- Storage is local; there is no cloud copy.
- Directories use `0700` permissions; the database and attachments use `0600`.
- Database encryption is **not** implemented. Backups and snapshots may contain
  clipboard history in plaintext.
- Deleting the folder removes local history and settings-independent data. The
  app also supports deleting entries and clearing history in the UI.

## Uninstalling

1. Quit OpenClipy from the menu bar.
2. Remove `/Applications/OpenClipy.app`.
3. Remove `~/Library/Application Support/org.openclipy.OpenClipy/`.
4. Remove the app’s preferences domain if desired:

   ```bash
   defaults delete org.openclipy.OpenClipy
   ```

There is no uninstaller.

## Verifying downloads

No public build exists, so no official checksums are published. For a locally
built artifact, use the SHA-256 printed by `scripts/package.sh` and verify:

```bash
shasum -a 256 build/dist/OpenClipy-0.1.0-unsigned.dmg
codesign --verify --deep --strict /Applications/OpenClipy.app
```

A signed, notarized artifact would additionally pass:

```bash
spctl --assess --type execute --verbose=4 /Applications/OpenClipy.app
```

The unsigned build is expected to fail `spctl`.

## Troubleshooting installation

See [`Troubleshooting.md`](Troubleshooting.md), particularly the Gatekeeper,
packaging and first-launch entries.

## Related

- [`Release.md`](Release.md) — signing, notarization and release checklist.
- [`PRIVACY.md`](PRIVACY.md) — stored data and privacy controls.
- [`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md) — what is and is not tested.
