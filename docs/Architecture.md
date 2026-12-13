# OpenClipy — Technical Architecture

**Document status:** v1.0 — implementation through Phase 25 (pre-release)  
**Target:** Native macOS application, minimum macOS 10.13 High Sierra  
**Primary stack:** Swift + AppKit

## 1. Architecture objectives

OpenClipy must provide reliable clipboard history while remaining compatible with older macOS releases and Intel Macs. The architecture prioritizes:

- Compatibility with the macOS 10.13 deployment target.
- Low idle CPU and memory usage.
- Separation between pasteboard capture, domain logic, persistence and UI.
- Safe storage of text and binary attachments.
- Consistent behavior between the quick popup and full manager.
- Local-first privacy and no network dependency for core functionality.
- Testability of classification, retention, organization and storage logic.

## 2. Confirmed platform decisions

| Concern | Decision |
|---|---|
| Minimum OS | macOS 10.13 High Sierra |
| Language | Swift |
| UI framework | AppKit |
| App interaction | Menu-bar utility with quick popup and full manager window |
| History default | 500 items |
| Retention default | 7 days |
| Intended clipboard types | Text, RTF, images, URLs, files/folders, code, HTML and colors |
| Organization | Automatic categories, pins, collections and tags; automatic + manual |

The deployment target is an explicit requirement that must be validated by compiling and testing on the oldest supported environment. Do not assume that a modern Xcode toolchain, current SDK or newer Swift feature automatically supports macOS 10.13 at runtime.

## 3. High-level architecture

Use a layered architecture with dependency direction toward domain abstractions:

```text
┌────────────────────────────────────────────────────────────┐
│                         App Layer                           │
│ AppDelegate · ApplicationCoordinator · MenuBarController    │
└──────────────────────────────┬─────────────────────────────┘
                               │
┌──────────────────────────────▼─────────────────────────────┐
│                         UI Layer                            │
│ Quick Popup · Full Manager · Settings · View Models         │
└──────────────────────────────┬─────────────────────────────┘
                               │
┌──────────────────────────────▼─────────────────────────────┐
│                       Service Layer                         │
│ History · Search · Organization · Retention · Hotkeys       │
└───────────────┬──────────────────────────────┬─────────────┘
                │                              │
┌───────────────▼──────────────┐  ┌────────────▼─────────────┐
│      Clipboard Adapter       │  │      Storage Layer       │
│ NSPasteboard Reader/Writer   │  │ SQLite + Attachment     │
│ Type Detection / Monitor     │  │ Store + Migrations      │
└──────────────────────────────┘  └──────────────────────────┘
```

The UI must not access SQLite or `NSPasteboard` directly. It calls services, which depend on protocols or narrow adapters.

## 4. Application lifecycle and surfaces

### 4.1 App lifecycle

- Use an AppKit application lifecycle, normally coordinated by `AppDelegate` and an `ApplicationCoordinator`.
- Configure the application as a menu-bar utility if the final product interaction confirms that behavior.
- Create a status item using `NSStatusItem`.
- Start storage and migration checks before enabling history capture.
- Register the global hotkey after required services are ready.
- Start clipboard monitoring only when the user-facing monitoring preference is enabled.
- Shut down observers, timers, hotkeys and pending writes cleanly.

### 4.2 Quick popup

Use an AppKit panel/popover implementation selected after interaction prototyping. `NSPanel` is a candidate for a floating, keyboard-focused window; `NSPopover` may be suitable if its anchoring and focus behavior meet requirements. Do not commit to either before testing focus, outside-click dismissal, multiple displays and full-screen app behavior on macOS 10.13+.

### 4.3 Full manager

Use a standard `NSWindow` with a split-view style layout. It should read from the same `HistoryService` and organization services as the popup.

## 5. Clipboard monitoring and capture

### 5.1 Pasteboard abstraction

Create a protocol boundary, for example:

```swift
protocol ClipboardReading {
    func currentChangeCount() -> Int
    func readCurrentItems() throws -> [CapturedClipboardItem]
}
```

The concrete AppKit adapter uses `NSPasteboard.general` and its pasteboard items/types.

### 5.2 Change detection

A practical initial implementation can observe `NSPasteboard.changeCount` on a scheduled background-capable polling loop. The polling interval must be benchmarked; an early prototype may test approximately 0.5–1.0 seconds, but this is not a final product requirement.

Requirements:
- Do not poll aggressively while monitoring is paused.
- Do not perform image decoding, hashing or database writes on the main thread.
- Compare the observed change count with the last processed value.
- Handle rapid successive changes and transient pasteboard contents defensively.
- Avoid reprocessing the same change count.
- Measure idle CPU usage and capture latency on supported hardware.

### 5.3 Capture pipeline

Proposed pipeline:

1. Detect a new pasteboard change.
2. Snapshot available pasteboard items and type identifiers as safely as possible.
3. Extract supported representations into a normalized capture model.
4. Determine a primary display type and preview.
5. Compute a content fingerprint for deduplication.
6. Persist metadata and binary attachments.
7. Run category classification and update the search index, once specified.
8. Publish a history-changed event to the UI.

The capture pipeline must tolerate unavailable or lazily provided pasteboard data. It should not assume that all data can be read synchronously or that a source application will keep providing it indefinitely.

### 5.4 Type handling strategy

| Logical type | Capture approach | Important caveat |
|---|---|---|
| Plain text | Read string representation and preserve text | Encoding and very large payload handling |
| RTF | Preserve RTF data where available; derive plain preview | Some apps expose alternate rich formats |
| HTML | Preserve HTML representation when available; derive safe preview | Avoid rendering untrusted HTML as active content |
| Image | Read supported image representations and store attachment | Multiple formats/representations may coexist; enforce a future size policy |
| URL | Preserve URL/string representation | URL metadata may not be available |
| File/folder | Preserve file URL or file-promise metadata when supported | A reference is not the same as copying the file's contents |
| Code | Initially treat as text with optional language metadata | Language detection/highlighting is not confirmed |
| Color | Detect supported color pasteboard types and normalize values | Representation varies by source app and color space |

Store original type identifiers when practical so that future versions can improve restoration fidelity.

### 5.5 Sensitive content and exclusions

The system must eventually support a user-visible pause control and app exclusions. The exact exclusion mechanism and sensitive-content detection policy remain open. Do not claim complete protection against capturing passwords or secrets: clipboard monitoring is inherently subject to timing and source-app behavior.

## 6. Domain model

A suggested logical model:

```text
ClipboardEntry
- id: UUID
- primaryType: ClipboardContentType
- previewText: String?
- sourceApplicationBundleID: String?
- sourceApplicationName: String?
- capturedAt: Date
- lastUsedAt: Date?
- contentFingerprint: String
- isPinned: Bool
- categoryID: UUID?
- representations: [ClipboardRepresentation]

ClipboardRepresentation
- id: UUID
- entryID: UUID
- pasteboardType: String
- storageKind: inline | attachment | reference
- textValue: String?
- attachmentRelativePath: String?
- metadata: serialized structured metadata?

Category
- id: UUID
- name: String
- systemKey: String

Collection
- id: UUID
- name: String
- createdAt: Date
- sortOrder: Int

Tag
- id: UUID
- name: String
- colorToken: String?

ClipboardEntryCollection
- entryID: UUID
- collectionID: UUID

ClipboardEntryTag
- entryID: UUID
- tagID: UUID
```

This is a logical model; physical schema and migration details should be finalized after validating query patterns and data volume. Categories are primarily system-managed; collections and tags are user-managed. Whether users can create custom categories remains undecided.

## 7. Persistence and storage

### 7.1 Storage location

Recommended default application support directory:

```text
~/Library/Application Support/OpenClipy/
├── OpenClipy.sqlite
├── Attachments/
│   ├── <content-hash>.<ext>
│   └── ...
├── Thumbnails/
└── Exports/
```

Resolve the path through Foundation's user Application Support directory APIs rather than hard-coding the home directory string. Do not store clipboard history in the app bundle or temporary directory.

### 7.2 Database

Use SQLite through the system `sqlite3` library or a carefully selected compatible wrapper. A direct SQLite layer minimizes dependency and deployment-target risk.

Responsibilities:
- Persist item metadata, representations, categories, collections, tags and relationships.
- Use transactions for multi-step changes.
- Use prepared statements and parameter binding.
- Add schema versioning and sequential migrations.
- Protect concurrent access with a serial database queue or a well-defined connection strategy.
- Handle database corruption or migration failure without silently deleting user data.

### 7.3 Attachments

Store binary image and other large payloads outside SQLite. Use content-addressed or collision-safe filenames, atomic writes and metadata references. Clean up orphaned attachments only after confirming they are not referenced by any record.

### 7.4 Retention

Initial defaults:
- Maximum count: 500 entries.
- Maximum age: 7 days.

The exact cleanup semantics are not approved yet. Before implementing destructive cleanup, confirm:
- Whether an item is deleted when either limit is exceeded or only when both are exceeded.
- Whether pinned items bypass age-based cleanup.
- Whether pinned items count toward the count limit.
- Whether the user can change or disable either limit.

Implement cleanup as a dedicated `RetentionManager` with testable policy inputs, not as scattered SQL deletion logic.

## 8. Organization services

### 8.1 Automatic categories

A deterministic classifier should assign a category based on detected content representations. Classification should be explainable and should not mutate the underlying clipboard payload.

Potential initial categories: Text, Rich Text, Image, Link, File, Code and Color. The final taxonomy is not approved.

### 8.2 Pins

Pin state belongs to a history entry. The UI and retention policy must share the same pin semantics.

### 8.3 Collections

Collections are user-created named groups. Model membership as a many-to-many relationship unless discovery confirms a strict one-collection-per-item rule.

### 8.4 Tags

Tags are user-created labels and should support many-to-many relationships. Normalize tag names consistently while preserving display casing.

## 9. Search architecture — pending specification

Search features have not yet been selected by the product owner. Do not finalize the search UI or add expensive indexing dependencies yet.

Potential capabilities under consideration:
- Instant text search.
- Fuzzy matching.
- Filters by content type, date, source app, tag and collection.
- Advanced combined filters.
- OCR over images.
- Code-aware search and language filters.

A first implementation could use SQLite queries and an indexed text column; SQLite FTS availability and tokenizer behavior must be validated on the system SQLite versions present on supported macOS releases. Do not assume the system SQLite build exposes identical optional extensions on every supported OS. OCR should be treated as an optional, availability-gated subsystem and benchmarked for CPU, memory and privacy implications.

## 10. Global keyboard shortcut

A Carbon `RegisterEventHotKey` implementation is a candidate for global shortcut registration compatible with older macOS versions. Encapsulate it behind a `GlobalHotKeyManaging` protocol.

