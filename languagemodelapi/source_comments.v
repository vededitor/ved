// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelapi

// Original production documentation retained next to the translated API.
// `futures::channel::mpsc` parks a full sender behind a `std` mutex that the
// receiver also locks, which traps when the receiver polls on the browser's
// main thread.
/// The outcome of an explicit [`LanguageModel::compact`] request.
/// The replacement context to persist and use in subsequent requests.
/// Token usage of the compaction request itself, as reported by the
/// provider.
// Has complete token usage after the stream has finished
/// A language model offered by a [`LanguageModelProvider`].
///
/// This is plain data: identity, capabilities, and limits. Everything that
/// talks to a backend (streaming completions, counting tokens, compaction)
/// lives on the provider, which is handed the model it should serve and
/// resolves its own configuration for it by `id`. Find that provider with
/// [`LanguageModelRegistry::provider_for_model`].
/// Identifies the model within its provider. Stable across provider
/// refreshes; the name and capabilities may change.
/// The provider that ultimately serves requests, when it differs from
/// `provider_id` (for example, a model offered through a gateway).
/// Whether this model is the "latest", so we can highlight it in the UI.
/// Why the model is currently disabled, if it is.
/// Whether requests to this model require the user to consent to the
/// upstream provider retaining inference logs (i.e. the model cannot be
/// offered with Zero Data Retention).
/// When this model refuses a request, the model ID to fall back to (same provider).
/// Information about the cost of using this model, if available.
/// Whether thinking can be turned off entirely for this model. Some
/// models (e.g. Claude Fable 5) always think and cannot honor an "off"
/// request. Only meaningful when `supports_thinking` is `true`.
/// Whether instruction updates can retain their positions in conversation history.
/// The effort levels that can be used when thinking.
/// Whether this model supports provider-side automatic context
/// compaction (requested via `LanguageModelRequest::compact_at_tokens`).
/// Whether native compaction honors `LanguageModelRequest::max_output_tokens`.
/// The provider-enforced input size required for explicit compaction.
/// How Zed builds prompt-based compaction requests. This does not affect
/// provider-native compaction.
/// Whether this model or provider supports streaming tool calls.
/// Whether this model/provider reports accurate split input/output token
/// counts. When true, the UI may show separate input/output token indicators.
/// The model's context-window capacity.
/// The input ceiling before reserving output from any shared window.
/// Equals `max_token_count` unless the model has a separate prompt limit.
/// Preserve tools, system instructions, conversation history, and reasoning
/// settings while disabling tool calls. Providers must only opt in when
/// `tool_choice: none` is enforced without invalidating that cached prefix.
/// Which [`LanguageModelToolChoice`] values a model accepts.
/// Creates a model with the given identity and conservative defaults for
/// every capability. Providers override the capabilities they support
/// with struct update syntax.
/// Whether thinking can be turned off at the selected effort level.
/// Returns the default effort level to use when thinking.
/// Returns the input ceiling before reserving output from any shared window.
/// Returns the combined input and output ceiling, if one applies.
///
/// This shares the context window with output.
/// The error for a request to `model` when its provider doesn't offer it.
/// Either a built-in icon name or a path to an external SVG.
/// A built-in icon from Zed's icon set.
/// Path to a custom SVG icon file.
/// Sends requests to a provider's models.
/// Streams a completion of `request` from `model`, which must be one of
/// this provider's models.
/// Streams the text of a completion of `request` from `model`.
/// Completes `request` from `model`, resolving to its first complete tool use.
/// Counts request input without generating output, when supported by the provider.
///
/// Counts may be estimates and differ from subsequent measured usage. Callers
/// choose the content to count; this does not infer which input is already
/// covered by a previous usage report. Unsupported providers return `None`.
/// Compacts `request` into replacement context, for models that report
/// [`LanguageModel::supports_explicit_compaction`].
/// The API key used to serve `model`, if this provider uses one.
/// Copy shown when this provider rejects a request as unauthenticated
/// (HTTP 401). The default assumes API-key authentication; providers using
/// other mechanisms (account or subscription based auth) should override
/// this so users aren't told to check an API key they don't have.
/// Copy shown when a request fails because no credentials are configured
/// for this provider. The default assumes API-key authentication;
/// providers using other mechanisms (account or subscription based auth)
/// should override this.
/// Copy shown the first time a user enables fast mode for a model from
/// this provider. Returning `None` skips the confirmation prompt and lets
/// the toggle apply silently.
/// A provider's settings UI, modeled as mutually exclusive presentation modes.
/// A live snapshot of a single-API-key provider's credential state, used by the
/// settings UI to render the provider's "API Key" section.
/// The subtitle rendered beneath a provider's name when its configuration is
/// shown inline.
/// A clickable "Where to find key" link pointing at the given URL, for
/// API-key based providers.
/// Plain descriptive text, e.g. explaining a sign-in based provider.
/// Provider-specific copy shown the first time a user enables fast mode.
/// Cost per 1,000 input and output tokens
/// Cost per request
