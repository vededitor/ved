// SPDX-License-Identifier: GPL-3.0-or-later
module openrouterprovider

// Complete original production comment ledger, attached by Rust source line.
// Rust line 197
// /// Every model this provider lists, in order: the fetched list, with
// Rust line 198
// /// settings entries replacing fetched ones of the same name or appended.
// Rust line 243
// /// The listed model with `id`, or the built-in default model when `id`
// Rust line 244
// /// names it, even if the fetched list doesn't include it.
// Rust line 255
// /// The current configuration of `model`, if this provider still offers it.
// Rust line 459
// // Anthropic models via OpenRouter don't accept reasoning_details being echoed back
// Rust line 460
// // in requests - it's an output-only field for them. However, Gemini models require
// Rust line 461
// // the thought signatures to be echoed back for proper reasoning chain continuity.
// Rust line 462
// // Note: OpenRouter's model API provides an `architecture.tokenizer` field (e.g. "Claude",
// Rust line 463
// // "Gemini") which could replace this ID prefix check, but since this is the only place
// Rust line 464
// // we need this distinction, we're just using this less invasive check instead.
// Rust line 465
// // If we ever have a more formal distionction between the models in the future,
// Rust line 466
// // we should revise this to use that instead.
// Rust line 467
// // OpenRouter aliases are prefixed with `~` (e.g. `~anthropic/claude-sonnet-latest`).
// Rust line 578
// // OpenRouter's top-level automatic cache_control restricts routing to
// Rust line 579
// // Anthropic direct; explicit block breakpoints also work on Bedrock and Vertex.
