# ACP log viewer adapters and ownership

Rank 444 translates all 30 production functions and both source comment tokens
from `crates/acp_tools/src/acp_tools.rs` at revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Actual shared state and native lifetimes

`AcpTools` owns a real `Arc[Core]`. The core contains shared viewer state, including
project/focus handles, watched connections, messages, Markdown handles, selected
connection and subscriptions. Toolbar ownership and public `ConnectionView` read
handles retain this same core. They keep the actual state alive after another
tools handle is dropped. Read-view accessors return cloned values and look up the
agent again under the lock; a removed agent yields `none`. Mutable selection
helpers return an index used only inside the exclusive state lock, with no raw
reference escaping a resizable collection.

Workspace/store observers, stream callbacks and UI callbacks use `Weak[Core]`.
Native entity identities use independently counted Arcs and a final release hook.
Connection sharing adapts Rust's UI-thread Rc to Arc, and `arc.ptr_eq` preserves
allocation identity: replacing a connection with a different allocation having
the same agent or native ID still cancels the old watcher and starts a new one.
Unique task/subscription leases release their native operation on Drop. A stream
task explicitly cancels its lease before releasing its captured receiver. Core
Drop clears owned shared-state fields, subscriptions and tasks, then releases
project, focus and workspace handles.

`Host.start_debug_stream` starts the missing native receive loop. The local
`stream_receive` function performs one receive result: a closed/failed receiver
ends the loop; a failed weak view update is logged and permits another receive,
matching the source. The scheduler must honor lease cancellation and GPUI's
non-reentrant callback model. Host operations called with a core lock held must
schedule callbacks after the current update, not re-enter that core synchronously.

## Connection and message algorithms

The translation handles workspace registration, opening a focused ACP item,
store equality/replacement, and workspace-driven store changes. Refresh retains
only watchers whose agent and connection allocation both remain active, skips
unchanged subscriptions and connections without a debug stream, replays backlog
messages through the same correlation logic, and starts a bottom-aligned list
with 2048-pixel overdraw. The keyed watcher collection uses an owning array with
lookup by agent ID. Its fallback chooses the first available watcher; the source
HashMap also leaves that fallback order unspecified. The visible connection menu
is explicitly sorted in both implementations.

Refresh keeps a selected agent if it is watched or its store status is anything
other than Disconnected, so connecting agents remain selected. It clears expansion
state and notifies even when connections are unchanged. Selecting an unchanged
agent returns without notifying. Restart resolves the current workspace's AgentPanel
services, constructs that agent's server from its filesystem and thread store,
and restarts through the current connection store.

Incoming and outgoing request-method maps remain separate. A response consumes
the corresponding request from the opposite direction. Missing IDs receive the
source's `[unrecognized response]` label. Numeric and string IDs have distinct
keys. Numeric IDs use canonical decimal text supplied by the protocol decoder,
preserving the decoder's entire integer range without a floating-point conversion;
they still serialize as JSON numbers. Requests/responses arriving on the stderr
direction are ignored; notifications and stderr content retain their source
behavior. Every appended message splices exactly one row at the previous length.

Clearing affects only the selected watched connection, resets its native list,
clears both correlation maps and expansion state, and notifies. A missing selected
watcher leaves expansion state unchanged. Expanding a valid message regenerates
its Markdown and reveals its row; collapsing only removes the expanded index.

## JSON, Markdown and UI boundaries

`JsonValue`, `Params`, `ProtocolError` and `DebugMessage` are typed adapters for
missing protocol/serde types. `Params` represents success-with-value,
success-without-value, or protocol error. Native request/notification inputs must
use one of the success states, as guaranteed by the Rust protocol variants.
`Host.serialize_json` supplies serde-compatible compact/pretty encoding and
`Host.error_json` supplies protocol-error conversion. These are external codec
services, not replacements for the source's export algorithm.

The local export code creates every `_direction`, `_type`, `id`, `method` and
`params` field, uses JSON null for absent IDs/params, skips errors whose JSON
conversion fails, and returns `none` if pretty serialization fails. Collapsed
Markdown adds spaces after `{`, `:`, and `,`, and before `}` for **every character**,
including punctuation inside JSON strings, preserving the source's behavior.
Expanded Markdown uses pretty JSON. Both forms use a fenced `json` code block
and an empty JSON string on serialization failure. Error conversion is silent
for collapsed previews/export but logged during expansion.

Other Host methods supply native workspace/project/connection-store snapshots,
debug subscriptions, agent server construction, focus, list operations, Markdown
entities and current theme/font/syntax values. The native Markdown constructor
takes ownership of its language-registry handle. The native renderer consumes
`Node` trees and their retained entity handles and wires typed weak callbacks to
the translated action entry points.

The message nodes retain source IDs, hover group, spacing, buffer font, border,
hover opacity, direction icons/colors, method label, hover-only type chip and
request-ID chip. Markdown styling retains text/syntax/selection colors, horizontal
scrolling, buffer font at 80% of editor text size, an expanded-only hover copy
button, hidden wrap button and no code-block border. The main view preserves the
subtle connection selector, restart/copy/clear tooltips and enabled states, the
empty/reconnecting labels, automatic list sizing and vertical scrollbar. Toolbar
rendering stays empty and location stays Hidden; changing to an ACP item retains
its core and notifies even when it was already selected.

## Verification

Ten behavior groups cover registration and store observers, allocation-identity
replacement/cancellation, unsupported streams, pending-agent selection, request
correlation in both directions with overlapping numeric/string IDs, export/error
conversion, Unicode and punctuation formatting, expansion/rendering, clearing,
current-store restart, list/empty-state rendering and toolbar/read-view lifetimes.
Lifetime checks confirm that the last core owner releases project, task, receiver
and subscription owners. A retained read view also safely reports a removed agent.

An imported positive fixture exercises connection Arc cloning, nested JSON value
cloning and full-width numeric ID text. A negative fixture rejects reuse after a
connection owner moves. The full batch gate runs production, normal behavior,
imported ownership fixtures and ASAN/UBSAN with the current unmodified upstream V
compiler in `-ownership` mode. Its sanitizer environment uses
`ASAN_OPTIONS=detect_leaks=0`; the targeted reference-count and weak-expiration
checks verify native-owner release separately.
