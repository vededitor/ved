# Anthropic provider translation

This module translates rank 348, `crates/language_models/src/provider/anthropic.rs`, from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb` (blob `163466ad48a69f8f7641458f725e1b5fdcdf40c2`). The source crate declares `GPL-3.0-or-later`; its pinned Cargo manifest blob is `0370a6476af5bc5bcbc0024a7c1b8352aa37bf3b`. Production ranges are **1–633 and 1027–1081**. The `language_model` function after the inline test module is included. All 33 production functions and 20 comment tokens are mapped in `anthropicprovider_translation.json`, with an exact comment ledger in `source_comments.v`.

## Preserved behavior

Fetched models form the initial provider model map. Settings entries add or replace models with the same ID. `provided_models` sorts IDs to reproduce the Rust `BTreeMap` order. Defaults and recommendations choose candidates from the fetched list, then resolve the chosen ID through the merged configuration. Prefix order takes precedence over version order; within a prefix, the lexicographically greatest ID wins, including Rust's last-equal-entry tie behavior.

Settings conversion preserves optional temperatures, output limits, thinking budgets, adaptive effort levels, explicit fast-mode overrides, tool overrides and extra beta headers. Duplicate beta-header checks use Rust's Unicode whitespace set and exact case-sensitive text comparison. The `language_model` translation preserves native constructor defaults and applies every capability, fallback, compaction threshold and effort-level field assigned in the production suffix.

Authentication and key storage return owned resumable tasks. Key changes clear fetched models immediately; successful installation of a present key starts a fetch, while successful removal does not. Authentication success starts a fetch. A URL settings notification always invokes the native key-state URL handler and notifies the state; only a changed URL clears models and launches authentication. Replacement of a pending model-fetch task cancels its native future. Fetch errors are logged and stored using alternate native error formatting, while successful fetches clear that error. Updates after state destruction preserve each Rust branch's error or ignored-update behavior.

Request conversion preserves the distinct ordering of completion, count and compaction. Ordinary completion and token counts select tool overrides and retain thinking types only when the request ID matches the configured model ID. Compaction selects `request_id(false)` and keeps configured thinking types. Unsupported completion/compaction speed is cleared; token-count speed is retained. Counting waits for its rate-limit permit before propagating a conversion error, transforms the count request before checking the key, and wraps the successful native count in an option. Compaction checks capability before conversion and retains its permit through stream collection.

## Required native boundaries

No adapter supplies a production success fallback. A complete native integration must implement these interfaces:

| Boundary | Missing sibling responsibility | Ownership contract |
| --- | --- | --- |
| `ApiKeyStore` | `language_model::ApiKeyState`, credential persistence, environment-key handling and URL changes | Own its internal state; return owned `Job[Unit]` values. Async callbacks retain the supplied weak identity, never a borrowed V interface or a guarded `StateCell` pointer. |
| `Runtime.settings` | Global Anthropic settings | Return an independent snapshot. This deliberately adds allocation relative to Rust's synchronous shared reference. |
| `ModelServices` and equivalent runtime methods | Anthropic capability predicates, request IDs, beta headers and `LanguageModel::new` defaults | Read their input borrows synchronously; return owned metadata. They must implement the pinned sibling behavior, not approximate model IDs. |
| `Runtime.observe_settings`, `detach_auth`, `schedule_fetch` | GPUI observation, executor registration and wakeup | Consume and retain the supplied observer/task/weak handle. Registration and detach enqueue work; they do not poll it synchronously. Detached work is handed off after the V state guard has been released. Poll only on the appropriate actor; cancel by destroying the owner. |
| `Runtime.list_models`, `stream_completion`, `count_input_tokens` | Native Anthropic HTTP endpoints | Consume all captures and request bodies into an owned concrete native future. Pending futures retain these values; completion or cancellation releases them. |
| `Runtime.convert_request`, `into_count_tokens_request`, `into_compact_request` | `anthropic::completion::into_anthropic` and sibling request transformations | Consume request payloads. `RequestConversion` includes the exact request ID, temperature, output limit, mode, optional thinking types, per-message-effort flag, automatic cache mode and provider ID. |
| `Runtime.model_limiter`, `acquire` | `ModelRateLimiters` and per-model stream/run limiting | Return an owning permit once acquisition completes. A native permit must retain everything needed to release its reservation exactly once. |
| `map_events`, `stream_in_background`, `collect_compaction_result` | Anthropic event mapping, background execution and compaction extraction | Consume streams/executor handles and return owning streams or futures. Compaction context and usage remain owned outputs. |
| `NativeOwner` | Native HTTP client, credentials, limiter, executor and opaque request/event/result bodies | Implement deterministic `drop`; the V wrappers own and release this interface. |

`Failure` retains an error category, ordinary display message, provider identity and an optional alternate-display message. Native adapters should supply `alternate_message` when Rust's `{:#}` representation differs from ordinary `Display`. Fetch errors use that alternate representation; callers and logs retain the original error fields.

The sibling constants used by this file were checked against pinned `crates/anthropic/src/anthropic.rs`, blob `f91ca33d7b23ee927d25c4fe9d4d3c6bc180b2cb`. The HTTP default, fast-mode and thinking-binding beta headers, Fable fallback prefix/model and minimum compaction trigger are copied exactly.

## Ownership and execution

`Provider` owns strong HTTP, state and limiter-registry handles. `StateHandle` wraps `Arc[StateCell]`; async updates and the detached observer retain `StateWeak`. State interior access uses an atomic exclusive guard over the retained allocation. No borrowed pointer escapes the guarded operation or crosses a pending poll. Successful weak upgrades are explicitly dropped after their synchronous work. A weak callback therefore cannot keep the provider state alive accidentally.

`AuthTask`, `FetchModelsTask`, `StreamRequestTask`, `CompletionTask`, `CountTask` and `CompactionTask` are owned resumable jobs. Native work starts at the corresponding poll stage. Their `Drop` implementations cancel pending native futures and release captured values. Poll outputs transfer owned values through mutable taking helpers; they do not clone native request bodies, tool owners, permits, streams, or compaction outputs.

`CompletionStream` owns the acquired rate-limit permit together with its stream. Producing the stream does not release the permit. The consumer's stream destruction releases both. Count and compaction permits are held until final completion, error, or cancellation; compaction keeps its permit throughout collection of the mapped background stream.

`ModelMode`, simple scalar records and enum values use `Copy`. Model/settings DTOs use `IClone`, corresponding to the Rust clones. Shared native resources use explicit `Arc.clone()`. Consuming handles, payloads and native callable objects remain noncopyable.

## Current compiler adaptations and limits

Validation uses unmodified **V 0.5.2 929a437**, full source revision `929a437f0278ec29a60348bfc04f629b09c28b30`, with `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache`. No compiler patch or downgrade was applied.

The current compiler exposed a use-after-free when individual fields of an owned `FetchCapture` were handed directly to a native interface call: it also cleaned those moved fields when the function returned. The handoff now gives the native future explicit independent metadata/Arc owners while keeping the original capture intact. The behavioral suite and ASan regression cover that path. The request body and native stream ownership transfers still move their noncopyable owners.

Some successful weak upgrades and early-error input owners also needed explicit release because generated cleanup was omitted. Exact destructor and final-Weak-expiry assertions remain in the tests. Dropping a borrowed clone of a field is insufficient: custom destructors drain native-owner arrays and free original stored metadata directly. Intermediate poll carriers receive explicit scope cleanup.

The current compiler's imported generic native-implementation destructor limitation, recorded in `remoteconnections/compiler_probes`, also applies to this interface pattern. Use **concrete native implementation structs**, or a concrete facade around a generic implementation, for `Future[T]`, `NativeOwner` and `EventStream`. The positive fixture imports a concrete `Future[CountedTokens]` and proves both destructor invocation and capture expiry. The generic interface and `Job[T]` containers remain typed and usable.

The imported fixtures also use the canonical `anthropicprovider` module name: the same positive fixture with an `ap` import alias caused the 929a437 compiler to emit an undefined `Poll_ap__CountedTokens` C type. Canonical qualification preserves the exact typed interface and passes without a compiler change.

Allocation behavior differs from Rust in documented places: settings are independent snapshots; `config` clones the selected model instead of removing it from a temporary map; native HTTP handoff copies immutable metadata; draining an owned model vector uses another array container while moving its elements. No claim is made that V currently enforces every possible aggregate lifetime relationship. Public async values here own their captures and expose no borrowed aggregate origin that must survive a later poll.

## Verification

Run the exact source/comment audit, all-declarations compilation, behavioral suite, two expected-error ownership fixtures and imported positive fixture with:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch4.py --module anthropicprovider
```

The focused gate passes all 33 mapped functions, 20 comment tokens, 28 behavior groups, two expected-error ownership fixtures and the imported positive control. The behavioral suite covers model precedence and metadata, Unicode header deduplication, settings and authentication, missing-key/error order, pending work and cancellation, successful weak-state updates, stream permit retention, token counting, compaction collection, and exact native destruction. ASan/UBSan run the same behavior executable with `ASAN_OPTIONS=detect_leaks=0`; explicit native destructor/Weak assertions remain enabled. LeakSanitizer's global leak accounting is not claimed. Live Anthropic networking, credential persistence and the full Zed UI require the native adapters above.

The combined declaration smoke can reference `anthropicprovider.ModelMode{}`.
