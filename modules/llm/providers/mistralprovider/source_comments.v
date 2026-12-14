// SPDX-License-Identifier: GPL-3.0-or-later
module mistralprovider

// Exact pinned source comments; adaptations are explained at the corresponding V logic.
// Rust line 128
/// Every model this provider offers, keyed by id: the built-in models,
// Rust line 129
/// with settings entries added or overriding built-in ones.
// Rust line 158
/// The current configuration of `model`, if this provider still offers it.
// Rust line 389
// Tool use is not supported in User messages for Mistral
// Rust line 421
// Mistral API returns a 400 if there's neither content nor tool_calls
// Rust line 474
// Tool results are not supported in Assistant messages
// Rust line 507
// Images and tools are not supported in System messages
// Rust line 573
// Explicitly disable thinking rather than relying on the API's
// Rust line 574
// default.
// Rust line 577
// Models for which thinking can't be disabled will reject
// Rust line 578
// "none" as the `reasoning_effort` value. Omitting the field is
// Rust line 579
// the only way to request the API's default effort.
// Rust line 648
// We currently don't emit a separate event for images in responses.
