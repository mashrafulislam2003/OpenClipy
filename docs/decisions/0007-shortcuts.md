# 0007 — Global shortcuts and defaults

- **Status:** Accepted — approved by the Phase 16 task (2026-12-12)
- **Decision owner:** Product owner
- **Related:** Q-14, `PRD.md` FR-RET-01/07, `Architecture.md` §10, §32

## Context

The default global shortcut and customization were undecided (Q-14). Phase 16
requires global hotkeys, default shortcuts, customization, conflict handling and
in-app shortcuts.

## Decision

1. **Defaults:** `⌥⌘V` opens the Quick Popup; `⌥⌘M` opens the Manager. Both are
   global and user-editable.
2. **Implementation:** Carbon `RegisterEventHotKey` via a registrar protocol
   (TDR-005). No Accessibility permission is required for global shortcuts.
3. **Customization:** the manager Organize menu exposes a Keyboard Shortcuts
   sheet with recorder buttons for each action. Shortcuts are persisted in
   preferences and restored on launch. A combination without at least one
   modifier is rejected. Duplicate combinations between OpenClipy actions are
   rejected.
4. **Conflict handling:** registration failure (including conflicts) is logged
   and surfaced in the customization sheet; the previously working shortcut is
   re-registered on a failed update. The app keeps working through the menu bar if
   any global shortcut cannot register.
5. **In-app shortcuts:**
   - Popup: `↑/↓` navigate, `↩`/`Enter` paste, `⌥↩` paste, `⌘C` copy,
     `⌘F` focus search, `esc` close.
   - Manager: standard table/collection navigation, `⌘C` copy, `⌘P` pin/unpin,
     `⌘F` focus search, `Delete` delete selection.
6. **No system-wide capture beyond registered combos**, no always-on event taps,
   no permission prompts.

## Alternatives considered

| Option | Why not chosen |
|---|---|
| `⌘⇧V` default | Widely used by other utilities; higher conflict rate |
| Event taps for shortcuts | Requires Accessibility, heavier, unnecessary |
| Third-party hotkey library | Adds a dependency for a small Carbon bridge |
| No customization | Contradicts the approved requirement |

## Consequences

- Registration is attempted at launch; failures are non-fatal and logged.
- Customization changes take effect immediately and persist.
- Shortcut state is stored in preferences, not SQLite (device-specific).
- Real Carbon registration cannot be exercised in this environment; API use is
  compile-verified and the service logic is covered by tests.

## Verification

`GlobalShortcutServiceTests` covers defaults, display strings, registration,
duplicate rejection, modifier validation, rollback, reset and persistence.
Manager and popup tests cover shortcut application and in-app key handling. A
scratch harness exercised the full flow with a fake registrar.
