// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

// Exact Rust comment tokens, indexed by their pinned source line.

// Rust source line 76
/// Structured input for counting, including images and tool definitions.

// Rust source line 129
/// Packages a canonical replacement window into opaque provider state owned by

// Rust source line 130
/// `owner`.

// Rust source line 131
///

// Rust source line 132
/// Several backends speak the OpenAI Responses protocol (OpenAI itself, Zed

// Rust source line 133
/// Cloud's OpenAI models, OpenAI-compatible endpoints, and others), but their

// Rust source line 134
/// encrypted compaction items are not interchangeable: only the backend that

// Rust source line 135
/// produced an item can decrypt it. The owner recorded here is what

// Rust source line 136
/// [`provider_compaction_items`] later compares against, so it must identify

// Rust source line 137
/// the backend whose infrastructure produced the items, not merely the wire

// Rust source line 138
/// protocol.

// Rust source line 151
/// Recovers the canonical replacement window from `state` if it is owned by

// Rust source line 152
/// `owner`, or `None` when the state belongs to a different backend and the

// Rust source line 153
/// caller should fall back to replaying the full transcript.

// Rust source line 256
/// Server-side context management configuration.

// Rust source line 257
///

// Rust source line 258
/// <https://developers.openai.com/api/docs/guides/compaction>

// Rust source line 436
/// Payload of the top-level `error` SSE event from the Responses API.

// Rust source line 437
///

// Rust source line 438
/// OpenAI's spec documents the error fields as being at the top level of the

// Rust source line 439
/// event, but in practice the API often nests them under an `error` object.

// Rust source line 708
/// Deserialization-only catch-all; must never be serialized back to the API.

// Rust source line 809
/// Counts structured input, including images and tools, without generating output.

// Rust source line 1048
// No synthesized deltas; the `OutputItemDone`

// Rust source line 1049
// event pushed below carries the full item.
