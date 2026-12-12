# Technical Research — OpenClipy

**Document status:** Draft v0.1 — awaiting product-owner approval
**Phase:** 02 — Technical Research & Feasibility Validation
**Date:** 2026-12-12
**Scope:** research and validation only. No application code was written and no
implementation phase is started.

Companion documents: [`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md),
[`TECH_DECISIONS.md`](TECH_DECISIONS.md),
[`TECHNICAL_RISKS.md`](TECHNICAL_RISKS.md),
[`ARCHITECTURE_RECOMMENDATION.md`](ARCHITECTURE_RECOMMENDATION.md).
Phase 01 input: [`PRD.md`](PRD.md), [`../Agents.md`](../Agents.md),
[`Architecture.md`](Architecture.md), [`Design.md`](Design.md).

## 0. Evidence levels

Every claim below carries one of these labels.

| Level | Meaning |
|---|---|
| **A — verified here** | Measured/queried on this machine during this phase |
| **B — Apple documentation** | Apple's published docs or the macOS SDK headers |
| **C — secondary source** | Vendor/project documentation or an official forum post |
| **U — unverified** | Plausible but not confirmed; requires a probe before it is relied on |

**No runtime test on macOS 10.13 has been performed.** Nothing in these documents
constitutes a compatibility claim for 10.13 or for Intel hardware beyond the
build-environment evidence listed.

## 1. Environment audit (Level A)

Measured on the development machine on 2026-12-12:

| Item | Result | Implication |
|---|---|---|
| OS | macOS 13.7.8 Ventura, build 22H730 | Not the target OS; cannot test 10.13 here |
| Architecture | `x86_64` (Intel) | Intel builds can be produced locally |
| Active developer directory | `/Library/Developer/CommandLineTools` | **Xcode is not installed** |
| `xcodebuild` | fails: requires Xcode | The project cannot be built or archived today |
| Swift | 5.8.1 (swiftlang-5.8.0.124.5) | Compiler is newer than the one needed for pinning |
| SDK | macOS 13.3 (`MacOSX.sdk`), plus 12.x/13.1 | Newer than needed, older than current |
| `sqlite3` in `PATH` | 3.50.6 at `~/Library/Android/sdk/platform-tools` | **Not** the system library; misleading for validation |
| `/usr/bin/sqlite3` | 3.39.5, with `ENABLE_FTS3`, `ENABLE_FTS4`, `ENABLE_FTS5`, WAL defaults | Valid only for macOS 13.7, not 10.13 |
| Git | 2.56.0 | Fine |

**Conclusion:** the only currently reproducible build path is CI. Local verification
requires installing Xcode; on macOS 13.7 the newest installable release is
Xcode 15.2 (Xcode 15.3+ requires Sonoma), which still supports a 10.13 deployment
target (see §3). The `sqlite3` on `PATH` shadows the system binary — future
probes must call `/usr/bin/sqlite3` explicitly.

## 2. Swift + AppKit as the core technology

**Verdict: validated with constraints. Recommended.**

- AppKit is the only native UI layer that runs on 10.13 without raising the floor.
  SwiftUI requires macOS 10.15 and Combine requires 10.15, so both are excluded
  from the baseline ([`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md)).
