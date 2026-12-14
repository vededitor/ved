// SPDX-License-Identifier: GPL-3.0-or-later
module bedrockclient

// Original production comments from the pinned Rust source.
// The SDK field is an i32, and "as" would wrap a large limit into a negative one.
/// `None` sends the explicit opt-out, `reasoning.effort = "none"`.
/// Explicitly turns thinking off. Required by Claude Opus 5 and Haiku 5.5,
/// where adaptive thinking runs by default when the `thinking` field is
/// omitted; only accepted at effort `high` or below.
///
/// <https://docs.aws.amazon.com/bedrock/latest/userguide/model-card-anthropic-claude-opus-5.html>
/// The lowest thinking setting, for models that think by default but
/// reject [`Thinking::Disabled`] (Claude Sonnet 5.5).
/// Converts the request's thinking configuration into the
/// `additionalModelRequestFields` entries understood by the model on
/// the Converse API.
// Opus 5.5 and Fable 5.1 bind replayed thinking to the prefix, which Zed can change.
// On Claude Opus 5 omitting the `thinking` field means adaptive
// thinking runs by default, so turning it off requires this
// explicit opt-out. No effort is attached: `disabled` combined
// with effort `xhigh`/`max` is rejected with a 400.
/// The output limit. Bedrock applies its own default when this is unset.
/// System content blocks in prefix order. Typically `[Text(...)]` or, when
/// the model supports prompt caching, `[Text(...), CachePoint(...)]` so the
/// system prompt anchors its own cache prefix independent of tools and
/// messages.
