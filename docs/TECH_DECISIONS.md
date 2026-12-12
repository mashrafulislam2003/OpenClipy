# Technical Decisions — OpenClipy

**Document status:** Draft v0.1 — **all decisions are proposals awaiting
product-owner approval**
**Phase:** 02 — Technical Research & Feasibility Validation
**Date:** 2026-12-12

Nothing here is accepted or implemented. Each record follows the format in
[`Architecture.md`](Architecture.md) §18 so that accepted decisions can be copied
into `docs/decisions/NNNN-*.md` once approved. Decisions that depend on an open
product question say so and must not be treated as settled.

Evidence basis: [`TECHNICAL_RESEARCH.md`](TECHNICAL_RESEARCH.md) and
[`COMPATIBILITY_MATRIX.md`](COMPATIBILITY_MATRIX.md).

| ID | Decision | Status | Depends on |
|---|---|---|---|
| TDR-001 | Swift + AppKit baseline, no SwiftUI/Combine | Proposed | — |
| TDR-002 | Deployment target 10.13 with pinned Xcode 16.4 | Proposed | Q-13 |
| TDR-003 | GCD/OperationQueue concurrency, no Swift concurrency | Proposed | — |
| TDR-004 | Pasteboard change-count polling with explicit thread ownership | Proposed | Q-06 |
| TDR-005 | Carbon `RegisterEventHotKey` behind a protocol | Proposed | Q-14 |
| TDR-006 | Non-activating `NSPanel` for the Quick Popup | Proposed | Q-03 |
| TDR-007 | System SQLite behind a thin wrapper, WAL, no FTS dependency | Proposed | Q-02, Q-08 |
| TDR-008 | File-based attachment store with atomic writes | Proposed | Q-05 |
| TDR-009 | Deterministic classification from pasteboard types + legacy UTI | Proposed | Q-09 |
| TDR-010 | Normalized `LIKE` search for the first release | Proposed | Q-02 |
| TDR-011 | Restore-only default; auto-paste opt-in with Accessibility | Proposed | Q-04 |
| TDR-012 | Launch at login via `SMLoginItemSetEnabled` helper | Proposed | Q-10 |
| TDR-013 | CI on `macos-15-intel` with Xcode 16.4 | Proposed | — |
| TDR-014 | `LSUIElement` app, Developer ID signing, notarization | Proposed | Q-11 |
| TDR-015 | Availability discipline and compatibility gates | Proposed | — |

---

## TDR-001 — Swift + AppKit baseline

**Context:** The product requires macOS 10.13. SwiftUI and Combine require 10.15.

**Options:** (a) Swift + AppKit; (b) SwiftUI with AppKit fallback; (c) Objective-C.

**Proposed decision:** Swift 5 language mode with AppKit for all UI. No SwiftUI,
no Combine in the baseline. Value types for domain data; protocols at storage,
pasteboard and hotkey boundaries.

**Rationale:** only option that meets the OS floor natively and matches the
approved stack in [`Architecture.md`](Architecture.md) §2. Objective-C offers no
benefit for a new codebase.

**Consequences:** more UI code than SwiftUI; explicit target/action and delegate
plumbing; easier precise control over the popup and keyboard behavior.

**Verification:** build with `MACOSX_DEPLOYMENT_TARGET=10.13` and no
`@available`-violating symbols (compiler + `vtool`, V-01/V-02).

## TDR-002 — Deployment target and toolchain pin

**Context:** Xcode 16.4 is the last release that supports a 10.13 deployment
target; Xcode 26+ starts at 11. The newest Xcode silently raises the floor.

**Options:** (a) pin Xcode 16.4 + target 10.13; (b) use newest Xcode and raise the
target; (c) maintain two build configurations.

**Proposed decision:** target `MACOSX_DEPLOYMENT_TARGET = 10.13`, pinned to
Xcode 16.4 for production builds. CI fails if the effective deployment target is
not 10.13. Locally, Xcode 15.2 is the newest installable on the current Ventura
machine.

**Rationale:** preserves the confirmed requirement (Agent rules §3) and the
product's main differentiator without inventing a new OS floor.

**Consequences:** builds depend on an older Xcode; newer SDK features are
unavailable; toolchain age becomes a maintenance risk (TR-02).

**Verification:** V-01, V-02, plus the existing deployment-target CI step.

## TDR-003 — Concurrency without Swift concurrency

**Context:** `async`/`await` and actors are back-deployed only to 10.15.

**Options:** (a) GCD + `OperationQueue`; (b) Swift concurrency with a 10.15 floor;
(c) third-party concurrency library.

**Proposed decision:** GCD serial queues and `OperationQueue` with completion
handlers. Explicit queue ownership: `capture`, `processing`, `database`,
`cleanup`. Main thread for UI only.

**Rationale:** only compatible option; also matches `Architecture.md` §12.

**Consequences:** manual back-pressure and cancellation handling; must resist
contributor drift toward `async/await` (TR-14).

**Verification:** CI grep/compile gate rejecting `async`/`await`/`actor` in
baseline sources; code review checklist.

## TDR-004 — Pasteboard polling and thread ownership

