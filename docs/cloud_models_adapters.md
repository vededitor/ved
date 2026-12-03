# Cloud language models: rank 91

`cloudmodels` translates the production portion of `crates/language_models_cloud/src/language_models_cloud.rs` at [Zed commit 1ee5d079e0c70319134f3579db345be210b808bb](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/language_models_cloud/src/language_models_cloud.rs). The source and this modified translation are GPL-3.0-or-later.

Production comprises lines 1–1399: **35 function bodies, four trait declarations, 51 original comment entries, 15 macro sites, 49 closures, five derive sites and 28 separate async blocks**. The trailing Rust test module is excluded according to `top 200.txt`. Every production declaration maps to real V logic or one of the four typed token-provider trait methods. Original comments are retained exactly in `source_comments.v`; all 51 also map to adapted comments beside their corresponding V functions, fields or types.

## Behavior implemented in V

The module owns the cached-token request and its single refresh/retry, request URL/header/body construction, status negotiation, payment and transport error classification, upstream error-status precedence, optional status validation, model list replacement/default/recommendation matching, model descriptors, data-retention consent checks, provider-specific conversion choices, output-token capping, token-count routing, compaction routing, streamed queue/status/error handling and explicit end-of-stream detection.

Anthropic compaction uses `/completions`; OpenAI compaction uses `/completions/compact` and preserves OpenAI's identity as the owner of its compacted context. Counting uses `/count_tokens`, omits conversation IDs and status headers, and returns an absent count for Google and xAI. Google effort matching is ASCII case-insensitive, while Anthropic/OpenAI enum parsing is case-sensitive. The exact dependency constants, effort variants, header names and converter signatures are recorded in `cloud_models_dependencies.json`.

`ConversionOptions` names the actual sibling arguments. OpenAI's `supports_prompt_cache_key` is true; xAI's is false. Neither is a streaming override. Anthropic uses `allows_per_message_effort = true`, automatic prompt caching and absent `thinking_types`. OpenAI/xAI maximum-token and default-effort options remain absent at the converter boundary. xAI selects `MaxCompletionTokens` and disables interleaved reasoning. The native converters choose their own wire `stream` fields.

## Typed missing dependencies

`NativeApi` is the integration surface for code outside the selected source file. It contains individual typed callbacks, rather than a generic command dispatcher. Fallible missing services return explicit errors. The default limiter registry is unavailable (ID zero), and any attempt to acquire from it returns an error. Non-fallible capability and classification placeholders return conservative false/other values and must be replaced by the corresponding sibling functions.

| Adapter family | Contract |
| --- | --- |
| Token provider | `auth_context`, `cached_token`, `refresh_token` and consent queries represent the four Rust trait methods. Token failures preserve the typed `ClientApiError` variants. |
| HTTP and URL | Build the native URL, validate request construction, send the complete request, read a body, poll a complete UTF-8 line, wait for readiness and close each transferred body ID once. Header matching is ASCII case-insensitive. |
| JSON codecs | Serialize the provider request separately from the outer `CompletionBody`; these failures use the upstream provider and Zed respectively. Decode model lists, counts and cloud errors with the pinned serde field/default/type rules. |
| Stream decoding | `decode_event` receives an explicit `ResponseCodec`: Anthropic event, OpenAI response event, Google event, chat-completion event or OpenAI compacted response. It must validate the entire selected response type before returning a payload. This preserves `DeserializeResponse` for valid JSON with an invalid compacted-response schema. The status wrapper is decoded only when negotiated. |
| Provider conversion | Implement the existing `into_anthropic`, `into_open_ai_response`, `into_open_ai`, `into_google` and compact-request converters. Preserve `payload_json` plus every typed field override; it is not permissible to ignore maximum-token, speed or reasoning changes. |
| Provider event mappers | Construct one mapper per stream, preserve its mutable state, return its ordered zero-or-more output items, and destroy it when the stream ends or is abandoned. |
| Rate limiters | Each provider creates a distinct native registry. Acquisition/release is keyed by host, registry and permit IDs. Registry clones share a real V Arc. Active streams retain that Arc after their provider drops. |
| Executor | Await-style callbacks block until their native operation completes. `poll` remains incremental and returns pending/item/done. The executor callback receives the original background-execution choice: Anthropic/OpenAI/xAI use a background executor; Google uses the consumer's executor. The host must schedule polling accordingly. |
| Compaction and errors | The Anthropic collector receives a borrowed live stream and can stop early. The OpenAI compacted-context/token-usage converter runs only after schema validation. Provider error classification, cloud failure normalization and Anthropic capability helpers are typed sibling contracts. |

All callbacks borrow their input for the call and must return independent owning data, retain only separately owned native resources, and preserve the source service's thread-safety guarantees. The host's final Arc drop releases its native service lease. No live network service, UI entity, executor or model SDK is synthesized by the placeholders.

## Ownership and resource lifetime

Compile with **V `-ownership`**. No `unsafe`, compiler patches, ownership-disabling attributes or global ownership bypasses are used in production code.

`Host`, `ModelLease` and `LimiterSet` use `sync.arc.Arc`; clones retain allocation identity. Model configurations are immutable. Public catalog/default getters return owned Arc leases, and `ModelLease.get()` returns an independent configuration snapshot. This deliberately avoids exposing a borrowed view that could become invalid after catalog replacement or provider destruction. Internal references remain scoped within the operations that own their source. The ownership fixtures verify that the owning handles cannot be reused after a move or moved/reassigned through a live explicit borrow, and that cloned leases and scoped reads remain valid.

The stream has one owning handle over a private Arc core, with synchronized mutable polling state. It owns the response body, event mapper, rate-limit permit and limiter registry. `next()` returns an owning `CompletionPoll`; failures are typed stream items. Consumers do not need manual cleanup. Both a completed stream and a stream abandoned after its first item release the body, mapper and permit once. Native compaction calls have lexical cleanup guards because they may return after the first payload or fail before reading the rest of a response. Those guards are internal and keep the public ownership contract automatic.

The unmodified compiler used for validation is recorded in `cloud_models_validation.json`. These source adaptations avoid its conservative alias/cleanup paths: immutable array-index borrows prevent unintended Arc copies, public views own their storage, and native collector/compaction exits have explicit local cleanup guards. The compile-fail fixtures check ownership diagnostics rather than unrelated type or privacy errors.

## Reproduce validation

From the repository root, point `V_COMPILER` at an ownership-enabled V compiler. `TMPDIR` can be set to a writable directory if the host lacks `/tmp`.

```sh
python3 scripts/record_cloud_models_translation.py /path/to/zed/crates/language_models_cloud/src/language_models_cloud.rs
bash scripts/test_cloud_models.sh
python3 scripts/check_cloud_models_ownership.py
V_COMPILER=/path/to/v bash scripts/build_ranks_91_93_95.sh
```

The behavior suite uses deterministic typed dependency fixtures. It checks the selected file's control flow, state and resource lifetimes without pretending that the missing native services are integrated. The whole-module shared-library build uses `-no-skip-unused`, so declarations outside the example's call graph are also compiled.
