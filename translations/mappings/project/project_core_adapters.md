# Project core: ownership and dependency adapters

This is the V translation of rank **31**, `crates/project/src/project.rs`, at
Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The production inventory
covers source lines 1–7483: **342 function bodies, four `ProjectItem` declarations,
and 244 comments**. Twelve helpers behind test-only configuration and the inline
test module are excluded. Production definitions after individual test-only
helpers remain included. The exact source, function/site maps, original comment
ledger, translated comments, hashes and licensing are recorded in the adjacent
`project_core_*.json` files. The upstream project crate is GPL-3.0-or-later.

## Module organization

| V file | Responsibility |
| --- | --- |
| `types.v`, `models.v` | Project records, optional values, completion/inlay types, conversions, settings, `ProjectItem`, formatting and streaming hashes |
| `native.v`, `native_ops.v` | Owning native leases, Host, Weak, retained model guards, synchronized download state and explicit external dependency operations |
| `project.v` | Local/remote/collaboration construction, sharing, roles, history, release and ownership destruction |
| `paths.v`, `path_primitives.v`, `candidates.v` | Path workflows, relative-path validation, project groups and fuzzy traversal |
| `buffers.v`, `entries.v` | Buffer opening/saving, ordered operations, diff scheduling, synchronization and filesystem entry operations |
| `lsp.v`, `forwarders.v` | LSP/debugger requests, server selection, toolchains, search selection and sibling-store forwarding |
| `events.v`, `rpc.v`, `downloads.v` | Event dispatch, RPC continuations, prompts, search batching, peer sharing and file transfers |
| `debug_helpers.v` | Debug expression selection, scope-aware inline values and prompt severity conversion |
| `source_comments.v` | Exact original comments with source coordinates |

## Native dependencies are explicit

`NativeApi.call` has this owning contract:

```v
fn (host_id u64, request NativeRequest) !NativeReply
```

`NativeRequest` is an owning, enum-tagged request. `service` identifies the sibling
module and `op` identifies a concrete external operation. Its typed fields carry
paths, buffers, versions, transactions, server capabilities, operations and
native leases. The adapter consumes the request. It must complete the particular
external await before returning, or move/clone the payload into the external
operation that owns it. It may borrow that payload temporarily within its call;
it must not store a raw pointer to it. The returned `NativeReply` owns its arrays,
strings and model snapshots.

The default adapter returns an error naming the missing service and operation.
A compiling module does not imply that GPUI, LSP stores, filesystem, RPC transport,
protobuf/serde codecs, search primitives or worktree implementations are present.
These are dependencies from other modules. Fixtures inject narrow implementations
so the translated project orchestration can be executed and checked independently.

Examples of leaf boundaries are `anchor_before`/`anchor_after` on a language
buffer, `serialize_ops` and `split_operations` in language/proto, an RPC request,
a worktree snapshot, and an adaptive batcher's channel operations. Selected-file
branching, iteration, filtering, ordering and cleanup remain V implementations.
`Search::MAX_SEARCH_RESULT_FILES` is read from the search dependency, and the V
selection code explicitly adds one when constructing the searcher.

### IDs and leases

Numeric IDs have operation-specific meanings. A buffer ID, worktree ID, RPC
project ID, anchor token or file-transfer ID is an identifier; it does not itself
own any native resource. Fields that the V implementation passes to
`host.native(id)` have a different contract: that reply must transfer **one newly
acquired native lease**. This includes construction results, client subscriptions,
response channels, search streams, batchers and scheduled task handles.

`Native` stores a real `sync.arc.Arc[NativeCore]`. Cloning `Native` increments that
same Arc's strong count. Its final owner invokes `NativeApi.release(host_id, id)`
exactly once. `WeakNative` holds a real Weak, and upgrading it succeeds only while
the corresponding Arc is live. Do not independently wrap a borrowed model ID
with `host.native`: that would claim a new lease without acquiring one. If two
separate replies use the same numeric native ID, each reply must have acquired
its own native retain/release obligation.

Subscription return conventions follow the source. Client `subscribe_entity`
returns a subscription lease; remote-server entity routing registration does not.
`NativeReply.handles` is a list of newly acquired subscription leases for the
subscription helper. The structured `Buffer.native` and `Worktree.native` fields
already contain owning `Native` values when an adapter returns such snapshots.

A Host owns the callback context through its own Arc. Its `close` callback runs
when the final Host clone, including clones held by Native objects, is released.
The process-wide file-transfer counter is a real atomic, shared even by separately
created Hosts, corresponding to Rust's static `NEXT_FILE_ID`.

## Ownership adaptations

Immutable receivers and short-lived inputs use `&`; exclusive updates use `mut`.
Owned values move at function calls and into requests or task payloads. Cloning a
native entity preserves its shared identity; cloning a value snapshot makes an
independent value. Public snapshot returns own their contents, so they do not
export references whose owners can be destroyed by a caller.

Rust's immutable `Arc<RelPath>` is represented by an owning normalized string.
That preserves path values and ordering but changes allocation sharing. Completion
list defaults retain real Arc sharing. Fuzzy iterators own immutable worktree
snapshots, preserving traversal and filtering while avoiding an escaping borrow.
`Cow` completion results likewise use independent owning values at the public
boundary.