**Context:** `NSPasteboard` has no change notification. Thread safety is
undocumented.

**Options:** (a) main-thread timer checks `changeCount`, background queue reads
payload; (b) all pasteboard work on the main thread; (c) event taps/notifications.

**Proposed decision:** option (a). A main-thread timer reads `changeCount` only;
a serial capture queue performs the payload read, normalization and hand-off.
Never process the same change count twice. Record our own writes to avoid
re-capturing restores.

**Rationale:** keeps the main thread free of image decoding/hashing while limiting
off-main pasteboard access to a serial queue that can be stress-tested.

**Consequences:** relies on behavior Apple does not document; may need revisiting
to "all on main" if stress tests show instability (TR-04).

**Verification:** V-06, V-05. **Depends on Q-06** for the polling interval.

## TDR-005 — Global shortcut via Carbon

**Context:** Carbon `RegisterEventHotKey` is available since 10.0 and does not
require Accessibility. `NSEvent` global monitors and event taps do.

**Options:** (a) Carbon; (b) `NSEvent.addGlobalMonitorForEvents`; (c) event tap;
(d) third-party wrapper.

**Proposed decision:** Carbon behind a `GlobalHotKeyManaging` protocol, with
explicit registration error reporting, unregistration on shutdown and a menu-bar
fallback.

**Rationale:** works without permissions on 10.13, small code surface, used
industry-wide. Header shows no deprecation in the 13.3 SDK.

**Consequences:** legacy API with long-term availability risk (TR-08); one
abstraction point allows replacement later.

**Verification:** V-07, V-08. **Depends on Q-14** for the default combination.

## TDR-006 — Non-activating panel for the Quick Popup

**Context:** The popup must appear over the active app, accept keystrokes, and
dismiss predictably. `NSPanel` vs `NSPopover` remains undecided in `Design.md`.

**Options:** (a) `NSPanel` with `NSWindowStyleMaskNonactivatingPanel`; (b)
`NSPopover` anchored to the status item; (c) a regular window.

**Proposed decision:** prototype (a) first; keep the surface behind a
`PopupPresenting` protocol so (b) remains swappable. Do not finalize until V-07
passes on 10.13.

**Rationale:** panels give control over level, collection behavior and focus;
popovers tie the UI to the menu-bar anchor and constrain positioning.

**Consequences:** focus handling may require careful `canBecomeKey` /
`NSApp.activate` work; a prototype is mandatory (TR-07).

**Verification:** V-07. **Depends on Q-03.**

## TDR-007 — Storage on system SQLite

**Context:** SQLite is available as a system library. FTS5 presence on 10.13 is
unverified. A wrapper library adds a dependency.

**Options:** (a) system `libsqlite3` behind a thin Swift wrapper; (b) bundled
SQLite amalgamation; (c) GRDB/Core Data (Core Data is available but opaque and
ties the schema to the framework).

**Proposed decision:** (a); WAL journaling; serialized database queue; prepared
statements; explicit schema-version table and sequential migrations. Runtime
feature detection for optional modules. Revisit (b) only if 10.13's build proves
inadequate.

**Rationale:** no dependency, works at the OS floor, full control of SQL and
migrations, testable behind a protocol.

**Consequences:** hand-written SQL and mapping code; must detect FTS/WAL support
rather than assume it (TR-06).

**Verification:** V-04; migration tests in `OpenClipyTests`.

## TDR-008 — Attachment store on the filesystem

**Context:** Images and large payloads should not bloat SQLite.

**Options:** (a) files with content-addressed names + atomic rename; (b) SQLite
BLOBs; (c) hybrid with size threshold.

**Proposed decision:** (a) under
`~/Library/Application Support/OpenClipy/Attachments/`, names derived from a
content hash, written to a temporary file then renamed. Orphan cleanup only after
reference checks. Payload limits remain open (Q-05).

**Rationale:** keeps the database small and backup/copy operations predictable;
matches `Architecture.md` §7.3.

**Consequences:** two-phase consistency between DB row and file; needs failure
tests and orphan detection (TR-10).

**Verification:** write/read failure tests, crash-during-write tests.

## TDR-009 — Deterministic classification

**Context:** Categories must be explainable and identical on 10.13.

**Options:** (a) rules over pasteboard types/UTI; (b) NLP/heuristics; (c) ML
classifier.

**Proposed decision:** (a). Rules map representations to a fixed taxonomy; the
fallback category is always defined. Custom categories remain a product question
(Q-09).

**Rationale:** no UI stalls, no platform-version variance, trivially testable.

**Consequences:** classification is coarse; language detection is excluded until
approved.

**Verification:** unit tests with representative pasteboard-type sets.

## TDR-010 — Search for the first release

**Context:** Search scope is unresolved (Q-02). FTS5 on 10.13 is unverified.

**Options:** (a) `LIKE` over a normalized column; (b) FTS5 with runtime detection;
(c) in-memory filtering.

**Proposed decision:** (a) for the first release, with a lowercased/normalized
search column, executed off the main thread and debounced. Design the schema so
FTS5 can be added later without migration pain. Do not ship FTS5 until V-04
confirms support on 10.13.

