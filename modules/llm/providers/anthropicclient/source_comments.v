// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production comment ledger from crates/anthropic/src/anthropic.rs.
// Pinned source: 1ee5d079e0c70319134f3579db345be210b808bb.
// Function and type implementations use V ownership; referenced Rust API names
// below identify upstream documentation and map to the accompanying V symbols.
module anthropicclient

// Source line 29
// <https://platform.claude.com/docs/en/build-with-claude/compaction>
// Source line 32
// <https://platform.claude.com/docs/en/build-with-claude/effort-per-message>
// Source line 35
// The smallest input-token trigger Anthropic accepts for compaction.
// Source line 38
// Fast mode availability does not follow model version order.
// Source line 39
// <https://platform.claude.com/docs/en/build-with-claude/fast-mode#feature-availability>
// Source line 51
// Explicit opt-out for models that think by default, used when the Models API
// Source line 52
// doesn't advertise an off mode. Keep this model-specific: Opus 5 accepts
// Source line 53
// `disabled`, but Opus 5.5 rejects it.
// Source line 54
//
// Source line 55
// <https://platform.claude.com/docs/en/build-with-claude/thinking#turning-thinking-off>
// Source line 64
// Whether the model's default opt-out still produces thinking between tools.
// Source line 81
// Mythos Preview accepts manual thinking but still rejects non-default temperature.
// Source line 82
// <https://platform.claude.com/docs/en/build-with-claude/thinking#sampling-parameters>
// Source line 95
// <https://platform.claude.com/docs/en/build-with-claude/preserved-thinking/prefix-checks#outcomes>
// Source line 104
// Checks for models that reject forced tool choice on every request, not
// Source line 105
// request-specific restrictions such as manual extended thinking.
// Source line 106
// <https://platform.claude.com/docs/en/build-with-claude/thinking#response-prefill-and-forced-tool-use>
// Source line 119
// Whether this model accepts system messages inside conversation history.
// Source line 120
//
// Source line 121
// Infer support for newer versions of known model families. The cutoff is
// Source line 122
// family-specific: Sonnet 5 lacks support even though Opus 4.8 has it.
// Source line 123
// <https://platform.claude.com/docs/en/build-with-claude/mid-conversation-system-messages>
// Source line 149
// Only infer from plain versions, not dated snapshots or custom aliases.
// Source line 153
// Whether the Claude API accepts per-message effort for this model.
// Source line 154
//
// Source line 155
// Infer support for newer versions of known families from the earliest model
// Source line 156
// listed in Anthropic's [per-message effort availability table].
// Source line 157
//
// Source line 158
// [per-message effort availability table]: https://platform.claude.com/docs/en/build-with-claude/effort-per-message#availability
// Source line 179
// Capabilities reported by the Anthropic models endpoint for a given model.
// Source line 257
// A model id to substitute when invoking tools, used for models that
// Source line 258
// don't support tool calling natively.
// Source line 260
// Extra `Anthropic-Beta` header values to send with each request.
// Source line 265
// Construct a `Model` from an entry returned by the `/v1/models` listing endpoint.
// Source line 382
// Generate completion with streaming.
// Source line 403
// A validated model entry returned by the Anthropic models listing endpoint.
// Source line 462
// Fetch the list of models available to the current API key. The returned
// Source line 463
// models are constructed by feeding each raw entry through
// Source line 464
// [`Model::from_listed`].
// Source line 465
//
// Source line 466
// See https://docs.claude.com/en/api/models-list.
// Source line 515
// Generate completion without streaming.
// Source line 548
// Estimates input tokens without generating a message.
// Source line 549
//
// Source line 550
// Anthropic's estimate may differ slightly from usage reported during generation.
// Source line 689
// An individual rate limit.
// Source line 720
// <https://docs.anthropic.com/en/api/rate-limits#response-headers>
// Source line 732
// Check if any rate limit headers exist
// Source line 757
// Parses the Retry-After header value as an integer number of seconds (anthropic always uses
// Source line 758
// seconds). Note that other services might specify an HTTP date or some other format for this
// Source line 759
// header. Returns `None` if the header is not present or cannot be parsed.
// Source line 815
// Some proxies and gateways append `data: [DONE]` as a
// Source line 816
// stream-termination sentinel (an OpenAI convention).
// Source line 817
// It is not part of the Anthropic streaming spec and is
// Source line 818
// not valid JSON, so skip it to avoid a spurious
// Source line 819
// deserialization error.
// Source line 847
// Anthropic's default ephemeral TTL (currently 5 minutes). Refreshes for
// Source line 848
// free on every cache hit.
// Source line 851
// Anthropic's extended ephemeral TTL (currently 1 hour). Costs 2x base
// Source line 852
// input tokens to write, but persists across longer idle gaps.
// Source line 861
// Omitted (None) means the API's default 5-minute TTL. Anthropic requires
// Source line 862
// that cache entries with longer TTLs appear before shorter ones in the
// Source line 863
// prefix order (tools → system → messages).
// Source line 927
// Opaque metadata from a prior compaction that must be round-tripped
// Source line 928
// verbatim for Anthropic to recognize the block.
// Source line 1017
// Explicitly turns thinking off. Some models only accept it at effort
// Source line 1018
// `high` or below.
// Source line 1020
// The lowest thinking setting, for models that think by default but
// Source line 1021
// reject [`Thinking::Disabled`] (Claude Sonnet 5.5).
// Source line 1033
// Controls for models that bind thinking blocks to the request prefix (see
// Source line 1034
// [`binds_thinking_blocks_to_prefix`]). Requires the
// Source line 1035
// [`THINKING_BINDING_CONTROLS_BETA_HEADER`] beta header.
// Source line 1044
// Drop an invalidated thinking block and continue, instead of rejecting
// Source line 1045
// the request with a 400.
// Source line 1074
// Server-side context management configuration.
// Source line 1075
//
// Source line 1076
// <https://platform.claude.com/docs/en/build-with-claude/compaction>
// Source line 1082
// A context management edit strategy.
// Source line 1090
// Stops after emitting the compaction block instead of continuing the response.
// Source line 1096
// When to trigger server-side compaction.
// Source line 1116
// Top-level cache_control opts into Anthropic's automatic prompt caching.
// Source line 1117
// When set, Anthropic places the cache breakpoint on the last cacheable block
// Source line 1118
// in the request (covering tools + system + the full conversation prefix), so
// Source line 1119
// we don't have to micromanage per-block breakpoints ourselves.
// Source line 1140
// Input counted by Anthropic, excluding generation and service settings.
// Source line 1170
// Configures this request to stop after native compaction.
// Source line 1171
//
// Source line 1172
// Tool definitions remain in the request so the trigger observes the same
// Source line 1173
// context and prompt-cache prefix as normal generation. Tool choice is
// Source line 1174
// disabled because explicit compaction must only produce replacement
// Source line 1175
// context.
// Source line 1176
//
// Source line 1177
// Claude 4.6 and later reject requests ending in an assistant message as
// Source line 1178
// unsupported prefill, so completed conversations receive a final user
// Source line 1179
// turn that requests compaction.
// Source line 1238
// Per-sampling token counts returned when the compaction beta is enabled.
// Source line 1239
//
// Source line 1240
// The top-level token fields exclude compaction iterations, so total
// Source line 1241
// billable usage is the sum across all iterations.
// Source line 1282
// Changes the API made to the request before the model read it. Only sent
// Source line 1283
// with the [`THINKING_BINDING_CONTROLS_BETA_HEADER`] beta header.
// Source line 1346
// Failed to serialize the HTTP request body to JSON
// Source line 1349
// Failed to construct the HTTP request body
// Source line 1352
// Failed to send the HTTP request
// Source line 1355
// Failed to deserialize the response from JSON
// Source line 1358
// Failed to read from response stream
// Source line 1361
// HTTP error response from the API
// Source line 1367
// Rate limit exceeded
// Source line 1373
// Server overloaded
// Source line 1379
// API returned an error response
// Source line 1394
// An Anthropic API error code.
// Source line 1395
// <https://docs.anthropic.com/en/api/errors#http-errors>
// Source line 1399
// 400 - `invalid_request_error`: There was an issue with the format or content of your request.
// Source line 1401
// 401 - `authentication_error`: There's an issue with your API key.
// Source line 1403
// 402 - `billing_error`: There's an issue with the account's billing.
// Source line 1405
// 403 - `permission_error`: Your API key does not have permission to use the specified resource.
// Source line 1407
// 404 - `not_found_error`: The requested resource was not found.
// Source line 1409
// 409 - `conflict_error`: The request conflicts with the current state of the resource.
// Source line 1411
// 413 - `request_too_large`: Request exceeds the maximum allowed number of bytes.
// Source line 1413
// 429 - `rate_limit_error`: Your account has hit a rate limit.
// Source line 1415
// 504 - `timeout_error`: Anthropic's gateway timed out while processing the request.
// Source line 1417
// 500 - `api_error`: An unexpected error has occurred internal to Anthropic's systems.
// Source line 1419
// 529 - `overloaded_error`: Anthropic's API is temporarily overloaded.
// Source line 1446
// -- Conversions from/to `language_model_core` types --
// Source line 1551
// Anthropic sends credit exhaustion as invalid_request_error rather than
// Source line 1552
// the billing_error documented at https://platform.claude.com/docs/en/api/errors.