- Swift is ABI-stable since Swift 5, but the OS only began shipping the Swift
  runtime in macOS 10.14.4. A 10.13 deployment target therefore requires the app
  to **embed the Swift standard libraries** (Xcode's "Always Embed Swift Standard
  Libraries" is forced on for such targets). Consequence: larger app bundle and a
  runtime-embedding setting that must be verified in the built product
  (**C/U** — documented Swift ABI behaviour; verify with `otool -L` on the built
  bundle).
- Swift concurrency (`async`/`await`, actors, structured concurrency) is
  back-deployed only to **macOS 10.15+**. Apple's Swift Forums announcement states
  applications deploying to macOS 10.15 or newer can use it; a 10.13 target
  cannot (**C**). The baseline must use GCD, `OperationQueue`, notifications and
  completion handlers, matching [`Architecture.md`](Architecture.md) §12.
- Language mode: the newest compiler that can target 10.13 is Xcode 16.4 with
  Swift 6.1, which still offers Swift 5 language mode. Swift 6 strict-concurrency
  language mode is not a requirement and would fight the GCD design; use Swift 5
  mode for the baseline (**B/C**).
- AppKit APIs chosen for the UI are old enough: `NSStatusItem` (button API 10.10),
  `NSPanel` with `NSWindowStyleMaskNonactivatingPanel` (style mask 10.0, renamed
  constant 10.12), `NSSearchField`, `NSTableView`, `NSCollectionView`,
  `NSVisualEffectView` (10.10) (**B**, SDK headers).

## 3. macOS 10.13 compatibility and Intel support

### 3.1 Toolchain (Level B — Apple's own support table)

Apple publishes, per Xcode release, the macOS versions it can build for:

| Xcode | Can run on | macOS deployment targets | Swift |
|---|---|---|---|
| 14.3.1 | Ventura 13.x | **10.13–13.3** | 5.8.1 |
| 15.2 | Ventura 13.5 – Sonoma 14.x | **10.13–14.2** | 5.9 |
| 15.4 | Sonoma 14.x | **10.13–14.5** | 5.10 |
| 16.0 – 16.4 | Sonoma 14.5 – Tahoe 26.1 | **10.13–15** | 6.0 – 6.1 |
| 26.0 – 26.6 | Sequoia 15.6 – Tahoe 26.x | 11–26 | 6.2 – 6.3 |
| 27.x | Tahoe 26.6+ | 12–27 | 6.4 |

**Finding:** Xcode **16.4 is the newest release that can target macOS 10.13**.
Every Xcode 26/27 release has dropped 10.13 (minimum 11 or 12). This confirms risk
R-01 is real but *not* fatal — a supported toolchain exists today.

**Implication:** the deployment target must be pinned together with the toolchain.
Building with the newest Xcode silently raises the floor, so CI and local setup
must select Xcode 16.4 explicitly, and a check must fail the build if
`MACOSX_DEPLOYMENT_TARGET` differs from 10.13.

### 3.2 Runtime floor by feature (Level B, verified against Apple docs/SDK)

| Capability | Introduced | Usable on 10.13 |
|---|---|---|
| SwiftUI | macOS 10.15 | No |
| Combine | macOS 10.15 | No |
| Swift concurrency (back-deployed) | macOS 10.15 | No |
| `UniformTypeIdentifiers` framework (`UTType`) | macOS 11.0 | No — use legacy `kUTType*`/`UTTypeCreate…` from CoreServices |
| Vision text recognition (`VNRecognizeTextRequest`) | macOS 10.15 | No — OCR must be unavailable or gated |
| SF Symbols (`NSImage(systemSymbolName:)`) | macOS 11.0 | No — ship vector/PDF assets |
| `SMAppService` (login items) | macOS 13.0 | No — use `SMLoginItemSetEnabled` + helper bundle |
| Dark appearance (`NSAppearance.Name.darkAqua`) | macOS 10.14 | No — 10.13 is light-only |
| `NSPasteboard.PasteboardType.fileURL` / `.URL` | **macOS 10.13** | Yes, exactly at the floor |
| `NSPasteboard.PasteboardType` RTF/HTML/PNG/color | macOS 10.6 | Yes |
| `NSPasteboardItem` | macOS 10.6 | Yes |
| `AXIsProcessTrustedWithOptions` | macOS 10.9 | Yes |
| `RegisterEventHotKey` | Mac OS X 10.0 | Yes |
| `NSWorkspace.frontmostApplication` | macOS 10.7 | Yes |
| `NSStatusItem.button` | macOS 10.10 | Yes |
| `NSVisualEffectView` | macOS 10.10 | Yes |
| `NSUserNotification` | macOS 10.8 | Yes (if notifications are ever needed) |

The `fileURL`/`URL` result is load-bearing: the content types the product requires
are reachable, but only because the deployment target is exactly 10.13 or newer.
Supporting 10.12 would require fallback string/file-path handling and is out of
scope.

### 3.3 Intel / Apple Silicon

- A 10.13 deployment target can only produce **x86_64** slices; macOS 11 is the
  arm64 floor. Therefore the 10.13-compatible artifact is Intel-only by
  definition (**B**, known platform constraint).
- A universal (`arm64` + `x86_64`) build is possible only if the deployment target
  is raised to 11.0+, which conflicts with the confirmed 10.13 requirement.
  Recommended: ship x86_64 for 10.13–current (runs under Rosetta 2 on Apple
  Silicon), and treat a native arm64 slice as a separate decision once the OS
  floor changes (Q-13).
- Apple Silicon testing requires a separate machine/VM; none is available in this
  environment (**U**).

## 4. Clipboard monitoring with `NSPasteboard`

### 4.1 API facts

| Fact | Evidence |
|---|---|
| `NSPasteboard.general` is the system clipboard | B |
| `changeCount` increments on every change; reading it is cheap | B (property, no `introducedAt` — long-standing) |
| There is **no change notification / KVO / delegate** on `NSPasteboard` | B (API surface contains none) |
| `NSPasteboardItem` exposes per-type data and lazy providers | B |
| `readObjects(forClasses:options:)` returns typed objects (strings, URLs, images) | B |
| `clearContents()` returns a new change count; `writeObjects(_:)` restores items | B |
| Multiple items per copy are normal; one copy ≠ one type | B |
| Apple does not document `NSPasteboard` as thread-safe | **U** — treat as unsafe; serialize and validate |

### 4.2 Consequences

1. **Polling is mandatory.** Compare `changeCount` with the last processed value;
   never process the same count twice. A 0.5–1.0 s interval is the community norm
   (Maccy defaults to 500 ms) but must be benchmarked (**C**).
2. **Thread ownership is an open technical question.** Reading pasteboard contents
   off the main thread is common practice but undocumented. Recommended approach:
   read `changeCount` on a lightweight timer on the main thread, then perform the
   *payload* read on a serial background queue, and validate stability with stress
   tests on 10.13 (see [`TECHNICAL_RISKS.md`](TECHNICAL_RISKS.md) TR-04).
3. **Lazy providers may fail later.** A source app can advertise a type whose data
   is only produced on demand; capture must tolerate `nil` and partial data.
4. **Own writes must not re-capture.** Record the change count produced by our own
   restore so it is skipped, otherwise every restore creates a duplicate entry.
5. **Ignoring sensitive types is a convention, not an API.** `org.nspasteboard.
   ConcealedType`, `TransientType`, `AutoGeneratedType` and password-manager
   specific types are community conventions used by competitors (Maccy documents
   them) (**C**). Apple does not enforce them; treat as best-effort filtering and
   never claim completeness.
6. **Secure input:** check `IsSecureEventInputEnabled()` before attempting
   synthetic paste; behavior in password fields is restricted by macOS (**C/B**).
7. **Sandbox:** a sandboxed app can read/write the general pasteboard, but cannot
   drive other apps through Accessibility/`CGEvent`, so App Store distribution and
   auto-paste conflict (see §9, Q-11).

## 5. Global shortcuts and popup window

### 5.1 Global hotkey

- `RegisterEventHotKey` is declared in the macOS 13.3 SDK's Carbon HIToolbox
  headers with availability "Mac OS X 10.0 and later" and **no deprecation
  attribute** in that SDK (**A/B**). It does not require Accessibility permission,
  which is why it remains the standard choice for this class of app.
- Alternatives:
  - `NSEvent.addGlobalMonitorForEvents` — requires Accessibility trust for key
    events; also cannot swallow the event.
  - Event taps (`CGEvent.tapCreate`) — require Accessibility/root; heavier.
  - Third-party wrapper (MASShortcut) — small, MIT, but a dependency requiring
    license and compatibility review (**C**).
- Conflicts: registration can fail if another app or a system shortcut owns the
  combination; return a clear error and never silently substitute another
  combination. Multi-layout behavior (e.g. Option combinations producing
  characters) must be tested.

### 5.2 Popup implementation

- `NSPanel` with `NSWindowStyleMaskNonactivatingPanel` (style mask since 10.0,
  renamed constant in 10.12) is the compatible candidate for a floating,
  keyboard-focused quick window (**B**).
- Required configuration to study in phase 11: window level (`.floating`),
  `collectionBehavior` (`.canJoinAllSpaces`, `.fullScreenAuxiliary`),
  `hidesOnDeactivate`, `becomesKeyOnlyIfNeeded`, `canBecomeKey` override,
  `NSApp.activate(ignoringOtherApps:)`, and `LSUIElement = YES`.
- **Unverified:** exact key-focus behavior for a non-activating panel on 10.13,
  dismissal on outside click, and behavior over full-screen apps. These need a
  prototype; `Design.md` §4.2 already requires proving `NSPanel` vs `NSPopover`.
- `NSPopover` is simpler but anchors to the status item and has less control over
  screen positioning; not recommended as the primary surface without prototyping.

## 6. SQLite and local file storage

| Question | Finding | Evidence |
|---|---|---|
| Can we link SQLite without a dependency? | Yes, system `libsqlite3.tbd` is available to Xcode targets | B |
| WAL mode | Supported by system SQLite | A (13.7) / U (10.13) |
| FTS5 for search | Enabled in macOS 13.7 system SQLite; **10.13 not verified** | A / U |
| System SQLite version on 10.13 | Not published by Apple; must be probed | U |
| Third-party wrapper (GRDB) | Adds dependency and a newer-Swift requirement risk | C |

**Recommendation:** use the system SQLite via a thin wrapper protocol, prefer
`WAL`, and **do not depend on FTS5 for the MVP**. Search is literal in the MVP
(Q-02); if FTS5 is chosen later, detect support at runtime with
`PRAGMA compile_options` and fall back to `LIKE`. Bundling the SQLite amalgamation
is the fallback if 10.13's system build proves inadequate — a decision requiring
approval because it adds a third-party component.

**Storage layout:** resolve `FileManager.default.urls(for: .applicationSupportDirectory,
in: .userDomainMask)` and append the bundle identifier — never hard-code the home
path. Database, attachments and thumbnails live there; attachments are written to
a temporary file and atomically renamed into place. Sandboxed and non-sandboxed
builds resolve different directories, so the path must be read at runtime.

## 7. Clipboard content types

| Type | Pasteboard constant (availability) | Capture | Restore | Limitation |
|---|---|---|---|---|
| Plain text | `.string` (10.0) | `string(forType:)` / `readObjects(as: String.self)` | `setString` | Encoding fidelity for exotic sources |
| RTF | `.rtf` (10.6) | `data(forType:)`; derive plain preview via `NSAttributedString` | write original data | Source may supersede with RTFD or HTML |
| HTML | `.html` (10.6) | `data(forType:)`/string; strip tags for preview | write original data | Never render untrusted HTML actively |
| Image | `.tiff` (10.0), `.png` (10.6) | `data(forType:)`; normalize to PNG/TIFF; thumbnail off-main | write preferred representation | Multi-format duplicates; size policy needed (Q-05) |
| URL | `.URL` (10.13), `.string` fallback | `readObjects(as: NSURL.self)` | write URL + string | Older apps only put `.string` |
| File/folder | `.fileURL` (10.13) | `readObjects(as: NSURL.self)` filtering `isFileURL` | write file URL | Reference only, not contents; file may move |
| File promise | `NSFilePromiseReceiver` (10.12) | Out of scope for MVP | — | Requires drag-session context; not a copy event |
| Color | `.color` (10.6) | `NSColor(from: pasteboardPropertyList)` | write color property list | Color space differences across apps |
| Code | text + metadata | classification only | as text | Language detection not approved (Q-02) |
| PDF/others | `.pdf`, `.rtfd` | optional later | — | Not in the confirmed product scope |

UTI mapping: `UniformTypeIdentifiers` is macOS 11+, so the baseline uses the
legacy CoreServices functions (`UTTypeCreatePreferredIdentifierForTag`,
`UTTypeConformsTo`) which remain available on 10.13 (**B**), or classifies
directly from pasteboard type strings. `NSImage`/`NSBitmapImageRep` and
`NSAttributedString` are old enough for all of the above.

## 8. Search, categorization and organization

- **Search:** `LIKE '%term%'` over a normalized text column is available everywhere,
  is case-insensitive only for ASCII with `NOCASE`, and does not rank. Store a
  lowercased/normalized search column to make behavior predictable. FTS5 improves
  ranking and tokenization but availability on 10.13 is unverified (§6). Fuzzy
  matching and OCR are not feasible on 10.13 (Vision is 10.15+).
- **Automatic categorization:** deterministic rules over pasteboard types and UTI
  conformance (text, rich text, image, link, file, color). No ML required; works
  identically on every OS version and is explainable.
- **Organization:** collections/tags are pure relational modelling in SQLite
  (many-to-many join tables, normalized tag names). No platform risk; scope is a
  product decision (Q-09).
- **Retention:** SQL-based cleanup with indexed `capturedAt`/`isPinned`; semantics
  still blocked by Q-07.
- **Scale:** 500 items with text previews is small. No need for a separate index
  process; queries must run off the main thread regardless.

## 9. Permissions, privacy and platform restrictions

| Area | Finding | Evidence |
|---|---|---|
| Pasteboard reading/writing | No user permission required for the general pasteboard | B |
| Synthetic paste (Cmd+V) | Requires Accessibility trust (`AXIsProcessTrustedWithOptions`, 10.9) and `CGEvent` posting | B |
| Permission persistence | TCC identifies apps by code signature; ad-hoc builds can re-prompt after every build (Clipy documents this) | C |
| Secure input | `IsSecureEventInputEnabled()`; synthetic events are blocked in secured fields | B |
| Screen Recording | Not required for pasteboard capture | B |
| Full Disk Access | Not required | B |
| App Sandbox | Clipboard works; Accessibility-driven paste does not | B/C |
| Notarization | Independent of deployment target; hardened runtime + Developer ID signing | B |
| Universal Clipboard | Cross-device content arrives as an ordinary pasteboard change; identifiable via the `com.apple.is-remote-clipboard` type (used by competitors) | C |
| Launch at login | `SMLoginItemSetEnabled` + a login-item helper bundle on 10.13; `SMAppService` is 13.0+ | B (SDK) |
| Crash/log privacy | Nothing in the platform forces payload-free logging; this is our responsibility | — |

**Implication:** the default retrieval path must be restore-to-clipboard only.
Auto-paste is an opt-in capability with an explicit permission flow and a
documented fallback, as required by `Design.md` §6 and Q-04.

## 10. What remains unverified

These items require execution on real hardware/toolchains and are **not** claimed:

1. Any runtime behavior on macOS 10.13 (launch, capture, panel focus, restore).
2. Whether the installed Xcode 16.4 build actually emits a 10.13-compatible
   binary and passes App Store/notarization checks.
3. The system SQLite version and compile options on 10.13 (including FTS5/WAL).
4. Pasteboard thread-safety under load and during rapid successive copies.
5. Per-source-app fidelity for RTF, HTML, images, files and colors.
6. Memory/CPU behavior on older Intel Macs with a 500-item history.
7. Apple Silicon behavior under Rosetta 2 and native arm64 (out of the 10.13
   artifact).
8. Whether a 10.13-compatible `.app` still passes Gatekeeper on current macOS
   after notarization.

Validation steps for each are specified in
[`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md) §6 and
[`ARCHITECTURE_RECOMMENDATION.md`](ARCHITECTURE_RECOMMENDATION.md) §10.

## Sources

Apple and primary sources accessed 2026-12-12 (plus local SDK inspection):

| Source | Used for |
|---|---|
| [Apple — SDKs and system requirements](https://developer.apple.com/xcode/system-requirements/) | Xcode-to-deployment-target table (10.13 support ends after 16.4; 26.x starts at 11) |
| Apple documentation JSON: `NSPasteboard.PasteboardType.fileURL` | Introduced macOS 10.13 |
| Apple documentation JSON: `NSPasteboard.PasteboardType.{rtf,html,png,color}`, `NSPasteboardItem` | Introduced macOS 10.6 |
| Apple documentation JSON: `VNRecognizeTextRequest` | Introduced macOS 10.15 |
| Apple documentation JSON: `NSWorkspace.frontmostApplication` | Introduced macOS 10.7 |
| Local SDK headers (`MacOSX13.3.sdk`): `NSPasteboard.h`, `CarbonEvents.h`, `AXUIElement.h`, `SMLoginItem.h`, `SMAppService.h`, `NSWindow.h`, `NSStatusItem.h`, `VNRecognizeTextRequest.h` | Exact availability and deprecation annotations |
| [Swift Forums — Swift concurrency back deployment](https://forums.swift.org/t/swift-concurrency-back-deployment/51908) | Concurrency usable only from macOS 10.15 |
| [Swift.org — ABI stability](https://www.swift.org/blog/abi-stability-and-more/) | Swift runtime embedding for pre-10.14.4 targets |
| [actions/runner-images — available images README](https://github.com/actions/runner-images#available-images) and the macOS 15 image readme | `macos-13` no longer listed; `macos-15-intel` (x64) with Xcode 16.4 default |
| Local system probe (`/usr/bin/sqlite3`) | macOS 13.7 SQLite 3.39.5 with FTS3/4/5 and WAL |
