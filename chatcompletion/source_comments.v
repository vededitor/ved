// SPDX-License-Identifier: GPL-3.0-or-later
module chatcompletion

// Source-comment ledger; implementation comments adapt the same explanations.
// Rust L1: ! Wire types and event mapping for streaming responses of OpenAI-compatible
// Rust L2: ! Chat Completions APIs.
// Rust L3: !
// Rust L4: ! Multiple providers (OpenAI, OpenRouter, LM Studio, llama.cpp, and various
// Rust L5: ! OpenAI-compatible proxies) share this format, so the types are deliberately
// Rust L6: ! lenient: every field a consumer does not strictly require is optional or
// Rust L7: ! defaulted, because real-world providers routinely omit fields or send
// Rust L8: ! explicit `null`s where the OpenAI reference implementation would not.
// Rust L21: / A single decoded Chat Completions stream chunk: either an event or a
// Rust L22: / provider error envelope (`{"error": {...}}`).
// Rust L23: /
// Rust L24: / The error payload is generic so providers with richer error envelopes
// Rust L25: / (e.g. OpenRouter) can preserve their extra fields.
// Rust L33: / `#[derive(Deserialize)]` with `#[serde(untagged)]` is avoided here because
// Rust L34: / untagged enums report unhelpful errors ("data did not match any variant")
// Rust L35: / and, with the lenient event type below, would silently swallow error
// Rust L36: / envelopes as empty events. Instead:
// Rust L37: /
// Rust L38: / * A non-null top-level `error` field decodes as an error, taking
// Rust L39: /   precedence over any event payload in the same chunk.
// Rust L40: / * A chunk with a `choices` or `usage` field decodes as an event,
// Rust L41: /   preserving the underlying deserialization error message on failure.
// Rust L42: / * Anything else (e.g. non-standard error envelopes like `{"detail": ...}`
// Rust L43: /   or `{"object": "error", ...}`) is rejected so it surfaces as a stream
// Rust L44: /   error instead of being silently dropped as an empty event.
// Rust L73: / The error payload most OpenAI-compatible providers send inside an
// Rust L74: / `{"error": {...}}` envelope.
// Rust L97: / Usage-only chunks from some providers omit `choices` entirely or send
// Rust L98: / an explicit `null` instead of an empty array.
// Rust L112: / Deserializes a missing field or an explicit `null` as the type's default,
// Rust L113: / honoring this module's leniency guarantee for fields that are not
// Rust L114: / themselves optional.
// Rust L128: / Reasoning text as sent by OpenRouter and compatible providers.
// Rust L131: / Reasoning text as sent by DeepSeek-style providers and `llama-server`
// Rust L132: / (when started with a reasoning format, e.g. `--reasoning-format deepseek`).
// Rust L137: / Provider-defined structured reasoning metadata.
// Rust L142: / Incremental content, which may change representation between chunks.
// Rust L168: / Text and reasoning blocks carried by compatible streaming APIs.
// Rust L176: / A text fragment within a structured reasoning block.
// Rust L185: / `None` when the provider omits the index, sends `null`, or sends a
// Rust L186: / negative sentinel such as `-1` (#42584).
// Rust L195:  There is also an optional `type` field that would determine if a
// Rust L196:  function is there. Sometimes this streams in with the `function` before
// Rust L197:  it streams in the `type`
// Rust L201: / Treats an explicit `null` and negative sentinels like `-1` (#42584) as an
// Rust L202: / absent index rather than a malformed chunk.
// Rust L214: / Provider-defined metadata required to replay a reasoning tool call.
// Rust L224: / Prompt-cache usage when reported by the provider.
// Rust L229: / Reports prompt-cache token usage from compatible providers.
// Rust L232: / Tokens read from a prompt cache.
// Rust L234: / Tokens written to a prompt cache.
// Rust L239: / Converts to a [`TokenUsage`] update, splitting cache reads and writes
// Rust L240: / out of `prompt_tokens` when the provider reports them.
// Rust L241: /
// Rust L242: / Returns `None` unless both `prompt_tokens` and `completion_tokens` are
// Rust L243: / present, because a partial usage object carries no usable totals.
// Rust L265: / Accumulates structured reasoning metadata from compatible providers.
// Rust L266: /
// Rust L267: / Array entries are matched by `index` and then `id`. Fragmented `text`,
// Rust L268: / `summary`, and `data` fields are concatenated while other non-null fields
// Rust L269: / replace their previous values.
// Rust L270: /
// Rust L271: / # Examples
// Rust L272: /
// Rust L273: / ```
// Rust L274: / use language_model_core::chat_completion::ReasoningDetailsAccumulator;
// Rust L275: / use serde_json::json;
// Rust L276: /
// Rust L277: / let mut accumulator = ReasoningDetailsAccumulator::default();
// Rust L278: / accumulator.push(json!([{"index": 0, "text": "first "}]));
// Rust L279: / let details = accumulator
// Rust L280: /     .push(json!([{"index": 0, "text": "second"}]))
// Rust L281: /     .expect("non-empty reasoning details");
// Rust L282: /
// Rust L283: / assert_eq!(details[0]["text"], "first second");
// Rust L284: / ```
// Rust L291: / Merges `chunk` and returns the updated metadata snapshot.
// Rust L292: /
// Rust L293: / `null` and empty arrays do not replace previously accumulated metadata
// Rust L294: / and return `None`.
// Rust L362: / Accumulates streamed tool calls, matching chunks by their ID and index when
// Rust L363: / both are present. Either value alone is unreliable because some providers
// Rust L364: / omit indices (#42584), reuse indices, or repeat IDs across parallel calls.
// Rust L381: / Returns the call `chunk` belongs to, creating it if the chunk starts
// Rust L382: / a new call. Fails rather than guessing (and corrupting arguments) when
// Rust L383: / the available identity matches multiple calls in flight.
// Rust L409:  A new ID continues the call at its index only while that
// Rust L410:  call is anonymous; a different ID means the index was
// Rust L411:  reused for another parallel call.
// Rust L431:  Some providers send the ID only partway through a call.
// Rust L464: / Removes and returns every call, in the order they appeared in the stream.
// Rust L471: / Maps a stream of Chat Completions chunks to [`LanguageModelCompletionEvent`]s.
// Rust L472: /
// Rust L473: / This is shared by every provider that speaks an OpenAI-compatible Chat
// Rust L474: / Completions dialect (OpenAI, OpenAI-compatible endpoints, OpenRouter,
// Rust L475: / LM Studio, llama.cpp, Bedrock/Mantle, and others), so its behavior must
// Rust L476: / stay provider-neutral: any provider-specific interpretation belongs in the
// Rust L477: / provider's own adapter before or after this mapping.
// Rust L532:  Gateways can mirror the same reasoning delta in both fields.
