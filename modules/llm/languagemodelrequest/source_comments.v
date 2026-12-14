// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelrequest

// Complete original production comment archive. Implementation comments use V names.
// Rust source line 11
// /// Dimensions of a `LanguageModelImage`
// Rust source line 20
// /// A base64-encoded PNG image.
// Rust source line 37
// /// Parse Self from a JSON object with case-insensitive field names
// Rust source line 74
// /// The raw tool output, if available, often for debugging or extra state for replay
// Rust source line 79
// /// Concatenates all `Text` parts of the content, ignoring non-text parts.
// Rust source line 90
// /// Returns true when there are no content parts, or every part is empty.
// Rust source line 95
// /// Returns an iterator over all the images presents in the content parts.
// Rust source line 104
// /// Serde helper that accepts both the legacy single-value shape and the new
// Rust source line 105
// /// array shape for `LanguageModelToolResult::content`, and normalizes both to
// Rust source line 106
// /// `Vec<LanguageModelToolResultContent>`.
// Rust source line 163
// // 1. Try as plain string
// Rust source line 168
// // 2. Try as object
// Rust source line 179
// // Accept wrapped text format: { "type": "text", "text": "..." }
// Rust source line 189
// // Check for wrapped Text variant: { "text": "..." }
// Rust source line 198
// // Check for wrapped Image variant: { "image": { "source": "...", "size": ... } }
// Rust source line 209
// // Try as direct Image
// Rust source line 263
// /// The upstream vendor, independent of the route used to reach it.
// Rust source line 285
// /// Captured reasoning selection at this system-message boundary.
// Rust source line 296
// /// Opaque state the producing backend needs round-tripped alongside
// Rust source line 297
// /// the summary (e.g. Anthropic's `encrypted_content`). `None` when the
// Rust source line 298
// /// summary stands alone.
// Rust source line 305
// /// Opaque context produced by a provider's native compaction mechanism.
// Rust source line 306
// ///
// Rust source line 307
// /// Only the provider identified by `provider_id` may interpret `payload`.
// Rust source line 308
// /// `format` lets that provider evolve its representation without exposing it
// Rust source line 309
// /// through the shared language model API.
// Rust source line 374
// /// Leading system messages form the initial prompt; later ones update the conversation.
// Rust source line 375
// ///
// Rust source line 376
// /// Supporting providers preserve later system messages at their position.
// Rust source line 377
// /// Other providers may flatten them into the initial instructions.
// Rust source line 495
// /// Provider cache affinity, independent of conversation and transport session identity.
// Rust source line 496
// ///
// Rust source line 497
// /// Supporting providers fall back to `thread_id` when absent for legacy callers.
// Rust source line 512
// /// An output-token ceiling, including reasoning tokens where the provider counts them.
// Rust source line 513
// ///
// Rust source line 514
// /// Providers must forward this limit (clamped to a known model maximum), or reject
// Rust source line 515
// /// capped requests when unsupported. `None` preserves the provider's default.
// Rust source line 521
// /// Combines the request's output limit with the model's output limit.