**Rationale:** guaranteed availability, simple ranking-free semantics, small data
set (500 items).

**Consequences:** no ranking, ASCII-only case folding unless normalized in code;
fuzzy matching and OCR stay out (TR-09).

**Verification:** search latency at 500 items; Unicode probe (Turkish İ, accents).

## TDR-011 — Restore-only default

**Context:** Auto-paste needs Accessibility and fails in secure fields.

**Options:** (a) restore-only default, explicit paste action; (b) auto-paste
default; (c) user-selectable default.

**Proposed decision:** (a), with paste as an explicit action when permission is
granted. Never request Accessibility at launch; explain it only when the action is
invoked. Detect secure input and report failure.

**Rationale:** matches `Design.md` §6 and avoids surprising behavior.

**Consequences:** one extra keystroke for users who want auto-paste; permission
flow must be designed carefully (TR-11).

**Verification:** V-10. **Depends on Q-04.**

## TDR-012 — Launch at login

**Context:** `SMAppService` is macOS 13+; the target is 10.13.

**Options:** (a) `SMLoginItemSetEnabled` + helper bundle; (b) LaunchAgent plist;
(c) no launch at login.

**Proposed decision:** (a) when the feature is approved (Q-10), behind a
`LoginItemManaging` protocol so `SMAppService` can be used on newer systems later.

**Rationale:** the only supported pre-13 mechanism; avoids writing to
`~/Library/LaunchAgents` manually.

**Consequences:** requires a signed helper app inside the bundle; increases
packaging complexity.

**Verification:** login/logout test on 10.13 and current macOS.

## TDR-013 — CI runner and toolchain pin

**Context:** `.github/workflows/*.yml` pin `macos-13`, which is no longer an
available GitHub-hosted image. `macos-15-intel` exists as x64 and ships Xcode 16.4
as its default.

**Options:** (a) `macos-15-intel` + explicit Xcode 16.4; (b) `macos-15` (arm64);
(c) self-hosted Intel macOS.

**Proposed decision:** (a) for both workflows, selecting Xcode 16.4 explicitly via
`xcode-select`/`DEVELOPER_DIR` so a runner update cannot silently change it.

**Rationale:** Intel runner matches the only architecture the 10.13 artifact can
target, and Xcode 16.4 is the newest release that supports the floor.

**Consequences:** runner image and tool version must be monitored; a future image
update could remove Xcode 16.4 (TR-13).

**Verification:** a workflow run that prints `xcodebuild -version` and the
effective deployment target, then passes V-01.

> **Requires a workflow edit** — not applied in this phase.

## TDR-014 — App packaging and distribution

**Context:** Distribution is undecided (Q-11); sandboxing conflicts with
auto-paste.

**Options:** (a) `LSUIElement` app, Developer ID signed, notarized, direct
download; (b) Mac App Store; (c) unsigned local builds only.

**Proposed decision:** (a) as the recommended target, with `LSUIElement = YES`,
hardened runtime, Developer ID signing and notarization. Do not enable App Sandbox
for the direct-download build, because it blocks synthetic paste. Revisit the App
Store only if auto-paste is dropped or replaced.

**Rationale:** preserves optional auto-paste and avoids store review constraints
while still satisfying Gatekeeper.

**Consequences:** update mechanism still needed; notarization requires an Apple
Developer account and CI secrets; unsigned builds trigger TCC re-prompts (TR-11).

**Verification:** V-13.

## TDR-015 — Availability discipline and compatibility gates

**Context:** It is easy to introduce a 10.15+ API and silently raise the floor.

**Options:** (a) documented rules + CI checks; (b) rely on code review; (c) build
two targets.

**Proposed decision:** (a):
1. All newer API use wrapped in `Availability.swift` with an explicit fallback.
2. CI compiles with the 10.13 deployment target and fails on deployment-target
   drift.
3. CI greps for banned constructs (`async`, `await`, `actor`, `SwiftUI`,
   `Combine`, `UTType(`) in baseline sources and fails.
4. PR template already asks for availability confirmation.

**Rationale:** cheap, deterministic, and catches the most likely regression class
(R-13/TR-14).

**Consequences:** some false positives to manage; wrappers add indirection.

**Verification:** deliberately introduce a violating symbol and confirm CI fails.

---

## Rejected alternatives (summary)

| Alternative | Why rejected |
|---|---|
| SwiftUI-first UI | Requires 10.15; violates confirmed requirement |
| Swift concurrency baseline | Back-deployed only to 10.15 |
| `macos-latest` CI runner | arm64 + Xcode 26 cannot target 10.13 |
| GRDB/Core Data | Dependency/opacity without a problem it solves at this scale |
| Bundled SQLite in the first release | Unnecessary until 10.13's system build is proven inadequate |
| FTS5 search at launch | Availability on 10.13 unverified |
| `SMAppService` launch items | macOS 13+ |
| App Store sandbox | Blocks synthetic paste |

## Approval process

For each TDR the owner should either approve it, request a change, or defer it.
On approval, a numbered ADR is written to `docs/decisions/` with status
*Accepted*, and this table is updated. Until then the status remains **Proposed**.
