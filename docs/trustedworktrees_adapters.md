# Trusted worktrees (rank 419)

The port preserves the three trust levels, explicit restrictions, deduplicated events, upstream/downstream propagation, host-separated persistence, removed-worktree handling, and local Windows casing recovery. All 21 production functions and 100 production comment tokens are mapped in `trustedworktrees_translation.json`. Original comments remain verbatim in `source_comments.v`; V-specific explanations are beside the translated logic.

`StoreData` and `Worktree` are owning snapshots supplied by the missing GPUI/WorktreeStore adapter. Entity identity is represented by stable numeric IDs. The application refreshes snapshots through `update_worktrees` and marks released entities with `remove_store`. Event and RPC queues are drained through `take_events` and `take_messages`; a host integration must deliver those typed payloads to the appropriate service.

`FileSystem` is the injectable filesystem boundary. The resolver rejects network paths, uncheckable ancestors, symlinks and junctions. Its three stages (`prepare_casing_resolution`, `CasingResolution.resolve`, and `apply_casing_resolution`) allow a real executor to move the owned request to a background task. The apply stage rechecks persisted grants, so clearing trust while resolution runs does not restore it. Existing explicit restrictions are retained.

`schedule_serialization` returns an owned `SerializationJob` and monotonically increasing generation. The embedding application replaces/cancels its previous persistence task and writes the job's complete snapshot. This module implements snapshot merging and persistence bookkeeping; database I/O belongs to the missing persistence adapter.

State aggregates own their dynamic arrays and strings under `-ownership`. Read APIs borrow receivers, jobs own captured data, and explicitly independent snapshots use `clone`. Borrowed global references remain tied to their owner. Behavior tests cover trust hierarchy, path boundaries, per-host persistence, event deduplication, Windows casing and clearing races. Native RPC, GPUI entity scheduling and database writes require application adapters.