Requirements:
- Shortcut is configurable if the final settings scope includes customization.
- Registration conflicts must be surfaced clearly.
- Unregister on shutdown and when changing shortcuts.
- Do not silently fall back to an unexpected shortcut.
- Test keyboard layouts, modifier combinations, full-screen apps and macOS version behavior.

The default shortcut has not been confirmed. A prior suggestion of `⌘ + Shift + V` is only a candidate, not an approved decision.

## 11. Clipboard restoration and paste behavior

Provide a `ClipboardWriting` abstraction that restores captured representations to `NSPasteboard` where possible.

Keep two distinct operations:

1. **Restore/Copy:** write the selected item's available representations to the general pasteboard.
2. **Paste into target app:** restore the item, then attempt to trigger paste in the previously active app.

The second operation may require Accessibility permission and can be unreliable across apps and secure contexts. It must not be the only way to use OpenClipy. The default selection behavior remains undecided and must be confirmed before release.

## 12. Concurrency and performance

The app targets older hardware; design for low overhead.

- Main thread: AppKit UI and UI state only.
- Monitoring queue: change detection and capture coordination.
- Processing queue: decoding, normalization, hashing, thumbnails and classification.
- Database queue: serialized persistence operations.
- Cleanup queue: retention and orphan attachment maintenance.

Avoid unbounded queues and duplicate processing. Apply back-pressure if a large pasteboard payload takes time to process. Measure idle CPU, memory footprint, popup launch latency, capture latency and database growth with realistic workloads.

Do not use Swift concurrency (`async`/`await`, actors or APIs requiring newer OS runtimes) in the baseline implementation unless a compatibility-safe architecture is proven. GCD and `OperationQueue` are suitable baseline mechanisms.

## 13. Compatibility strategy

### 13.1 API discipline

- Configure the deployment target as macOS 10.13.
- Build with a toolchain that can still target the required OS, or document the exact build environment needed.
- Audit availability annotations and runtime behavior.
- Use `#available` checks for newer APIs and provide fallbacks.
- Avoid making newer frameworks a hard dependency for baseline functionality.

### 13.2 Hardware

The product goal includes older Intel Macs. Apple Silicon support should be tested separately; the macOS 10.13 minimum inherently limits which hardware/OS combinations are possible. Produce and validate appropriate architecture builds rather than assuming one artifact covers every target.

### 13.3 Test matrix

At minimum, plan tests for:
- macOS 10.13 on supported Intel hardware or a reliable test environment.
- A later Intel macOS release, including the developer's Ventura environment.
- Current macOS release(s) selected for distribution.
- Intel and Apple Silicon builds where supported by the chosen OS range.

## 14. Security and privacy architecture

- Core app operation is local-only.
- No network service is required for clipboard capture, history, search or organization.
- Do not include clipboard content in logs, analytics or crash reports.
- Keep permissions optional where possible and explain their purpose.
- Restrict file access to the user's application data and user-selected resources.
- Consider macOS file protection and backup implications; do not claim database encryption unless it is implemented and tested.
- Document what is stored, where it is stored and how the user can clear it.

## 15. Error handling and recovery

Handle at least:
- Pasteboard data becoming unavailable during capture.
- Unsupported or malformed representations.
- Attachment write/read failure.
- Database open, write or migration failure.
- Global hotkey registration conflict.
- Permission denial.
- Insufficient disk space.
- Corrupt or orphaned attachment files.

Failures should not crash the menu-bar app or silently destroy history. Use structured error reporting and offer recovery steps where possible.

## 16. Suggested implementation phases

These are sequencing recommendations, not a finalized release commitment.

### Phase A — Technical validation
- Confirm Xcode/toolchain strategy for macOS 10.13.
- Build a minimal AppKit menu-bar application.
- Prototype global hotkey registration.
- Prototype pasteboard change detection and type enumeration.
- Measure idle CPU and capture latency on older Intel hardware.

### Phase B — Core history foundation
- Domain models and SQLite repository.
- Text and URL capture/restoration.
- Deduplication and history ordering.
- Attachment storage for images.
- Basic retention framework with policy kept configurable until approved.

### Phase C — Primary experience
- Quick Popup.
- Full Manager.
- Keyboard navigation and basic search after search requirements are confirmed.
- Restore-to-clipboard behavior.

### Phase D — Organization and format breadth
- Automatic categories.
- Pins, collections and tags.
- RTF, HTML, file references and color handling.
- Improved image handling and previews.

### Phase E — Hardening and release
- Privacy controls and app exclusions.
- Accessibility and error states.
- Compatibility matrix, performance and data migration tests.
- Signing, notarization and distribution workflow.

## 17. Architecture decisions still required

1. Search feature set and indexing engine.
2. Exact popup implementation and focus/dismissal rules.
3. Restore-only versus automatic paste behavior.
4. Clipboard type fidelity and maximum payload sizes.
5. Monitoring interval and capture/exclusion policy.
6. Retention precedence and pinned-item exceptions.
7. Database encryption, backup and export/import requirements.
8. Default and customizable global shortcuts.
9. Launch-at-login and menu-bar lifecycle details.
10. License, distribution channel, signing/notarization and update mechanism.
11. Final MVP scope and acceptance criteria.

## 18. Architecture decision record policy

Record consequential decisions in a lightweight `docs/decisions/` directory using numbered records, for example:

```text
docs/decisions/
├── 0001-native-appkit.md
├── 0002-local-sqlite-storage.md
└── 0003-clipboard-retention-policy.md
```

Each record should include context, decision, alternatives considered, consequences, compatibility impact and status. Only mark a decision accepted after product-owner approval.

## 19. Initial acceptance criteria

The architecture foundation is validated when:
- The app builds for macOS 10.13 with the chosen toolchain.
- The menu-bar app can run without a main window.
- Clipboard changes can be detected without blocking the UI.
- Supported representations can be enumerated and captured safely.
- Text history can be persisted and restored.
- Attachments can be stored and retrieved independently of SQLite.
- The popup and full manager can consume the same history service.
- Tests cover core persistence, deduplication and retention policy boundaries.
- Clipboard payloads are absent from logs and network traffic.

## 20. Phase 04 implementation record — core foundation

This section records what actually exists after Phase 04. It refines, but does not
replace, the specification above. Clipboard capture, storage, search and UI
features are **not** implemented; only the domain layer, service boundaries,
configuration, logging, errors and inter-module events exist.

### 20.1 Implemented modules

| Module | Files | Status |
|---|---|---|
| `App/` | `main.swift`, `AppDelegate`, `ApplicationCoordinator`, `ApplicationEnvironment`, `MenuBarController` | Composition root, lifecycle and menu bar wired |
| `Clipboard/` | `ClipboardContentType`, `ClipboardItem` (+ `ClipboardSource`, `ClipboardRepresentation`), `ClipboardService` | Models and protocols; no pasteboard adapter |
| `History/` | `HistoryRepository`, `HistoryServicing`, `RetentionPolicy` | Protocols and policy value type |
| `Storage/` | `ApplicationStorageLocation`, `AttachmentStoring`, `StorageLocating` | Path resolution and directory creation only |
| `Organization/` | `ClipboardCategory`, `Classifying` | Value type and protocol; no taxonomy decision |
| `Search/` | `SearchQuery`, `Searching` | Query value type and protocol |
| `Hotkeys/` | `HotKey`, `GlobalHotKeyManaging`, `HotKeyError` | Value type and protocol; no Carbon bridge |
| `UI/Manager/` | `ManagerWindowController` | Placeholder window only |
| `UI/Popup/` | `PopupPresenting` | Protocol only |
| `Support/` | `AppInfo`, `AppConfiguration`, `Preferences`, `Logging`, `AppError`, `EventBus` | Implemented infrastructure |

### 20.2 Service boundaries

| Protocol | Module | Purpose | Concrete implementation |
|---|---|---|---|
| `ClipboardReading` | Clipboard | Read change count and a pasteboard snapshot | `GeneralPasteboardReader` (phase 5) |
| `ClipboardWriting` | Clipboard | Write representations back to the pasteboard | None yet |
| `ClipboardMonitoring` | Clipboard | Start/pause/stop change detection, delegate callbacks | `PasteboardMonitor` (phase 5) |
| `HistoryRepository` | History | Persist and query entries | None yet (phase 5) |
| `HistoryServicing` | History | Record snapshots, list, pin, remove | None yet (phase 6) |
| `AttachmentStoring` | Storage | Store/load/remove binary attachments | None yet (phase 8) |
| `Classifying` | Organization | Assign a category to an entry | None yet (phase 15) |
| `Searching` | Search | Query history | None yet (phase 25) |
| `GlobalHotKeyManaging` | Hotkeys | Register/unregister a shortcut | None yet (phase 10) |
| `PopupPresenting` | UI | Show/hide the quick popup | None yet (phase 11) |
| `Logging` | Support | Structured, payload-safe events | `OSLogLogger` |
| `Preferences` | Support | Typed preference storage | `UserDefaultsPreferences` |

Repository and service methods use completion handlers with
`Result<Value, AppError>`. No Swift concurrency is used, per TDR-003.

### 20.3 Domain model as implemented

`ClipboardItem` mirrors [`Architecture.md`](Architecture.md) §6:

- `id: UUID`, `primaryType: ClipboardContentType?`, `previewText: String?`
- `source: ClipboardSource` (bundle identifier and application name, both optional)
- `capturedAt: Date`, `lastUsedAt: Date?`
- `contentFingerprint: String` (computed later, not in this phase)
- `representations: [ClipboardRepresentation]`
- `isPinned: Bool`, `categoryKey: String?`

`ClipboardRepresentation` carries `pasteboardType`, `storageKind`
(`inline`/`attachment`/`reference`), optional `textValue`, optional
`attachmentRelativePath`, and `byteCount`.

`ClipboardContentType` is a `String`-backed enum covering text, rich text, HTML,
image, link, file and color. It deliberately defines **no** category taxonomy —
that remains open (Q-09) and belongs to `Classifying`.

`ClipboardSnapshotItem`/`ClipboardSnapshotRepresentation` are adapter-facing DTOs
(raw type strings + `Data`) so pasteboard access stays out of the domain layer.

### 20.4 Configuration

`AppConfiguration` is the single source of build-time and path configuration:

- `info: AppInfo` (bundle name/version/build)
- `bundleIdentifier: String`
- `storageLocation: ApplicationStorageLocation`
- `retentionPolicy: RetentionPolicy` (approved defaults: 500 items, 7 days)

`AppConfiguration.live(bundle:fileManager:)` resolves the bundle identifier and the
Application Support directory; it throws `AppError.configurationFailure` when the
identifier is missing rather than inventing a fallback.

