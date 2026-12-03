# Bedrock provider translation and native adapter contracts

This module translates rank 32, `crates/language_models/src/provider/bedrock.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its 101 production functions occupy lines 1–3620. The trailing Rust test module is excluded under `top 200.txt`'s scope rule. `bedrock_translation_map.json` maps every production function to executable V declarations. `bedrock_comment_preservation.json` and `bedrock/source_comments.v` retain all 190 production comments exactly; ownership and continuation notes accompany the corresponding V logic.

## Code organization

| V file | Responsibility |
| --- | --- |
| `types.v`, `models.v` | Owned request, credential, model, settings and completion values; known/unknown capability overlays; Anthropic compatibility predicates; effort selection and telemetry identity |
| `conversion.v` | Complete Converse message/tool/system conversion, signed reasoning replay, strict base64 decoding, tool/image compatibility, sibling-image ordering, cache points, placeholder history tools, output caps, thinking and sampling controls |
| `streams.v` | Converse tool/reasoning/usage/stop conversion and Mantle cumulative-snapshot state machine |
| `state.v`, `auth.v` | Settings/auth generation changes, credential serialization, account listings, public capability cache and refresh loop, credential expiry and timeout continuations |
| `provider.v` | Provider identity, stable model order, Mantle replacement, defaults, refusal fallback and current-model lookup |
| `http.v`, `completions.v` | Client configurations, bearer/signing inputs, incremental SSE, request/stream lifecycle, error categories and Converse/Mantle routing |
| `ownership.v`, `host_api.v` | Arc/Weak owners, task cancellation, synchronized state and typed native completions |
| `configuration.v` | Configuration input values, focus order, save/reset callbacks and the complete render tree and instructional copy |

## Ownership

Rust owned strings, vectors, maps, enum payloads and request values become owning V aggregates. Source-local read operations use reference receivers; mutations use `mut`. Public conversion functions consume their request values. Independent snapshots and retained data are cloned explicitly. Request reasoning details retain a shared Arc allocation, and token limits preserve the source's unsigned 64-bit range. Whitespace-only messages and system text include the pinned language-model helper semantics. `StateSnapshot.settings_view()` returns `&'a Settings`, tied to its snapshot's lifetime.

`BedrockLanguageModelProvider`, settings views and pending completion requests retain a real `sync.arc.Arc` allocation containing the provider state. `WeakState` holds a real `arc.Weak`; upgrading it cannot revive a destroyed state. The state mutex protects each operation. The only interior-mutation `unsafe` blocks obtain and initialize the locked Arc payload; no reference to that payload leaves the lock. The generic callback helper is module-private. Public callers receive owned snapshots, scalar results and typed completion methods.

The shared `NativeServices` bundle has a final-owner destructor. Its numeric ID only routes native lifecycle callbacks. State-owned listing, cache, credential and resolver tasks own `TaskLease` values; emitted operations receive weak `TaskTicket` controls. Replacing a task cancels its native operation. Completing it marks the control finished. A pending stream retains its state strongly and cancels unresolved auth and transport when dropped. A caller dropping a credential result ticket does not reorder or cancel the state-owned credential queue.

Readonly inspection of owning options occurs through immutable receiver helpers. In V ownership mode, unpacking an owning option through a mutable receiver takes its payload; that operation is reserved for actual state transitions. Deadline inspection returns weak `TaskInfo` rather than retaining another strong native task. Explicit idempotent Arc drops cover temporary ownership wrappers and native lifecycle counts are checked in the regression suite.

## Native request loop

Construct a provider with `new_provider` or `new_provider_with_cache`. Supply settings, the environment snapshot and a registered `NativeServices` bundle. The cache-root argument replaces the upstream `paths::temp_dir()` dependency; the normal constructor appends `bedrock/models.json`.

Use `provider.observable_entity()` to retain state. Call `StateHandle.take_effects()` to obtain native work. Each operation has an ID, a weak ticket, a weak target and typed inputs. Before starting work or delivering a result, the host must check that the ticket remains alive and upgrade the target. Host results enter through these public methods:

| Operation | Completion |
| --- | --- |
| `subscribe_settings` | Deliver settings changes to `StateHandle.sync_settings`; stop observing when the ticket dies |
| `read_credentials`, `write_credentials`, `delete_credentials` | `complete_credential_operation`; read results supply the actual serialized credential value or an error |
| `list_models` | `complete_model_listing`; supply a complete catalog only after every required listing call/page succeeds |
| `load_catalog_cache` | `complete_catalog_cache`, including freshness determined by the native cache implementation |
| `fetch_catalog` | `complete_capability_fetch`; supply the parsed Bedrock catalog and serialized cache subset |
| `store_catalog_cache` | Persist the supplied cache subset; cache-write failure is a host log and does not discard the successfully fetched catalog |
| `wait_catalog_refresh` | Call `tick` when the recorded deadline arrives |
| `resolve_credentials` | `complete_request_auth`; supply actual AWS credentials including expiry |
| `converse_stream`, `mantle_http` | Deliver transport output to the owning `CompletionRequest` methods |

Account listing first resolves authentication through the same local environment/cache/expiry logic as completion requests. Only a resolved control-plane client configuration is dispatched to the native listing API; the single listing deadline includes this authentication wait.

