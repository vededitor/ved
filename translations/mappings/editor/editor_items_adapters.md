# Editor item translation

`editoritems` translates rank 75, `crates/editor/src/items.rs`, from Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. All 98 production bodies through line
2604 are mapped, together with 62 comments, 19 macro calls, 160 closures and
three separately spelled async blocks. The trailing inline test module is
excluded by the repository's existing translation policy. The implementation
and original source are GPL-3.0-or-later.

The module implements follow-state serialization and updates, excerpt-anchor
waits, workspace item behavior, tab presentation, save/format/reload decisions,
session persistence, reopening and deferred restoration, search/replace,
parallel search chunk orchestration, path targets and LSP show-document
responses. It compiles separately from the complete editor. `NativeApi` contains
explicit dependencies on unconnected GPUI, editor, project, database, search and
buffer implementations; it does not supply a functioning GUI or storage backend.

## Ownership and callbacks

Build with an unmodified V compiler and `-ownership`. The validated compiler is
`4309b14acf57bfd2acbff8e1329acf11a3ee33f0`. No unsafe blocks, ownership exemptions,
compiler patches or substitute reference counters are used by this module.

Read-only parameters and receivers borrow with `&`. Mutable editor state uses
`mut`. Snapshot strings, vectors and maps own their storage. `IClone` is used
only when independent snapshot data is needed. Returned search-hit text is an
owned copy of the mutable line cache, so it can safely outlive that cache.

`Host` and `Entity` contain actual `sync.arc.Arc` owners. Cloning an entity shares
the existing lease and does not duplicate native state or call retain again.
`retain_entity` acquires a native lease; `adopt_entity` accepts a lease already
returned by a native operation. The last Arc releases that lease. Each lease
also owns its Host, retaining the callback context until final cleanup.

`WeakEntity` owns a generation-safe native weak token. Downgrading must not
retain the strong native allocation. Upgrade atomically checks the original
allocation's liveness and returns an already-retained native identity. ID reuse
must never revive an old weak token. The native bridge supplies this operation
because separate V wrappers can reference the same GPUI entity.

`SharedQuery` preserves Rust `Arc<SearchQuery>` sharing among chunk jobs.
`SharedText` preserves `Arc<str>` sharing across non-contextual replacements.
Their public `copy_query` and `copy_string` methods return independent owners.
The tested compiler accepted moving an owner after a method returned a borrowed
field, so that public borrow API was removed; the accepted probe is recorded in
[compiler limitations](editor_items_compiler_limitations.md). Ordinary scoped
borrows still use `&`; negative checks verify that a live ordinary borrow blocks
a move, and that moving a query owner prevents subsequent use of that owner.

Native callbacks must be capture-free functions. Their state belongs to the
Host context identified by the first argument. They must not retain borrowed V
arguments. A native operation that keeps data or an entity after returning must
make its own copy or retain. Source callbacks that themselves have state use
explicit owned values: future structs, SharedQuery, SharedText, a responder
Entity, or a concrete `RestorationWriter` interface object. No owning closure is
hidden in a V `fn` field.

## Tasks and scheduling

`Task` uniquely owns a native receiver ticket, the complete Request and its
explicit Entity captures. Drop cancels unfinished work and releases the ticket
once. Waiting twice is an error. Completion clears the source captures; dropping
the ticket also destroys its Request, including nested Arc query owners.

`FollowTask`, `SaveTask`, `RestoreTask`, `SerializeTask` and `SearchTask` are owned
continuations. Their `run` methods consume them. Each uses a concrete owning
local and deferred destructor so captures are released on success or error at
completion, even where conservative return analysis would retain a by-value
receiver until a caller scope ends. Abandonment also destroys all captured
owners. `ReloadTask`, `ShowDocumentTask` and `RestorationWrite` expose guarded
one-shot mutable continuations because they hold mutable native receiver or
callback state; repeated execution is rejected.

The host schedules continuation execution on the appropriate GPUI or background
executor. `wait_task` resolves the actual native receiver; it may park that
executor, but must not reenter the same borrowed editor. This is a suspension
bridge, not an instruction to block a UI thread. Standalone tests use immediate
fake receivers. Uninstalled native operations fail explicitly rather than
pretending an editor, buffer, disk write or query succeeded.

Save captures the selected buffer entities, deduplicating base buffers before
the future runs. The format phase takes current snapshots and language/diff
settings after upgrading the weak editor. A read-only save returns an empty
ready continuation and acquires no host, project or weak captures. The selected
buffers remain strongly owned until save completion or abandonment.

The follow update holds only the weak editor across its anchor wait. It starts
the buffer wait while an upgraded editor is live, releases that temporary
strong lease, and upgrades again before applying selection/scroll state.
Path opening similarly releases its temporary workspace lease before awaiting
the open operation. Directory activation upgrades the original weak workspace
again. An opened file remains successful when best-effort cursor navigation
fails; that failure is logged.

Search builds all chunk Requests for a segment before waiting on any of them.
Every Request owns its buffer snapshot and a clone of the same SharedQuery.
Native `start_task(.search)` starts sibling `SearchQuery::search`; V computes
line/UTF-8 chunk boundaries, retains ordering, awaits in receiver order, ignores
dropped receivers and converts the returned chunk-relative offsets into normal
or deleted-hunk anchors. Completion order never changes result order. The host
must permit these native jobs to run concurrently.

## Native data contracts

