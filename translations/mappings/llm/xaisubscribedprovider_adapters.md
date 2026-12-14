# SuperGrok language-model provider (rank 903)

This module translates all 17 production functions and all three original comments
from `crates/language_models/src/provider/x_ai_subscribed.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`. The inline Rust test module is represented
by focused V behavior tests, including the original initial-load authentication
scenario. [The source map](xaisubscribedprovider_translation.json) lists every
production function and retained comment.

## Implemented decisions

The provider validates model IDs against the real `xaisubscribed` catalog. It
always returns Grok 4.7 as its default and Grok Build 0.1 as its fast default;
authentication gates the offered-model list, but not the recommended default.
The provider identity, icon, settings titles, descriptions and error messages are
preserved. Unavailable-model errors contain the original provider and **model ID**,
matching the neighboring `language_model::unavailable_error` contract.

Authentication returns an owned pollable task. Already-authenticated states succeed
immediately; states without an initial-load task return `CredentialsNotFound`.
Otherwise the task owns a clone of the actual sibling shared-load task and a weak
state reference. It waits for loading, preserves alternate error detail, upgrades
the state only after success, and then checks authentication. Dropping the provider
does not keep its state alive through this task. Completing or dropping the task
releases its captures.

Settings factories and button callbacks clone strong state handles, as the Rust
closures do. Rendering returns a typed tree containing every source branch, label,
layout setting, loading/disabled flag and error decoration. Compact views omit
the description and full-width styling. Signed-in cards display the email when
present and capture the sign-out action; signed-out buttons start sign-in. Sign-out
hands its owning task to the native detached-error-logging attachment.

Completion first validates the model, then selects the limiter by the exact model
ID and delegates to the real sibling `xaisubscribed.stream_completion`. Invalid
models produce an immediate failing future without asking for a limiter or
starting conversion. The request and completion future move into their owners.

## Existing modules and typed attachment boundaries

* `xaisubscribed` supplies the actual shared/weak state, credential loading and
  sign-in/sign-out tasks, model catalog/metadata, request conversion pipeline,
  credential refresh, rate-limited completion work and stream owner. This source
  is a distinct provider shim; it does not claim to retranslate rank 275.
* `languagemodelcore` supplies authentication and completion error records. Strings
  represent the provider identifier/name and the built-in `AiXAi` icon at this
  attachment boundary; native wrappers reconstruct their GPUI wrapper types.
* `xaisubscribed.Host` and `ModelServices` are the existing typed native I/O,
  executor, model-capability and model-constructor contracts. No network requests,
  browser authentication or native GPUI application are started by these tests.
* `ProviderServices` attaches the imported `ModelRateLimiters` constructor and
  per-model lookup, plus `Task::detach_and_log_err`. The implementation must retain
  a stable limiter per model ID and own detached work until completion/cancellation.
* The native renderer consumes `ConfigurationElement` and installs its owning
  button callbacks. A task executor drives `AuthenticationTask.poll`; native
  wakeups/scheduling are outside the selected source's logic.

## Ownership and checks

Provider, authentication/completion tasks, settings factories, views and callbacks
are explicit `Owned` values. Custom destruction releases nested shared handles and
pending tasks. Shared reads use the existing state guard and release it before
starting an action. The task retains `StateWeak`, while settings/render closures
retain `StateHandle`, preserving the distinct Rust capture lifetimes.

Six behavior groups cover model defaults/order/authentication gating, two tasks
awaiting the same credential load, missing/cancelled/dropped-state authentication,
compact/full sign-in UI and errors, email/fallback labels and callback lifetime,
and model rejection before per-model limiter lookup/delegation. The callback test
checks weak expiry after every strong capture is released. Imported ownership
fixtures accept deliberate task movement and reject use after task consumption.
The standard batch gate compiles all declarations and executes behavior checks
normally and under ASAN/UBSan with `-ownership -gc none` on the unmodified compiler.
