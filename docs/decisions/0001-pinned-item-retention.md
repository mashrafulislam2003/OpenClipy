# 0001 — Pinned items are exempt from age and count cleanup

- **Status:** Accepted — product owner approved 2026-12-12
- **Decision owner:** Product owner
- **Related:** Q-07, `Agents.md` §8, `Architecture.md` §7.4, `PRD.md` FR-HIS-03

## Context

OpenClipy defaults to a 500-item and 7-day history. It was undecided whether
pinned entries are deleted by age cleanup, count cleanup, both, or neither, and
whether they count toward the item cap. The product owner approved a rule so
cleanup could be implemented without inventing semantics.

## Decision

Pinned entries are **exempt from both age and count cleanup**:

1. Age cleanup only considers unpinned entries. A pinned entry never ages out.
2. The 500-item cap applies to unpinned entries only. Pinned entries do not count
   toward the cap, so total history can exceed 500 when items are pinned.
3. Pinning does not affect ordering; entries remain ordered by capture time.
4. Unpinning an entry makes it immediately eligible for both rules on the next
   cleanup pass.

## Alternatives considered

| Option | Why not chosen |
|---|---|
| Pins exempt from age, counted toward cap | Could delete a pinned item to satisfy the cap, contradicting "keep" expectations |
| Cleanup only when both limits are exceeded | Violates the independent default limits and is harder to explain |
| No pin exemptions | Pinning would not protect anything except ordering |

## Consequences

- `RetentionPolicy` gains `exemptPinnedItems` (default `true`).
- `RetentionManager` filters age-eligible and count-eligible entries accordingly.
- History can grow beyond 500 items in proportion to pins; storage usage must stay
  visible (settings work is later).
- Cleanup remains triggered on capture and by explicit request; no background
  timer is added in this phase.

## Compatibility impact

None. The rule is implemented in pure Swift above the storage layer and is
identical on every supported macOS version.

## Verification

`RetentionManagerTests` and `ClipboardHistoryServiceTests` cover both pin-exempt
and pin-counted policies, age and count boundaries, and pin survival across
cleanup. A scratch harness additionally exercised the full capture pipeline.
