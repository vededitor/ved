# Write-file evaluation translation

The pinned source is `crates/agent/src/tools/evals/write_file.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. All 12 production functions are mapped in
`writefileeval_translation.json`. The two standalone Rust evaluation tests are
excluded by the common inventory rules; ten local behavior groups exercise
the translated production logic. There are no original production comment tokens.

## Implemented local behavior

The module preserves initialization order and save settings, starts every
provider authentication before waiting for any, ignores the initial collection's
authentication results, and authenticates the selected provider again with error
propagation. The default model remains `anthropic/claude-sonnet-4-6-latest`.
Missing providers and models retain the original panic behavior. Native setup
and invalid selected-model errors are explicit V results rather than Rust unwraps.

Evaluation requires a conversation and marks its last message cacheable. It
optionally installs the input file, builds the complete system-prompt context,
prepends the cacheable system message, retains all built-in tools, enables thinking,
and clones the request for each retry. Thread configuration owns its project,
model and context registry; the write tool owns its project, action log and
language registry and retains only a weak reference to the thread.

The stream is read one event at a time. The first complete `write_file` event is
parsed immediately, and all remaining input is dropped without reading it.
Required `path` and `content` JSON fields are decoded as strings in strict mode.
Invalid input ends the stream immediately. Other tools, incomplete calls and unrelated events are ignored.
Text buffering tests the existing byte length before adding a whole chunk, so
the last included chunk may exceed 2,000 bytes, as in Rust. Stop reasons and
write-file parse errors are retained for exhaustion diagnostics. Diagnostics
trim Unicode whitespace at both ends and omit whitespace-only text. Stream-start
and per-event transport errors retain their completion-error context.

Retries stop after at most 20 requests. Only failures are classified. The final
attempt is returned directly without retry classification, logging or delay.
The harness checks transport errors, unsuccessful edit outputs, path mismatch,
and content mismatch before producing the displayable successful result.

## Explicit missing integrations

`Runtime` is a typed native interface, with no permissive default implementation.
The module compiles independently, but executing a real evaluation requires a
host implementation of the following external operations:

- GPUI executor parking, global filesystem installation, test settings, Tokio,
  HTTP/client/user-store initialization, token refresh listener, and model registry.
- Fake filesystem insertion, project construction, provider enumeration,
  authentication tasks and native language-model streams.
- Built-in tool definitions, system prompt rendering, local date and platform/shell
  detection, language/context registries, thread/action-log creation, and write-tool execution.
- The existing shared rate-limit classifier, async timer, retry logging, and
  GPUI evaluation result reporting.

Each initialization step is explicit, and its inputs include the actual save
settings and `agent tests` HTTP user agent. An adapter must implement those
named operations; returning synthetic success would not provide this integration.
`PromptEnvironment` must provide the local `YYYY-MM-DD` date and the same
platform flags and default-shell selection as the Rust host. Stop events carry
the upstream stop reason's debug text. Requests contain the fields this source
sets explicitly; the host adds the language-model request's remaining defaults.

V calls are synchronous continuation boundaries. The native adapter must await
the corresponding GPUI/authentication/stream/timer operation before returning.
All authentication tasks are started before local waits begin, preserving their
concurrent start. `run_eval` requires a host already running in its GPUI test
context; `complete_eval` supplies the missing `run_gpui_eval` reporter and maps
the normalized passed/failed result into its native output format.

The path adapter implements POSIX paths. A Windows host must supply its native
path parsing conventions before using this module for Windows-specific input.
Diagnostics use Rust-style quoted strings for ordinary text and ASCII controls;
uncommon Unicode non-printing characters may use V's printable form instead of
Rust's version-specific Unicode debug-escape tables. JSON serialization uses
`json2` instead of unavailable serde, retaining the input values and a formatted
`raw_input` representation.

## Ownership

`EvalInput`, messages, requests, JSON input and results are owning values.
Borrowed Rust receivers use `&WriteToolTest` and output formatting borrows its
receiver. The retry request object has an explicit lifetime for its borrowed test
and owns its request snapshot. The host is borrowed mutably for the duration of
each native operation. No unchecked reference into local owned data is returned.

Real `sync.arc.Arc` and `Weak` model native shared/weak ownership. A `NativeHandle`
must be constructed with a release callback and destroys exactly one host handle;
it contains only scalar/function-pointer fields. The resource wrappers retain
their owning fields in V, rather than relying on an identity number as a fake
reference count. The stream owner destroys its dynamic stream and all captures
on every exit. Explicit deferred destruction is used in borrowed method bodies
where the current compiler otherwise omits local cleanup. Test stream callbacks
also explicitly destroy their consumed native owners. The output retains an
owned input snapshot before temporary tool data is destroyed.

Behavior tests verify native and stream weak-reference expiration after normal
completion, early stream return, stream failure and tool failure. Imported
positive and moved-input rejection fixtures supplement the behavior tests.
The compiler remains unmodified; compiler identity and sanitizer results are
recorded in the translation map.