`ApplicationStorageLocation` resolves `OpenClipy.sqlite`, `Attachments/`,
`Thumbnails/` and `Exports/` under
`~/Library/Application Support/<bundle identifier>/` and can create those
directories idempotently. It never hard-codes the home directory and is fully
injectable with a base URL for tests.

User-editable settings are not part of this phase; `Preferences` provides typed
`UserDefaults` access for later phases without defining any product defaults.

### 20.5 Logging

`LogEvent` is a typed value: `category`, `name`, `level` and a
`[String: LogValue]` map where `LogValue` is restricted to counts, identifiers,
flags and durations. **There is no free-form message parameter**, which makes it
difficult to log clipboard payloads accidentally. `formattedMessage()` sorts keys
so output is deterministic and testable.

`OSLogLogger` writes through `os_log` with a public format string containing only
the typed values. No clipboard content, image bytes, file contents or sensitive
URLs are logged anywhere in the foundation.

### 20.6 Errors

`AppError` is a closed, `Equatable` enum with cases for storage, clipboard,
configuration, permission and unavailable features. Each case provides an
`errorDescription` and `recoverySuggestion` via `LocalizedError`. Cases carry
operation names or keys — never user content.

### 20.7 Inter-module communication

`EventBus` is an in-process, thread-safe publish/subscribe bus:

- `subscribe(_:)` returns an `EventSubscription` that cancels on deinit.
- `publish(_:)` snapshots subscribers under a lock and invokes them
  **synchronously on the publishing thread**; UI subscribers must dispatch to the
  main queue themselves.
- Events: `applicationLaunched`, `clipboardMonitoringChanged(isRunning:)`,
  `historyChanged`, `configurationChanged`.

`AppDelegate` composes the environment, logs `application_launched` and publishes
`.applicationLaunched`. It terminates cleanly if configuration resolution fails.

### 20.8 Composition root

```text
AppDelegate
  └── ApplicationEnvironment (configuration, logger, preferences, events)
        └── ApplicationCoordinator (menu bar, manager window)
```

`ApplicationEnvironment.live()` is the only place that constructs concrete
infrastructure. Tests and future phases can inject any conforming type instead.

### 20.9 Explicitly not implemented

- Pasteboard writing (restore) — see §21 for the reading and monitoring engine.
- SQLite schema, queries, migrations or attachment I/O.
- Retention cleanup execution at the time of Phase 04 (implemented in Phase 08;
  see §24).
- Classification rules, search normalization or queries.
- Global shortcut registration, popup presentation or settings UI.
- Permission prompts or synthetic paste.

### 20.10 Verification performed

- All application sources compile with `swiftc` for
  `x86_64-apple-macos10.13` (macOS 13.7.8 host, SDK 13.3).
- A scratch harness exercising the models, retention policy, event bus,
  preferences, storage location, logging formatting, errors and configuration
  passed 28 checks at runtime.
- `OpenClipyTests` contains nine unit-test files covering the same surface.
  XCTest itself could not run because Xcode is not installed on the development
  machine; the project and test bundles remain unverified by `xcodebuild`.

### 20.11 Decisions referenced

TDR-001 (Swift/AppKit), TDR-002 (10.13 target), TDR-003 (no Swift concurrency),
TDR-007 (storage abstraction), TDR-015 (availability discipline). See
[`TECH_DECISIONS.md`](TECH_DECISIONS.md).

## 21. Phase 05 implementation record — clipboard monitoring engine

Implements change detection, capture, type detection and consecutive-duplicate
suppression. Restoring content, persistence and UI remain unimplemented.

### 21.1 Components

| File | Role |
|---|---|
| `Clipboard/PasteboardReader.swift` | `GeneralPasteboardReader`: reads `NSPasteboard` items into a sorted snapshot; records the frontmost application as the source |
| `Clipboard/PasteboardMonitor.swift` | `PasteboardMonitor`: timer-driven change detection, pause/resume/stop, capture dispatch, error reporting |
| `Clipboard/ClipboardFingerprint.swift` | SHA-256 fingerprint over sorted representations (CommonCrypto) |
| `Clipboard/ClipboardTypeDetector.swift` | Maps pasteboard type identifiers to `ClipboardContentType`; derives preview text |
| `Clipboard/ClipboardDuplicateDetector.swift` | Recent-fingerprint ring used to suppress repeated captures |

### 21.2 Change detection

- The monitor polls `NSPasteboard.changeCount` on a `Timer` scheduled on the main
  run loop in `.common` mode. Default interval: **0.5 s**, with a 20% tolerance.
  The value is a candidate from [`TECHNICAL_RESEARCH.md`](TECHNICAL_RESEARCH.md);
  Q-06 remains open, so it is not a permanent product decision.
- `start(interval:)` records the current change count as a **baseline**, so
  content already on the clipboard at launch is not captured.
- A change is processed only when the count differs from the last processed value.
  The same count is never read twice.
- `poll()` is internal and used by tests; it returns `false` when no change is
  pending or the monitor is not running.

### 21.3 Change-count semantics discovered during implementation

Measured on macOS 13.7.8 (`NSPasteboard` named pasteboard and the general board):

- `clearContents()` increments `changeCount`.
- Writing after `clearContents()` does **not** increment it again.

Consequences:

- A writer must clear first; the monitor sees one change per copy operation.
- Our own restores will later increment the count; **own-write suppression is not
  implemented yet** and belongs to the restore/paste phase (Roadmap phase 12).
  Until then, a restore performed by this app would be captured as a new change.

### 21.4 Threading

| Work | Queue |
|---|---|
| Timer tick, `changeCount` read, state transitions, duplicate check | Main thread (state is main-confined) |
| Pasteboard payload read, fingerprint computation | `captureQueue` (serial, utility QoS) |
| Capture/failure delivery | `delegateQueue` (`.main` by default) |

The delegate is `weak`. Stopping or pausing while a capture is in flight discards
the result because the completion re-checks state on the main thread. All public
methods hop to the main thread when called elsewhere.

### 21.5 Capture model

- All pasteboard items in one copy are merged into a **single snapshot**; the first
  occurrence of a pasteboard type wins.
- Empty or unreadable representation data is skipped; a snapshot with no
  representations is treated as an empty clipboard and ignored.
- Representations are sorted by type identifier so fingerprints and tests are
  deterministic.
- The source application is taken from `NSWorkspace.frontmostApplication` at read
  time (bundle identifier and localized name), and is injectable for tests.

### 21.6 Type detection

Priority order (highest first): file URL → URL → HTML → RTF → PNG/TIFF → color →
plain text. Unknown types return `nil`. Preview text comes from the plain-text
representation, truncated to 200 characters **by `Character`**, not by byte.

The taxonomy is not decided by this detector: it maps to content types only, and
categories remain blocked by Q-09.

### 21.7 Duplicate detection

- Fingerprint: SHA-256 over `type + 0x00 + data + 0x00` for each sorted
  representation. `CryptoKit` is macOS 10.15+, so CommonCrypto is used (available
  at the deployment floor).
- Order-independent and type-sensitive; an empty snapshot has a stable digest.
- `RecentClipboardDuplicateDetector` keeps a small ring. Default capacity is
  **1**, so only consecutive identical content is suppressed (re-copying the same
  text does not create an immediate repeat). Larger capacities are supported for
  tuning but are not used by default.
- History-level deduplication (collapsing repeats across the timeline and moving
  an entry to the top) is **not** implemented; that is Phase 06 and uses the same
  fingerprint.

### 21.8 Pause, resume and stop

| Transition | Effect |
|---|---|
| `start` | Baseline current count; schedule timer; state `.running` |
| `pause` | Invalidate timer; state `.paused`; no captures |
| `resume` | Re-baseline current count (content copied while paused is **not** captured); reschedule timer; state `.running` |
| `stop` | Invalidate timer; clear baseline; state `.stopped` |

`start` is ignored unless stopped; `pause` only applies while running; `resume`
only applies while paused; `stop` is idempotent.

### 21.9 Errors, empty and unsupported content

- A read failure is logged as `capture_failed` (operation identifier only) and
  reported through `clipboardMonitor(_:didFailWith:)`; monitoring keeps running
  and later changes are still captured.
- Empty clipboards, unsupported types and unreadable representations are ignored
  without raising an error; a failed snapshot does not mark content as a duplicate.
- Logging never includes clipboard payloads: events carry representation counts,
  interval durations and reason identifiers.

### 21.10 Wiring

`ApplicationEnvironment` now constructs `GeneralPasteboardReader` and
`PasteboardMonitor`. Monitoring is **not started automatically**: there is no
history consumer yet, so capture would be discarded. Phase 06 starts it once a
history service exists and can persist entries.

### 21.11 Verification performed

- All sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 36 runtime checks: fingerprint determinism and
  sensitivity, type priority, preview truncation, duplicate suppression, baseline
  behaviour, capture delivery, same-count suppression, pause/resume semantics,
  failure reporting and recovery, and real reads/writes against a named
  `NSPasteboard` (single type, multiple representations, empty board).
- The app launches and terminates cleanly with the engine wired into the
  environment but stopped.
- XCTest and `xcodebuild` still cannot run on this machine (no Xcode).

### 21.12 Known limitations

1. Polling observes clipboard **state**, not events: multiple copies between two
   ticks collapse to the last one. Interval tuning is part of Q-06.
2. Own-write suppression is absent until the restore phase.
3. macOS 10.13 runtime behaviour of timers, `NSPasteboard` off-main reads and
   `NSWorkspace` lookups remains unverified.
4. The monitor reads payloads on a background queue per TDR-004; Apple does not
   document `NSPasteboard` thread safety, so this remains a tracked risk (TR-04).
5. No content size limits yet (Q-05); a very large image is read fully into memory.

## 22. Phase 06 implementation record — content detection and processing

Adds a synchronous, side-effect-free processing layer that turns a clipboard
snapshot into validated content, preview text, metadata and an image thumbnail.
Nothing is persisted and no UI consumes the result yet.

### 22.1 Components

| File | Role |
|---|---|
| `Clipboard/ClipboardProcessingModels.swift` | `ProcessedClipboardContent`, representation, metadata, thumbnail, warnings and outcome types |
| `Clipboard/ClipboardTextProcessors.swift` | UTF-8/UTF-16 text decoding, HTML-to-text extraction, RTF-to-text extraction |
| `Clipboard/ClipboardImageProcessors.swift` | Pixel dimensions via ImageIO, bounded PNG thumbnails |
| `Clipboard/ClipboardValueProcessors.swift` | URL, file-reference and color parsing |
| `Clipboard/ClipboardContentProcessor.swift` | Orchestration, preview selection, metadata assembly, warnings |
| `Clipboard/ClipboardContentProcessingService.swift` | Duplicate-suppressing entry point returning `.processed`, `.duplicate` or `.empty` |

### 22.2 Format support

