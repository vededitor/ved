# LM Studio provider translation (rank 310)

The primary source is `crates/language_models/src/provider/lmstudio.rs` at
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob
`71a81d14b2b2814d355b6fc07e2201b638944d61`. All 36 production functions and
15 production comment tokens are mapped. The inline tests beginning at line
939 are excluded. Source comments remain verbatim in `source_comments.v`.

## Implemented behavior

Discovery snapshots the URL, optional API key and custom headers, filters
embedding models, prefers loaded context length over maximum context length
and the sibling model's 2048-token default, derives tool/image support, sorts
model identifiers, updates the entity and notifies observers. Settings entries
replace discovered models with the same ID. Both default-model methods return
None to avoid implicitly loading an expensive local model. Model metadata
retains the conservative defaults from `LanguageModel::new`.

The V task state machines preserve source sequencing. Jobs snapshot inputs
before returning and start network I/O on their first poll. Replacing the
stored task cancels the previous job. Disabling AI clears that owner and
returns a ready success. The local one-shot channel preserves cancellation's
success fallback and logs an unsuccessful send when its receiver has gone.
Fetch errors record their full causal-chain message; success clears that
error. Background jobs capture weak entities and cannot keep provider state
alive. Authentication starts key loading before its authenticated early
return, awaits it when necessary, and classifies connection-refused causes
from the subsequent fetch. Setting a key starts storage, restarts discovery
immediately and returns the storage task. The observer handles settings and
AI-disable changes independently, including two restarts when both change.

Request conversion consumes the source request and retains custom-tool error
precedence, role grouping, Plain/Multipart transitions, ignored reasoning
content, images, tool calls and multimodal results. Content following an
assistant message without content creates a new message. Limits are checked
against i32 and default to -1. Stop sequences are present even when empty;
temperature is omitted unless supplied. Tool-call JSON is normalized through
the precision-preserving OpenAI JSON adapter. Function-tool envelopes, optional
fields and tool-choice mapping retain their wire representations.

Completion validates model availability before obtaining a limiter handle,
then converts the request and snapshots settings. Starting the owning task
acquires a permit, opens the imported stream and applies the imported event
mapper. Stream exhaustion and cancellation release the native reader and
permit. The stream retains its limiter owner until it is dropped.

The complete configuration UI is a typed `UiNode` tree with exact control
IDs, text, links, sizes, colors, spacing, button styles, tooltips and explicit
start/end icon slots. Editor entities are shared owners. View callbacks use
weak entities; URL callbacks retain their service owner. Native rendering
mounts the tree and dispatches click/Confirm bindings while respecting disabled
controls. Save/reset/retry callbacks retain trimming, early returns, editor
clearing, deferred key writes, key reset before URL writes, parent-creation
rules, model clearing, and notification order.

## Required sibling adapters

`Services` provides the missing credentials/HTTP integration, GPUI executor
and observers, settings-file updates, URL opening, rate limiters and imported
event mapper. These are required typed methods with no successful defaults.
Source-local branches and orchestration execute in V.

`KeyBackend` represents the imported mutable `ApiKeyState`, not a copied key
string. Its real owning Arc retains background loads after their result task
is dropped. Its methods must preserve the pinned sibling's environment-key
precedence, URL identity and mismatch logging, disabled credential-read gate,
shared loading, deferred storage effects, state notifications and cancellation.
The initial adapter receives a weak provider entity. Dropping the final native
key-state owner releases retained loading work.

`ModelsFuture`, `KeyFuture`, `ScheduledTask`, `Subscription`, `ResponseStream`
and `EventStream` own native resources and expose Drop. The scheduler owns
supplied jobs, drives poll on the correct executor, and destroys jobs on
completion or cancellation. Completed handles may remain in provider state,
but their jobs must already have been destroyed. Detached jobs are removed
after completion. Futures must retain their callback contexts until dropped.

`begin_get_models` implements pinned `lmstudio::get_models` with timeout None;
`open_stream` implements the sibling's HTTP, JSON and SSE behavior;
`map_chat_completion_stream` implements
`ChatCompletionEventMapper::new().map_stream(...)`. All request, model-entry
and stream contracts are concrete typed data. Shared request types reuse
`googlecompletion`; their foreign JSON values represent valid owned serde
values and their image payloads are PNG base64. Multipart content reuses the
identical `openaiclient` behavior. No network or credential implementation is
silently substituted.

## Ownership and validation

The shared cell owns a native rwlock within `sync.arc.Arc`. Live guards retain
the owner and expose apostrophe-lifetime borrowed projections. Weak handles
upgrade to independent strong owners. Requests, jobs, channel endpoints,
native task handles, callbacks and streams move under `-ownership`. The
catalog is an independent snapshot; the current checker requires an explicit
clone when returning its mutable map.

Validation uses unmodified upstream V 0.5.2 `03b6396`, revision
`03b6396996becea6f8a2d9fbce698aa978dcd54c`, explicitly built `v_ownership`,
`-ownership`, `-nocache`, `-gc none`, GCC, `-no-parallel`, `-W` and
`-no-skip-unused`. The source map references the final batch report for exact
behavior groups, full-declaration builds, ownership controls and ASan/UBSan
results. No compiler source changes or ownership-checking exemptions are used.
