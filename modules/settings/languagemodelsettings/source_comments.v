// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelsettings

// Original production commentary retained verbatim from the pinned Rust source.
// Rust source line 52
/// The model's name in the provider's API. e.g. claude-3-5-sonnet-latest

// Rust source line 54
/// The model's name in Zed's UI, such as in the model selector dropdown menu in the assistant panel.

// Rust source line 56
/// The model's context window size.

// Rust source line 58
/// A model `name` to substitute when calling tools, in case the primary model doesn't support tool calling.

// Rust source line 65
/// The model's mode (e.g. thinking)

// Rust source line 76
/// Whether to send explicit `cache_control` breakpoints for prompt caching.

// Rust source line 77
/// Leave disabled if the provider rejects requests containing them.

// Rust source line 94
/// The model's name in the Anthropic API. e.g. claude-3-5-sonnet-latest, claude-3-opus-20240229, etc

// Rust source line 96
/// The model's name in Zed's UI, such as in the model selector dropdown menu in the agent panel.

// Rust source line 98
/// The model's context window size.

// Rust source line 100
/// A model `name` to substitute when calling tools, in case the primary model doesn't support tool calling.

// Rust source line 102
/// Configuration of Anthropic's caching API.

// Rust source line 109
/// Whether Anthropic's fast mode is available for this model.

// Rust source line 111
/// The model's mode (e.g. thinking)

// Rust source line 118
/// Custom Converse models. Names are sent exactly as written. Omitted

// Rust source line 119
/// capabilities are inherited from discovery or the models.dev catalog when known.

// Rust source line 121
/// Custom models served through the `bedrock-mantle` endpoint's

// Rust source line 122
/// OpenAI-compatible APIs. Zed does not include built-in Mantle models.

// Rust source line 125
/// A custom Converse endpoint. When nonempty, Zed skips AWS model listing

// Rust source line 126
/// and offers models.dev profiles for the Region plus custom models.

// Rust source line 127
/// Does not change the endpoint for Mantle models.

// Rust source line 132
/// Prefer global inference profiles over geographic profiles. Defaults to

// Rust source line 133
/// false, but a model without a matching geographic profile still uses its

// Rust source line 134
/// global profile. Does not change pinned custom or application profiles.

// Rust source line 136
/// The guardrail identifier (ARN or ID) to apply to Converse inference requests.

// Rust source line 138
/// The guardrail version to use. Defaults to "DRAFT" if not specified.

// Rust source line 175
/// The model id as expected in Bedrock Mantle request bodies, e.g. `openai.gpt-5.5`.

// Rust source line 180
/// The OpenAI-compatible API this model must be called through.

// Rust source line 184
/// Whether this custom Mantle model supports OpenAI reasoning effort parameters.

// Rust source line 190
/// The OpenAI Chat Completions API (`/chat/completions`).

// Rust source line 193
/// The OpenAI Responses API (`/responses`).

// Rust source line 206
/// IMDSv2, PodIdentity, env vars, etc.

// Rust source line 224
/// The model name in the Ollama API (e.g. "llama3.2:latest")

// Rust source line 226
/// The model's name in Zed's UI, such as in the model selector dropdown menu in the agent panel.

// Rust source line 228
/// The Context Length parameter to the model (aka num_ctx or n_ctx)

// Rust source line 230
/// The number of seconds to keep the connection open after the last request

// Rust source line 232
/// Whether the model supports tools

// Rust source line 234
/// Whether the model supports vision

// Rust source line 236
/// Whether to enable think mode

// Rust source line 243
/// Keep model alive for N seconds

// Rust source line 245
/// Keep model alive for a fixed duration. Accepts durations like "5m", "10m", "1h", "1d", etc.

// Rust source line 250
/// Keep model alive until a new model is loaded or until Ollama shuts down

// Rust source line 268
/// Whether to show OpenCode Zen models. Defaults to true.

// Rust source line 270
/// Whether to show OpenCode Go models. Defaults to true.

// Rust source line 300
/// The API protocol to use for this model: "anthropic", "openai_responses", "openai_chat", or "google". Defaults to "openai_chat".

// Rust source line 302
/// The subscription for this model: "zen" or "go". Defaults to Zen.

// Rust source line 304
/// Custom Model API URL to use for this model.

// Rust source line 306
/// Supported reasoning effort levels, for example `["low", "medium", "high"].

// Rust source line 308
/// When using OpenAiChat protocol, whether thinking tokens are sent as a dedicated `reasoning_content` field or inline in message text.

// Rust source line 336
/// Whether to automatically discover models served by the llama.cpp server.

// Rust source line 337
/// Defaults to true.

// Rust source line 340
/// Overrides the context length reported for every llama.cpp model.

// Rust source line 348
/// The model id reported by the llama.cpp server (its `--alias` or the model file path).

// Rust source line 350
/// The model's name in Zed's UI, such as in the model selector dropdown menu in the agent panel.

// Rust source line 352
/// The Context Length parameter to the model (aka n_ctx).

// Rust source line 354
/// Whether the model supports tools.

// Rust source line 356
/// Whether the model supports vision.

// Rust source line 358
/// Whether the model emits reasoning/thinking content.

// Rust source line 564
/// The provider of the language model.

// Rust source line 566
/// The model's name in the provider's API. e.g. claude-3-5-sonnet-20240620

// Rust source line 568
/// The name displayed in the UI, such as in the agent panel model dropdown menu.

// Rust source line 570
/// The size of the context window, indicating the maximum number of tokens the model can process.

// Rust source line 572
/// The maximum number of output tokens allowed by the model.

// Rust source line 574
/// The maximum number of completion tokens allowed by the model (o1-* only)

// Rust source line 576
/// Override this model with a different Anthropic model for tool calls.

// Rust source line 578
/// Indicates whether this custom model supports caching.

// Rust source line 580
/// The default temperature to use for this model.

// Rust source line 583
/// Any extra beta headers to provide when using the model.

// Rust source line 586
/// The model's mode (e.g. thinking)

// Rust source line 649
/// Configuration for caching language model messages.