| Format | Detection source | Processing | Preserved |
|---|---|---|---|
| Plain text | `public.utf8-plain-text`, `NSStringPboardType` | UTF-8, then UTF-16 decoding; preview truncated to 200 characters | Original bytes |
| Code snippets | Plain-text types | Treated as text (no language detection or highlighting — unconfirmed) | Original bytes |
| Rich text (RTF) | `public.rtf` | `NSAttributedString` RTF import; plain preview derived | Original RTF bytes |
| HTML | `public.html` | Tag stripping with script/style suppression and entity decoding; **never rendered** | Original HTML bytes |
| Images | `public.png`, `public.tiff` | ImageIO dimension inspection; thumbnails bounded to 160 px | Original image bytes |
| URLs | `public.url` | UTF-8 string or property-list string; scheme required | Original bytes |
| Files/folders | `public.file-url` | File URL parsing, existence and directory flags; **contents never read** | Original reference |
| Colors | `com.apple.cocoa.pasteboard.color` | `NSPasteboardReading` decode with keyed-archive fallback; normalized to sRGB hex | Original bytes |

### 22.3 Metadata

`ClipboardContentMetadata` records total byte size, representation count,
character count of the selected text, image pixel width/height, file reference
count, color hex and `processedAt`. The clock is injectable so tests are
deterministic. Capture time, source application and the fingerprint stay on the
snapshot/history side.

### 22.4 Multiple representations

- Every representation is processed independently; one unreadable representation
  does not discard the others.
- Preview priority: plain text → RTF-derived → HTML-derived → URL →
  file display names → color hex.
- The primary content type still comes from `ClipboardTypeDetector`, not from
  preview selection.

### 22.5 Validation and error handling

- Known types that fail to decode add a `ClipboardProcessingWarning`
  (`unreadableText`, `unreadableRichText`, `unreadableHTML`, `unreadableImage`,
  `unreadableColor`, `invalidURL`, `invalidFileReference`), deduplicated.
- Unknown pasteboard types are ignored silently: snapshots routinely contain
  private types that are not errors.
- Corrupt image data yields a warning and no thumbnail while text previews from
  the same snapshot survive.

### 22.6 Duplicate processing and memory

- `ClipboardContentProcessingService` computes the SHA-256 fingerprint and returns
  `.duplicate` for a repeated snapshot before any decoding happens, so expensive
  image or RTF work is skipped. `.empty` is reported for snapshots with no
  representations.
- The monitor already suppresses consecutive duplicates; this guard protects any
  other caller (for example a future importer). The service keeps state and must
  be used serially.
- Representation `Data` is value-shared rather than copied. Images are inspected
  through ImageIO and thumbnailed at a bounded size, so full-resolution decoding
  never happens during processing. Payload size caps are still open (Q-05).

### 22.7 Threading

Processing is synchronous and free of shared state (apart from the service's
dedupe ring). It performs no UI work and is intended to run on the processing
queue; callers must not invoke it on the main thread with large images.

### 22.8 Verification performed

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 45 checks covering text/HTML/RTF extraction, image
  dimensions and thumbnails, URL/file/color parsing, orchestration, warnings,
  dedupe and full pipelines over a real named `NSPasteboard` (multi-representation
  text+image, URL, file, color and RTF).
- XCTest and `xcodebuild` still cannot run on this machine (no Xcode).

### 22.9 Known limitations

- HTML extraction is a heuristic preview, not a full HTML parser; complex markup
  may leave stray text.
- RTF import uses AppKit and can be comparatively slow for very large documents.
- Colors are normalized to sRGB; source color space is not retained.
- File references are not validated for accessibility later, and contents are
  never copied.
- OCR is unavailable on macOS 10.13 (Vision requires 10.15).
- No OCR, language detection, syntax highlighting or content size limits.

## 23. Phase 07 implementation record — local database and storage

Adds SQLite persistence and file-based attachments. No history service, retention
policy or UI uses them yet. Full operational detail:
[`Storage.md`](Storage.md).

### 23.1 Components

- `SQLiteDatabase`: one connection per file, serial queue, `SQLITE_OPEN_FULLMUTEX`,
  2 s busy timeout, foreign keys on, WAL, `synchronous = NORMAL`, reentrant
  transactions with rollback.
- `MigrationRunner` + `StorageMigrations`: `PRAGMA user_version`, ascending
  transactional migrations, rejection of newer or duplicate versions.
- `SQLiteHistoryRepository`: insert, update, fetch, fetchRecent, delete,
  deleteAll, count for entries and representations; completion APIs conform to
  `HistoryRepository`.
- `FileSystemAttachmentStore`: SHA-256 content-addressed files, atomic writes,
  dedupe, traversal-safe path resolution.
- `StorageMaintenanceService`: attachment listing, explicit orphan removal and
  storage-size reporting.
- `StorageBootstrapper` / `StorageStack`: directory creation, database open and
  migration in one call.

### 23.2 Schema

Version 1 creates `entries`, `representations` (unique per entry and pasteboard
type, with sort order), `categories`, `collections`, `entry_collections`, `tags`
and `entry_tags`, plus indexes on capture time, fingerprint, pin state and
representation ownership. Deletes cascade.

### 23.3 Integrity rules

- Entry writes and representation replacement are transactional.
- Corrupt rows raise `decode_entry`/`decode_representation`; data is never
  silently dropped.
- Deleting an entry never deletes attachments implicitly; orphan removal is
  explicit and caller-supplied.
- A database newer than the app is refused rather than migrated.

### 23.4 Explicitly not implemented

- Retention policy at the time of Phase 07 (implemented in Phase 08; see §24).
- Export/import and encryption (Q-08), persisted thumbnails, collections/tags
  APIs, and multi-instance coordination.
- Wiring storage into `ApplicationEnvironment` (done in Phase 08, §24).

### 23.5 Verification

Sources compile for `x86_64-apple-macos10.13`; a scratch harness passed 31
storage checks including migrations, CRUD, rollback, cascade, corruption,
attachments and persistence across reopen. XCTest and `xcodebuild` remain
unverified because Xcode is not installed.

## 24. Phase 08 implementation record — history management

Connects monitoring, processing and storage into an automatic history, and
implements the approved retention rule. No UI consumes the history yet.

### 24.1 Components

| File | Role |
|---|---|
| `History/HistoryStore.swift` | Synchronous repository contract used by services (`insert`, `update`, `fetch`, `fetchByFingerprint`, `fetchAll`, `fetchRecent`, `delete`, `delete(ids:)`, `deleteAll`, `count`) |
| `History/SQLiteHistoryRepository.swift` | Now also conforms to `HistoryStore`; adds fingerprint lookup, bulk fetch and batch delete |
| `History/RetentionManager.swift` | Pure decision function: which entries exceed the policy at a given time |
| `History/ClipboardHistoryService.swift` | Records snapshots, deduplicates by fingerprint, stores inline text or attachments, pins, removes, clears and enforces retention |
| `History/HistoryCapturePipeline.swift` | Bridges monitor events to the history service on a utility queue |
| `App/ApplicationEnvironment.swift` | Opens storage at launch and wires the pipeline; monitoring now starts automatically |

### 24.2 Capture path

```text
PasteboardMonitor (main) → HistoryCapturePipeline (utility queue)
    → ClipboardHistoryService.record
        → fingerprint lookup → insert or bump existing entry
        → retention cleanup → orphan attachment sweep
        → historyChanged event
```

- New content is processed once, converted to representations and stored.
- Plain text, URL and file-URL data are stored inline; RTF, HTML, images and
  colors are stored as content-addressed attachments so original bytes are
  preserved.
- Recording happens off the main thread; the monitor itself still polls on main.

### 24.3 Deduplication and ordering

- Fingerprint is the SHA-256 of sorted representations.
- A repeat of known content does not create a second row: the existing entry is
  updated with a new `capturedAt`, which moves it to the top. Pinning, category and
  representations are preserved.
- Ordering is `captured_at DESC, id DESC`; ties are deterministic.
- Consecutive repeats are already suppressed by the monitor, so they usually never
  reach the service.

### 24.4 Retention (approved decision)

Decision record:
[`decisions/0001-pinned-item-retention.md`](decisions/0001-pinned-item-retention.md).

- Unpinned entries older than 7 days are removed.
- Unpinned entries beyond the 500 newest are removed.
- Pinned entries are exempt from both rules and do not count toward the cap.
- Cleanup runs after each capture and via `ClipboardHistoryService.cleanup()`.
- Removal is transactional and followed by an orphan attachment sweep.
- Invalid policies are ignored (no deletion) rather than guessing.

### 24.5 Retrieval, pinning, deletion and clearing

- `recentItems(limit:)`, `count()`, `setPinned(_:for:)`, `remove(id:)`,
  `clearAll()` are available synchronously and through `HistoryServicing`
  completion APIs.
- `remove` and `clearAll` sweep now-unreferenced attachment files.
- `clearAll` deletes every entry and every attachment file within the store.

### 24.6 Wiring and startup behaviour

`ApplicationEnvironment.live()` now opens the storage stack (creating directories
and migrating), builds the history service with the configuration's retention
policy, and constructs the capture pipeline. `ApplicationCoordinator.start()`
starts the pipeline after the menu bar is installed; `stop()` stops it. A failure
to open storage terminates startup with a logged bootstrap error rather than
running without persistence.

### 24.7 Explicitly not implemented

- Popup or manager UI, settings for limits, search, categories, collections/tags
  APIs, export/import, encryption.
- A background cleanup timer; cleanup is event-driven.
- Own-write suppression for restores (restore is not implemented yet).

### 24.8 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 28 history checks end-to-end: inline and attachment
  storage, dedupe bumps, recency ordering, pin state, remove/clear attachment
  sweeps, count and age retention with both pin policies, and automatic capture
  through the monitor → pipeline → storage path.
- The app launches with storage and the pipeline wired.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed.

### 24.9 Known limitations

- Retention evaluates all entries after each capture; at the 500-item scale this
  is acceptable but should be revisited if the cap grows.
- The polling interval remains the 0.5 s candidate (Q-06 open).
- No UI indicates monitoring or storage state yet.
- Storage growth from pinned items is unbounded by design until settings exist.

## 25. Phase 09 implementation record — quick popup

Implements the floating clipboard popup with list, previews, keyboard navigation
and restore-to-clipboard. The Full Manager remains a placeholder and no global
shortcut exists yet.

### 25.1 Components

