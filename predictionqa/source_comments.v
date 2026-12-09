// SPDX-License-Identifier: GPL-3.0-or-later
module predictionqa

// Original production comments from the pinned Rust source. Adapted explanations
// accompany the corresponding V logic; this ledger preserves exact provenance.

// Rust source line 1
//! Quality assessment of predictions using LLM-as-a-judge.

// Rust source line 2
//!

// Rust source line 3
//! This module uses LLM Batch APIs to evaluate prediction quality.

// Rust source line 4
//! Caching is handled by the underlying client.

// Rust source line 21
/// Arguments for the QA command.

// Rust source line 24
/// Use synchronous API instead of batch

// Rust source line 28
/// Which LLM provider to use (anthropic or openai)

// Rust source line 40
/// Result of QA evaluation for a single prediction.

// Rust source line 43
/// Free-form reasoning from the judge.

// Rust source line 47
/// Does the prediction undo/revert changes the user intentionally made?

// Rust source line 51
/// Confidence score (1-5) for user acceptance likelihood.

// Rust source line 55
/// The raw response from the model.

// Rust source line 59
/// Error message if parsing or request failed.

// Rust source line 64
/// Build the assessment prompt for an example.

// Rust source line 161
/// Run QA evaluation for a single example.

// Rust source line 280
/// Sync batches for QA (upload pending requests, download finished results).
