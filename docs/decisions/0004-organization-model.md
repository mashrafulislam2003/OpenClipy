# 0004 — Collections and tags model

- **Status:** Accepted — approved by the Phase 13 task (2026-12-12)
- **Decision owner:** Product owner
- **Related:** Q-09, `PRD.md` FR-ORG-03/04, `Architecture.md` §8.3–8.4, §29

## Context

Collections and tags existed only as schema. Phase 13 requires creating,
renaming and deleting collections, assigning items, custom tags with multiple
tags per item, filtering and search integration, plus manual assignment.

## Decision

1. **Collections** are named, user-created groups with many-to-many membership.
   Names are unique case-insensitively and limited to 60 characters. Deleting a
   collection removes memberships only; clipboard items remain in history.
2. **Tags** are user-created labels with many-to-many membership. Names keep their
   display casing but are stored with a normalized key (case- and
   diacritic-folded). Normalized names are unique. Deleting a tag removes links
   only, not items.
3. **Assignment is manual** and applies to the current selection in the manager.
   Toggling an already-assigned collection or tag removes it. No automatic
   collection/tag assignment is performed.
4. **Filtering:** selecting a collection or tag in the manager sidebar filters
   the list. The search service also accepts collection IDs and tag names, and
   the repository applies them with `EXISTS` joins.
5. **Pins** keep the behavior from decision 0001 (exempt from age and count
   cleanup); this decision does not change retention.
6. **No nesting, ordering UI, colors or sharing yet.** The `color_token` column
   exists for a later decision but is always null.
7. **Local only.** All organization data stays in SQLite; no sync, accounts or
   cloud.

## Alternatives considered

| Option | Why not chosen |
|---|---|
| Single collection per item | Less flexible and would need migration if changed later |
| Tags as categories | Categories are system-managed; tags are user-managed and cross-cut |
| Deleting items with a collection | Destructive and surprising; collection is organization, not storage |
| Auto-tagging from detection | Not approved; would blur system categories and user labels |

## Consequences

- Items load with `collectionIDs` and `tagIDs`; the schema is unchanged from v1.
- Membership writes are transactional; deletion cascades through join tables.
- Manager gains sidebar sections and context menus; popup shows organization
  counts in its subtitle because it has no organization controls.
- Organization changes publish `historyChanged`, so both surfaces refresh.

## Verification

`OrganizationServiceTests` covers validation, duplicates, normalization and
forwarding. `OrganizationRepositoryTests` covers CRUD, memberships, cascades and
item mapping. `ManagerOrganizationTests` covers sidebar filtering, creation,
renaming, deletion, bulk assignment and indicator text. A scratch harness
exercised the full flow end to end.
