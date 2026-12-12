# Architecture Recommendation — OpenClipy

**Document status:** Draft v0.1 — submitted for product-owner approval
**Phase:** 02 — Technical Research & Feasibility Validation
**Date:** 2026-12-12

This document synthesizes the feasibility work into a recommended architecture.
It refines [`Architecture.md`](Architecture.md) without changing approved product
requirements, and it records the deviations explicitly in §12.

Evidence and rationale: [`TECHNICAL_RESEARCH.md`](TECHNICAL_RESEARCH.md),
[`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md),
[`TECH_DECISIONS.md`](TECH_DECISIONS.md),
[`TECHNICAL_RISKS.md`](TECHNICAL_RISKS.md).

> No code exists yet. Nothing here has been built or run on macOS 10.13.

## 1. Recommendation at a glance

| Area | Recommendation | Basis |
|---|---|---|
| Language / UI | Swift 5 mode + AppKit, no SwiftUI/Combine | TDR-001 |
| Deployment target | macOS 10.13, Xcode 16.4 pinned | TDR-002 |
| Concurrency | GCD serial queues + `OperationQueue`; no `async`/`await` | TDR-003 |
| Pasteboard | `changeCount` polling; main-thread check, serial background read | TDR-004 |
| Global shortcut | Carbon `RegisterEventHotKey` behind a protocol | TDR-005 |
| Popup | Non-activating `NSPanel` (prototype before finalizing) | TDR-006 |
| Persistence | System `libsqlite3`, WAL, thin wrapper, sequential migrations | TDR-007 |
| Attachments | Content-addressed files + atomic rename | TDR-008 |
| Classification | Deterministic rules over pasteboard types / UTI | TDR-009 |
| Search (v1) | Normalized `LIKE`, off-main, debounced | TDR-010 |
| Paste behavior | Restore-only default; opt-in Accessibility paste | TDR-011 |
| Launch at login | `SMLoginItemSetEnabled` + helper bundle (when approved) | TDR-012 |
| CI | `macos-15-intel` + explicit Xcode 16.4 | TDR-013 |
| Packaging | `LSUIElement`, Developer ID, hardened runtime, notarized | TDR-014 |
| Guardrails | Availability wrappers + CI deployment-target/banned-API gates | TDR-015 |

**Feasibility verdict:** the required product can be built on the stated stack and
OS floor with no third-party runtime dependency. The two genuine unknowns are
(A) runtime behavior on 10.13 — untestable in this environment — and (B)
pasteboard thread-safety/fidelity, which need prototypes.

## 2. Constraints that shape the design

1. macOS 10.13 is the floor; Xcode 16.4 is the newest toolchain that supports it.
2. The 10.13 artifact is `x86_64` only; a native arm64 slice requires raising the
   floor to 11.0.
3. No Swift concurrency, SwiftUI, Combine, Vision OCR, SF Symbols, `UTType`
   framework, or `SMAppService`.
4. The Swift runtime must be embedded for 10.13 targets.
5. No network requirement; no telemetry.
6. Thread safety of `NSPasteboard` is undocumented → serialize all access.
7. App Sandbox is incompatible with synthetic paste.

## 3. Layered architecture

```text
┌──────────────────────────────────────────────────────────────────┐
│ App layer                                                        │
│ ApplicationCoordinator · MenuBarController · LoginItemManager     │
└───────────────────────────────┬──────────────────────────────────┘
                                │ delegate/notification boundaries
┌───────────────────────────────▼──────────────────────────────────┐
│ UI layer (AppKit)                                                │
│ QuickPopup · ManagerWindow · SettingsWindow · ViewModels         │
│ PopupPresenting protocol · accessibility identifiers             │
└───────────────────────────────┬──────────────────────────────────┘
                                │ service protocols (no SQL/pasteboard)
┌───────────────────────────────▼──────────────────────────────────┐
│ Service layer                                                    │
│ HistoryService · SearchService · OrganizationService             │
│ RetentionManager · ClassificationService · HotKeyService         │
└──────────┬───────────────────────────────────────┬───────────────┘
           │ ClipboardReading/Writing              │ HistoryRepository
┌──────────▼───────────────┐          ┌────────────▼───────────────┐
│ Clipboard adapter        │          │ Storage layer              │
│ PasteboardReader/Writer  │          │ SQLiteDatabase · Migrations │
│ Monitor (changeCount)    │          │ AttachmentStore · Retention │
│ TypeDetector (UTI)       │          │ (serial DB queue)           │
└──────────────────────────┘          └─────────────────────────────┘
```

Rules preserved from `Architecture.md` §3: UI never touches SQL or
`NSPasteboard`; services depend on protocols; storage and clipboard adapters are
replaceable and testable.

### Module map (matches the committed folder skeleton)

| Folder | Contents | Key protocol |
|---|---|---|
| `App/` | Coordinator, menu bar, lifecycle, login item | — |
| `Clipboard/` | Monitor, reader, writer, type detector, capture model | `ClipboardReading`, `ClipboardWriting`, `ClipboardMonitoring` |
| `History/` | History service, dedupe, retention, ordering | `HistoryRepository`, `RetentionPolicy` |
| `Organization/` | Classifier, pins, collections, tags | `Classifying`, `OrganizationRepository` |
| `Search/` | Query builder, normalization, result ranking (none in v1) | `Searching` |
| `Storage/` | SQLite wrapper, migrations, attachment store | `Database`, `AttachmentStoring` |
| `Hotkeys/` | Carbon bridge | `GlobalHotKeyManaging` |
| `UI/` | Popup, manager, settings, shared components | `PopupPresenting` |
| `Support/` | `Availability.swift`, logger (payload-free), preferences | `Logging`, `Preferences` |

## 4. Concurrency model

| Queue | Responsibility | Rules |
|---|---|---|
| **Main** | AppKit UI, `changeCount` reads, panel presentation | No I/O, no decoding, no SQL |
| **capture** (serial) | Pasteboard payload reads, normalization | One capture at a time; skip if the change count was already processed |
| **processing** (concurrent, bounded) | Hashing, image decode/thumbnail, classification | Bounded width (e.g. 2); back-pressure on large payloads |
| **database** (serial) | All SQLite access, migrations | Never re-entered; transactions only here |
| **cleanup** (serial, low priority) | Retention, orphan sweep | Never deletes before reference checks |

Invariants:

1. Each pasteboard change is processed at most once; our own writes are recorded
   and skipped.
2. Attachments are written before the referencing row is committed.
3. UI updates are marshalled to the main queue; view models are immutable snapshots.
4. No unbounded queue growth: if the pipeline is saturated, newest captures win and
   intermediate ones may be dropped with a logged count (never payload).

## 5. Capture pipeline

```text
timer (main)                     capture queue               processing queue            database queue
  │ changeCount != last?          │                           │                           │
  ├───────────── dispatch ───────►│ read items + types        │                           │
  │                              ├─ build capture model ─────►│ hash + preview + class    │
  │                              │                           ├──── persist entry ───────►│ transaction
  │                              │                           │                           ├─ attachment write*
  │                              └───────────────────────────┴───────────────────────────┘
  │                                                                                        │
  └──────────────────────────── history-changed notification to UI ◄────────────────────────┘
```

\* attachment bytes are staged to a temp file before the transaction and renamed
into the store during commit.

Failure handling: unavailable provider data → store what exists and mark the entry
partial; attachment failure → keep the entry with metadata and a clear state; DB
failure → surface an actionable error, never delete history.

## 6. Storage design (direction, not final schema)

Database at `…/Application Support/OpenClipy/OpenClipy.sqlite`, WAL mode,
`PRAGMA foreign_keys = ON`, `user_version` for migrations.

Proposed tables (aligned with `Architecture.md` §6):

| Table | Purpose | Notes |
|---|---|---|
| `entries` | id, primaryType, previewText, searchText, sourceBundleID, sourceName, capturedAt, lastUsedAt, fingerprint, isPinned, categoryKey | indexes on `capturedAt`, `fingerprint`, `isPinned`, `categoryKey` |
| `representations` | entryID, pasteboardType, storageKind, textValue, attachmentPath, metadata | unique (entryID, pasteboardType) |
| `categories` | key, displayName | system-managed; custom categories pending Q-09 |
| `collections` | id, name, createdAt, sortOrder | |
| `entry_collections` | entryID, collectionID | many-to-many |
| `tags` | id, name, normalizedName, colorToken | unique normalizedName |
| `entry_tags` | entryID, tagID | many-to-many |
| `schema_migrations` | version, appliedAt | if `user_version` is insufficient for audit |

Design notes:

- `searchText` holds a normalized, lowercased projection of preview text so search
  is deterministic across Unicode edge cases (TDR-010).
- `fingerprint` is a content hash used for dedupe; computed on the processing
  queue.
- Attachments: `Attachments/<sha256>.<ext>`, thumbnails in `Thumbnails/`.
- Retention: `RetentionManager` translates an approved policy (`RetentionPolicy`)
  into SQL; pinned semantics remain blocked by Q-07.
- Migration policy: sequential, idempotent, each wrapped in a transaction, with a
  pre-migration backup copy on first upgrade.

## 7. Search and organization

- **v1 search:** normalized `LIKE` with debounce, executed on the database queue,
  returning entries plus match context, limited to a page size. Document that it is
  substring, not fuzzy.
- **Later:** FTS5 only after V-04 confirms it on 10.13; `Searching` protocol allows
  swapping the implementation without UI changes.
- **Classification:** fixed taxonomy keyed by pasteboard representation (Text,
  Rich Text, Image, Link, File, Code, Color), with a deterministic fallback.
  Taxonomy changes are product decisions (Q-09).
- **Collections/tags:** relational operations only; no platform risk.

## 8. UI surfaces

| Surface | Implementation | Notes |
|---|---|---|
| Menu bar | `NSStatusItem` (button API 10.10) with menu | Always available even if the hotkey fails |
| Quick Popup | Non-activating `NSPanel`, `.floating` level, joins all spaces, full-screen auxiliary | Prototype focus/dismissal first (V-07) |
| Full Manager | `NSWindow` + split view (sidebar/list/detail) | Same services as popup |
| Settings | `NSWindow` with toolbar or tabbed groups | Scope pending Q-10 |
| Previews | AppKit views; thumbnails generated off-main; no HTML rendering | Avoid WebView |

Accessibility: `setAccessibilityLabel` on custom controls, standard AppKit
controls where possible, logical key-view loop, VoiceOver verification in the MVP
exit criteria. Avoid SF Symbols; ship PDF/template assets.

## 9. Permissions and privacy implementation

- Default: restore to clipboard only. No Accessibility prompt at launch.
- Paste action: check `AXIsProcessTrusted()`; if false, explain and offer a
  System Settings link (`x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`),
  then fall back to restore-only.
- Check `IsSecureEventInputEnabled()` before synthetic paste; report failure.
- Never log payloads: the logger accepts identifiers and outcomes only; a
  `Logging` protocol prevents accidental string interpolation of content in tests.
- Diagnostics show app version, OS build, storage path and counts — never content.
- Universal Clipboard: detect `com.apple.is-remote-clipboard`; behavior pending
  Q-17.

## 10. Build, packaging and CI

**Target settings**

| Setting | Value |
|---|---|
| `MACOSX_DEPLOYMENT_TARGET` | `10.13` |
| `ARCHS` (release) | `x86_64` only while the floor is 10.13 |
| `SWIFT_VERSION` | `5.0` language mode |
| `ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES` | YES (required below 10.14.4) |
| `LSUIElement` | YES |
| Hardened runtime | YES for distribution builds |
| Signing | Developer ID Application; notarization (Q-11) |

**CI (proposed change, not applied):**

```yaml
runs-on: macos-15-intel            # replaces the removed macos-13 label
steps:
  - run: sudo xcode-select -s /Applications/Xcode_16.4.app
  - run: xcodebuild -version && swift --version
  - run: ./scripts/build.sh --configuration Debug
```

Gate steps: deployment target equals 10.13; `vtool -show-build` reports `minos
10.13`; banned-symbol grep (`async`, `await`, `actor`, `SwiftUI`, `Combine`,
`systemSymbolName`, `UTType(`) in baseline sources.

## 11. Compatibility guardrails

- `Support/Availability.swift` centralizes `#available` checks and fallbacks for
  anything newer than 10.13.
- Prefer the oldest API that does the job; document each newer symbol with its
  availability in a comment near the wrapper.
- No SF Symbols, no dynamic colors that require 10.14, no `UTType` framework, no
  `SMAppService`.
- `fileURL`/`URL` pasteboard constants are legal at exactly 10.13 but must never be
  used in a context that also supports 10.12.
- Build and test must select Xcode explicitly; never rely on the default.

## 12. Deviations from `Architecture.md`

| `Architecture.md` position | Recommendation | Why |
|---|---|---|
| "SQLite through the system library **or** a carefully selected wrapper" | System library only, no wrapper | Dependency risk and newer-Swift requirements (TDR-007) |
| Search: "SQLite queries and an indexed text column; FTS availability must be validated" | Normalized `LIKE` first; FTS5 only after V-04 | Availability on 10.13 unverified |
| Popup: `NSPanel` **or** `NSPopover`, undecided | Prototype `NSPanel`; keep `PopupPresenting` swappable | Focus behavior unproven (TDR-006) |
| Hotkey: Carbon is "a candidate" | Carbon, behind a protocol | Only option without permissions (TDR-005) |
| Launch at login: not specified | `SMLoginItemSetEnabled` helper for 10.13 | `SMAppService` is 13+ |
| OCR: "optional, availability-gated" | Not available on 10.13 at all | Vision is 10.15+ |
| CI: unspecified | `macos-15-intel` + Xcode 16.4 | `macos-13` removed; newest Xcode dropped 10.13 |

## 13. Validation gates before implementation

| Gate | Requirement | Owner |
|---|---|---|
| G-01 | Install Xcode 15.2 locally (or accept CI-only builds) | Engineering |
| G-02 | CI runner corrected to `macos-15-intel` (TDR-013) | Engineering |
| G-03 | 10.13 hardware/VM acquired, or the compatibility claim revised (Q-13) | Product |
| G-04 | Phase 1 prototype proves panel focus, polling and restore on 10.13 | Engineering |
| G-05 | Q-03, Q-04, Q-06, Q-07, Q-14 decided before the related phase | Product |
| G-06 | Q-02 decided before search work; Q-05 before payload limits | Product |

## 14. Decisions required from the product owner

1. Approve or amend TDR-001…TDR-015 (especially the 10.13 claim versus a 10.13
   *build target*).
2. Decide whether to acquire 10.13 test hardware/VM (Q-13).
3. Approve the CI runner/toolchain change so the workflows can run (TDR-013).
4. Confirm restore-only default and the permission UX (Q-04).
5. Confirm search scope; otherwise the MVP ships recency + type filtering (Q-02).
6. Settle retention/pin semantics before destructive cleanup (Q-07).

## 15. Explicitly out of scope for this recommendation

- Any implementation, prototypes or test code.
- Schema finalization (depends on Q-05/Q-07/Q-09).
- Distribution channel and update mechanism (Q-11).
- arm64 native builds (requires a floor above 11.0).
- OCR, fuzzy search, AI or sync features.
