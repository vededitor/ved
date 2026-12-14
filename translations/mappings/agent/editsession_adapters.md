# Edit session ownership and native adapters

`editsession` translates all 28 production functions and 50 source comment tokens
from `crates/agent/src/tools/edit_session.rs` at Rust revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The source map includes the complete
1–1301 line inventory; the final `cfg(test)` helper is excluded from the production
function count. The source-comment archive preserves every original token.

The existing `streamingeditparser`, `streamingfuzzymatcher`, and `streamingdiff`
ports provide actual incremental parsing, matching, and edit generation. The
small adjacent reindent dependency is implemented locally, including separate
first/rest-line deltas, blank-line handling, incomplete indentation, and final
flush. It is supporting code, not an additional completed primary source file.

## Missing native module contracts

`Host` is the typed boundary for GPUI, project/worktree/filesystem services,
language buffers, formatting/saving, ACP tool events, action logging, settings,
and background diff computation. These methods are required integration
placeholders. The production module has no fake native success path. A binding
must implement the complete interface; tests provide an in-memory binding.

`Host.begin` takes ownership of a typed `NativeRequest` and returns an Arc-owned
native task lease. Its final release must cancel native work and destroy its
request captures. `poll` borrows that lease and returns pending, an owned typed
response, or an error. The V state machines retain all context, buffers, snapshots,
event streams, and requests across pending boundaries. Completion, cancellation,
and errors release the appropriate request owners. The finalizer guard must run
the source's weak-diff finalization callback on release. The host's event stream
retains a strong diff owner while displaying it.

Native snapshots own immutable UTF-8 text and a version. The native buffer adapter
must resolve the supplied before/after-biased anchors against that snapshot's
version, preserving CRDT identity across streamed edits. All offsets passed by
this port are UTF-8 byte offsets. `begin_effect` returns a guard that keeps the
transaction, agent-tagged edit completion, and action-log update inside the same
effect cycle. `parent_path` and `file_name` follow the requested platform's Rust
path semantics; `native_path_style` is the local Rust `PathBuf` style, independently of a remote project's style. Global skill files use their own host's path style.
The global resolver enforces its imported skill allowlist before returning a
path. Unified diff generation remains the imported language-module operation.

`subscribe_clean` takes the sole owned `CleanSender`, retains it for the buffer
subscription, and forwards native events to `CleanSender.handle_event`. The V
callback filters saved/reloaded/dirty-changed events, checks that the buffer is
clean, and sends once. Dropping the sender also completes `CleanSignal`, matching
the ignored cancellation result of the source's oneshot receiver. The host must
drop the sender when its subscription or callback is destroyed. Dirty resolution
checks the receiver before polling the prompt, preserving `select_biased!`
priority. The native
permission prompt supplies save/discard/keep decisions; the V module preserves
manual-save overwrite cancellation, prompt content, permission resolution,
and save/reload error context. Tests do not execute user prompts or disk writes.

## Ownership representation

Shared Rust context, entities, snapshots, and task captures use `sync.arc.Arc`
and the existing `lsplogstore.Entity`/`WeakEntity` native leases. Cloning is
explicit, mutable session/pipeline/task access is exclusive, and borrowed text
does not outlive its owner. Owned futures and parser/diff state are consumed by
their result-taking functions. Optional native owners use zero-or-one arrays,
which are emptied in place before aggregate destruction. The completed session
variant requires exactly one array element; the failed variant permits zero or
one. This preserves Rust's enum/Option semantics while avoiding current upstream
V cleanup gaps for moved fields in sum variants. Named consuming helpers release
temporaries upgraded from Weak and drained from sums. No compiler patch or
unsafe ownership bypass is used.

The tests cover validation before authorization, pending native work,
subscription/request cancellation, manual-resolution priority, saved timestamps,
format/save errors, UTF-8 character edits, exact/fuzzy indentation, streamed
replacement, output serialization/replay, and success/partial-failure results.
Native release counters and Weak expiry complement compiler rejection fixtures.
These checks establish the translated module behavior with a typed host; they do
not establish a running native editor or a complete filesystem integration.
