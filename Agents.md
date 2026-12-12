# OpenClipy — Agent Instructions

**Document status:** v1.0 — governing rules (implementation pre-release)  
**Purpose:** Operating rules for AI coding agents and human contributors working on OpenClipy.

> **Implementation status (Phase 25):** the application is implemented and an
> unsigned Intel DMG has been built and launch-verified on macOS 13.7.8. macOS
> 10.13 runtime, XCTest/CI and a VoiceOver audit remain unvalidated. The project is
> MIT-licensed. The product decisions in §2 and the open questions in §12 remain
> authoritative; resolved or partially resolved items are tracked in
> [`docs/OPEN_QUESTIONS.md`](docs/OPEN_QUESTIONS.md) and `docs/decisions/`.

## 1. Product mission

OpenClipy is an open-source, local-first clipboard manager for macOS. Its goal is to provide a fast, approachable clipboard-history experience comparable to the convenience of Windows clipboard history, while offering deeper organization and management tools.

The product must balance:
- Fast access through a compact global-shortcut popup.
- Detailed management through a separate full application window.
- Broad clipboard-format support where macOS APIs make reliable capture and restoration possible.
- Low resource consumption and compatibility with older Intel Macs and older macOS releases.
- Privacy-conscious, local storage and transparent behavior.

Do not turn OpenClipy into a cloud clipboard or account-based service unless the product owner explicitly changes this direction.

## 2. Confirmed product decisions

Treat the following as approved requirements unless the product owner explicitly revises them:

| Area | Confirmed decision |
|---|---|
| Minimum OS target | macOS 10.13 High Sierra |
| Primary implementation | Native Swift + AppKit |
| Product audience | Developers, designers, office/productivity users, general Mac users, business professionals, students and researchers |
| Main interaction | Hybrid: quick floating popup plus a separate full management window |
| Clipboard content goals | Plain text, RTF, images, URLs/links, files/folders, code snippets, HTML and colors |
| History capacity | Default maximum of 500 items |
| History age | Default retention period of 7 days |
| Organization | Automatic categories, pinned items, collections/folders and tags/labels |
| Organization mode | Both automatic and manual organization |

The desire to support all listed content types from the beginning is a product aspiration, not proof that every source application exposes every representation in a capturable/restorable form. Validate each type on real macOS versions and document limitations.

## 3. Non-negotiable engineering principles

1. **Compatibility first.** Every API used by production code must be checked against the macOS 10.13 deployment target. Guard newer APIs with availability checks and provide a functional fallback where feasible.
2. **AppKit-first UI.** Use AppKit for the supported baseline. Do not make SwiftUI a dependency for core functionality.
3. **No unnecessary dependencies.** Prefer Apple frameworks and system libraries. Any third-party dependency requires a clear benefit, maintenance review, license review and compatibility assessment.
4. **Local-first.** Clipboard history is stored on the user's Mac. Do not transmit clipboard content, metadata or usage information over the network.
5. **Privacy by design.** Clipboard contents can include passwords, personal information and confidential work. Avoid logging clipboard payloads. Provide pause and exclusion controls as the design matures.
6. **Reliable capture.** Never assume that a pasteboard item contains only one representation. Preserve useful representations and metadata where practical.
7. **Responsive UI.** Clipboard monitoring, image/file processing, indexing, database work and cleanup must not block the main thread.
8. **Data integrity.** Use transactions, safe file writes, schema migrations and recoverable failure handling.
9. **Explicit behavior.** Do not silently simulate paste, request Accessibility access, overwrite clipboard content or delete user data without clear user-facing behavior.
10. **Accessible interaction.** Core actions should be keyboard-operable and have meaningful accessibility labels.

## 4. Repository and change boundaries

- Inspect the existing repository structure before changing files.
- Preserve existing conventions, naming, build settings and working behavior unless the task explicitly requests a change.
- Do not overwrite user work or remove existing functionality as part of unrelated refactoring.
- Keep modules cohesive and avoid giant view controllers or singleton-heavy designs.
- Do not introduce generated assets, packages or scripts without a clear need.
- Update the relevant documentation and tests whenever behavior, data models, APIs or settings change.

If the repository contains additional project-level instructions, read and follow them. In case of conflict, ask the product owner rather than silently choosing one.

## 5. Suggested source organization

This is a logical organization guide, not a mandate to restructure an existing repository without approval.

```text
OpenClipy/
├── App/
│   ├── AppDelegate.swift
│   ├── ApplicationCoordinator.swift
│   └── MenuBarController.swift
├── Clipboard/
│   ├── ClipboardMonitor.swift
│   ├── PasteboardReader.swift
│   ├── PasteboardWriter.swift
│   ├── ClipboardItem.swift
│   └── ClipboardTypeDetector.swift
├── History/
│   ├── HistoryRepository.swift
│   ├── HistoryService.swift
│   ├── RetentionManager.swift
│   └── DeduplicationService.swift
├── Organization/
│   ├── CategoryClassifier.swift
│   ├── CollectionService.swift
│   ├── TagService.swift
│   └── PinService.swift
├── Search/
│   ├── SearchService.swift
│   └── SearchIndex.swift
├── Storage/
│   ├── Database.swift
│   ├── Migrations/
│   └── AttachmentStore.swift
├── Hotkeys/
│   └── GlobalHotKeyManager.swift
├── UI/
│   ├── Popup/
│   ├── Manager/
│   ├── Settings/
│   └── Shared/
├── Support/
│   ├── Availability.swift
│   ├── Logger.swift
│   └── Preferences.swift
└── Resources/
```

## 6. Coding rules

