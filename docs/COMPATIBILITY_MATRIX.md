# Compatibility Matrix — OpenClipy

**Document status:** Draft v0.1 — awaiting product-owner approval
**Phase:** 02 — Technical Research & Feasibility Validation
**Date:** 2026-12-12

Status legend used throughout:

| Status | Meaning |
|---|---|
| **Doc** | Confirmed by Apple documentation or SDK headers |
| **Local** | Measured on the development machine (macOS 13.7.8, Intel) |
| **Untested** | No runtime evidence exists; a claim would be unsupported |
| **Blocked** | Cannot be validated until a prerequisite exists (hardware, Xcode, project) |

> **Bottom line:** a supported toolchain for a macOS 10.13 deployment target
> exists (Xcode 16.4), but **no part of the app has been run on 10.13**, and the
> current CI pin (`macos-13`) is no longer a valid runner label.

## 1. Toolchain matrix

| Xcode | Host macOS requirement | macOS deployment targets | Swift | Can target 10.13? |
|---|---|---|---|---|
| 14.3.1 | Ventura 13.x | 10.13–13.3 | 5.8.1 | Yes |
| 15.2 | Ventura 13.5 – Sonoma 14.x | 10.13–14.2 | 5.9 | Yes |
| 15.4 | Sonoma 14.x | 10.13–14.5 | 5.10 | Yes |
| 16.0–16.4 | Sonoma 14.5 – Tahoe 26.1 | 10.13–15 | 6.0–6.1 | Yes (**newest**) |
| 26.0–26.6 | Sequoia 15.6 – Tahoe 26.x | 11–26 | 6.2–6.3 | **No** |
| 27.x | Tahoe 26.6+ | 12–27 | 6.4 | **No** |

Source: Apple's SDK and system requirements table (accessed 2026-12-12).

**This machine (macOS 13.7.8 Ventura):** Xcode 15.3+ cannot be installed (requires
Sonoma). The newest installable options are **Xcode 15.2** (needs 13.5+) and
**Xcode 14.3.1**. Both can target 10.13. Xcode is currently **not installed** —
only Command Line Tools (Swift 5.8.1, SDK 13.3) — so local builds are blocked
until one of those is installed.

**Recommended pin:** Xcode **16.4** on CI (newest supported for 10.13) and
Xcode **15.2** locally on this machine, with a CI check that fails if
`MACOSX_DEPLOYMENT_TARGET != 10.13`.

## 2. CI runner matrix

Derived from `actions/runner-images` (available-images table and macOS 15 image
readme, accessed 2026-12-12).

| Runner label | Arch | Preinstalled Xcode (observed) | Suitable for 10.13 builds? |
|---|---|---|---|
| `macos-15-intel` | x64 | 16.4 (default), 16.0–16.3, 26.0.1–26.3 | **Yes** — select Xcode 16.4 |
| `macos-15` | arm64 | Not verified in this phase | Possible (Xcode 16.4 available is likely, unverified) |
| `macos-26-intel` | x64 | 26.x | No — Xcode 26 dropped 10.13 |
| `macos-26` / `macos-latest` | arm64 | 26.x | No |
| `macos-13` | x64 | — | **No longer listed — current workflow pin is invalid** |

**Required repository change:** `.github/workflows/build.yml` and `tests.yml`
currently specify `runs-on: macos-13`. That label is gone from GitHub's available
images, so the jobs would never start. Recommended replacement:

```yaml
runs-on: macos-15-intel        # x64, default Xcode 16.4 (supports macOS 10.13)
```

plus an explicit `sudo xcode-select -s /Applications/Xcode_16.4.app` (or
`DEVELOPER_DIR`) step so a runner image update cannot silently raise the floor.

> This change is proposed, not applied: Phase 02 deliverable is documentation and
> the workflow edit affects CI configuration. Approve TDR-013 to apply it.

## 3. OS feature availability

Rows are the platform capabilities the architecture depends on or must avoid.
"10.13" is the first product-relevant column.

