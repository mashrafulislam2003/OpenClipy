# Troubleshooting

Problems are grouped by area. Each entry states whether it is **verified** (the
repository behaves this way today) or **expected** (anticipated but untested).

## Building and scripts

### `error: xcodebuild is not available` — verified

`scripts/build.sh` and `scripts/test.sh` exit with code `6`. Xcode is not installed
on the current development machine (Command Line Tools only), so the Xcode project
cannot be built or tested locally. Install Xcode and select it:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
xcodebuild -version
```

On Ventura 13.7 the newest installable release is Xcode 15.2; CI uses Xcode 16.4 on
`macos-15-intel`. See `docs/Development.md`.

### `error: no Xcode project or workspace found` — expected

Exit code `2`. The project (`OpenClipy.xcodeproj`) is committed, so this only
appears if the checkout is incomplete or `PROJECT_PATH` points somewhere invalid.

### `xcodebuild: error: ... requires Xcode, but active developer directory ... is a command line tools instance` — verified

Xcode is installed but not selected:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

### `zsh: permission denied: ./scripts/build.sh` — expected

The executable bit was lost (for example, after copying files outside Git):

```bash
chmod +x scripts/build.sh scripts/test.sh
```

Git records the mode, so a fresh clone should not need this.

### `Multiple projects found` / `Multiple workspaces found` — expected

The scripts refuse to guess when more than one container exists. Point at one
explicitly:

```bash
PROJECT_PATH=OpenClipy.xcodeproj ./scripts/build.sh
```

### `no scheme could be detected` — expected

Schemes must be **shared** to be visible on the command line. In Xcode:
*Product → Scheme → Manage Schemes…* → check *Shared* for the scheme.

### `no shared scheme with a configured Test action` — expected

The test target exists but no scheme runs it. Edit the scheme's *Test* action,
add the test target, enable *Shared*, commit the `.xcscheme` file.

## Toolchain and macOS 10.13

### `The macOS deployment target 'MACOSX_DEPLOYMENT_TARGET' is set to 10.13, but the range of supported deployment target versions is …` — expected

The installed Xcode/SDK no longer supports 10.13. Options:

- Use an older Xcode that still supports it (Apple's minimum deployment target
  has increased over time).
- Keep a second Xcode installed and select it with `xcode-select -s`.
- Document the chosen toolchain and record the decision in `docs/decisions/`.

Do not raise the deployment target to satisfy the compiler — that silently drops
a confirmed product requirement. Raise it only with explicit product-owner
approval.

### `building for macOS-arm64 but attempting to link with file built for macOS-x86_64` — expected

Architecture mismatch. A 10.13 deployment target cannot produce arm64 slices
(macOS 11 is the arm64 floor). Build the correct slice:

```bash
./scripts/build.sh --destination 'platform=macOS,arch=x86_64'
```

CI uses `macos-15-intel` with Xcode 16.4 for this reason. Validate the pin when
the workflows first run.

### `The operation couldn't be completed. Unable to locate a Java Runtime` — expected

Unrelated to OpenClipy; usually an Xcode build script or third-party tool. Ignore
unless the build actually fails because of it.

## Code signing

### `No signing certificate "Mac Development" found` / `Signing for "OpenClipy" requires a development team` — expected

`scripts/build.sh` keeps the app code-signed with an ad-hoc identity (`-`) by
default, which needs no certificate and is enough to hold a macOS Accessibility
grant for that exact binary. `scripts/test.sh` still passes
`CODE_SIGNING_ALLOWED=NO` for the test host. If you build in Xcode or archive
manually, configure a development team or use ad-hoc signing. The local DMG path
uses an ad-hoc signature; Developer ID signing and notarization are documented in
`docs/Release.md` and require credentials that are not in this repository.

Ad-hoc signatures change their code hash on every rebuild, so macOS may require
Accessibility to be re-granted after replacing the app. Install the built app to
`/Applications/OpenClipy.app` and grant access to that copy; avoid running a
second, differently-signed copy (for example from `build/DerivedData`) if a grant
already exists.

## SwiftLint

### `swiftlint: command not found` — expected

SwiftLint is optional. Linting is not required to build. Install it if you want
local lint feedback; nothing in the build depends on it.

### SwiftLint fails on a new Xcode version or with sourcekit errors

SwiftLint's bundled Swift parser can lag behind Xcode. Update SwiftLint, or run
lint on the supported toolchain only. If a rule is genuinely obstructive, propose
the change in `.swiftlint.yml` with a comment explaining why — do not delete
rules silently.

## CI / GitHub Actions

### Workflow is green but nothing was built — verified (by design)

`build.yml` and `tests.yml` emit a skip notice and a job summary when no Xcode
project or test target exists. Green means "nothing to do", not "the app builds".
Read the job summary.

### `macos-15-intel` runner unavailable or Xcode 16.4 missing — expected

Workflows select Xcode 16.4 on the Intel runner so the 10.13 target remains
available. If GitHub retires that image or changes preinstalled Xcode versions,
update `runs-on` and the `xcode-select` path together, then re-validate the
deployment target. See `docs/Development.md` and TDR-013.

### Deployment-target check fails with "no MACOSX_DEPLOYMENT_TARGET found"

The setting is missing from both `project.pbxproj` and any `.xcconfig`. Set it to
`10.13` at project level, commit, and re-run.

## Packaging and Gatekeeper

### `OpenClipy.app is damaged and can’t be opened` or “cannot be opened because the developer cannot be verified” — verified for the unsigned build

The local package is ad-hoc signed and **not notarized**, so Gatekeeper blocks it.
Use Finder → right-click **Open** for a build you produced, or remove quarantine
only from that specific app:

```bash
xattr -dr com.apple.quarantine /Applications/OpenClipy.app
```

Do not disable Gatekeeper system-wide. A future Developer ID-signed and
notarized release should open normally; see `docs/Release.md`.

### `scripts/package.sh` fails with “required tool missing” — expected

The script needs Command Line Tools (`xcrun`, `codesign`, `hdiutil`, `plutil`,
`ditto`, `shasum`). Install/select the tools and re-run.

### `Embedded Swift runtime libraries: 0` — expected on unusual toolchains

The script could not find the toolchain’s Swift runtime directory and the app
will rely on the host OS. Treat that artifact as machine-specific; do not
distribute it.

### `spctl` rejects the package — expected

`spctl` acceptance requires a Developer ID signature and notarization. The local
verification artifact intentionally fails this check.

## Clipboard behavior

### Nothing appears in history

Check, in order: monitoring is enabled and not paused; the app has been granted
any required permission; the pasteboard change was not filtered as an app
exclusion; the content type is supported. Do not paste real secrets while
debugging.

### An item cannot be restored with full fidelity

Clipboard fidelity depends on the source application. Proprietary or transient
pasteboard types may not be restorable. Preserve original type identifiers when
possible and report the specific app and content type.

### Files show as references, not contents

Copying files places file references on the pasteboard in some apps; OpenClipy
intends to store references, not file contents. See
`docs/Architecture.md` §5.4.

### Tests behave differently in CI

AppKit/pasteboard tests can depend on a logged-in GUI session. Isolate such tests
from CI or gate them behind an explicit environment check rather than retrying
until they pass.

## Reporting a problem

Use the issue templates and include macOS version, hardware architecture, Xcode
version and the exact command output. Redact personal paths and **never** include
clipboard contents, database files or credentials.

Security issues go to [`../SECURITY.md`](../SECURITY.md) instead.