### Swift and AppKit
- Use clear, descriptive type and method names.
- Keep UI state and business logic separate.
- Prefer protocols at meaningful boundaries, especially storage and pasteboard access, to support testing.
- Use value types for immutable domain data where appropriate.
- Avoid force unwraps and forced casts in production paths.
- Handle Objective-C/AppKit callbacks safely and document ownership assumptions.
- Do not use Swift concurrency features that prevent the app from running on macOS 10.13. Use compatible GCD, `OperationQueue`, notifications and completion handlers unless a separately compiled/guarded implementation is proven safe.

### API availability
- Set and verify the deployment target at macOS 10.13.
- Check availability for every newer API, symbol, property and behavior.
- Do not infer availability from the compiler version alone.
- Keep compatibility checks centralized where useful, but retain local checks when they make code safer and clearer.

### Threading
- UI changes happen on the main thread.
- Database access should be serialized or otherwise protected against concurrent writes.
- Large images, hashing, previews, indexing and cleanup run off the main thread.
- Avoid expensive repeated reads of the pasteboard.

### Errors and logging
- Return typed or clearly classified errors from service boundaries.
- Provide actionable user-facing errors for recoverable failures.
- Use OSLog or a compatible logging abstraction, but never log raw clipboard text, image bytes, file contents or sensitive URLs.
- Log identifiers and operation outcomes only when they do not expose clipboard payloads.

## 7. Clipboard capture and restoration rules

- Treat `NSPasteboard` as a collection of pasteboard items and representations, not a simple string slot.
- Use `changeCount` to detect pasteboard changes, but validate the best polling strategy through profiling and tests.
- Do not assume a fixed polling interval is final. Measure CPU use, latency and missed-change behavior on supported systems.
- Capture representations that can be read safely and meaningfully. Preserve source type identifiers where practical.
- Store large binary payloads as attachment files rather than expanding the SQLite database without limit.
- Use atomic writes or a temporary-file-and-rename strategy for attachments.
- Do not promise perfect restoration of proprietary, transient or application-specific pasteboard types.
- Distinguish **Copy/Restore to Clipboard** from **Paste into Previous App**. The latter may require Accessibility permission or another supported mechanism and must be optional, explained and tested.
- Never simulate keystrokes without explicit user action.

## 8. Data, retention and organization rules

- The currently approved defaults are 500 history items and 7 days.
- The exact cleanup precedence, pinned-item exemptions and whether pinned items count toward the 500-item cap are still open decisions. Do not hard-code an unapproved interpretation.
- Organization must support automatic categories and manual organization through pins, collections and tags.
- Do not equate categories, collections and tags: categories classify content; collections group items intentionally; tags are flexible labels.
- Preserve item identity when moving between categories or collections.
- Destructive actions should be undoable where practical or require clear confirmation.

## 9. Testing expectations

Add tests for:
- Clipboard type detection and normalization.
- Pasteboard items containing multiple representations.
- Deduplication and history ordering.
- Retention and count-limit behavior, including pinned-item edge cases once decided.
- Database migrations and transaction rollback.
- Attachment write/read failures and orphan cleanup.
- Category assignment, collection membership and tag operations.
- Search behavior once the search specification is approved.
- Global shortcut registration failure and shortcut conflicts.
- OS availability fallbacks.

Use unit tests for deterministic logic and manual integration tests for real pasteboard behavior, app-to-app copying, hotkeys and paste restoration. Maintain a compatibility test matrix that includes macOS 10.13 on Intel hardware or a suitable test environment, plus current supported macOS versions.

## 10. Security and privacy requirements

- Clipboard monitoring must be visible and controllable.
- Provide a clear pause/resume mechanism before release.
- Design app exclusions and sensitive-content handling before claiming password-manager safety.
- Do not claim that heuristic sensitive-data detection catches every password or secret.
- Keep all content local by default. No telemetry or crash payload may include clipboard content.
- Explain any Accessibility permission request and provide a useful experience without it.
- Do not add cloud sync, analytics, automatic uploads or remote diagnostics without explicit product approval.

## 11. Definition of done

A change is complete only when:
- It meets the relevant confirmed requirement and does not silently settle an open product decision.
- It builds with the intended deployment target and has been checked for API availability.
- Relevant tests pass, or missing test coverage is explicitly documented.
- UI work is keyboard-accessible and does not block the main thread.
- Clipboard payloads are not exposed in logs.
- Data migrations and failure paths are considered.
- Documentation is updated.
- Any limitations, assumptions and manual test steps are reported clearly.

## 12. Open product decisions — do not assume

The following remain unresolved in discovery and must be confirmed before the related behavior is finalized:

1. Search capabilities and indexing strategy, including fuzzy search, filters, OCR and code-aware search.
2. Popup positioning, size, preview layout, dismissal and focus behavior.
3. Whether selecting an item only restores the clipboard or also automatically pastes it.
4. Exact clipboard format fidelity and file/image size limits.
5. Monitoring interval, pause behavior, app exclusions and sensitive-content rules.
6. Whether pinned items are exempt from age and count cleanup.
7. Whether pinned items count toward the 500-item limit.
8. Backup, export/import and database encryption expectations.
9. UI visual language, themes, density and accessibility scope.
10. Launch-at-login, menu-bar behavior and settings structure.
11. Distribution channel, signing/notarization and update strategy.
12. Open-source license, contribution policy and project naming validation.
13. Final MVP scope and release acceptance criteria.

When implementing work that depends on an open decision, stop and ask the product owner or implement a clearly isolated, reversible prototype—not a hidden permanent assumption.
