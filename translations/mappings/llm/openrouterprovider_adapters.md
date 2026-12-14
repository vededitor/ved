# OpenRouter provider translation

`openrouterprovider` translates the entire production section of rank 289, `crates/language_models/src/provider/open_router.rs`, at pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Every production function and original comment has an exact-source mapping. The typed dependency boundaries are in `adapters.v`.

## Preserved logic

Authentication starts native credential storage/loading immediately and retains the operation until polling completes. Saving a key restarts fetching only on success; authentication restarts fetching on either success or failure and returns the original authentication result. Settings changes compare the complete settings snapshot, update it, detach authentication and notify. A provider constructor only registers its observer and initializes state; it does not fetch eagerly.

Model fetching handles missing keys, pending operations, weak entity expiry, success notification and recorded/logged errors. Futures retain typed authentication/completion failures, including status, category and retry delay, alongside their diagnostic text. Replacing a scheduled fetch releases its prior task outside the state lock. Unauthenticated refresh clears available models and the last error without inventing a cancellation absent from Rust. Listed models preserve API ordering, replace settings duplicates in place and append new settings entries. Default-model lookup includes the imported Auto Router fallback.

Request conversion preserves contiguous role merging and the assistant-without-content boundary, tool signatures, tool result images, non-Anthropic reasoning details, Anthropic cache breakpoints, system one-hour TTL, reasoning/effort policy, output limits, default temperature, usage, choice, provider preferences and the SHA-256 domain-separated session identifier. Custom tools are rejected. Native wire types retain complete typed request data for the transport adapter.

## Ownership and external services

Optional shared reasoning values use an owned zero-or-one element `ReasoningDetails` wrapper with explicit Arc cloning and destruction. This retains the exact shared JSON allocation through repeated message copies without consuming an optional owner during a read. Runtime assertions verify that two output assistant messages retain exactly two strong references after the source request is consumed. Indexed field reads avoid creating unwanted temporary owned message copies; stop strings are explicitly cloned into the returned request before the consumed source is destroyed.

`SharedCell` uses real Arc ownership and a native read/write lock. Read guards expose explicit lifetime-bound references; write guards release the lock on destruction. GPUI callbacks/tasks capture Weak state handles, while native credentials, HTTP service handles, request data, rate-limit registries, limiters and stream permits have owning lifetimes. Completed or cancelled futures release captured resources. Temporary successful Weak upgrades are explicitly released at scope exit; exact state-owner counts cover authentication, successful model fetches, and recorded fetch failures. Completion streams keep the permit alive through events and release it at EOF or destruction.

`Services` defines the missing credentials, settings observation, scheduler, model-list request, streaming HTTP request, chat event mapping, background stream and rate-limiter operations. The runtime integration must own scheduled jobs, poll them on the executor and drop them on cancellation; no placeholder reports successful remote work. `KeyBackend` supplies native ApiKeyState behavior. Imported open_router model helpers match the pinned defaults: default Auto Router, max output unspecified, parallel tool support true. Existing googlecompletion content types, openaiclient exact JSON/shared JSON and languagemodelcore errors/effort values are reused.

## Verification

The tests cover replacement order, settings/authentication notification order, fetch polling and errors, weak expiry, model capabilities, role merge boundaries, signatures, cache TTL placement, thinking modes, session hashing, custom tools, and stream/limiter cleanup. Expected-failure fixtures reject request reuse and a borrowed guard escaping its owner; a positive imported request-conversion fixture succeeds.

Run `V_COMPILER=$PWD/build/toolchain/v/v python3 scripts/validate_top400_batch5.py --module openrouterprovider` with the latest unmodified managed compiler.
