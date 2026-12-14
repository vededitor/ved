// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicprovider

// Exact production comment ledger for the pinned Rust source.
// The corresponding logic comments also appear next to the V implementation.

// Rust source line 34
/// Extend Zed's list of Anthropic models.

// Rust source line 36
/// User-configured headers added to every Anthropic request.

// Rust source line 197
/// Every model this provider offers, keyed by id: the fetched list, with

// Rust source line 198
/// settings entries added or overriding fetched ones.

// Rust source line 202
// Models reported by Anthropic's `/v1/models` endpoint are the

// Rust source line 203
// primary source. The list will be empty until authentication has

// Rust source line 204
// succeeded and the first fetch completes.

// Rust source line 209
// User-defined `available_models` from settings can either add

// Rust source line 210
// entirely new entries or override fields on a fetched model with

// Rust source line 211
// the same id (e.g. enable Fast mode or set a tool override).

// Rust source line 220
/// Describes the offered model with `id`.

// Rust source line 225
/// The current configuration of `model`, if this provider still offers it.

// Rust source line 316
// Pick the highest-version Sonnet we know about; otherwise the first

// Rust source line 317
// Claude model returned. Returning `None` until the fetch completes

// Rust source line 318
// matches the Ollama provider's behavior.

// Rust source line 549
/// Pick the model from `models` whose id starts with the earliest matching

// Rust source line 550
/// prefix in `preferred_prefixes`. Within a single prefix bucket the model

// Rust source line 551
/// with the lexicographically greatest id wins, which roughly corresponds to

// Rust source line 552
/// the highest version since Anthropic ids embed dated suffixes.

// Rust source line 569
/// Convert a settings-defined `available_models` entry into an `anthropic::Model`.