| File | Role |
|---|---|
| `UI/Popup/QuickPopupPanel.swift` | Borderless `NSPanel` subclass that can become key and routes Return/Escape |
| `UI/Popup/QuickPopupController.swift` | Window construction, list data source, selection, previews, loading/empty/error states, restore, dismissal |
| `UI/Popup/PopupLayout.swift` | Pure geometry: centered horizontally, inset from the top of the active screen |
| `UI/Popup/PopupFormatting.swift` | View models, type badges, titles, subtitles and relative timestamps |
| `UI/Popup/PopupHistoryProviding.swift` | Narrow history contract and item actions (pin/delete) used by the popup |
| `UI/Design/DesignSystem.swift` | Semantic spacing, typography, colors, metrics, guarded icons, motion and accessibility helpers |
| `UI/Design/NativeComponents.swift` | Hover row, content-type badge, empty state and detail text view |
| `Clipboard/PasteboardWriter.swift` | Restores inline text and attachment data to `NSPasteboard` |

### 25.2 Window behavior

- Borderless `NSPanel`, non-activating style, transparent background with a
  `NSVisualEffectView` (popover material, 12 pt corner radius), floating level,
  joins all spaces and appears over full-screen apps.
- Positioned on the screen containing the mouse pointer: horizontally centered,
  80 pt from the top, clamped to the visible frame.
- The app activates on show and the table becomes first responder. A global
  mouse-down monitor closes the popup; Escape also closes it.
- **Provisional:** placement, size and dismissal follow `Design.md`'s open
  decisions and Q-03; this is a prototype, not a final interaction contract.

### 25.3 List and previews

- Loads the most recent 100 entries off the main thread with a generation guard,
  then reloads on main. A `historyChanged` subscription refreshes the list while
  visible.
- Rows use a native content-type badge (SF Symbol on macOS 11+, text badge
  fallback), up to 80 characters of preview (newlines flattened), a subtitle
  (pin state, type, relative time, source app), a pin indicator and hover/focus
  states through `HoverRowView`.
- Relative times use `DateComponentsFormatter` because
  `RelativeDateTimeFormatter` requires macOS 10.15.
- The preview area shows the text preview (or a type placeholder) and metadata.
  Image entries load a 96 px thumbnail from the attachment on a background queue
  through ImageIO; stale results are discarded by generation. HTML is never
  rendered.
- Empty, loading and error states replace the list; load errors keep the popup
  usable.

### 25.4 Keyboard and selection

| Input | Action |
|---|---|
| ↑ / ↓ | Move selection (NSTableView) |
| Return / Enter | Paste the selected item into the previous app and close |
| ⌘C | Copy the selected item to the clipboard (context menu and shortcut) |
| ⌘P | Pin or unpin the selected item |
| Delete (context menu) | Confirm, then remove the item from history |
| Double-click | Restore the selected item to the clipboard and close |
| Escape | Close without changing the clipboard |

The first row is selected after every load. Copy or paste failures keep the popup
open and display the error description.

### 25.5 Restore behavior

- `GeneralPasteboardWriter` writes all representations of the selected entry in
  one `NSPasteboardItem`, reading inline text from `textValue` and binary data
  from the attachment store.
- The pasteboard is cleared first, then written; an empty entry or an entry whose
  data cannot be resolved raises `clipboardFailure` instead of writing partial
  garbage.
- Restore-to-clipboard only. Automatic paste remains unimplemented and
  unapproved (Q-04).
- Own-write suppression is still absent; restoring content re-enters the monitor,
  but the history fingerprint rule bumps the existing entry rather than creating a
  duplicate.

### 25.6 Wiring

`ApplicationEnvironment` now exposes a clipboard writer.
`ApplicationCoordinator` owns the popup controller and opens it from the menu bar
("Open Clipboard Popup"); the global shortcut arrives with Phase 10.

### 25.7 Explicitly not implemented

- Global shortcut (Phase 10), search field (Q-02), pin/delete actions from the
  popup, categories/collections/tags, the Full Manager UI.
- VoiceOver and full accessibility audit; only standard AppKit controls and
  labels are used so far.
- Multiple-display and macOS 10.13 interaction testing.

### 25.8 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 21 popup checks: layout geometry, badges, titles,
  subtitles, relative timestamps, writer restore paths, controller load/select/
  restore and empty/error handling.
- A window smoke test created the real panel, showed it, loaded one item, and
  hid it successfully.
- The app launches and the menu bar exposes the popup command.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed.

## 26. Phase 10 implementation record — full manager window

Replaces the placeholder manager with a three-pane AppKit window offering list
and grid views, category navigation, previews and bulk actions. Search remains
unimplemented by rule.

### 26.1 Components

| File | Role |
|---|---|
| `UI/Manager/ManagerWindowController.swift` | Window, sidebar, list, grid, detail pane, states, actions, loading |
| `UI/Manager/ManagerCategory.swift` | Category enum, matching rules, filtering and counts |
| `UI/Manager/ManagerSelection.swift` | Selection model: copy/modify eligibility, pin state, summary |
| `UI/Manager/ManagerHistoryProviding.swift` | Manager-facing history contract |
| `UI/Manager/ManagerThumbnailCache.swift` | Bounded (120) async thumbnail cache using ImageIO |
| `UI/Manager/ManagerGridItem.swift` | Collection-view card with badge, title, subtitle and thumbnail |

### 26.2 Layout

- `NSSplitViewController` with a collapsible sidebar (180–300 pt), flexible
  center and collapsible detail pane (240–420 pt); native dividers replace the
  former fixed separators. An `NSToolbar` provides a sidebar toggle.
- Sidebar is a source-list `NSTableView` over an `NSVisualEffectView` (sidebar
  material) with SF Symbol category icons and native group rows on macOS 11+.
- Content accessory bar: search, date/app filters, List/Grid segmented control,
  item count, Copy, Pin/Unpin, Delete, Clear…, and Organize.
- List and grid share the same filtered data and selection; switching modes
  preserves selected identifiers.

### 26.3 Categories

Navigation is by approved content type plus pin state. Custom categories,
collections and tags are **not** exposed: the taxonomy is undecided (Q-09) and
only the schema exists. Items appear in their type category and in Pinned when
pinned.

### 26.4 Views

- **List:** single-column table, row height 46 (38 compact), native content-type
  badge + truncated title + subtitle + pin symbol, hover rows, multiple selection.
- **Grid:** `NSCollectionViewFlowLayout`, 180×112 cards with a dynamic
  appearance-aware card background, selection accent, hover state, two-line title,
  subtitle and a 48 pt thumbnail for image entries. Thumbnails load asynchronously
  from the attachment store through a 120-entry cache; stale callbacks are ignored
  by comparing the represented item identifier.
- **Detail:** selectable text preview in a scroll view (or type placeholder),
  metadata line (pin · type · relative time · source) and a bounded image
  preview. Multi-select shows “N items selected”; no selection shows a hint.

### 26.5 Actions

| Action | Behavior |
|---|---|
| Copy | Enabled only for a single selection; writes through the shared pasteboard writer |
| Pin / Unpin | Applies to the whole selection; target state is the inverse of “all pinned” |
| Delete | Confirms, then bulk-deletes entries and sweeps orphaned attachments |
| Clear… | Confirms, then deletes every entry and attachment, including pinned items |

Destructive actions require confirmation through a sheet; tests exercise the
non-confirming path. Transient outcomes (“Copied to clipboard”, “Deleted 2
items”, “History cleared”) appear in the status area for two seconds.

### 26.6 States and refresh

- Loading, empty (per category), error and transient status states share one
  centered status label with a spinner.
- Data loads off the main thread with a generation guard; the list refreshes on
  `historyChanged` while the window is visible.
- Actions reload synchronously so the UI reflects storage immediately.

### 26.7 Reuse and consistency

The manager shares `PopupFormatting` (badges, titles, subtitles, relative time),
`ThumbnailGenerator`, `GeneralPasteboardWriter`, `ClipboardHistoryService` and
the `EventBus` with the popup, so wording and behavior stay aligned.

### 26.8 Explicitly not implemented

- Search (explicitly excluded from this phase; Q-02).
- Custom categories, collection membership and tag editing (Q-09).
- Drag and drop, bulk copy of multiple items, import/export (Q-08).
- Dedicated keyboard shortcuts beyond standard table/collection navigation.
- Accessibility audit and macOS 10.13 interaction testing.

### 26.9 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 22 manager checks: loading, category filtering,
  selection summaries, copy, multi-select restrictions, pin toggling, bulk
  delete, clear, view-mode switching, empty/error states and a real window that
  shows, reloads and closes.
- The app launches with the manager wired to the menu bar.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed.

## 27. Phase 11 implementation record — search and filtering

Implements instant and fuzzy text search plus content-type, date, application,
tag and collection filters, and exposes search in both UI surfaces. Decision:
[`decisions/0002-search-scope.md`](decisions/0002-search-scope.md). No FTS, OCR or
code-aware search.

### 27.1 Components

| File | Role |
|---|---|
| `Search/SearchFilters.swift` | Content-type/date/application/tag/collection filters and folding normalization |
| `Search/SearchMatcher.swift` | Ranking: exact, prefix, word boundary, substring, fuzzy subsequence; filter evaluation |
| `Search/SearchService.swift` | `SearchQuery` (text + filters), `Searching` and `ClipboardSearching` protocols |
| `Search/ClipboardSearchService.swift` | Candidate fetch + in-memory ranking with completion API |
| `Search/SearchCandidatesProviding.swift` | Store contract for facet-filtered candidates |
| `Storage/SQLiteHistoryRepository.swift` | `fetchCandidates(filters:)` with `EXISTS` subqueries for tags/collections |

### 27.2 Matching and ranking

1. Fold text with case- and diacritic-insensitive folding.
2. Score: exact 1000, prefix 900, word-boundary 800, substring 700, fuzzy
   subsequence 300 + length credit − gap penalty.
3. Sort by score, then capture time descending, then identifier.
4. Empty text returns everything passing filters in recency order.

Fuzzy matching requires at least two query characters; single characters only
match through substring rules. Scores are intentionally simple and not persisted.

### 27.3 Filters

| Filter | Applied where |
|---|---|
| Content type | `SearchMatcher` (service) and manager local filtering |
| Date range | `SearchMatcher` using the current clock |
| Application bundle identifier or name | `SearchMatcher` |
| Tag names | SQL `EXISTS` join on `entry_tags`/`tags`, normalized with the same folding |
| Collection identifiers | SQL `EXISTS` join on `entry_collections` |
| Category keys | `entry.category_key` in SQL and `SearchMatcher` (phase 12) |

Values within one filter are OR; different filters are AND. Tag/collection
filters require storage-level joins because those relationships are not part of
`ClipboardItem`.

### 27.4 UI integration

- **Popup:** a search field between the header and preview, debounced 120 ms. Text
  queries go through `ClipboardSearchService`; an empty field shows recent items.
  Without a search service the popup falls back to local matching over recent
  items. Empty results show a query-specific message.
