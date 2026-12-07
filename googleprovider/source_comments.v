// SPDX-License-Identifier: GPL-3.0-or-later
module googleprovider

// Original production comment token inventory; corresponding logic comments
// also appear beside their translated declarations and algorithms.

// Rust source line 45
/// The maximum number of tokens to use for reasoning. Must be lower than the model's `max_output_tokens`.

// Rust source line 68
// Try GEMINI_API_KEY first as primary, fallback to GOOGLE_AI_API_KEY

// Rust source line 119
/// Drops models fetched with an outdated key or endpoint, cancelling any fetch in flight.

// Rust source line 201
/// Every model this provider offers, keyed by id: the fetched catalog,

// Rust source line 202
/// with settings entries added or overriding fetched ones.

// Rust source line 206
// Empty until authentication succeeds and the first catalog fetch completes.

// Rust source line 219
/// The newest offered Flash-Lite model, else the newest Flash model.

// Rust source line 231
/// The current configuration of `model`, if this provider still offers it.

// Rust source line 378
// Long decode only continues past one response's output limit when the budget allows

// Rust source line 379
// it. Google accepts the whole context window as that budget.

// Rust source line 386
// A thread keeps its effort across model switches, and Gemini rejects levels a model

// Rust source line 387
// doesn't accept, including any level for models that budget thinking by tokens.

// Rust source line 438
/// Converts a settings-defined `available_models` entry into a `google_ai::Model`.
