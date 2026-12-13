# Storage

**Status:** implemented in Phases 07–08. Database, migrations, repository,
attachment store and the history service that enforces retention exist; no UI
consumes them yet.

All clipboard data stays local. Storage lives under the application-support
directory resolved at runtime (never a hard-coded home path):

```text
~/Library/Application Support/<bundle identifier>/
├── OpenClipy.sqlite
├── OpenClipy.sqlite-wal
├── OpenClipy.sqlite-shm
├── Attachments/
│   └── <sha256>.<ext>
├── Thumbnails/
└── Exports/
```

`Thumbnails/` and `Exports/` are created but unused so far; thumbnails currently
live only in memory as processed content. Database encryption is not implemented
and is not promised (Q-08).

## Components

| Type | File | Responsibility |
|---|---|---|
| `SQLiteDatabase` | `Storage/SQLiteDatabase.swift` | Connection lifecycle, serial queue, WAL, foreign keys, transactions, bindings and row access |
| `MigrationRunner`, `StorageMigrations` | `Storage/StorageMigrations.swift` | Sequential schema versions via `PRAGMA user_version` |
| `SQLiteHistoryRepository` | `Storage/SQLiteHistoryRepository.swift` | CRUD for entries and representations; synchronous and completion APIs |
| `FileSystemAttachmentStore` | `Storage/FileSystemAttachmentStore.swift` | Content-addressed attachment writes, reads and removals |
| `StorageMaintenanceService` | `Storage/StorageMaintenanceService.swift` | Attachment listing, orphan removal, storage size |
| `StorageBootstrapper`, `StorageStack` | `Storage/StorageBootstrapper.swift` | Creates directories, opens the database and runs migrations |

## Connection rules

- One `SQLiteDatabase` per file, with an internal serial queue. All access goes
  through it; there is no connection sharing.
- `SQLITE_OPEN_FULLMUTEX`, a 2 s busy timeout, `foreign_keys = ON`,
  `journal_mode = WAL`, `synchronous = NORMAL`.
- Transactions use `BEGIN IMMEDIATE`; nested `transaction` calls join the outer
  transaction instead of deadlocking, and a thrown error rolls back.
- Repositories and attachment stores expose synchronous methods for tests and
  completion-handler methods conforming to the Phase 04 protocols. Completions
  are delivered on a configurable queue (main by default).

## Schema (version 2)

| Table | Purpose |
|---|---|
| `entries` | One row per clipboard item: id, primary type, preview, source app, capture/last-used timestamps, fingerprint, pin flag, category key, notes, image dimensions, file kind/extension/size, screenshot flag, per-item shortcut key/modifiers |
| `representations` | Pasteboard representations per entry: type, storage kind, inline text or attachment path, byte count, sort order; unique per `(entry_id, pasteboard_type)` |
| `categories` | System category keys and display names (taxonomy undecided, Q-09) |
| `collections`, `entry_collections` | User groups, many-to-many |
| `tags`, `entry_tags` | User labels, many-to-many, unique normalized name |

Indexes: `captured_at` (descending), `content_fingerprint`, `is_pinned`, and
`representations.entry_id`. Deleting an entry cascades to its representations,
collection links and tag links.

UUIDs are stored as text, dates as Unix seconds (`REAL`), booleans as integers.

## Migrations

- Version is tracked in `PRAGMA user_version`; `StorageMigrations.latestVersion`
  is 2.
- Version 2 (`linkhiv_metadata`) additively adds `notes`, `image_width`,
  `image_height`, `file_is_directory`, `file_extension`, `file_size`,
  `is_screenshot`, `shortcut_key_code` and `shortcut_modifiers` to `entries`,
  plus an `is_screenshot` index. Version 1 is never edited.
- Migrations run in ascending order inside a transaction that also updates the
  version. A failure rolls back both the schema change and the version.
- A database newer than the app's migrations is rejected
  (`database_newer_than_app`) rather than modified.
- Duplicate migration versions are rejected before anything runs.
- Never edit a shipped migration; add a new version.

## Attachments

- Files are named `<sha256 of bytes>.<sanitized extension>` under `Attachments/`
  and stored relative to the storage base as `Attachments/<name>`.
- Identical content is stored once; repeating a store returns the same path.
- Writes use `Data.write(options: .atomic)` (temporary file plus rename), so a
  crash cannot leave a half-written attachment.
- Extensions are lowercased, stripped to letters/digits, truncated to 8
  characters, and default to `bin`.
- Paths from the database are re-validated on read/remove: absolute paths,
  empty paths and traversal outside the base directory are rejected.
- Missing files produce `attachment_missing`; removal is idempotent.
- Deleting an entry does not delete its attachment bytes at the storage layer.
  `ClipboardHistoryService.remove`/`clearAll` and retention cleanup ask
  `StorageMaintenanceService` to remove files that are no longer referenced by any
  remaining entry, so shared content addressed files are never removed while
  another entry still points at them.

## Integrity and failure handling

- Multi-row writes (entry plus representations, updates, migrations) are
  transactional.
- Reads map corrupt rows to `AppError.storageFailure` (`decode_entry`,
  `decode_representation`) rather than silently dropping data; one corrupt row
  fails the query instead of being skipped.
- A missing attachment is reported to the caller; attached metadata stays
  readable.
- Opening a corrupt or non-SQLite file fails with `open_database`.
- Repository operations after `close()` fail with `database_closed`.
- No automatic deletion of user data occurs anywhere in this layer.

## Maintenance

`StorageMaintenanceService` provides foundations only:

- `attachmentRelativePaths()` — list stored attachment paths.
- `removeOrphanedAttachments(referencedRelativePaths:)` — delete unreferenced
  files and return what was removed.
- `totalStorageSizeInBytes()` — recursive size of the storage directory.

Retention is enforced by `ClipboardHistoryService`, not by this service. The
approved rule (decision
[0001](decisions/0001-pinned-item-retention.md)) is:

- 500-item cap applied to **unpinned** entries only;
- 7-day age limit applied to **unpinned** entries only;
- pinned entries are never removed by cleanup and do not count toward the cap;
- cleanup runs after each capture and can be invoked explicitly.

The maintenance service itself stays policy-free: it only removes exactly the
paths the caller marks as unreferenced.

## Backup, export and encryption

- Undecided (Q-08). The database and attachments are ordinary local files; any
  backup tool that copies the directory captures clipboard history, including
  sensitive text, unencrypted.
- Application-level export/import is not implemented.
- Database encryption is not implemented and must not be claimed.

## Verification

- Sources compile for `x86_64-apple-macos10.13`.
- A scratch harness passed 31 storage checks plus 28 history checks: migrations,
  CRUD, ordering, updates, corruption reporting, duplicate rejection,
  transactions, foreign-key cascades, attachment round-trips, dedupe, traversal
  rejection, orphan removal, size accounting, persistence across reopen, dedupe
  bumps, retention with pinned exemptions, and the automatic capture pipeline.
- XCTest and `xcodebuild` remain unverified on this machine (no Xcode).
- macOS 10.13 runtime behaviour — including its system SQLite version and WAL
  support — is still unverified (V-04).

## Known limitations

- Retention is fixed at the approved defaults; user-editable limits are not
  implemented (settings phase).
- No export/import or encryption (Q-08).
- Thumbnails are not persisted.
- No attachment size limits (Q-05); a very large payload is written in full.
- Collections and tags have schema but no API yet.
- Single-process assumption: no coordination with a second running instance.
