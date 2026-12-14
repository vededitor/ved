// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioprovider

// Rust line 90
// As a proxy for the server being "authenticated", we'll check if its up by fetching the models

// Rust line 176
// If any cause in the error chain is an std::io::Error with

// Rust line 177
// ErrorKind::ConnectionRefused, treat this as "credentials not found"

// Rust line 178
// (i.e. LM Studio not running).

// Rust line 266
/// Every model this provider offers, keyed by id: the models LM Studio

// Rust line 267
/// reports, with settings entries added or overriding reported ones.

// Rust line 295
/// The current configuration of `model`, if this provider still offers it.

// Rust line 329
// We shouldn't try to select default model, because it might lead to a load call for an unloaded model.

// Rust line 330
// In a constrained environment where user might not have enough resources it'll be a bad UX to select something

// Rust line 331
// to load by default.

// Rust line 336
// See explanation for default_model.

// Rust line 504
// In LM Studio you can configure specific settings you'd like to use for your model.

// Rust line 505
// For example Qwen3 is recommended to be used with 0.7 temperature.

// Rust line 506
// It would be a bad UX to silently override these settings from Zed, so we pass no temperature as a default.

// Rust line 731
// Clear API key when URL changes since keys are URL-specific
