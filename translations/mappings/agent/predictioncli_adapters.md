# Prediction CLI ownership translation

Source: `crates/edit_prediction_cli/src/main.rs`, rank 202 in `top400.txt`, at
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.
The production ranges are lines 1–622 and 647–1704. The inline Rust test module
is excluded; the production code following it is included. All 24 production
functions and 65 source comment tokens have an explicit translation ledger.

## Local implementation

The port implements command formatting; provider defaults, aliases, parsing,
formatting and string serialization; context defaults and context-source
selection; in-place output selection; exact and approximate deduplication;
union-find with path halving; greedy maximum-minimum diversity; token shingles;
input categorization and ordering; file-first offsets and limits; remote fetch
ordering; name/repository filtering; resume validation and output rewriting;
chunk sizing; early-command dispatch; application and worker task bodies;
writer-channel handling; per-example error policy; project cleanup; batch
synchronization, waiting and reprocessing; report selection; and final atomic
rename decisions. These are V implementations, not native callbacks.

`source_comments.v` preserves source documentation and logic comments with their
original line numbers. `help.v` retains the complete input help text.

## Ownership and native integration

| Rust concept | V representation |
| --- | --- |
| Unique file, HTTP, progress, project and task resources | `Resource implements Owned, Drop`; the nonzero token is released exactly once |
| `Arc` service/entity handles | `Object` and `Host` contain actual `sync.arc.Arc` owners; `clone` increments the real strong count |
| Borrowed resource/backend access | Apostrophe lifetime methods bind `Object.resource`, `Host.formats`, and `Host.constants` to their owners |
| Owned closure/future captures | `TaskJob implements Owned, Drop`; executor submission consumes the job and its host/config/entity captures |
| Shared immutable arguments | `RunOwner` owns an `Arc[RunData]`; a job cannot outlive its captured configuration |
| `Mutex<VecDeque<...>>` and finished examples | `QueueOwner` owns an `Arc[QueueData]` containing an initialized mutex; locks never cross imported callbacks |
| `Option<String>` and other optional owning payloads | Zero/one arrays retain ownership without copying a raw handle or optional string |
| Imported `Example` state | Owned `Object` handles retain the imported state; `state_project` returns the project's own shared handle |
| Native replies | `Reply.drop` releases actual owned fields and is idempotent |

`HostApi` is the compileable boundary for missing sibling modules, external
crates, and platform services. Its defaults return a named error or panic when
an essential adapter has not been installed. They do not silently fabricate a
successful network request, file write, model response, or project operation.

`FormatApi` supplies the imported `ZetaFormat` enum's default, parser, display,
debug spelling, choices and iteration. Provider and teacher-backend parsing
remain local. The clap adapter must preserve defaults, required arguments,
help text, value-enum validation and the imported argument JSON payloads.
`Constants` supplies the imported paths and token-budget constants.

Code deduplication uses `predictionworddiff.tokenize` locally.

The native `call` operations are individual imported operations: filesystem
open/read/write/flush/rename; stdout/stderr/logging; HTTP/application/service
construction; progress calls; timestamp fetch functions; FxHasher and
ExampleSpec hashing; gaoya minhash primitives;
Example serialization and filename/markdown conversion; provider batch calls;
and individual imported command/report routines. A request carries typed
payloads and borrowed access lasts only for that call. Its operation, process
operation, batch kind, flags, limits and command payload are selected in V.
Asynchronous adapters must retain any arguments they need after returning by
making an explicit clone; they may not retain a borrowed request pointer.

`spawn` consumes a `TaskJob` and returns a task handle. A native executor must
own that job until completion or cancellation, call `run` at most once, and
release its captures on both paths. `join` awaits completion; `detach` transfers
execution responsibility to the executor. `run_application` consumes the
application closure. Imported awaited calls run on the platform's compatible
executor/fiber boundary. No Tokio, GPUI, networking, Snowflake, or model-service
implementation is claimed by the in-process fixtures.

The writer task owns its file and receiver. Each worker owns the application
state and a sender clone; the native unbounded channel closes when its sender
owners are released. The detached-writer scheduling matches the source; the
port does not add a new final join that the Rust file does not contain.

`main_with_host` applies the source's fatal-error panic path and returns the
process exit status for the executable adapter. `run_cli` exposes that status
and recoverable setup result for embedding. Native backend failures are never
reported as a successful completed batch.

The native filesystem path and serialization adapters preserve the imported
ExampleSpec fields in `source_json`; these fields participate in the imported
hash and serialization, rather than being reconstructed from the small set of
fields accessed by this source file.

## Validation scope

The behavior fixture uses allocated native tokens with exact acquisition and
release counts, actual Arc counts, and an injected scheduler. It exercises
provider aliases/round trips; command formatting/defaults; Unicode whitespace
and token windows; union-find/diversity; chunk boundaries; all six fetch kinds,
their ordering and shared offset/limit; file-limit and in-place short circuits;
QA and repair resume rules; output modes; early commands and failures; worker,
writer, batch-wait and rename behavior; evaluation/error policy; project
cleanup; and cancellation of an unrun task with retained captures.

The module is checked with the latest unmodified upstream ownership compiler,
including a full `-no-skip-unused -shared` build, normal execution, and ASan/UBSan
execution. Exact commands, compiler revision, coverage and source hashes are
recorded in `docs/predictioncli_translation.json`. Sanitizer leak detection is
disabled for the standard library under `-gc none`; native-resource leak checks
are independent explicit assertions.
