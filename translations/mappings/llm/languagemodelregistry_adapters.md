# Language model registry adapters

Source: `crates/language_model/src/registry.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 438.

All production functions and comments are retained. The test-only fake-provider
initializer and Rust test module are excluded. Provider order, identity checks,
extension hiding, configuration errors, model selections, fallback precedence,
event suppression and authentication retry/error rules are implemented locally.

## Ownership

Providers use `arc.Arc` with `arc.ptr_eq` for registration and deferred refresh
identity. Provider observers and authentication jobs hold weak registry owners.
Authentication requests hold weak task owners, so replacing/unregistering a
provider cancels queued work when the task map releases its last strong owner.
Task completion uses an atomically shared ready flag.

The public methods forward resource-owning work into ordinary functions. This
keeps implicit cleanup of provider/model leases and upgraded weak owners visible
to the pinned ownership compiler, whose method cleanup lookup uses a different
qualification from its checker. Retry and authentication checks bind successful
weak upgrades to named owners and explicitly release the temporary guards before
calling the native adapter. Public signatures and source branch ordering remain
unchanged; no compiler patch or manual memory management is used.
Temporary provider/model collections use private owned wrappers so an early
selection return also releases any unselected native leases in the collection.

`LanguageModel` is the typed facade for the external model value; native leases
retain its complete capabilities, while the registry reads only model/provider
IDs. Cloning explicitly retains those leases. Consuming model setters use an
empty-or-single-element owned array to represent Rust's `Option<LanguageModel>`;
the entry point asserts at most one value. Returned models are independent
clones. Selected model IDs use `Arc[string]`, matching the upstream IDs' `SharedString`
wrappers; `provider_name` and `model_name` borrow that shared storage with explicit
apostrophe lifetimes. Alternative-model and global-registry views use the same
lifetime notation.

## Native interfaces

The inspected provider/model facades in `openaicompatible`, `bedrock`,
`languagemodelsinit` and `modelselector` are provider-specific rather than a
shared registry trait. `Runtime` therefore declares the external provider
operations: subscription, authentication, model catalog/default/recommendation
lookups, refresh, logging and the debug-only no-provider environment check.
The host owns these implementations and routes subscription events back through
`provider_state_changed`. Subscription receives an explicit provider Arc clone;
its native implementation may retain that clone with the detached subscription.

The registry queues authentication and deferred-refresh requests instead of
inventing a GPUI executor. A host takes a request, runs the native authentication
future, and calls `complete_authentication`; `run_authentication` is the same
sequence for a synchronous native adapter. Deferred refreshes validate both the
registry lifetime and provider pointer identity before running. Error suppression
for credentials, connection refusal, LM Studio, Ollama and Copilot Chat follows
the source. Fallback refresh happens after each completed live authentication.

`App` provides an owned standalone global registry with a retained entity token;
the native GPUI application can bind that token to its entity map. Missing
provider lookup returns a typed `ModelUnavailableError` carrying both IDs.
The source `init` entry point is named `init_registry`, because V reserves the
zero-argument `init()` name for a private module initializer without a result.

## Verification

Tests cover parsing model IDs containing slashes, all configuration-error cases,
Zed-first provider order, visibility notifications, model-change suppression,
fast/default/compaction fallback rules, pending and ready retries, stale-provider
refresh guards, cancelled queued authentication and noisy-error suppression.
Negative ownership fixtures cover a consumed selection and escaping provider
name; the positive control checks borrowing and shared provider identity.
Compiler and sanitizer results are recorded separately in the batch gate.

Native lifetime regressions additionally check duplicate registration, hidden
and unauthenticated providers, catalog selection and rejected models, fallback
recommendations, cancelled authentication and deferred refreshes. They verify
exact provider/model owner counts, expired weak identities and one native lease
release after the last owner. The subscription fixture explicitly disposes of
the provider clone it does not retain.
