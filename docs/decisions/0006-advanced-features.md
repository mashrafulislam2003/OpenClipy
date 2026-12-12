# 0006 — Advanced clipboard features

- **Status:** Accepted — approved by the product owner for Phase 15 (2026-12-12)
- **Decision owner:** Product owner
- **Related:** `Design.md` §11.7–11.9, Q-10, `Architecture.md` §31

## Context

Text editing, code language detection, URL metadata and editable history settings
were previously undecided. The Phase 15 task was approved with all four feature
groups plus editable history limits.

## Decision

1. **Plain-text editing** in the manager for entries whose primary type is text
   and that carry an inline text representation. Editing replaces that text,
   recomputes the content fingerprint and preview, preserves pin/organization
   state, and keeps the capture timestamp. Rich text, HTML, images and file
   references are not editable in this phase. The category is not reclassified on
   edit, so manual corrections survive.
2. **Code language labels** are heuristic identifiers shown in the subtitle
   ("Code · Swift"). Supported labels: Swift, JavaScript, TypeScript, Python,
   JSON, Shell, SQL, HTML, CSS, Ruby, Go, Java, C, C++, or generic "Code". There
   is **no syntax highlighting and no code-aware search**; ties resolve to
   generic Code rather than guessing.
3. **Color utilities** expose hex, `rgb(...)` and `hsl(...)` values and render a
   swatch in popup/manager previews. Copy actions exist for each format.
4. **Quick actions** are local-only: copy as plain text, open link, reveal file
   in Finder, copy image as PNG, copy color values. No network requests, no
   metadata fetches, no automatic actions.
5. **Editable history limits** through the manager Organize menu: item count and
   retention days, persisted in preferences and applied immediately (cleanup
   runs). Values must be positive; pinned-item exemption from decision 0001 is
   unchanged. These limits apply to unpinned entries, as the approved retention
   policy states.
6. **No other features** are added in this phase.

## Alternatives considered

| Option | Why not chosen |
|---|---|
| Rich-text editing | High complexity, unsupported by the storage model |
| Syntax highlighting | Rendering cost and unapproved scope; labels only |
| Network URL unfurling | Violates local-first and privacy goals |
| Settings window | Larger UI scope; the dialog covers approved limits for now |

## Consequences

- Editing changes fingerprints; a later re-copy of the edited text matches the
  edited entry rather than creating a new one.
- Language detection is best-effort and deliberately conservative.
- Saved limits are applied at launch after the history service is created.
- Q-10 remains open for the full settings structure and appearance options.

## Verification

`CodeLanguageDetectorTests`, `ColorUtilitiesTests`, `QuickActionServiceTests` and
`HistorySettingsServiceTests` cover the new engines. `ClipboardHistoryServiceTests`
covers editing and policy application; manager tests cover edit, quick-action and
settings hooks. A scratch harness exercised the full flow.
