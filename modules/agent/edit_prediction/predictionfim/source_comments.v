// SPDX-License-Identifier: GPL-3.0-or-later
module predictionfim

// Source comment inventory retained alongside the translated implementation.

// Rust source line 171:
/// Infers the FIM prompt format from an Ollama/OpenAI-compatible model name.

// Rust source line 172:
/// Returns `None` if the model isn't a known FIM-capable model.

// Rust source line 225:
// OpenAI-compatible servers such as vLLM reject requests with more than 4 stop

// Rust source line 226:
// sequences, so each format may only list up to 4 tokens.
