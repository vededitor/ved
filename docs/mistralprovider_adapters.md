# Mistral provider translation (rank 354)

Source: `crates/language_models/src/provider/mistral.rs`, pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The translation covers all 28
production functions and all 13 production comment tokens. The inline Rust
unit-test module is excluded from production scope.

## Local behavior

The port implements global provider reuse, settings updates and notifications,
model override precedence and sorted listing, model metadata, default model
selection, API-key settings, request conversion, streaming event mapping and
rate-permit ownership. Request conversion retains role restrictions, text
concatenation, multipart transitions, image/thinking capability gates,
assistant tool-call coalescing, tool-result placement, output-token limits,
thread affinity, tool-choice defaults and reasoning-effort omission rules.
The built-in model metadata and small wire helpers come from the same pinned
`crates/mistral/src/mistral.rs` sibling source.

The event mapper uses only the first response choice, preserves content/tool/
usage/stop order, accumulates indexed function fragments, ignores empty or
`"null"` IDs, emits partial calls after JSON repair, drains completed calls,
and emits structured parse failures. Like Rust's `flat_map`, a stream error
is an event and does not prevent subsequent source items; EOF does not invent
a stop event. Hash-map draining order is intentionally unspecified.

## Typed integration boundaries

`Services` is the missing GPUI, credentials, HTTP, limiter and executor contract.
It must own its native handles and implement initial/environment key loading,
credential persistence, URL-change handling, observer registration, notifications,
per-model limiter acquisition/release, HTTP streaming, argument-parser creation
and background scheduling. `open_stream` receives owned wire requests and affinity
plus borrowed URL, API key and custom-header snapshots. It is responsible for the
Mistral HTTP/SSE codec, which belongs to the imported sibling crate in Rust.

`ToolArgumentParser` is a required adapter for the imported
`language_model::util::{fix_streamed_json, parse_tool_arguments}` functions.
The exact parser remains an integration dependency; production has no permissive
or silent replacement. Behavior tests supply controlled parser responses to
verify when partial/final parsing is called and how its results are handled.
`googlecompletion` supplies the shared typed `language_model_core` request,
event, Arc-string and JSON contracts. Mistral does not invoke Google's protocol
conversion or event mapping.

`KeyTask.run()` and `CompletionTask.start()` are explicit executor entrypoints.
Tasks own their captured state and request snapshots. The host schedules these
entrypoints; `stream_in_background` must return an executor-backed `EventStream`
for live integration. Tests use synchronous fixtures without network access.
The settings observer receives a Weak provider; invoking `settings_changed`
performs the Rust observer closure and notifies after state update.

## Ownership

Requests, conversion results, tasks, mapper state and streams move by value.
Read-only helpers borrow with `&`; state uses a real Arc with a native RwMutex.
Read/write guards retain that Arc and expose references tied to the guard's
apostrophe lifetime. Unsafe mutable access is confined to an exclusive write
guard. Native locks are destroyed when their final owner is dropped.
The global slot stores zero or one Arc in a private array to avoid current V's
owning-Option cleanup issue; it remains logically optional. Mutable updates and
returned snapshots explicitly clone independent strings/arrays when needed.

A completion task retains the provider's limiter registry after the provider
and app disappear. Starting it acquires a permit before checking the captured
API key, matching the Rust limiter-wrapped future. A scoped transfer flag releases
the raw permit on every setup error. Successful setup moves the shared registry
and a Drop-owned permit into the returned stream; cancellation/drop releases the
permit exactly once. There are no fake Arc counters or garbage-collector-only
resource lifetimes.

## Validation

The unmodified upstream compiler is V 0.5.2 `929a437`, revision
`929a437f0278ec29a60348bfc04f629b09c28b30`, using explicit `v_ownership`.
Validation compiles every production declaration with
`-ownership -nocache -gc none -cc gcc -no-parallel -W -no-skip-unused -shared`.
Eleven behavior groups cover conversion, fragmented calls, event ordering,
provider lifecycle, snapshots and native permit cleanup. Native and ASan/UBSan
runs check those paths; process-wide leak scanning is disabled. Ownership
controls reject request reuse and a guard-backed reference escaping its scope,
while a positive control exercises a live borrow and an owned conversion.
Actual executed results are recorded in the batch validation report.
