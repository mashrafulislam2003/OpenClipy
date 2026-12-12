# 0008 — Centralized settings and preferences

- **Status:** Accepted — approved by the Phase 17 task (2026-12-12)
- **Decision owner:** Product owner
- **Related:** Q-10, `PRD.md` FR-SET, `Design.md` §4.3, `Architecture.md` §33

## Context

Settings were scattered between a manager history dialog and shortcut sheets, and
several preferences were undecided. Phase 17 requires a native Settings window,
general/appearance/popup/history/exclusion/shortcut/startup preferences,
persistence and validation.

## Decision

1. **One settings model** (`AppSettings`) persisted in `UserDefaults` through the
   existing `Preferences` abstraction. Keys are shared with the history-retention
   keys so both surfaces stay consistent. `HistorySettingsService` is removed in
   favour of the unified `SettingsService`.
2. **Settings window** with tabs: General, History, Exclusions, Popup, Shortcuts.
   Changes apply on **Apply**, are validated first, and are persisted only after
   validation succeeds. The window is opened from the menu bar.
3. **General:** clipboard monitoring can be paused/resumed. The coordinator
   starts or stops the capture pipeline when settings change, which doubles as
   the "start monitoring at launch" preference.
4. **History:** maximum item count and retention days with validation
   (1–10,000 items, 1–365 days), plus Clear History with confirmation. Pinned
   items remain exempt from cleanup.
5. **Exclusions:** content-type checkboxes and a bundle-identifier list. The
   capture pipeline checks both before recording; excluded content is skipped
   without touching existing history.
6. **Popup/appearance:** item limit (1–500), close-after-copy toggle and compact
   rows. Popup and manager both honor compact rows.
7. **Shortcuts:** the Settings window reuses the recorder controls and
   `ShortcutConfiguring`; conflicts and validation errors are shown without
   closing the window.
8. **Not approved/implemented:** launch at login (helper bundle required),
   appearance themes beyond compact rows, storage location editing, export/import
   and per-app shortcut scopes.

## Alternatives considered

| Option | Why not chosen |
|---|---|
| Separate preferences per feature | Inconsistent values and duplicated validation |
| Save on every keystroke | Partial/invalid intermediate states would be persisted |
| SQLite for preferences | Preferences are device-specific and small; `UserDefaults` is the native fit |
| Launch-at-login toggle now | Requires a login-item helper that does not exist yet |

## Consequences

- One validation path protects both the UI and programmatic updates.
- Monitoring and retention changes take effect immediately on Apply.
- Settings are local to the device; no sync.
- The manager keeps its quick history/shortcut sheets, which write through the
  same service, so both paths stay consistent.

## Verification

`SettingsServiceTests` covers defaults, persistence, validation, exclusions,
history conformance and events. `SettingsWindowControllerTests` covers apply,
validation/shortcut errors and history clearing. `CaptureExclusionTests` covers
bundle and content-type exclusions through the pipeline. Popup and manager tests
cover item limits, close-after-copy and compact rows. A scratch harness exercised
the full flow.
