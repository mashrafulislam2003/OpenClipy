# 0002 — Search scope: instant, fuzzy and filtered search

- **Status:** Accepted — approved by the Phase 11 task (2026-12-12)
- **Decision owner:** Product owner
- **Related:** Q-02, `PRD.md` FR-SRC, `Architecture.md` §9, §27

## Context

Search scope and indexing were previously undecided (Q-02). The Phase 11 brief
explicitly requires instant text search, fuzzy search, content-type, date and
application filters, and tag/collection search integration, while excluding OCR
and code-aware search unless separately approved.

## Decision

1. **Instant text search** over the stored text preview with case- and
   diacritic-insensitive folding.
2. **Fuzzy search** as a subsequence match with a simple gap-based score, used
   only when substring matching fails.
3. **Filters:** content type, date range (hour/day/week/month/custom), source
   application, tag names and collection identifiers. Multiple selected values
   within one filter are "any of"; different filters combine with AND.
4. **No FTS dependency.** SQLite FTS availability on macOS 10.13 is unverified
   (V-04), and history is bounded by retention, so candidates are filtered in SQL
   for tags/collections and ranked in memory.
5. **Tag and collection filters** query the existing schema via `EXISTS`
   subqueries. UI for choosing them is deferred until organization features and
   their management UI exist (Q-09).
6. **Excluded:** OCR (Vision requires macOS 10.15) and code-aware search. No
   network, no telemetry.
7. Search stays local-only and reuses the existing repository.

## Alternatives considered

| Option | Why not chosen |
|---|---|
| SQLite FTS5 index | Unverified on 10.13; adds migration and ranking complexity for a ≤500-item history |
| In-memory scan of every capture without SQL facets | Cannot filter tags/collections, which are not part of the item model |
| External search engine | Violates local-only, no-dependency constraints |

## Consequences

- Search cost is bounded by the retention cap; ranking runs off the main thread
  in the popup and in-memory in the manager.
- Fuzzy scoring is intentionally simple; relevance is approximate.
- Tag/collection filtering has no UI yet; the API and SQL are ready.
- The manager exposes content-type navigation plus text, date and application
  filters; the popup exposes text search.

## Verification

`SearchMatcherTests`, `ClipboardSearchServiceTests` and
`SQLiteSearchCandidatesTests` cover folding, ranking, fuzzy matching, all filter
types, limits and SQL tag/collection joins. A scratch harness exercised the full
popup and manager search paths.
