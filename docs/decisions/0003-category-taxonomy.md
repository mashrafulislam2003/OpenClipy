# 0003 — System category taxonomy and detection rules

- **Status:** Accepted — approved by the Phase 12 task (2026-12-12)
- **Decision owner:** Product owner
- **Related:** Q-09, `PRD.md` FR-ORG-01, `Architecture.md` §8.1, §28

## Context

Category taxonomy had been left open (Q-09). Phase 12 requires automatic
classification of text, images, URLs, files, code and colors, detection of
common text patterns, manual correction and search integration. Custom
categories, collections and tags remain undecided.

## Decision

1. **Fixed system categories:** Text, Rich Text, HTML, Image, Link, File, Color,
   Code, Email and Phone (keys `text`, `richText`, `html`, `image`, `link`,
   `file`, `color`, `code`, `email`, `phone`).
2. **Content-type mapping:** image, file, color, rich text, HTML and link map
   directly; `mailto:` links classify as Email with Link as an alternate.
3. **Text pattern rules:** email addresses, phone numbers and URLs are detected
   with regular expressions. Code is detected with a conservative structural
   heuristic (braces, calls, indentation, keywords, punctuation). Prose is not
   forced into Code.
4. **Single persisted category:** `entries.category_key` stores the primary
   category. The classifier also returns alternates (for example Code with a
   Link alternate), but alternates are not persisted because the schema has no
   place for them; they are available to future callers.
5. **Uncertain content stays uncategorized:** unknown pasteboard types and
   unreadable content leave `category_key` null rather than guessing.
6. **Manual correction:** the manager context menu can set any system category
   or clear it for the selection. A manual choice survives re-copying the same
   content.
7. **No custom categories, no machine learning, no cloud inference, no language
   detection or syntax highlighting.** Code detection answers "is this code-like",
   not "which language".

## Alternatives considered

| Option | Why not chosen |
|---|---|
| Machine-learned classifier | Heavy, non-deterministic, incompatible with 10.13 and the no-cloud rule |
| Persisting multiple categories | Requires a schema migration and UI semantics not yet approved |
| Treating every text snippet as Code when keywords appear | Produces incorrect, forced categorization |
| User-created categories now | Q-09 remains open; the taxonomy is intentionally minimal |

## Consequences

- Category filtering uses the primary key in SQL and in memory.
- Alternates are computed but not searchable; documenting this prevents false
  expectations.
- Heuristics are deterministic and testable but can miss unusual snippets; manual
  correction is the escape hatch.
- The manager sidebar gains Code, Email and Phone alongside the content types.

## Verification

`CategoryClassifierTests` covers every content type, email/phone/URL detection,
code and prose heuristics, mailto and multiple classifications.
`CategoryIntegrationTests` covers automatic assignment, category-filtered search,
manual correction, uncategorized content and correction persistence across a
re-copy. A scratch harness exercised the classifier, history assignment, search
and manager correction end to end.
