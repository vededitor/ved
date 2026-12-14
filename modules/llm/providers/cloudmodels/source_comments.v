// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module cloudmodels

// language_models_cloud.rs:L55:C001
// /// Trait for acquiring and refreshing LLM authentication tokens.

// language_models_cloud.rs:L69:C002
// /// Whether the user has consented to upstream providers retaining

// language_models_cloud.rs:L70:C003
// /// inference logs for models that require it (see

// language_models_cloud.rs:L71:C004
// /// [`LanguageModel::requires_data_retention`]).

// language_models_cloud.rs:L75:C005
// /// Why an authenticated request to the Zed LLM service failed before a

// language_models_cloud.rs:L76:C006
// /// response arrived.

// language_models_cloud.rs:L79:C007
// /// The token provider could not supply an LLM token.

// language_models_cloud.rs:L89:C008
// /// Classifies the failure as a completion error for a request to `host`.

// language_models_cloud.rs:L90:C009
// ///

// language_models_cloud.rs:L91:C010
// /// Credential and billing failures while acquiring a token become provider

// language_models_cloud.rs:L92:C011
// /// rejections, so callers can tell them apart from connectivity problems.

// language_models_cloud.rs:L154:C012
// /// Sends an authenticated request to the Zed LLM service, retrying once with

// language_models_cloud.rs:L155:C013
// /// a refreshed token if the server signals that the cached LLM token is

// language_models_cloud.rs:L156:C014
// /// expired or otherwise rejected. Returns the raw response so callers can

// language_models_cloud.rs:L157:C015
// /// inspect headers and stream the body.

// language_models_cloud.rs:L193:C016
// /// The maximum number of tokens to use for reasoning. Must be lower than the model's `max_output_tokens`.

// language_models_cloud.rs:L418:C017
// /// Represents error responses from Zed's cloud API.

// language_models_cloud.rs:L419:C018
// ///

// language_models_cloud.rs:L420:C019
// /// Example JSON for an upstream HTTP error:

// language_models_cloud.rs:L421:C020
// /// ```json

// language_models_cloud.rs:L422:C021
// /// {

// language_models_cloud.rs:L423:C022
// ///   "code": "upstream_http_error",

// language_models_cloud.rs:L424:C023
// ///   "message": "Received an error from the Anthropic API: upstream connect error or disconnect/reset before headers, reset reason: connection timeout",

// language_models_cloud.rs:L425:C024
// ///   "upstream_status": 503

// language_models_cloud.rs:L426:C025
// /// }

// language_models_cloud.rs:L427:C026
// /// ```

// language_models_cloud.rs:L456:C027
// // If there's a status code in the code string (e.g. "upstream_http_429")

// language_models_cloud.rs:L457:C028
// // then use that; otherwise, see if the JSON contains a status code.

// language_models_cloud.rs:L500:C029
// /// Describes a model from the Zed cloud model list.

// language_models_cloud.rs:L563:C030
// // Anthropic invalidates cached messages when `tool_choice` changes.

// language_models_cloud.rs:L582:C031
// // Anthropic cannot offer Fable models with Zero Data Retention

// language_models_cloud.rs:L706:C032
// /// The current configuration of `model`, if the model list still contains it.

// language_models_cloud.rs:L788:C033
// /// Explicit compaction via OpenAI's dedicated compact operation, proxied

// language_models_cloud.rs:L789:C034
// /// through the cloud's `/completions/compact` endpoint.

// language_models_cloud.rs:L806:C035
// // Cloud proxies to OpenAI's own infrastructure, so the resulting

// language_models_cloud.rs:L807:C036
// // compaction state is owned by (and interchangeable with) OpenAI

// language_models_cloud.rs:L808:C037
// // proper, not by the cloud transport.

// language_models_cloud.rs:L888:C038
// /// Compacts `request`'s conversation with the listed model `model`.

// language_models_cloud.rs:L919:C039
// // Unreachable while the `supports_explicit_compaction` guard

// language_models_cloud.rs:L920:C040
// // above holds, but a provider mismatch should degrade to the

// language_models_cloud.rs:L921:C041
// // same unsupported error rather than panic.

// language_models_cloud.rs:L932:C042
// /// Counts `request`'s input tokens for the listed model `model`, or

// language_models_cloud.rs:L933:C043
// /// returns `None` when its upstream provider cannot count them.

// language_models_cloud.rs:L1007:C044
// /// Streams a completion of `request` from the listed model `model`.

// language_models_cloud.rs:L1188:C045
// // A thread keeps its effort across model switches, and Gemini rejects levels a

// language_models_cloud.rs:L1189:C046
// // model doesn't accept, including any level for thinking-budget models.

// language_models_cloud.rs:L1345:C047
// /// A failure while reading the streamed completion response body.

// language_models_cloud.rs:L1346:C048
// ///

// language_models_cloud.rs:L1347:C049
// /// Kept as a typed error (rather than `anyhow::Error`) so the consumer can

// language_models_cloud.rs:L1348:C050
// /// attach the provider name and build a structured

// language_models_cloud.rs:L1349:C051
// /// [`LanguageModelCompletionError`] without a runtime downcast.