- **Manager:** a second header row with a search field (debounced 100 ms), a date
  range pop-up and an application pop-up built from the loaded history. Content
  type filtering remains the sidebar. Filtering happens in memory over the
  already-loaded items, so it is instant and keeps counts consistent.

### 27.5 Performance

- History is bounded by retention (500 unpinned plus pins), so candidate scans
  stay small; there is no unbounded index to maintain.
- Facet filters are pushed into SQL; text scoring runs over the remaining rows.
- Popup search runs on a serial background queue; manager filtering runs on the
  main thread over an in-memory array bounded by the same retention cap.

### 27.6 Explicitly not implemented

- SQLite FTS and any index persistence (unverified on macOS 10.13, V-04).
- OCR and code-aware search (excluded; Vision needs 10.15).
- Tag and collection pickers in the UI; the filters work but there is no
  organization UI yet (Q-09).
- Search history, saved searches, synonyms, ranking tuning.
- Server-side or network search of any kind.

### 27.7 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 24 checks: ranking order, diacritic folding, fuzzy
  subsequence, no-match behavior, type/date/application filters, service text
  matching, filter forwarding, SQL tag/collection joins, manager text/date/app
  filters and popup search through the service.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed.

## 28. Phase 12 implementation record — automatic categorization

Adds a deterministic classifier, automatic assignment at capture time, manual
correction and category-aware search. Decision:
[`decisions/0003-category-taxonomy.md`](decisions/0003-category-taxonomy.md).

### 28.1 Components

| File | Role |
|---|---|
| `Organization/SystemCategory.swift` | Fixed system taxonomy, display names and classification result |
| `Organization/CategoryClassifier.swift` | Content-type mapping, text pattern detection, code heuristic |
| `History/ClipboardHistoryService.swift` | Assigns the primary category on insert, exposes `setCategory` |
| `History/HistoryStore` / `SQLiteHistoryRepository` | Batch `updateCategory` |
| `UI/Manager/ManagerCategory.swift` | Sidebar categories for Code, Email and Phone; pattern-aware matching |
| `UI/Manager/ManagerWindowController.swift` | Context menu with Set Category / Uncategorized |
| `Search/SearchFilters.swift`, `SearchMatcher`, repository | `categoryKeys` filter end to end |

### 28.2 Rules

- Content types map directly: image, file, color, rich text, HTML, link.
- `mailto:` links become Email (Link alternate).
- Text detection: email regex, phone regex (7–15 digits with formatting or ≥10
  digits), URL regex, and a conservative code heuristic requiring structure plus
  a signal score of at least 3.
- Multiple detections produce a primary plus ordered alternates; only the primary
  is persisted (`category_key`).
- Unknown pasteboard types and empty previews stay uncategorized.
- Manual correction accepts any system category or nil; unknown keys are
  rejected with `invalid_category`. Corrections survive a re-copy.

### 28.3 Integration

- Capture assigns the category in `ClipboardHistoryService.record` before insert;
  duplicate bumps keep the existing (possibly manually corrected) category.
- Search filters by `categoryKeys` in SQL and in the local matcher.
- The manager sidebar counts include Code, Email and Phone; right-click offers
  Set Category for the selection.

### 28.4 Explicitly not implemented

- Persisting or filtering alternate categories (schema unchanged).
- Custom categories, collections and tag management (Q-09 still partially open).
- Language detection, syntax highlighting, machine learning or cloud inference.
- Confidence values in the UI; classification is deterministic and silent.

### 28.5 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 26 categorisation checks: every content type, email,
  phone, URL, code versus prose, mailto, multiple classifications, automatic
  history assignment, uncategorized content, search by category, manual
  correction, invalid keys, re-copy persistence and manager category filtering.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed.

## 29. Phase 13 implementation record — pins, collections and tags

Completes manual organization: collections and tags with membership, filtering,
search integration and manager UI. Pins were already implemented and keep the
retention behaviour from decision 0001. Decision:
[`decisions/0004-organization-model.md`](decisions/0004-organization-model.md).

### 29.1 Components

| File | Role |
|---|---|
| `Organization/OrganizationModels.swift` | `ClipboardCollection`, `ClipboardTag` |
| `Organization/OrganizationStore.swift` | Synchronous storage contract |
| `Organization/ClipboardOrganizationService.swift` | Validation, duplicate checks, normalization, events |
| `Storage/SQLiteHistoryRepository.swift` | Collection/tag CRUD, membership joins, item organization mapping |
| `Clipboard/ClipboardItem.swift` | `collectionIDs` and `tagIDs` loaded with each entry |
| `UI/Manager/ManagerOrganizationProviding.swift` | Manager-facing organization contract |
| `UI/Manager/ManagerWindowController.swift` | Sidebar sections, filters, Organize menu, item context submenus, rename/delete prompts |
| `UI/Manager/ManagerCategory.swift` | Sidebar row model including collection and tag rows |
| `UI/Popup/PopupFormatting.swift` | Subtitle shows collection/tag counts |

### 29.2 Semantics

- Collections: unique names (case-insensitive), ≤60 characters, many-to-many.
  Deleting a collection removes memberships only; items survive.
- Tags: unique normalized names (case/diacritic folded), display casing kept,
  many-to-many. Deleting a tag removes links only.
- Assignment is manual toggling for the current selection; no automatic
  collection/tag assignment.
- Item fetches attach sorted collection and tag identifiers via join queries.
- Organization mutations publish `historyChanged` so both surfaces refresh.

### 29.3 UI

- Manager sidebar gains Collections and Tags sections after the system
  categories; each row shows a count and filters the list.
- Header Organize menu creates collections and tags; sidebar context menu renames
  and deletes them with prompts and confirmations.
- Item context menu gains Add to Collection and Tags submenus with checkmarks and
  bulk application.
- Pinned items keep the pin dot; collection/tag counts appear in subtitles in both
  the manager and the popup.
- The window default grew to 1200×700 (minimum 1100×520) to fit the controls.

### 29.4 Search integration

- Manager filters by collection/tag in memory using the identifiers on items.
- The search service and repository already accept `collectionIDs` and
  `tagNames`; both are covered by tests. There is still no tag/collection picker
  inside the search field UI; the sidebar provides filtering.

### 29.5 Explicitly not implemented

- Nested collections, manual ordering UI, collection sharing.
- Tag colors (column reserved, always null), tag management outside the manager.
- Automatic collection or tag assignment.
- Organization controls in the popup (counts only).
- Cross-device sync, import/export (Q-08).

### 29.6 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 22 organization checks: validation, duplicates,
  normalization, membership, item mapping, search by collection/tag, popup
  counts, manager loading, filtering, bulk assignment, creation, rename, delete
  and item preservation.
- The app launches with the organization service wired.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed.

## 30. Phase 14 implementation record — restoration and paste

Implements multi-format restoration, explicit Accessibility-gated paste and
own-write suppression. Decision:
[`decisions/0005-paste-behavior.md`](decisions/0005-paste-behavior.md).

### 30.1 Components

| File | Role |
|---|---|
| `Clipboard/PasteboardWriter.swift` | Writes every representation into one `NSPasteboardItem`; reports the resulting change count |
| `Clipboard/ClipboardPasteService.swift` | Permission, secure-input, activation and synthetic `⌘V` posting; restore and paste API |
| `Clipboard/PasteboardMonitor.swift` | `ignoreChange(changeCount:)` adopts our own write as processed |
| `App/ApplicationEnvironment.swift` | Wires writer change reporting to the monitor and builds the paste service |
| `UI/Popup/QuickPopupPanel.swift`, `QuickPopupController.swift` | `↩`/`⌥↩` paste, target capture, error display |
| `UI/Manager/ManagerWindowController.swift` | Context action "Paste into Previous App", target tracking via `NSWorkspace` |

### 30.2 Restoration

- Inline text and attachment bytes are written as separate pasteboard types in a
  single item; the pasteboard is cleared first, then written.
- Empty items and items whose data cannot be resolved raise errors instead of
  writing a partial item.
- No format conversion: RTF, HTML, images, URLs, file URLs and colors keep their
  original representation bytes.

### 30.3 Paste flow

1. Require Accessibility trust; otherwise request the system prompt and throw
   `permissionDenied` (the UI stays open with an explanation).
2. Refuse if `IsSecureEventInputEnabled` is true.
3. Restore the item to the pasteboard.
4. After an 80 ms delay, reactivate the captured target bundle identifier and post
   `⌘V` key down/up events.

The target application is captured before our window activates and refreshed from
`NSWorkspace.didActivateApplicationNotification` for other applications.

### 30.4 Own-write suppression

`GeneralPasteboardWriter.didWriteChangeCount` fires after a successful write; the
environment forwards it to `PasteboardMonitor.ignoreChange`, which updates the last
processed change count on the main thread. Restoring therefore does not create a
duplicate history entry or alter ordering.

### 30.5 Explicitly not implemented

- Automatic paste without a user action, global paste hotkeys, per-app paste
  preferences.
- AppleScript/Automation-based paste (extra permission, less reliable).
- Any pasting when Accessibility is untrusted; restore remains available.
- Format conversion or plain-text-only paste options.

### 30.6 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 11 paste checks: plain-text and RTF restoration,
  change-count reporting, monitor suppression, write/activate/post ordering,
  permission prompting, secure-input blocking, popup and manager paste actions.
- The app launches with the paste service wired.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed; real
  `⌘V` delivery cannot be exercised in this environment.

## 31. Phase 15 implementation record — advanced features

Implements the owner-approved advanced set: plain-text editing, code language
labels, color utilities, local quick actions and editable history limits.
Decision: [`decisions/0006-advanced-features.md`](decisions/0006-advanced-features.md).

### 31.1 Components

| File | Role |
|---|---|
| `Clipboard/CodeLanguageDetector.swift` | Conservative language labels from snippet markers and JSON validation |
| `Clipboard/ColorUtilities.swift` | RGB/HSL conversion, hex/rgb/hsl strings, swatch rendering |
| `Clipboard/QuickActionService.swift` | Copy plain text/image/color, open link, reveal file; injectable pasteboard and opener |
| `History/HistorySettingsService.swift` | Preferences-backed item/age limits; applies policy and publishes configuration changes |
| `History/ClipboardHistoryService.swift` | `editText` (fingerprint + preview recompute) and `applyRetentionPolicy` |
| `UI/Manager/ManagerWindowController.swift` | Edit sheet, quick-action submenu, history settings dialog, color swatch |
| `UI/Popup/QuickPopupController.swift` | Color swatch in preview |
| `UI/Popup/PopupFormatting.swift` | "Code · Swift" style subtitles |

### 31.2 Text editing

Only entries with an inline plain-text representation are editable. The service
replaces the text, byte count, preview and fingerprint, preserves identity,
capture time, pin, category, collections and tags, and republishes
`historyChanged`. Categories are not reclassified after an edit.

