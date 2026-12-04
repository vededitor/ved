# Copilot language-model adapter (rank 167)

Source: `crates/copilot_chat/src/model.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. All **15 production functions**
and **14 production comment lines** are represented in
`copilotmodel_translation.json` and `copilotmodel/source_comments.v`. The
upstream inline test module is outside the translation scope.

## Implemented behavior

The port builds model descriptions, effort-level labels/defaults, capability
flags, tool-choice support, request/token pricing and token limits. It retains
the Anthropic Messages → Responses → Chat Completions protocol preference,
intent-to-location mapping, user-initiated classification and thinking-budget
clamping. Anthropic configuration preserves adaptive/summarized thinking,
proxy-specific tool settings, absent temperature and the interleaved-thinking
beta header.

Request conversion retains adjacent-role merging for Chat Completions,
tool-result ordering, vision fallbacks, text/thinking handling, tool schemas,
custom-tool rejection, raw Responses tool arguments, reasoning replay, detailed
reasoning summaries and the encrypted-reasoning include option. An existing
reasoning ID replaces its earlier input and returns immediately, as in the
pinned source; summaries are omitted from replayed reasoning items.

The two stream mappers preserve incremental tool argument accumulation,
repaired partial JSON, final parse errors, Gemini reasoning metadata, usage,
stop reasons and provider errors. The Responses mapper retains reasoning
items, replaces updated items with the same ID and avoids a duplicate tool-use
stop at completion. Mutable append helpers make the output-array borrow explicit
while each public mapper returns one owned array.

## Ownership and native boundaries

Requests, event batches, parsed JSON wrappers and streams own their data.
Shared Copilot/app handles use `sync.arc.Arc`, including real reference-counted
clones at asynchronous boundaries. A stream owns its native source and its
rate-limit permit; both use `Drop` callbacks. `CompletionPoll.pending` is distinct
from EOF so a native scheduler can resume the stream without losing its state.
The Responses mapper is constructed before the background-executor adapter is
called, retaining the source's scheduling boundary.

`Host` explicitly represents the imported GPUI, Copilot HTTP, Anthropic mapper,
rate limiter, background executor, JSON and language-model utility operations.
Its defaults return dependency errors or panic until connected. Missing code is
restricted to those dependencies; all source-local branching, accumulation,
normalization and mapping is implemented in V. Capabilities and image data in
the sibling-domain DTOs are supplied by the corresponding native adapters;
image URLs contain the result of the source image's base64-URL conversion. The
module does not provide network credentials, a native event loop or live
Copilot service access.

## Validation

Validated with **unmodified V 0.5.2**, source revision
`94e0969dbedad6922644123ceaf18ee55919e719`, through its ownership-enabled compiler.
Production compilation passes with:

```text
-ownership -nocache -W -gc none -enable-globals -cc gcc
-no-parallel -no-skip-unused -shared
```

All eight focused behavior tests pass under AddressSanitizer with leak detection
disabled. They cover budget/capability mapping, merged chat requests, Responses
conversion, streamed tool/reasoning accumulation, stop/error handling, reasoning
metadata deduplication and replay, and native-owner cleanup. The lifetime test
checks that shared handles remain alive while the stream runs and that the
native stream and rate-limit permit release exactly once at scope exit.