`tick(now)` enforces the single 30-second listing deadline, five-second credential-resolution timeout and hourly capability refresh. The host's clock is Unix seconds. A timeout drops the unfinished task owner, invoking native cancellation. Authentication and region generations prevent stale credential caching. A failed replacement listing retains the last complete successful listing; signing out cancels the listing and catalog loop. Cache refresh failures retain the last usable capabilities.

The credentials provider, filesystem, timers, catalog JSON/schema parsing and paginated AWS listing APIs belong to other Rust modules. They are explicit native boundaries, not fabricated local successes. `Catalog.models` is the resolved output of those APIs: its entries retain request IDs, foundation IDs, route, active/legacy state, global-route state and region membership. Native catalog resolution must supply aliases and region projections for the SDK request identifiers it supports. Settings overlays, sorting, default-model selection and the choice between account/public/settings models execute locally.

Credential operations reserve their place synchronously and only the queue head is dispatched. A write applies auth only if its captured generation is still current. A stale read ignores its result and error. Environment precedence matches the source, including an explicitly present empty SDK bearer variable and the separate `ZED_` static-credential variables. Nonexpiring provider-chain credentials are resolved for each request; only expiring credentials beyond the five-minute margin are cached.

## Completion adapters

`CompletionAdapters` declares external AWS signing, OpenAI request conversion and OpenAI stream mappers. Unconnected signing and OpenAI conversion fail explicitly. Unconnected OpenAI event mappers emit an explicit missing-adapter error. This module does not open network connections.

The AWS signing adapter receives the exact method, URI, headers, body bytes, owned credential snapshot, region, timestamp and service name **`bedrock-mantle`**. It returns the SDK's signing instructions as headers. Host derivation, bearer trimming, header validation and application of the signing result execute in V. `SdkConfig` preserves the requested region, nonempty profile, bearer preference, custom Converse endpoint, disabled SDK timeouts and disabled Converse stalled-stream protection. The control-plane configuration never receives the custom runtime endpoint.

The OpenAI conversion adapter corresponds to the sibling provider's `into_open_ai` and `into_open_ai_response`. It receives the complete request, model capabilities, protocol and selected/default reasoning effort. The model snapshot supplies its output-token cap. Chat conversion must use `max_completion_tokens`, with the source's disabled auxiliary flags. Responses conversion must apply the provider ID `amazon-bedrock`, disabled auxiliary flags, tool/thinking capabilities and default effort. Returned JSON must preserve the request schema. The V Responses path removes `context_management` from both the typed descriptor and actual serialized body before submission.

The host transport must apply the source `ModelRateLimiters.for_model(...).stream(...)` contract to `HostOperation.rate_limiter_model`, retaining the slot for the stream's lifetime. The stream task's lifecycle callback cancels transport and releases its slot; normal stream completion releases the slot without cancellation. This is the existing language-model limiter dependency, not a local guessed concurrency limit. Transport must obey task tickets and preserve event ordering.

For Converse, deliver typed `ConverseEvent` values to `accept_converse`. The source-local mapper accumulates per-index tool JSON and redacted bytes, emits reasoning provenance once, preserves usage and maps refusal/tool/end-turn stops. `StreamAdapters.fix_streamed_json` and `parse_tool_arguments` correspond to the language-model utility module. The default parser accepts complete JSON; an external incremental-repair adapter is required to emit repaired incomplete tool arguments before the JSON becomes complete. Final invalid tool arguments fall back to `{}` exactly where the source does. Tool denial converts emitted tool calls to the source's error text.

For Mantle, first call `accept_http_headers`, then feed validated UTF-8 byte-stream fragments to `accept_sse_bytes`. The SSE decoder retains partial lines, supports both `data:` prefixes, ignores empty/DONE records and forwards parse errors. The native HTTP adapter owns network framing and UTF-8 validation across chunks. `finish_stream` delivers a final unterminated SSE line and ends the native lease. OpenAI sibling mappers receive complete raw payloads in `ResponseEvent.payload`; unknown event kinds remain available for forwarding.

The Mantle mapper collapses only adjacent, same-phase strict-prefix extensions. Equal, shrinking, divergent and different-phase messages stay independent. Nonmessage items clear the previous snapshot. Content/refusal events retain the current message. Merged messages suppress duplicate StartMessage and ReasoningDetails events. These decisions execute in this module, independently of the external OpenAI mapper.

## Configuration host

`ConfigurationView` retains the state owner. `render()` produces a typed `UiElement` tree containing every source-local label, link, warning, reset-disable rule, tab order and callback action. A GPUI-compatible host supplies native input widgets, focus traversal, URL opening and actual drawing; its callbacks update the input values and call `save_credentials`, `reset_credentials`, `on_tab` or `on_tab_prev`. Native editor identity is not represented as a borrowed pointer with an invented lifetime.

## Validation scope

The test runners compile the production module and focused V regression programs with `-ownership`. They use typed host fixtures, exercise real state transitions and conversion logic and verify native owner-release counts. They do not run the excluded Rust tests or contact AWS. `check_bedrock_ownership.py` separately checks rejected moves, a snapshot-borrow escape, private-state mutation and a valid clone/borrow example. The sanitizer runner uses `-gc none` and AddressSanitizer with leak scanning disabled for standard-library GC-managed allocations; native lease release counts are asserted independently.

These checks establish the reported local behavior and ownership boundaries. They do not claim equivalence of an integrated AWS SDK, OpenAI sibling provider or GPUI runtime that has not yet been connected.
