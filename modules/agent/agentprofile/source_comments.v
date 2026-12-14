// SPDX-License-Identifier: GPL-3.0-or-later
module agentprofile

// Original production comments from the pinned Rust source. Adapted explanations
// accompany the corresponding V logic; this ledger preserves exact provenance.

// Rust source line 44
/// Saves a new profile to the settings.

// Rust source line 56
// Copy toggles from the base profile so the new profile starts with familiar defaults.

// Rust source line 69
// Preserve the base profile's model preference when cloning into a new profile.

// Rust source line 92
/// Returns a map of AgentProfileIds to their names

// Rust source line 102
/// A profile for the Zed Agent that controls its behavior.

// Rust source line 105
/// The name of the profile.

// Rust source line 110
/// Default language model to apply when this profile becomes active.

// Rust source line 119
/// Whether the built-in profile with the given id still matches the shipped

// Rust source line 120
/// default — i.e. the user has neither customized the built-in profile nor

// Rust source line 121
/// shadowed it with a custom profile of the same id. Custom profile ids are

// Rust source line 122
/// never considered unmodified defaults.
