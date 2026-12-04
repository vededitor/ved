// SPDX-License-Identifier: GPL-3.0-or-later
module copilotmodel

// Source comment ledger. Referenced Rust symbols map to the V functions and
// typed native/library adapters in this module.
// Rust L35: Describes a Copilot Chat model as a [`LanguageModel`].
// Rust L99: Streams a completion of `request` from the Copilot Chat model `model`.
// Rust L164: The Copilot proxy doesn't support eager_input_streaming on tools.
// Rust L178: Thinking block binding needs a beta header on
// Rust L179: the upstream Anthropic request, which the
// Rust L180: Copilot proxy controls, so opting in belongs
// Rust L181: server-side.
// Rust L344: Capture reasoning data from the delta (e.g. for Gemini 3)
// Rust L413: Gemini 3 models send reasoning_opaque/reasoning_text that must
// Rust L414: be preserved and sent back in subsequent requests. Emit as
// Rust L415: ReasoningDetails so the agent stores it in the message.
// Rust L570: Record that we already emitted a tool-use stop so we can avoid duplicating
// Rust L571: a Stop event on Completed.
// Rust L932: Extract reasoning_opaque and reasoning_text from reasoning_details