| Capability | Minimum macOS | 10.13 | Notes |
|---|---|---|---|
| AppKit (`NSStatusItem`, `NSPanel`, `NSTableView`) | 10.0–10.12 | Yes | Baseline UI |
| `NSVisualEffectView` | 10.10 | Yes | Material backgrounds |
| `NSPasteboard` + RTF/HTML/PNG/TIFF/color types | 10.6 | Yes | Core capture |
| `NSPasteboardItem` | 10.6 | Yes | Multi-representation capture |
| `NSPasteboard.PasteboardType.fileURL` / `.URL` | **10.13** | Yes (exactly) | File and URL capture |
| `RegisterEventHotKey` (Carbon) | 10.0 | Yes | Global shortcut; not marked deprecated in the 13.3 SDK |
| `NSWindowStyleMaskNonactivatingPanel` | 10.0 | Yes | Popup panel; renamed constant in 10.12 |
| `AXIsProcessTrustedWithOptions` | 10.9 | Yes | Optional paste permission |
| `SMLoginItemSetEnabled` + helper bundle | Present in SDK | Yes | Launch at login |
| `NSUserNotification` | 10.8 | Yes | Only if notifications are ever used |
| Legacy UTI functions (`UTTypeCreate…`) | 10.0 | Yes | Classification |
| Swift runtime embedded in OS | 10.14.4 | **No — embed** | Bundle size / build setting |
| Dark appearance | 10.14 | No | Light-only UI on 10.13 |
| SwiftUI | 10.15 | No | Excluded |
| Combine | 10.15 | No | Excluded |
| Swift concurrency (back-deployed) | 10.15 | No | GCD/OperationQueue only |
| Vision text recognition (OCR) | 10.15 | No | OCR must be gated/later |
| `UniformTypeIdentifiers` framework | 11.0 | No | Use CoreServices instead |
| SF Symbols (`systemSymbolName:`) | 11.0 | No | Ship assets |
| Native arm64 execution | 11.0 | No | 10.13 artifact is x86_64 only |
| `SMAppService` login items | 13.0 | No | Use SMLoginItemSetEnabled |
| Notarization (distribution practice) | Independent | Yes | Hardened runtime + Developer ID |

## 4. Hardware and architecture

| Target | Deployment target | Architectures produced | Status |
|---|---|---|---|
| macOS 10.13 Intel | 10.13 | `x86_64` | Intended; **untested** |
| macOS 10.14–10.15 Intel | 10.13 | `x86_64` | Intended; untested |
| macOS 11+ Intel | 10.13 | `x86_64` | Intended; untested |
| macOS 11+ Apple Silicon | 10.13 | `x86_64` under Rosetta 2 | Expected; **untested** |
| macOS 11+ Apple Silicon, native `arm64` | 11.0+ | `arm64` | Out of scope while 10.13 is required (Q-13) |
| Universal 2 (`arm64`+`x86_64`) | 11.0+ | both | Incompatible with a 10.13 floor |

The development machine is Intel (`x86_64`), which is the correct architecture for
the 10.13 artifact, but it runs macOS 13.7 — it cannot prove 10.13 runtime
behavior.

## 5. Capability support summary (product view)

| Product capability | Supported by platform on 10.13? | Confidence |
|---|---|---|
| Plain-text history | Yes | Doc |
| RTF / HTML capture and restore | Yes (10.6 types) | Doc |
| Images (TIFF/PNG) | Yes | Doc |
| URLs | Yes (10.13 constants) | Doc |
| File/folder references | Yes (10.13 constants) | Doc |
| Colors | Yes (10.6) | Doc |
| Code (as text) | Yes | Doc |
| Multiple representations per entry | Yes (`NSPasteboardItem`) | Doc |
| Quick popup + global shortcut | Yes (AppKit + Carbon) | Doc |
| Full manager window | Yes (AppKit) | Doc |
| Restore to clipboard | Yes | Doc |
| Auto-paste into previous app | Yes, with Accessibility permission | Doc |
| SQLite persistence | Yes (system libsqlite3) | Doc |
| FTS5 search | **Unknown on 10.13** | Untested |
| OCR over images | **No** (Vision 10.15+) | Doc |
| Dark mode | **No** (10.14+) | Doc |
| Native Apple Silicon slice | **No** (11+) | Doc |
| Native arm64 performance | **No** on the 10.13 artifact | Doc |

## 6. Verification plan

The compile/static checks and current-macOS runtime checks below have been
executed on the development machine (macOS 13.7.8, Intel). macOS 10.13 runtime
checks remain unexecuted. See §8 for the Phase 20 snapshot.

