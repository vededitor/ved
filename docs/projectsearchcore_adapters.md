# Project search pipeline translation

Primary source: `crates/project/src/project_search.rs`, rank 295, pinned Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`. The mapping covers all 25
production functions and preserves all 57 source comment tokens, including the
adaptive batcher at the end of the source.

## Owning asynchronous continuations

Rust async bodies and owning closures become explicit V continuation structs.
`Search.into_handle` prepares a `SearchTrigger`. Consuming `results` or
`matching_buffers` closes the unused receiver and transfers the trigger into
the native `Executor`. One-element owning slots implement the consuming field
transfers with `pop`, avoiding cleanup of a payload after its ownership moved
out of a heap-promoted aggregate.

`SearchRun.poll` drives the model-side stages. `Executor.start_worker` consumes
each worker into a native background task, allowing parallel file I/O and
query evaluation without blocking GPUI's main thread. The run owns and joins
those task handles. There are `max(num_cpus - 1, 1)` workers; zero CPUs remains
an assertion failure. Native model operations in `ProjectServices` execute on
the owning GPUI thread. No source-local search decisions are delegated to the
executor.

The local pipeline retains separately ordered candidate, buffer-open and
range-report stages. Every outstanding open future is polled while completed
buffers are emitted in insertion order. Workers prefer full searches, then
disk confirmation, then path filtering. The full-search and disk-confirmation
queues have capacity 64; remote buffer futures use a capacity-24 queue.
Pending sends retain their payload until the receiving stage has capacity.
Workers release their individual next-stage sender when upstream closes,
allowing other workers' in-flight requests to finish.

Channels use real `Arc` ownership, independent endpoint counts and
mutex-protected FIFO storage. Cloned receivers share consumption of the same
queue. Matching-buffer mode omits the snapshot consumer so the caller retains
every matching-buffer delivery. One-shot queues have one sender; dropping an
unmatched candidate cancels its ordered slot. Explicit generic cleanup destroys
completed payloads and releases the associated native/channel leases.
Concrete `PathMatchWait`, `BufferMatchWait` and `BufferOpenWait` payloads retain
the complete owning receiver or future while it waits in an ordered queue.
The remote continuation has an explicit complete destructor, including both
bounded-queue endpoints, so cancellation instantiates and executes every
required generic endpoint destructor with the current upstream compiler.

The task driver supplies an owning `Waker`. Channel pending operations register
notifications atomically with their readiness checks. Callbacks execute outside
the queue lock, and queue registrations hold weak wake references to avoid
task/queue ownership cycles. Imported futures receive the same explicit waker.
Continuations self-wake after internal transitions that leave immediate work,
and suspend when their remaining work is waiting on registered native futures
or channel operations.

## Imported model, query and file boundaries

`Model`, `Buffer`, `Worktree`, `Rope`, `BufferSnapshot`, `FileSystem`,
`PathHandle` and `RemoteClient` own native resources through `Arc`. IDs are copyable routing
data; they do not substitute for native owners. `NativeResource`,
`SnapshotBackend`, `QueryBackend`, `FsBackend`, `ReadSeek`, `FileContent`,
`WorktreeSettings`, `NativePath`, `NativeAnchor`, `EncodingIdentity`, `Logger`
and `ProjectServices` are required typed interfaces
for missing modules. Their concrete native payloads can implement `Drop`.

`ProjectServices` reads loaded-buffer metadata, supplies native worktree
snapshots/settings and scan barriers, opens buffers, takes buffer snapshots,
registers remote result streams and retains remotely created models.
`QueryBackend` supplies the sibling query implementation: pattern matching,
glob partitioning, text detection and full search. Returned jobs must own their
compiled query and snapshot resources. Glob partitioning corresponds to the
imported `wax::Glob` operation; ancestor/descendant traversal and exclusion
pruning remain local V logic.

Absolute worktree paths and glob prefixes retain native path objects through
`PathHandle`. The required native operations perform platform path joins,
ordering, prefix comparisons, relative-path validation and relative-path
push/pop. This preserves non-UTF8 paths, Windows prefix/verbatim rules and Unix
backslashes without reconstructing native paths from display text. Anchor
results carry the complete native CRDT anchor value, and encoding choices carry
the actual static encoding identity. Their clone operations preserve those
native values; numeric positions and encoding labels do not replace them.

`ReadFile` moves into each detection/encoding future and returns with its
result, preserving exclusive ownership across asynchronous I/O. Returned files
use one-element owning slots; a successful transfer consumes the slot with
`pop`, while all remaining result fields and completed files are explicitly
destroyed. A background
worker reads up to 8 KiB, analyzes the imported `FILE_ANALYSIS_BYTES` prefix,
skips binary content, validates complete or incomplete trailing UTF-8, and
retries invalid-data errors through decoded input, including errors whose
display message is empty. It rewinds before decoding
and again after inferred encoding. Disk matches deliberately send the default
position hint. Full snapshot searches apply line/byte offsets and construct
before/after anchors locally.

`Future[T].cancel` releases pending native work and is idempotent after
completion. `Job[T]` owns, cancels and destroys that future. A remote search
owns both its models-retention guard and a cancellation guard. Success releases
models and disarms cancellation; failure or early destruction sends the source
cancellation message through the owning client.

## Preserved boundary behavior

Unnamed and entryless buffers reduce the candidate limit with saturating
subtraction. Entryless file buffers merge into opened-buffer order. Loaded
buffer searches filter deleted/excluded/ignored files, sort native path keys,
and deduplicate adjacent entity IDs. Scan waits emit waiting/searching states;
included ignored directories are refreshed before the final snapshot is read.

The source's limit boundaries remain exact: candidate forwarding checks its
limit after the send (including a zero limit), and range reporting checks
strict `>` thresholds before adding the next buffer and range counts.

The generic `AdaptiveBatcher` returns a lifetime-bound borrowing push
continuation and an owning flush continuation. The native `BatchExecutor`
starts its task at high priority, and `TimerFactory` receives the same explicit
priority for flush timers. `BatchTask.poll` retains biased item-before-flush
selection, logarithmic 20–300 ms delays, final emission on item-channel closure
and draining on a terminating flush. Consuming `flush` retains the batch task
until the returned `BatchFlush` completes. The timer adapter supplies native
elapsed time; tests use a controlled clock.

These boundaries compile without the unported native crates. A real project
search requires their native implementations; focused tests supply deterministic
model, query, filesystem, future, logger and clock adapters.