The four `ProjectItem` contracts are represented by the V `ProjectItem` interface
(`entry_id`, `project_path`, `is_dirty`) and a typed `ProjectItemFactory.try_open`
callback for Rust's static generic constructor. The buffer implementation supplies
`buffer_project_item_factory`. Optional collections keep an explicit presence
flag when empty and absent differ, including code-action kinds and responses.
`HashSink` receives document color/presentation fields in source order; the caller
chooses its actual hashing algorithm, as Rust's generic Hasher does.

### Project and retained models

`Project` is a unique owned value with `Drop`. Destruction first calls the
translated, idempotent `release` method: remote processes shut down and the shared
or collaboration connection follows the corresponding unshare/leave/disconnect
path. Owned fields are then destroyed before the last Host clone is dropped.
The GPUI on-release hook can invoke `release` earlier; final Drop will not send
those side effects a second time.

`Models` is a real Arc around mutex-protected model state. The first retain guard
captures buffers/worktrees; subsequent guards increment the count, and newly
registered models are retained while the count is positive. The last guard clears
both collections. A `RemotelyCreatedModelGuard` contains only Weak, so a guard
outliving Project cannot keep all its models alive and does not release them twice.

### Async continuation boundaries

The portable API expresses sibling awaits as dependency calls that settle before
the next translated continuation. An application adapter supplies its executor and
native store context; the module does not pretend to provide GPUI's event loop.

Candidate search has an explicit scheduler callback:

```v
fn (host_id u64, task CandidateSearchTask) !u64
```

This consumes the concrete V continuation and returns one newly acquired native
task/cancellation lease. The executor must own the continuation until
`CandidateSearchTask.run()` finishes or cancellation has unblocked its channel
primitives. The handler registers that lease and returns its acknowledgement
without waiting for the whole search. It is the executor's responsibility to
cancel the registered task when the buffer store cancels the source search.

The V continuation owns its Host, search stream and project/buffer/client leases.
It filters private files before sharing, runs a separate V sender for adaptive
batches, flushes/closes the producer, joins the sender and only then sends Done.
`new_adaptive_batcher` transfers two distinct leases: `id` is the producer and `id2` the receiver. The sender owns the receiver, so a failed sender releases it independently and unblocks producer operations. `batcher_next` returns `present=false` at channel completion. `batcher_close` is
the external primitive corresponding to dropping the producer; it must unblock
pending reads on success and failure. The scheduler only schedules this body; it
does not implement project logic.

Buffer resynchronization owns a separate worker payload for every present buffer.
Workers serialize/split operations and await each chunk before sending the next
chunk for that buffer. Different buffers may progress concurrently. Invalid buffer
IDs become per-buffer errors, incomplete opens are still reissued, and every
worker finishes before the first error in source order is returned. Completion
results travel through an owning channel.

Prompt and show-document pending values own only Host, response channel and
immutable action/URI data. They do not retain Project while waiting for a UI
response. Buffer operation pumps preserve source batches of at most 128 messages
and flush buffered edits before language-server updates.

### Paths and downloads

Protocol paths use the strict `RelPath::from_unix_str` behavior. Repeated leading
`./` and trailing separators may be removed without normalizing internal
components. Interior empty, `.` or `..` components are rejected. The normalizing
constructor path is separate and follows the pinned path crate's component and
root rules, including Windows drive/UNC/verbatim prefixes. Root, component-prefix
and relative-path cases have a dedicated regression fixture.

Downloads are preregistered before their RPC to permit State to arrive before the
request completes. State supplies the authoritative file ID. Empty files are
written immediately. Chunks accumulate under the state mutex; completion extracts
bytes and destination, releases the lock, writes through the filesystem adapter,
and removes the completed entry even when the write fails. Unknown file IDs and
late duplicate chunks are ignored as in the source.

## Validation and compiler findings

Use the repository's pinned V compiler with the following flags:

```sh
TMPDIR="$PWD/build/tmp" "$V_COMPILER" -ownership -gc none -cc gcc \
  -cflags -pipe -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -no-skip-unused -shared \
  -o build/ranks_29_31_33/libprojectcore.so projectcore
V_COMPILER="$V_COMPILER" python3 scripts/check_project_core_ownership.py
```

The checker compiles negative programs using the actual public module types and
requires an ownership diagnostic at the designated line. Positive fixtures check
real Arc/Weak release counts, final Host closure, retained-model guard destruction,
implicit Project Drop, interfaces, path and state behavior, downloads, owned search
scheduling and ordered concurrent synchronization. The main batch adds independent
debug-expression and path-component fixtures. Missing dependency adapters are
also required to return an error.

Two cleanup hazards observed in the pinned compiler were handled in the API and
implementation, without disabling ownership or modifying the compiler. Passing
an owned request by address through a function pointer promoted it to an escaping
allocation and omitted its cleanup; the adapter now consumes the request by value.
Calling `drop_owned` on a borrowed Project field cloned the field before dropping
the clone; Project Drop instead resets its owning fields destructively. A third
code-generation limitation affected arrays of owned thread results; synchronization
uses an owning result channel while retaining per-buffer concurrency and ordering.
Borrowed service iteration also uses indexed references to avoid loop-item promotion, and batcher/worker leases have explicit idempotent cleanup at continuation boundaries. The runtime final-owner assertions are part of the regression coverage.

Regenerate traceability from the pinned source with:

```sh
python3 scripts/record_project_core_translation.py /path/to/crates/project/src/project.rs
```

The script validates source/Cargo provenance, records every production method and
site, distinguishes test-only exclusions, and inserts adapted comments beside V
implementations while preserving all original comment text in its ledger.
