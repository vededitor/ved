# Prompt-store core (rank 875)

The 21 production functions and 12 comment tokens from the pinned
`crates/prompt_store/src/prompt_store.rs` are translated. The built-in commit
message prompt is included verbatim from that same upstream revision; its byte
and Git-blob hashes are recorded in the source map. The inline Rust test module
is excluded, and ten focused V behavior groups exercise the translated core.

The port retains Copy UUID-backed IDs, enum conversions and display, built-in
metadata, fail-open decoding of metadata rows, optional-title ordering, newest
timestamp tie-breaking with nanosecond precision, built-in insertion, v1-to-v2
migration, atomic metadata/body updates, fallback content, and CR/CRLF
normalization. Existing v2 data wins when its timestamp is equal or newer;
legacy metadata without a body is skipped. Upgrade failures are retained as a
warning and do not prevent opening an otherwise readable store.

Legacy snapshot rows retain the database key separately from the metadata's
serialized ID. Migration uses that key, matching the Rust transaction even if
the payload ID disagrees. Existing v2 metadata is decoded only for legacy IDs
that have a body; an unrelated unreadable row cannot block valid migrations.

`StoreHost` and `PromptDatabase` are required typed interfaces for filesystem,
Heed/LMDB, transaction and serialization services. `initialize_v2` creates and
commits `metadata.v2` and `bodies.v2`; the open options retain the source's 1 GiB
map size and four-database limit. `commit_upgrade` must atomically persist the
entire owned update batch. The database adapter decodes the pinned Serde JSON
and legacy Bincode representations. These interfaces return explicit failures;
the core does not silently pretend that native storage exists. Tests provide a
transactional memory implementation to exercise the selected file's decisions.

`init` installs a shared future and returns an owning `InitTask` to the missing
GPUI executor adapter. The adapter schedules `run` in its background pool and
polls the future's phase/result from its wakeup integration. All global clones
observe the same pending, ready or failed state, and ready stores share the
same database/cache Arc allocations. Dropping an unrun job reports cancellation
to retained future owners. This explicit task boundary preserves capture and
sharing behavior without claiming to implement GPUI's scheduler or await/waker
protocol. Database `load` is the synchronous body used by the external task
executor.

Strings, rows, metadata and update batches have distinct owners; borrowed
queries use references. Metadata cloning preserves independent titles. Global
storage uses zero-or-one owned array slots to avoid current upstream optional
aggregate cleanup hazards. Custom Drop recursively frees its array/string
storage and releases its Arc handle. Tests check final database-owner release,
shared future identity, cancellation, transaction ordering/failure, UUID bits,
sort order, missing IDs and built-in content. The ownership fixture rejects
reuse of metadata moved into the cache.