### 31.3 Code and color

- Language detection requires at least two markers and resolves ties to generic
  "Code"; JSON is validated by parsing. No highlighting or code-aware search.
- Color values are normalized from stored color pasteboard data; hex, rgb() and
  hsl() strings are computed locally. Swatches are rendered with AppKit.

### 31.4 Quick actions

Available from the manager context menu for the selected item: copy as plain
text, open link, reveal file in Finder, copy image as PNG (TIFF converted
locally), copy color as hex/RGB/HSL. All are explicit user actions; nothing is
sent over the network.

### 31.5 Editable history limits

The manager Organize menu offers a two-field dialog (maximum items, retention
days). Values are validated as positive, stored in preferences, applied to the
retention policy immediately with cleanup, and re-applied at launch by
`ApplicationEnvironment`. Pinned items remain exempt per decision 0001.

### 31.6 Explicitly not implemented

- Rich-text/HTML/image editing, multi-item editing, edit history/undo.
- Syntax highlighting, code-aware search, automatic language detection in search.
- Network URL metadata, favicons or previews.
- Full settings window, appearance, launch at login (Q-10).
- Any new dependencies.

### 31.7 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 24 advanced checks: language labels for multiple
  languages, prose rejection, color formats and swatches, text editing and
  fingerprint change, non-text rejection, settings persistence/cleanup/apply,
  manager edit, copy-as-text, color copy and image copy.
- The app launches with the new services wired.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed.

## 32. Phase 16 implementation record — global shortcuts

Adds Carbon global hotkeys, default bindings, customization and in-app shortcuts.
Decision: [`decisions/0007-shortcuts.md`](decisions/0007-shortcuts.md).

### 32.1 Components

| File | Role |
|---|---|
| `Hotkeys/GlobalShortcutService.swift` | Action model, defaults, preferences persistence, registration orchestration, conflicts, rollback |
| `Hotkeys/CarbonHotKeyRegistrar.swift` | `RegisterEventHotKey` bridge with a single event handler and action mapping |
| `Hotkeys/HotKey.swift` | Key/modifier model plus display strings and key names |
| `UI/Components/ShortcutRecorderButton.swift` | Click-to-record control for the shortcuts sheet |
| `App/ApplicationEnvironment.swift` | Builds the service from preferences and the Carbon registrar |
| `App/ApplicationCoordinator.swift` | Registers shortcuts at start, routes actions, unregisters at stop |
| Manager | Keyboard Shortcuts sheet, `⌘C`/`⌘P`/`⌘F`/Delete handling |
| Popup | `⌘C`, `⌘F` alongside arrows, `↩`/`⌥↩` paste, `esc` |

### 32.2 Behavior

- Defaults: `⌥⌘V` popup, `⌥⌘M` manager; editable and persisted in preferences.
- Registration at launch returns a failure map; failures are logged and never
  crash the app. The menu bar remains a fallback.
- Updates validate modifiers and duplicates, unregister the previous binding,
  register the new one, and restore the previous binding if registration fails.
- Reset restores defaults through the same validated update path.
- Shortcut changes publish `configurationChanged`.

### 32.3 Explicitly not implemented

- Per-app shortcut scopes, global mouse gestures, media keys.
- System-wide event taps or any Accessibility requirement for shortcuts.
- Shortcut import/export or conflict detection against third-party apps beyond
  what the system registration API reports.
- A standalone settings window (the manager sheet covers approved scope).

### 32.4 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 21 hotkey checks: defaults and display strings,
  registration, action delivery, persistence, duplicate and modifier rejection,
  registrar conflict reporting, rollback, reset, unregister, manager shortcut
  application, `⌘C`/`⌘P` handling and popup `⌘C`/`⌘F`.
- Real Carbon registration and actual key delivery cannot be exercised in this
  environment; the registrar is compile-verified.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed.

## 33. Phase 17 implementation record — settings and preferences

Adds a unified, validated, persisted settings system and a native Settings
window. Decision:
[`decisions/0008-settings-system.md`](decisions/0008-settings-system.md).

### 33.1 Components

| File | Role |
|---|---|
| `Support/AppSettings.swift` | Settings model, capture exclusions, validation errors, history-clearing protocol |
| `Support/SettingsService.swift` | Preferences read/write, validation, history policy application, configuration events, `HistorySettingsProviding` conformance |
| `UI/Settings/SettingsWindowController.swift` | Tabbed Settings window with Apply, validation status, exclusions list, shortcuts |
| `History/HistoryCapturePipeline.swift` | Skips excluded bundle identifiers and content types before recording |
| `UI/Popup/QuickPopupController.swift` | Honors popup item limit, close-after-copy and compact rows |
| `UI/Manager/ManagerWindowController.swift` | Honors compact rows |
| `App/ApplicationCoordinator.swift` | Starts/stops monitoring on configuration changes, opens Settings |
| `App/ApplicationEnvironment.swift` | Builds the settings service and applies saved limits at launch |

### 33.2 Settings model

`monitoringEnabled`, `maximumHistoryItems`, `retentionDays`,
`excludedBundleIdentifiers`, `excludedContentTypes`, `popupItemLimit`,
`popupClosesAfterSelection`, `compactRows`. Defaults: monitoring on, 500 items,
7 days, 100 popup items, close after copy on, compact rows off.

Validation ranges: items 1–10,000; days 1–365; popup 1–500; bundle identifiers
must be non-empty without whitespace or commas. Invalid persisted values fall back
to defaults on read.

### 33.3 Persistence and application

- `UserDefaults` via `Preferences`; history keys are shared with the manager
  history dialog (which now writes through the same service).
- Validation runs before any write; history policy is applied after persisting;
  `configurationChanged` is published for monitoring synchronization.
- The capture pipeline reads exclusions per capture, so changes apply immediately.
- On launch, the saved retention policy is applied after the history service is
  created; monitoring starts only if enabled.

### 33.4 Settings window

Panes, switched by a native segmented control: General (monitoring, popup limit
and close behavior), Appearance (compact rows, system appearance note), Clipboard
History (limits + clear), Keyboard Shortcuts (recorders), Privacy & Security
(sensitive filtering, content-type and bundle exclusions, Accessibility status)
and Advanced (version, storage location, read-only diagnostics). All pane views
stay in the content hierarchy so accessibility identifiers are always
discoverable; each pane scrolls. Apply validates, persists, applies shortcuts and
refreshes controls. Errors are shown in the footer and never close the window.

### 33.5 Explicitly not implemented

- Launch at login: requires a login-item helper (TDR-012), still pending.
- Appearance themes beyond compact rows; storage-location editing; export/import.
- Per-app shortcut scopes and syncing settings across devices.

### 33.6 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 16 settings checks: defaults, persistence, policy
  application, exclusions, validation errors, Settings window apply/clear/show,
  bundle and content-type capture exclusions, popup item limit and stay-open
  behavior.
- The app launches with settings wired.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed.

## 34. Phase 18 implementation record — privacy and security

Adds sensitive-content filtering, always-ignored pasteboard types, stricter file
permissions, menu-bar pause/resume and privacy documentation. Decision:
[`decisions/0009-privacy-security.md`](decisions/0009-privacy-security.md).
Operational detail: [`PRIVACY.md`](PRIVACY.md) and
[`SECURITY_TEST_RESULTS.md`](SECURITY_TEST_RESULTS.md).

### 34.1 Components

| File | Role |
|---|---|
| `Clipboard/SensitiveContentDetector.swift` | Ignored pasteboard types, secret heuristics, `PrivacyFilteringProviding` |
| `History/HistoryCapturePipeline.swift` | Skips private pasteboard types and likely-secret text before recording |
| `Support/SettingsService.swift` | Persists the sensitive-filter toggle; conforms to privacy filtering |
| `Support/ApplicationStorageLocation.swift` | `0700` directories |
| `Storage/SQLiteDatabase.swift`, `StorageBootstrapper.swift` | `0600` database and WAL/SHM sidecars |
| `Storage/FileSystemAttachmentStore.swift` | `0700` attachment directory, `0600` files |
| `App/MenuBarController.swift` | Pause/Resume Monitoring item |
| `App/ApplicationCoordinator.swift` | Toggles monitoring setting and keeps menu title in sync |
| `UI/Settings/SettingsWindowController.swift` | Privacy section and exclusions |

### 34.2 Capture policy

- Concealed, transient, auto-generated and known password-manager pasteboard types
  are always ignored.
- User exclusions (bundle identifiers, content types) are checked next.
- If enabled, text resembling private keys, cloud keys, password assignments,
  bearer/provider tokens, JWTs or high-entropy tokens is skipped.
- Skips are logged as `capture_skipped` with a reason identifier only.

### 34.3 Storage and deletion

- Owner-only permissions applied on creation and secure writes (best-effort on
  filesystems without POSIX permissions).
- Deleting an entry removes its row and unreferenced attachments; clearing history
  removes all entries and attachment files.
- Deletion is logical, not secure erase.

### 34.4 Controls

Menu-bar Pause/Resume and Settings → General share one persisted setting; the
coordinator starts or stops the capture pipeline on change. Exclusions and the
secret-filter toggle live in Settings.

### 34.5 Explicitly not implemented

- Database encryption or a locked vault (Q-08).
- Automatic detection of every secret; no completeness claim.
- Physical secure erasure; protection against same-user malware.
- App-picker UI for exclusions beyond bundle-identifier entry.
- Screen-recording or Full Disk Access permissions (never requested).

### 34.6 Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 25 privacy checks: detection samples, ignored types,
  pipeline filtering, ordinary capture, payload-free logs, directory/database/
  attachment permissions, permanent deletion and settings persistence.
- Static review found no network APIs in the source.
- XCTest and `xcodebuild` remain unverified because Xcode is not installed; macOS
  10.13 and external-volume permission behavior are untested.

## 35. Phases 19–21 implementation record — performance, compatibility, accessibility

### 35.1 Performance

- `HistoryStore.fetchRetentionCandidates()` returns entries without
  representations or organization rows; retention cleanup uses it.
- Search loads lightweight candidates, ranks them, then hydrates only the
  limited result set through `fetchItems(ids:)`.
- Popup keeps a bounded 20-image preview cache; the manager's thumbnail cache
  remains bounded at 120.
- Popup and manager reloads are debounced (150/200 ms) and pending work is
  cancelled when a window hides or closes.
- Measurements: [`PERFORMANCE_REPORT.md`](PERFORMANCE_REPORT.md).

### 35.2 Compatibility tooling

`scripts/check-compatibility.sh` verifies the 10.13 deployment target, type-checks
the sources for `x86_64-apple-macos10.13`, and rejects async/concurrency, SwiftUI,
Combine, UniformTypeIdentifiers, SF Symbols, `SMAppService`, Vision and network
APIs. The manual binary reports `x86_64` with minimum macOS 10.13.

