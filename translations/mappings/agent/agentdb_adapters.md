# Agent database ownership translation

`agentdb` translates rank 251, `crates/agent/src/db.rs`, at pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Its source map accounts for all 21
production functions and all 46 production comment tokens. The inline Rust
tests and individually test-gated counters/write gates are excluded; their
comments are retained in the source comment corpus.

## Thread data and migration

`DbThread`, `DbThreadMetadata`, and `SharedThread` retain the source fields,
including summaries, shared messages, model/profile settings, request usage,
subagent context, draft and scroll state, terminal sandbox directory, and
persisted sandbox grants. `DbSandboxGrants` uses the translated sibling type
from `agentsandbox`; shared titles and token usage use `languagemodelcore`.
Imported message/model values not inspected by this source retain their native
JSON representation. The codec must preserve those values and the pinned
serde defaults instead of discarding unrecognized sibling variants.

Sharing clones the actual title and message Arc owners and writes shared
format version `1.0.0`. Reimporting consumes the shared thread, prefixes its
title with the link symbol, moves its messages and model, and resets the
nonshared fields. Shared bytes use Zstandard compression level 3.

The JSON reader inspects the version locally. Version `0.3.0` uses the current
schema; other or missing versions follow the legacy decoder and the local
migration. Migration discards system messages, generates fresh user message
IDs, maps user thinking text and context fallback, preserves assistant thinking
signatures and redacted data, converts complete tool calls, and reconstructs
ordered tool results. Duplicate result keys replace their value without moving
their first insertion position. Tool-name lookup consumes the matching name,
falling back to `unknown`. Per-request usage retains the original source-message
index and associates assistant usage with the most recent user ID. Only a
generated legacy summary becomes the detailed summary.

## Database work and SQL

The module contains the pinned table, column migration, covering index, upsert,
listing, loading, child traversal, and deletion SQL. Initialization preserves
the source's error policy: table creation is required, repeated optional column
adds are tolerated, a newly created timestamp column is backfilled, and index
creation errors are logged. Stateless and test-support databases use their
source-specific memory names; normal storage uses the threads directory and
`threads.db`.

`connect` reuses the global shared task. Public database methods create owned
`DatabaseWork` records. `run_database_work` performs their local algorithms
when the background scheduler runs them and wraps a newly connected database
in an actual Arc. Saving serializes and compresses before taking the connection
lock, binds nullable metadata and the ordered folder representation, and uses
the source upsert that preserves the original creation time. Listing reads
only metadata, preserves SQL ordering, and applies the imported path/date
codecs. Loading distinguishes missing rows, raw JSON, Zstandard bytes, and an
unknown data type.

Single-thread deletion follows parent-to-child links transitively using the
same work list as Rust, collects temporary directories from thread blobs, and
deletes the rows while holding the connection lock. Delete-all validates the
data types of all rows before deserializing them, collects each directory, then
clears the table. Both paths return the collected paths from the locked helper
before removing filesystem directories. Malformed thread blobs are logged and
skipped for directory cleanup; missing directories are harmless, while other
removal failures are logged.

## Imported service contracts

`Host` defines required boundaries for missing sibling or native operations.
There is no default implementation that fabricates successful persistence.

| Boundary | Required behavior |
| --- | --- |
| JSON and Zstandard | Encode/decode all declared fields and imported variants using the pinned serde schema and defaults; write the supplied current version; validate UTF-8; preserve exact JSON values; implement real Zstandard compression/decompression. |
| Message and ID helpers | Render the imported message sequence as markdown and generate new user-message IDs with the native identity rules. |
| Global task and scheduler | Return owning clones of the cached task; retain the supplied executor and work through completion or cancellation; invoke `run_database_work` exactly once; retain its typed shared result/error in the task for awaiting callers. Cancellation drops all captured owners. |
| SQLite | Open the requested database, hold an exclusive connection lease, prepare the provided SQL, bind values with native index semantics, return rows in query order, and propagate native errors. Statement destruction finalizes the native statement. |
| Paths and dates | Preserve path sorting plus stored original order, native path joining rules, UTC timestamps, and RFC3339 parsing/formatting. The empty path-order fallback has the source behavior. |
| Filesystem and diagnostics | Create the requested directories, distinguish absent directories when removing them, and report the supplied warnings. |

The scheduler must keep a running work record alive until its invocation
returns, even if its task handle is released during that call. Codec and SQL
hooks borrow their input only for the duration of the call; asynchronous native
operations must explicitly retain an owner when they need a longer lifetime.

## Ownership and verification

Connections, executors, scheduled tasks, message values, and shared text use
actual `sync.arc` ownership. Native factories require release hooks, and
`@[noinit]` prevents constructing a native resource without that hook. The
initial project snapshot and detailed summary use zero-or-one owning carriers
so inspecting an optional value cannot accidentally consume its owner. Work records consume
thread values and retain the required connection/executor captures.

Statements and connection guards have idempotent `Drop` implementations.
Explicit lexical cleanup ensures native statements and locks end at the same
boundaries as Rust, including early error returns and the lock-before-filesystem
cleanup boundary. Shared-thread clones preserve allocation identity rather
than copying message content into unrelated allocations. Migration and shared
imports explicitly clone retained owners before releasing their consumed input
where the compiler cannot safely lower a partial field move. Temporary-directory
extraction returns an owned path clone before the decoded thread is destroyed.

Expected-failure fixtures reject reuse of a consumed thread and of a scheduled
work record. The imported positive control checks shared title/message counts,
shared-thread reimport defaults, final native release counts for connections,
executors, tasks, statements and guards, and Weak expiration. Behavior tests
exercise source-local conversion, migration, database scheduling, SQL binding,
failure handling, and deletion cleanup through a controlled host.

Run the complete source audit, production build, behavior tests and ownership
controls with:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch5.py --module agentdb
```

The receipt records the actual unmodified compiler revision and each result.
These checks validate the local translation and imported service contracts;
native SQLite, Zstandard, executor, and full-editor integration still require
implementations of those contracts.
