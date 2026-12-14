// SPDX-License-Identifier: GPL-3.0-or-later
module googlecompletion

// Exact pinned source comments; functional adaptations appear beside the corresponding V logic.
// Rust line 107
// The API expects a valid JSON object
// Rust line 181
// Google AI doesn't have a system role
// Rust line 307
// Streamed chunks carry an empty `usageMetadata` until the final one.
// Rust line 308
// Reporting usage before the prompt count is known would show zero context.
// Rust line 342
// A long decode continues in another request, whose counts start over.
// Rust line 415
// Normalize empty string signatures to None
// Rust line 438
// Even when Gemini wants to use a Tool, the API
// Rust line 439
// responds with `finish_reason: STOP`
// Rust line 470
/// Later long decode hops count everything generated so far as input again. That's already in
// Rust line 471
/// the output counts, so the first hop's input counts are kept to avoid overstating the context.
