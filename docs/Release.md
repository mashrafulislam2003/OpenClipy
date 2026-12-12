# Release and packaging

This document separates the **local verification artifact** that can be built in
this environment from the **signed, notarized distribution** that requires an
Apple Developer ID.

## Status

| Item | Status |
|---|---|
| Unsigned/ad-hoc Intel DMG | Built and launch-verified locally (macOS 13.7.8) |
| Developer ID signed app | **Not produced** — no certificate available |
| Notarized app/DMG | **Not produced** — no credentials available |
| Public downloadable release | **Not published** |
| Clean-machine and macOS 10.13 install test | **Not performed** |
| Homebrew / Mac App Store | Not planned or evaluated |

Do not present the unsigned artifact as an official release.

## Versioning and bundle metadata

- `CFBundleShortVersionString` (`0.1.0`) and `CFBundleVersion` (`1`) live in
  [`OpenClipy/Resources/Info.plist`](../OpenClipy/Resources/Info.plist).
- The Xcode target settings mirror them via `MARKETING_VERSION` and
  `CURRENT_PROJECT_VERSION`. Keep both in sync.
- Changes are recorded in [`CHANGELOG.md`](../CHANGELOG.md).
- Release tags use `vMAJOR.MINOR.PATCH` (for example `v0.1.0`).
- Bundle identifier: `org.openclipy.OpenClipy`.
- Minimum system version: `10.13`; current artifact architecture: `x86_64` only.
- `LSUIElement` is `YES` (menu-bar agent, no Dock icon).
- MIT License and copyright are set in `NSHumanReadableCopyright`.

Do not bump versions, create tags or publish releases without owner approval.

## Local unsigned artifact

Produces an ad-hoc-signed app with the Swift runtime embedded and a compressed
DMG, then mounts it, copies the app out, verifies the signature and launches it:

```bash
./scripts/package.sh --unsigned --clean
```

Output:

```text
build/dist/OpenClipy-0.1.0-unsigned.dmg
```

The script prints size and SHA-256. A rebuild produces a different checksum.
This artifact is **not** signed with a Developer ID and is **not** notarized;
Gatekeeper blocks it on other Macs. Treat it as a local verification build only.
It has only been launched on macOS 13.7.8 Intel, not on macOS 10.13.

## Prerequisites for a signed release

1. Apple Developer Program membership.
2. A **Developer ID Application** certificate installed in a keychain.
3. Xcode 16.4 (the newest release that can still target macOS 10.13) selected via
   `xcode-select`.
4. An app-specific password or App Store Connect API key for notarization.
5. macOS 10.13 Intel hardware or a VM for the compatibility matrix.

Never commit certificates (`.p12`), private keys, provisioning profiles,
keychain passwords or notarization credentials.

## Signed build

Archive with a Developer ID identity. Replace `TEAMID` and the identity name with
your own values:

```bash
xcodebuild \
  -project OpenClipy.xcodeproj \
  -scheme OpenClipy \
  -configuration Release \
  -archivePath build/OpenClipy.xcarchive \
  -destination 'platform=macOS,arch=x86_64' \
  DEVELOPMENT_TEAM=TEAMID \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)' \
  OTHER_CODE_SIGN_FLAGS='--timestamp' \
  archive
```

Export using the template in
[`scripts/ExportOptions.plist.example`](../scripts/ExportOptions.plist.example).
Copy it outside the repository, replace `TEAMID`, then:

```bash
xcodebuild -exportArchive \
  -archivePath build/OpenClipy.xcarchive \
  -exportPath build/export \
  -exportOptionsPlist /path/to/ExportOptions.plist
```

The exported app is at `build/export/OpenClipy.app`.

### Verify the signature

```bash
codesign --verify --deep --strict --verbose=2 build/export/OpenClipy.app
codesign -dvvv build/export/OpenClipy.app
spctl --assess --type execute --verbose=4 build/export/OpenClipy.app
```

`spctl` should report `accepted` and `source=Notarized Developer ID` only after
notarization and stapling.

## Notarization

Store credentials once in the keychain (this prompt writes to your login
keychain, not the repository):

```bash
xcrun notarytool store-credentials openclipy-notary \
  --apple-id "you@example.com" \
  --team-id TEAMID \
  --password "app-specific-password"
```

Submit the zipped app:

```bash
ditto -c -k --keepParent build/export/OpenClipy.app build/OpenClipy.zip
xcrun notarytool submit build/OpenClipy.zip \
  --keychain-profile openclipy-notary \
  --wait
xcrun stapler staple build/export/OpenClipy.app
xcrun stapler validate build/export/OpenClipy.app
```

For a DMG, sign the disk image and notarize it as well:

```bash
codesign --force --sign 'Developer ID Application: Your Name (TEAMID)' \
  --timestamp build/dist/OpenClipy-0.1.0.dmg
xcrun notarytool submit build/dist/OpenClipy-0.1.0.dmg \
  --keychain-profile openclipy-notary \
  --wait
xcrun stapler staple build/dist/OpenClipy-0.1.0.dmg
xcrun stapler validate build/dist/OpenClipy-0.1.0.dmg
```

Notarization requirements change over time. Verify against Apple’s current
documentation before a release; this repository does not pin or guarantee a
notarization toolchain version.

## CI signing secrets

A signed CI workflow is **not configured** because no certificate exists. If one
is added later, use encrypted repository secrets; example names:

| Secret | Purpose |
|---|---|
| `DEVELOPER_ID_APPLICATION` | Base64-encoded Developer ID `.p12` |
| `DEVELOPER_ID_PASSWORD` | Password for the `.p12` |
| `KEYCHAIN_PASSWORD` | Temporary keychain password |
| `APPLE_ID` | Notarization Apple ID |
| `APPLE_TEAM_ID` | Developer team identifier |
| `APPLE_APP_PASSWORD` | App-specific password, or App Store Connect API key fields |

Import the certificate into a temporary keychain, build, notarize, staple, and
delete the keychain in an `always()` cleanup step. Never echo secrets or upload
the certificate as an artifact.

## Release checklist

- [ ] Version/build bumped in Info.plist and Xcode settings; CHANGELOG updated.
- [ ] `./scripts/check-compatibility.sh` passes.
- [ ] `xcodebuild` Release build, XCTest and packaging pass.
- [ ] QA report updated; no open critical bugs.
- [ ] Disk image signed, notarized and stapled; `codesign`, `spctl` and `stapler`
      validations pass.
- [ ] DMG mounted on a clean Mac, app copied to `/Applications`, first launch
      succeeds and Gatekeeper accepts it.
- [ ] Checksums published alongside the download.
- [ ] macOS 10.13 and Intel matrix completed (or the release notes state exactly
      what was not tested).
- [ ] Privacy behavior verified: monitoring pause, exclusions, permissions,
      no network activity, no payload logging.
- [ ] Release notes do not claim untested compatibility.
- [ ] Owner explicitly approves publishing.

## Installation verification performed here

The unsigned artifact was verified by the packaging script:

- app bundle built as `x86_64` with minimum macOS 10.13 metadata;
- 14 Swift runtime libraries embedded;
- ad-hoc signature verified with `codesign --verify --deep --strict`;
- DMG mounted read-only, app copied out, signature re-verified and app launched
  for two seconds without exiting.

`spctl` rejected it, as expected for a non-notarized build. No signed or
notarized build has been produced or tested.

See [`Installation.md`](Installation.md) for end-user installation steps and
[`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md) §8 for compatibility status.
