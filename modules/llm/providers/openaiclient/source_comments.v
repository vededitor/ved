// SPDX-License-Identifier: GPL-3.0-or-later
// Production comments from the pinned source, including the post-test section.
module openaiclient

// Rust line 120
/// The name displayed in the UI, such as in the agent panel model dropdown menu.
// Rust line 410
/// Returns whether the given model supports the `parallel_tool_calls` parameter.
// Rust line 411
///
// Rust line 412
/// If the model does not support the parameter, do not pass it up, or the API will return an error.
// Rust line 441
/// Returns whether the given model supports the `prompt_cache_key` parameter.
// Rust line 442
///
// Rust line 443
/// If the model does not support the parameter, do not pass it up.
// Rust line 448
/// Whether this model supports server-side compaction via the
// Rust line 449
/// `context_management` request parameter. OpenAI doesn't publish a
// Rust line 450
/// support matrix, but the GPT-5.5 guide notes compaction is a feature
// Rust line 451
/// shared with GPT-5.4, and the compaction docs exercise the GPT-5.3
// Rust line 452
/// Codex line, so we treat everything from GPT-5.3 onward as supported.
// Rust line 453
///
// Rust line 454
/// <https://developers.openai.com/api/docs/guides/compaction>
// Rust line 484
/// Whether the OpenAI Responses API offers Ultrafast for this model.
// Rust line 493
/// Whether OpenAI's Priority processing tier is available for this model.
// Rust line 494
/// Sourced from <https://openai.com/api-priority-processing/>. The `*-pro`,
// Rust line 495
/// `*-nano`, and legacy `gpt-4` variants are not eligible.
// Rust line 775
/// Whether to enable parallel function calling during tool use.
// Rust line 788
/// Selects the service tier for OpenAI requests.
// Rust line 789
///
// Rust line 790
/// This maps to the top-level `service_tier` field on Responses and Chat
// Rust line 791
/// Completions. `Priority` serializes as `priority` for compatibility, while
// Rust line 792
/// deserialization also accepts the `fast` value echoed by some models.
// Rust line 837
/// Provider-defined reasoning metadata required for replay.
// Rust line 923
/// Provider-defined metadata required to replay a reasoning tool call.
// Rust line 945
/// An error produced while sending an OpenAI-compatible request.
// Rust line 946
///
// Rust line 947
/// Transport and wire-format failures retain their category so callers can
// Rust line 948
/// present an appropriate error or translate it into provider-specific errors.
// Rust line 998
/// A framed Chat Completions server-sent event.
// Rust line 999
///
// Rust line 1000
/// `Done` is distinct from the underlying response body ending so callers can
// Rust line 1001
/// tell whether the server completed the stream according to the protocol.
// Rust line 1004
/// A JSON payload from a `data` field, kept as raw text so consumers can
// Rust line 1005
/// deserialize it into their own wire types in a single pass.
// Rust line 1007
/// The protocol terminator `data: [DONE]`.
// Rust line 1011
/// Sends a non-streaming compatible Chat Completions request.
// Rust line 1012
///
// Rust line 1013
/// The request may use any serializable envelope. The response body is returned
// Rust line 1014
/// as JSON so the caller can deserialize provider-specific extensions.
// Rust line 1015
///
// Rust line 1016
/// # Errors
// Rust line 1017
///
// Rust line 1018
/// Returns [`RequestError`] when request serialization or construction fails,
// Rust line 1019
/// the HTTP request fails, the server returns a non-success status, the response
// Rust line 1020
/// body cannot be read, or the response is not valid JSON.
// Rust line 1077
/// Starts a streaming compatible Chat Completions request.
// Rust line 1078
///
// Rust line 1079
/// The returned stream preserves the distinction between a `[DONE]` event and
// Rust line 1080
/// the response body ending without a protocol terminator.
// Rust line 1081
///
// Rust line 1082
/// # Errors
// Rust line 1083
///
// Rust line 1084
/// Returns [`RequestError`] before streaming begins when request serialization
// Rust line 1085
/// or construction fails, the HTTP request fails, or the server returns a
// Rust line 1086
/// non-success status. The returned stream yields [`RequestError`] when the
// Rust line 1087
/// response body cannot be read or a `data` field is not valid JSON.
// Rust line 1345
// -- Conversions to `language_model_core` types --
