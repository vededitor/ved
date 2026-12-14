# Google language-model provider

Source: `crates/language_models/src/provider/google.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb` (top800 rank 604), GPL-3.0-or-later.
All 27 production functions and callback bodies in lines 1–453 are translated.
The 13 original production comment tokens are inventoried and retained; logic
comments are also colocated with the corresponding declarations and algorithms.

## Behavior

`State` retains ApiKeyState, HTTP and credential owners and the fetched catalog.
Authentication and key storage wait for the imported credential operation before
scheduling catalog fetches. Replacing or clearing a key clears the old catalog
immediately. Header or URL changes cancel the old fetch, clear the old catalog,
and detach an authentication task. An unchanged settings notification still
calls the imported URL-change handler and notifies observers. A fetch without a
key only cancels its predecessor; it does not itself clear the existing catalog.
Failed catalog operations are logged without replacing models.

Catalog merge semantics use settings order for replacement and expose models in
ascending identifier order. Default and fast defaults choose the lexicographic
maximum `-flash-lite` identifier, falling back to `-flash`. Settings entries
replace the complete fetched entry, including clearing its output limit and
thinking-effort list. Display-name `Some("")` stays empty. The provider identity
is `google` / `Google AI` and all capability/default-effort metadata is retained.

Completion configuration is resolved for each request. Long-decode models use
the full context window as the default output budget and clamp explicit budgets
to it. Other models only clamp an explicitly supplied output budget. Unsupported
inherited effort values are removed before the actual `googlecompletion`
conversion. Credentials, URL and headers are captured before polling. The
per-model limiter permit spans both request setup and the returned stream.
The Google event mapping boundary is called directly, as in the source.

The separate provider-local `ModelMode` tagged enum supports `default` and
`thinking` with optional u32 budgets. Decoding rejects duplicate top-level `type` fields
and duplicate `budget_tokens` fields in thinking mode, including escaped key
spellings. Default mode ignores budgets. Nested keys and unknown fields do
not participate in these checks. The settings-defined model contract uses
the existing `googleaiclient.GoogleModelMode`, matching the Rust imported type.

## Ownership and external adapters

`StateHandle` and `WeakState` use actual `sync.arc.Arc` and `Weak`. A named
`StateGuard` borrow and atomic exclusive-access guard represent a GPUI state
update. Shared state is not artificially kept alive by tasks or observers.
`ScheduledTask` sets an atomic cancellation flag and releases its native task
handle on replacement or destruction. Async operations are explicit polling
state machines; they retain owned request/context values until completion or
cancellation and transfer stream/permit owners without copying native handles.

The existing `googlecompletion.LanguageModelRequest` has immutable fields and
belongs to the excluded first 400 source files. It is left unchanged. Adjusting
its output/effort settings reconstructs an independent request by deep-cloning
retained arrays, strings and nested owners through a borrowed helper, then
releasing the consumed original. This adds an integration-boundary copy while
preserving all Rust values and avoiding the current V partial-field move cleanup
issue. Native sanitizer tests retain and inspect nested transcript data after
the original request has been released.

`Host` specifies only missing sibling/native operations: application settings,
ApiKeyState and credentials, GPUI task scheduling/observation, native HTTP,
ModelRateLimiters, and the imported Google event mapper. The production module
contains the state/observer/future algorithms. A host must retain scheduled
`FetchTask`, detached `KeyTask` and `SettingsObserver` values and drive their
poll/change methods. Native resources have destructor callbacks in actual Arcs.
No live API, environment-secret lookup, or credential store is accessed by tests.
Existing `googleaiclient` model capability helpers and `googlecompletion` request
conversion are called directly instead of being replaced with adapters.

## Verification

The focused batch10 gate audits exact source identities, functions and comments;
compiles and runs behavior tests with `-ownership -gc none`; checks a moved native
owner is rejected on its annotated line and an imported positive example works;
and repeats behavior/imported execution with AddressSanitizer and
UndefinedBehaviorSanitizer. Native tests allocate real C resources and require
their live-allocation count to return to zero after each provider scenario.
Coverage includes auth/catalog success and failure, cancellation, weak state,
settings order, defaults, token limits, inherited effort, delayed completion,
credential snapshots, and returned-stream permit lifetime.