| ID | Check | Method | Environment | Blocks |
|---|---|---|---|---|
| V-01 | 10.13 deployment build succeeds | `xcodebuild -project OpenClipy.xcodeproj -scheme OpenClipy -destination 'platform=macOS,arch=x86_64' CODE_SIGNING_ALLOWED=NO` | Xcode 16.4 (CI) / 15.2 (local) | All implementation |
| V-02 | Binary claims 10.13 minimum | `vtool -show-build <binary>` → `minos 10.13` | Build output | Release claim |
| V-03 | App launches on 10.13 | Install on real 10.13 Intel hardware/VM; check Console for missing symbols | macOS 10.13 | Compatibility claim |
| V-04 | System SQLite version/features | `/usr/bin/sqlite3 :memory: 'select sqlite_version();'` and `pragma compile_options;` | macOS 10.13 | Search decision |
| V-05 | `fileURL`/`URL` capture works | Copy a file/URL from Finder/Safari; inspect captured types | 10.13 + current | File/URL features |
| V-06 | Pasteboard polling thread safety | Stress: 200 rapid copies while UI active; assert no crash/missed item | 10.13 + current | Capture architecture |
| V-07 | Popup focus and dismissal | Manual script: shortcut from 3 apps, full-screen app, 2 displays | 10.13 + current | Popup design |
| V-08 | Hotkey conflict handling | Register an already-used combination | 10.13 + current | Hotkey UX |
| V-09 | Permission re-prompt after rebuild | Rebuild with ad-hoc signing; check TCC behaviour | 10.13 + current | Developer experience |
| V-10 | Auto-paste under secure input | Attempt paste in a secure field | 10.13 + current | Paste feature |
| V-11 | Restore fidelity matrix | Per type × source app: TextEdit, Safari, Finder, Preview, Notes, Xcode, Figma | 10.13 + current | Content claims |
| V-12 | Rosetta behavior | Run x86_64 build on Apple Silicon | Apple Silicon | Hardware claim |
| V-13 | Notarized build passes Gatekeeper | `spctl -a -vv` after notarization | Current macOS | Distribution |
| V-14 | Performance on old hardware | 500-item DB: launch, popup latency, idle CPU, memory | Oldest Intel available | NFR claims |
| V-15 | Swift runtime embedding | `otool -L` for `libswiftCore.dylib` in app bundle | Build output | 10.13 compatibility |

## 7. Required test environments

| Environment | Purpose | Available now? |
|---|---|---|
| macOS 10.13 High Sierra, Intel | Primary compatibility target | **No** |
| macOS 10.14/10.15, Intel | Intermediate API behavior | No |
| macOS 13.7.8, Intel (dev machine) | Development and most testing | Yes |
| macOS current (15/26), Intel | CI (`macos-15-intel`) | Via GitHub Actions |
| macOS current, Apple Silicon | Rosetta/native testing | No |
| Xcode 16.4 | Production build | Via CI, not local |
| Xcode 15.2 | Local builds on Ventura | Not installed |

**Decision input for Q-13:** if no macOS 10.13 hardware or VM can be obtained, the
project can still *build* for 10.13, but cannot honestly *claim* 10.13 support.
Either acquire a test environment or revise the compatibility claim.

## 8. Phase 20 verification snapshot

| Area | Result | Evidence |
|---|---|---|
| Deployment target | Pass — 10.13 in project settings | `scripts/check-compatibility.sh` |
| Compile for 10.13 | Pass — type-check with `-target x86_64-apple-macos10.13` | Swift 5.8.1 / SDK 13.3 |
| Binary architecture | Pass — `Mach-O 64-bit executable x86_64` | `file` |
| Minimum OS in binary | Pass — `LC_VERSION_MIN_MACOSX version 10.13` | `vtool -show-build` |
| Banned APIs/frameworks | Pass — no async/await/actor, SwiftUI, Combine, UTType, SF Symbols, SMAppService, Vision, networking | `scripts/check-compatibility.sh` |
| Launch on macOS 13.7.8 Intel | Pass — app starts, windows build, menu bar installs | Local launch and harnesses |
| Popup/manager/settings behavior | Pass at metadata level — windows build and expose accessibility identifiers | Phase 21 harness |
| Clipboard monitoring | Pass — capture pipeline exercised with real pasteboard reader/writer in harnesses | Prior phases + Phase 19 harness |
| Global shortcut registration | Pass locally in an earlier harness; real Carbon registration runs at launch | Phase 16/17 harnesses |
| Idle CPU / memory | **Not measured** | Requires Instruments |
| macOS 10.13 runtime | **Not executed** | No 10.13 hardware/VM |
| macOS 10.14–10.15 runtime | **Not executed** | No environments |
| macOS 11–26 runtime | **Not executed** except 13.7.8 | No environments |
| Apple Silicon | **Not targeted** — Intel-only artifact by decision | `ARCHITECTURE_RECOMMENDATION.md` |
| Installation package | **Not produced** — no Xcode/signing | Distribution decision Q-11 |
| XCTest / `xcodebuild` | **Not executed** — Xcode absent | Local environment |

**Claim status:** the project builds for 10.13 and runs on the Intel test machine,
but macOS 10.13 compatibility is **not validated**. Q-13 remains open; do not
advertise 10.13 support until V-03 runs on real hardware or a VM.