`BufferSnapshot.id` is the native entity identity. `remote_id` is the protocol
BufferId; they are distinct. Protocol paths and text anchors use remote IDs.
Native task targets, entity leases and save requests use native identities.
`snapshot` accepts an editor, multibuffer or buffer identity. A buffer snapshot
returns exactly one BufferSnapshot. A snapshot's immutable text and revision
must describe the same state as its anchor resolver. Snapshot fields expose
sibling state; they must be refreshed from the real editor, not fabricated.

`Snapshot.active_buffer` is the native active-buffer result. File metadata
includes both the relative path and the project-resolved absolute path, with
the worktree-to-project-path fallback performed by those external path APIs.
`Snapshot.excerpts` is in multibuffer display order. Its path keys and ranges
must preserve the source order and remote BufferIds.

Anchor operations are sibling primitives. `resolve_anchor`, `anchor_at`,
`anchor_offset`, `text_anchor_at`, `visible_text_anchors` and `map_buffer_range`
must use the real text/CRDT and MultiBuffer snapshot. `display_offset` is only a
snapshot coordinate, never a replacement CRDT identity. Deleted-hunk anchors
retain the original anchor plus a separate diff-base text anchor.
`buffer_for_id` returns an optional already-retained native buffer identity for
a remote BufferId; missing project buffers are skipped as in the Rust loop.
`relative_path` implements `RelPath::from_unix_str` and returns its owned parsed
Unix representation. Path validation is not approximated by a new parser.

`adjusted_selections` implements the sibling all-adjusted selection operation,
including line mode and display wrapping. `newest_adjusted_selection` supplies
its newest-adjusted equivalent. For anchor selections, V preserves the sibling
rule: a pending selection takes precedence; otherwise greatest selection ID
wins, rather than document order. `surrounding_word` receives the explicit
Completion character-scope context and returns both range and CharKind; V only
uses Word ranges. Unicode White_Space trimming matches Rust's `str::trim`.

`start_task` receives the following operation families:

| Operations | Native responsibility |
|---|---|
| Open-buffer IDs, create buffer/multibuffer/editor, find worktree, open local/project path | Execute the named sibling operation; returned IDs transfer retained leases. |
| Wait text/editor anchors | Start the underlying buffer wait with the exact anchor list. |
| Format, save buffers, save as, reload | Execute editor/project primitives using the V-computed trigger, buffer set or ranges. |
| Query/save serialized state, cleanup | Read/write the exact owned SerializedEditor or delete unloaded editor rows. |
| Open paths, open absolute path | Honor visibility/focus flags and return ordered optional/error item results. |
| Search | Execute the captured query against the supplied chunk range and return relative match offsets. |

Every returned `OpenedItem` with a native identity is adopted, including entries
not ultimately used by the file/directory branch. Its `entity_kind` controls
release. The bridge must not return borrowed native IDs as owned results.

`Command` values name sibling mutations and notifications. V supplies their
ordering, arguments and conditions. For example, remote selection application
precedes autoscroll, restored mtime precedes text insertion and forgetting the
insertion transaction, and a non-contextual replace-all is a single transaction
whose edits share replacement text. Hosts dispatch these commands to the named
real methods; commands are not successful no-op placeholders.

## Persistence and presentation

Serialization retains an owned snapshot and optional path/mtime. Dirty contents
are persisted only under the All policy; Plain Text is omitted as an explicit
language when content language detection is enabled. Restoration tolerates a
missing/renamed language, creates an empty buffer before setting unsaved text,
preserves mtime ordering, opens standalone buffers without adding an item to the
wrong pane, then reads editor metadata. Every created or opened buffer lease is
adopted before fallible preparation starts, so a language, text or metadata error
releases the buffer and captured project owners.

`PaneRestoration` carries typed pane data plus presence/downcast status. V looks
up the current absolute file path, clips folds/selections and restores scroll.
`RestorationWrite.run` resolves the current workspace/pane context after the
current update, reads the current singleton file, resets a wrong storage type,
and applies the owned writer exactly once. The resulting pane write is explicit.

`TabContent` preserves the source layout decisions: horizontal gap, focus
tracking for inactive tabs, title color and deletion strike-through, preview
italics, full-width/min-width/overflow rules for middle truncation, and muted
small descriptions with start truncation. Native rendering supplies GPUI label
and flex primitives. Icon lookup, compact paths and title truncation remain
their original sibling operations. `InvalidItemView` carries exact constructor
arguments for the external invalid-item view.

## Verification

```sh
python3 scripts/record_editor_items_translation.py /path/to/pinned/zed
python3 scripts/audit_ranks_75_78_79.py /path/to/pinned/zed --module editoritems
V_COMPILER=/path/to/v/v_ownership python3 scripts/check_editor_items_ownership.py
```

The ownership checker compiles all declarations with `-no-skip-unused`, compiles
and executes behavioral tests and a positive ownership control, and requires
four negative fixtures to fail only at the intended ownership violation. The
behavioral tests exercise chunk boundaries and receiver ordering; modified-line
formatting; absent versus empty diffs; anchor protocol conversion; search
selection and highlight state; Unicode query rules; native versus remote IDs;
resource completion, abandonment and weak generation; read-only save; file-open
error policy; restoration preparation failures; and shared replacement ownership.
They are new V checks, not a
copy of upstream's excluded inline tests.

Direct compilation of `behavior_test.v` avoids compiling V's own `vtest` tool
under ownership. The fixture resets fields through its mutable context because
the tested compiler emits incorrect C for replacing an owning struct through a
mutable pointer. Neither workaround changes production ownership checking.
