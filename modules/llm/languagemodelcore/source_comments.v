// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelcore

// Complete original production comment ledger, attached by Rust source line.
// Rust line 34
// /// The events of a streaming completion, as produced by a provider.
// Rust line 40
// /// A completion event from a language model.
// Rust line 69
// /// Transformations the provider applied or flagged while processing the request.
// Rust line 73
// /// Provider-reported refusal metadata, not an inferred content classification.
// Rust line 77
// /// Only categories explicitly identified as blocking; empty means unavailable.
// Rust line 89
// /// A provider-reported transformation or mismatch affecting request content.
// Rust line 92
// /// Provider-specific transformation type, including unrecognized future types.
// Rust line 95
// /// Provider-specific location, such as `messages.1.content.0`.
// Rust line 97
// /// Provider-specific reason, such as `prefix_binding_mismatch`.
// Rust line 103
// /// A streamed response has started producing replacement context.
// Rust line 105
// /// A chunk of a natural-language summary, suitable for incremental display.
// Rust line 107
// /// The complete context to persist and use in subsequent requests.
// Rust line 109
// /// The provider abandoned the compaction without producing replacement
// Rust line 110
// /// context. This is a documented outcome, not a protocol error: the
// Rust line 111
// /// conversation simply continues on the uncompacted transcript.
// Rust line 143
// /// Normalized semantic classification of a provider-originated rejection.
// Rust line 144
// ///
// Rust line 145
// /// Each language model provider reports failures with its own wire format
// Rust line 146
// /// (Anthropic's `error.type` strings, OpenRouter's numeric codes, Zed cloud's
// Rust line 147
// /// `upstream_http_*` codes, ...). Callers that need to react to a rejection's
// Rust line 148
// /// meaning — deciding whether to retry, which message to show — shouldn't
// Rust line 149
// /// have to match on every provider's raw vocabulary. Wire-level parsing stays
// Rust line 150
// /// local to each provider crate, but is mapped once into this shared
// Rust line 151
// /// category so the rest of Zed only needs to understand one vocabulary.
// Rust line 152
// ///
// Rust line 153
// /// A category does not replace `ProviderRejection`'s `status`, `code`, and
// Rust line 154
// /// `message` fields: those are always preserved verbatim alongside it so a
// Rust line 155
// /// caller can fall back to them for a category that doesn't need special
// Rust line 156
// /// handling (`Other`) or for diagnostics.
// Rust line 159
// /// The request exceeded the model's context window, optionally including
// Rust line 160
// /// the provider-reported token count.
// Rust line 164
// /// The provider rejected previously-generated opaque content (e.g.
// Rust line 165
// /// encrypted reasoning state) as invalid or unreadable.
// Rust line 178
// /// No known semantic applies; callers should fall back to `status`/`code`.
// Rust line 183
// /// Classifies a rejection from an HTTP status that the provider actually
// Rust line 184
// /// returned, with message inspection for ambiguous bad-request responses.
// Rust line 190
// // Anthropic reports a context-window overflow as HTTP 400 with a
// Rust line 191
// // "prompt is too long" message rather than HTTP 413, so a
// Rust line 192
// // bad request must be sniffed for both providers' phrasings.
// Rust line 213
// // There is no `StatusCode` variant for the unofficial HTTP 529
// Rust line 214
// // ("the service is overloaded"), but providers such as
// Rust line 215
// // Anthropic send it in practice. See https://http.dev/529
// Rust line 225
// /// The model requires the user to consent to the upstream provider
// Rust line 226
// /// retaining inference logs (see `LanguageModel::requires_data_retention`)
// Rust line 227
// /// and that consent has not been given.
// Rust line 235
// /// A rejection reported by the language model provider itself, as
// Rust line 236
// /// opposed to a transport or plumbing failure on Zed's side.
// Rust line 237
// ///
// Rust line 238
// /// `status` and `code` are preserved verbatim from the provider's
// Rust line 239
// /// response even when `category` already gives them a known meaning, so
// Rust line 240
// /// callers that need the raw wire details (diagnostics, provider-specific
// Rust line 241
// /// workarounds) never lose them.
// Rust line 284
// /// The provider no longer offers a model with this id, for example after
// Rust line 285
// /// its settings or fetched model list changed.
// Rust line 397
// /// Builds a [`LanguageModelCompletionError::ProviderRejection`] from raw
// Rust line 398
// /// provider response fields and the category assigned by its adapter.
// Rust line 417
// /// Whether retrying the same request after a delay may succeed.
// Rust line 450
// /// Returns the delay before a retry attempt, honoring a provider-supplied
// Rust line 451
// /// delay before falling back to exponential backoff from five to forty
// Rust line 452
// /// seconds.
// Rust line 453
// ///
// Rust line 454
// /// `attempt` is one-based. Provider rejections that are not classified as
// Rust line 455
// /// transient, and error kinds without shared retry semantics, return
// Rust line 456
// /// `None`.
// Rust line 514
// // OpenAI sometimes returns 404 during service disruptions instead of a server-error status.
// Rust line 515
// // Retrying adds only bounded delay and network traffic when the endpoint is genuinely absent,
// Rust line 516
// // while potentially hiding a spurious failure from the user when the outage is transient.
// Rust line 637
// /// Thought signature the model sent us. Some models require that this
// Rust line 638
// /// signature be preserved and sent back in conversation history for validation.
// Rust line 703
// /// Typed parsing for JSON tool inputs; freeform (Text) inputs always error.
// Rust line 704
// ///
// Rust line 705
// /// Callers wanting the raw value should use [`Self::as_json`] or [`Self::into_json`].
// Rust line 738
// /// An error that occurred when trying to authenticate the language model provider.
// Rust line 821
// /// Settings-layer–free model mode enum.
// Rust line 822
// ///
// Rust line 823
// /// Mirrors the shape of `settings_content::ModelMode` but lives here so that
// Rust line 824
// /// crates below the settings layer can reference it.
// Rust line 836
// /// Settings-layer–free reasoning-effort enum.
// Rust line 837
// ///
// Rust line 838
// /// Mirrors the shape of `settings_content::OpenAiReasoningEffort` but lives
// Rust line 839
// /// here so that crates below the settings layer can reference it.