Runtime compatibility is documented in
[`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md) §8. macOS 10.13 remains
unvalidated; no compatibility claim is made.

### 35.3 Accessibility

- Accessibility labels and identifiers added to popup, manager and settings
  controls; clipboard rows expose a combined badge/title/subtitle label.
- Keyboard handling remains as documented; pause/resume is reachable from the
  menu bar.
- Semantic system colors and fonts respect appearance and contrast settings.
- Programmatic traversal checks pass. VoiceOver and keyboard-only walkthroughs
  are still required: [`USABILITY_TEST_RESULTS.md`](USABILITY_TEST_RESULTS.md).

### 35.4 Explicit gaps

- No Instruments session, release-build benchmark, idle CPU or memory measurement.
- No macOS 10.13/14/15 runtime testing and no Apple Silicon target.
- No VoiceOver, display-scaling or multi-display manual testing.
- No signed installer or notarized build.

## 36. Phases 22–23 implementation record — QA and UI polish

### 36.1 Testing

- End-to-end QA harness: 47 checks covering all seven content types, dedupe,
  empty/multi-representation payloads, search and every filter, tags/collections,
  pins, 500-item cap and retention with pinned exemption, persistence, deletion,
  restoration, privacy, and Carbon shortcut registration.
- Prior harnesses re-run: engine 37, processing 45, history 28, storage 31,
  organization 22, hotkeys 21, settings 16.
- Privacy harness 25 and performance/accessibility harness re-run.
- Static compatibility script, test parsing, docs links, YAML and project graph
  checks pass.
- Results and gaps: [`QA_REPORT.md`](QA_REPORT.md).

### 36.2 UI fixes

1. **Grid/separator appearance bug.** Layer `CGColor` values were resolved once
   from dynamic colors, so cards stayed dark in light appearance and did not
   follow appearance changes. Cards and separators now draw with dynamic
   `NSColor` at draw time; appearance changes invalidate display (10.14+).
2. **Popup preview.** Fixed 92 pt block with one-line truncation replaced by a
   72 pt block with two-line wrapping and a bottom constraint.
3. **Exclusions empty state.** Centered “No excluded applications” label, hidden
   when rows exist.

### 36.3 Constraints preserved

- No redesign, no new features, no change to retention or privacy rules.
- The 10.13 deployment target and banned-API policy still pass.
- XCTest, `xcodebuild`, macOS 10.13 runtime and VoiceOver remain unexecuted.

## 37. Phases 24–25 implementation record — documentation, packaging and release

### 37.1 Open-source preparation

- MIT License selected by the product owner (2026-12-12); copyright holder
  Md. Ashraful Islam.
- README rewritten to describe the implemented application, with screenshots,
  requirements, build/install steps, shortcuts, data paths, limitations and
  license.
- Installation, development, troubleshooting, release and QA documentation
  updated; contribution guidelines, PR template and issue templates refreshed.
- Unused `.gitkeep` placeholders removed; no build output, certificates, keys or
  environment files are tracked.

### 37.2 CI

- `build.yml` and `tests.yml` now run on `macos-15-intel`, select Xcode 16.4, run
  `scripts/check-compatibility.sh`, and then build/test.
- `release.yml` is a manual workflow that builds and uploads the **unsigned**
  local-verification DMG. It is not a public release and does not sign or notarize.
- None of these workflows has been executed locally.

### 37.3 Packaging

- `scripts/package.sh --unsigned` builds the app with the command-line toolchain
  for `x86_64-apple-macos10.13`, embeds the Swift runtime dylibs, ad-hoc signs,
  creates a UDZO DMG, mounts it, copies the app out, re-verifies the signature and
  launches it.
- Verified locally: `OpenClipy-0.1.0-unsigned.dmg` (approximately 4.3 MB),
  14 embedded Swift libraries, launch succeeds; `spctl` rejects it as expected.
- Bundle metadata adds display name, productivity category and copyright;
  version `0.1.0` (build 1). The signed/notarized distribution path is documented
  in `docs/Release.md` and requires a Developer ID certificate that is not
  available here.

### 37.4 Explicitly not done

- No Developer ID signed or notarized build; no stapled DMG.
- No public release, tag or download.
- No clean-machine or macOS 10.13 installation test.
- No executed CI run; no XCTest run.

## 38. Phase 26 implementation record — Manager dashboard redesign

Restyles the Full Manager to the supplied dark dashboard mockup while keeping the
native split view, table types and accessibility contracts. The Quick Popup,
Settings and services are unchanged. See decision record 0011.

### 38.1 Design foundation

- `AppPalette` (`UI/Design/DesignSystem.swift`) provides paired light/dark role
  colors: window base, panel surface, elevated and inset cards, row hover and
  selection, chip fill/stroke, separator, secondary/preferred text, accent and
  destructive.
- `AppAppearance` resolves dark vs light from `effectiveAppearance` and is guarded
  to macOS 10.14+; macOS 10.13 (light-only) uses the light palette.
- `AppIcon` adds per-category/content tints and a cached
  `NSWorkspace`-based source-application icon lookup.
- New reusable AppKit views in `UI/Design/NativeComponents.swift`:
  `ThemedPanelView` (per-corner rounded fill), `IconTileView`, `TagChipButton`,
  `IconActionButton`, `PrimaryPasteButton` and `SourceRowView`.

### 38.2 Layout

- Window gains `.fullSizeContentView`, a hidden title and transparent titlebar;
  the toolbar is retained but hidden so the manager is chrome-less. The content
  view still hosts a 3-item `NSSplitViewController`.
- Sidebar and center list share one rounded left/right panel
  (`ThemedPanelView(corners: .left/.right)`, panel surface, thin divider); the
  detail pane is a separate rounded elevated card.
- Sidebar rows are 32 pt with 26×26 tinted category tiles; the table keeps
  `manager.sidebar`, the `"Library"` label and source-list style. Selected text
  adapts to key/inactive state through `backgroundStyle`.
- The header adds a tag-filter `NSStackView` (`manager.tags`) and icon actions;
  search, date and application filters remain. A footer (`manager.footer`) shows
  the selection summary, clear-selection control, source application and utility
  buttons. `manager.status` stays the empty/error overlay and remains hidden when
  items exist.
- List rows show a source-app icon or tinted content tile, one-line preview, pin
  glyph and hover/selected copy/delete actions using `SourceRowView` blue insets.
  Row heights stay 46/38.
- The detail card keeps `manager.preview`/`manager.previewImage`, adds tag chips
  (`manager.detailTags`), a copy affordance (`manager.previewCopy`), pin/delete
  actions and a `PrimaryPasteButton` (`manager.paste`) that pastes into the
  previous application.

### 38.3 Compatibility

- SF Symbols remain guarded to macOS 11 with drawn-letter/tile fallbacks.
- `contentTintColor`, `viewDidChangeEffectiveAppearance` and dynamic-appearance
  lookups are guarded. No dynamic `NSColor` provider is required on 10.13.
- Release build with `MACOSX_DEPLOYMENT_TARGET = 10.13` succeeds; runtime 10.13
  remains unverified.

### 38.4 Verification

- 303 unit + 112 integration tests pass, including the manager accessibility
  identifier, split-view/toolbar, compact-row and new dashboard-control tests.
- Dark and Light renders were inspected manually; VoiceOver and macOS 10.13
  runtime audits remain outstanding.

## 39. Phase 27 implementation record — Linkhiv-inspired Library and Island

Rebuilds the Manager and Quick Popup against Linkhiv's actual Clipboard Library
and Clipboard Island while retaining OpenClipy's AppKit architecture and 10.13
target. See decision record 0012.

### 39.1 Data

- Schema v2 adds notes, image dimensions, file folder/extension/size metadata,
  a screenshot flag and per-item shortcut key/modifiers to `entries`.
- `ClipboardHistoryService.record` now persists `ClipboardContentMetadata` image
  and file reference information instead of discarding it.
- `ScreenshotFolderMonitor` (in `Clipboard/PasteboardMonitor.swift`) resolves the
  macOS screenshot folder, watches it with a dispatch file-system source and
  imports new supported images as screenshot history items. It runs only while
  monitoring and the `captureScreenshots` setting are enabled.
- `ItemShortcutService` + `ItemCarbonHotKeyRegistrar` register per-item shortcuts
  with UUID-keyed Carbon IDs, validate conflicts against the two global shortcuts,
  and paste through `ClipboardPasteService`.
- `SearchMatcher` folds item notes into its haystack.

### 39.2 Manager

- `ManagerCategory` now exposes 15 Linkhiv-style categories, all backed by real
  data: All, Screenshots, Text, Links, Colors, Email, Phone, Images, Videos,
  Snippets, Folders, Files, Shortcuts, Notes, Pinned.
- Sidebar: Linkhiv type colors/tiles, no heading, 240 pt preferred width.
- List rows: thumbnail/content tile, title, metadata subtitle (file size/kind or
  image dimensions, relative time, source app, note/shortcut indicators), source
  app icon, pin and hover copy/delete; soft blue selection.
- Header: List/Grid and tinted tag pills. Bottom bar: item count, search,
  date/application filters and utility icons.
- Detail: large media/text card, metadata line, tag chips, notes editor,
  per-item shortcut recorder, copy/pin/delete/organize/clear actions and paste.
- RTF/HTML previews use `NSAttributedString` document import; file rows show a
  local name/kind/size/path preview.

### 39.3 Quick Popup

- `PopupLayout.defaultSize` is 780×300 with a 12 pt top inset.
- A top-centered, rounded, near-black island surface hosts brand/count/search,
  Open Library, tag pills, type filter pills (with a More menu for the remaining
  types), a horizontal `NSCollectionView` rail of `IslandCardItem`s, a selected
  preview strip and a hint footer.
- Arrow keys move the rail; Return pastes; ⌘C/⌘P/⌘F/⌘O/Escape keep their roles.
  Selection, copy/pin/delete and status strings are unchanged.

### 39.4 Drag and drop

- `ClipboardDragPayload` builds pasteboard items from all representations and a
  custom history-item marker; used by Manager list/grid and the Island rail.
- Both surfaces register file/image/text drops and import them through
  `ClipboardHistoryService`, ignoring internal re-drops.

### 39.5 Compatibility and verification

- Only 10.13-safe APIs; appearance drawing guarded to 10.14+, dynamic appearance
  fallback to light on 10.13.
- 310 unit + 115 integration tests pass; Release build with
  `MACOSX_DEPLOYMENT_TARGET = 10.13` succeeds. Dark/Light renders of the Library
  and Island were compared with the Linkhiv reference images. macOS 10.13 runtime
  and VoiceOver remain unverified.
