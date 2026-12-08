// SPDX-License-Identifier: GPL-3.0-or-later
module openrouterclient

/// Anthropic's default ephemeral TTL (currently 5 minutes). Refreshes for
/// free on every cache hit.
/// Anthropic's extended ephemeral TTL (currently 1 hour). Costs 2x base
/// input tokens to write, but persists across longer idle gaps.
/// Omitting this field uses the API's default 5-minute TTL.
// OpenRouter returns display names in the format "provider_name: model_name".
// When displayed in the UI, these names can get truncated from the right.
// Since users typically already know the provider, we extract just the model name
// portion (after the colon) to create a more concise and user-friendly label
// for the model dropdown in the agent panel.
/// Failed to construct the HTTP request body
/// Failed to send the HTTP request
/// Failed to deserialize the response from JSON
/// Failed to read from response stream
/// API returned an error response
/// The shared Chat Completions transport failed.
/// OpenRouter reports a rate limit's reset time via `X-RateLimit-Reset` when
/// present, but omits it on some rate-limited responses; a minute is a
/// reasonable default backoff for those.
/// The HTTP status remains distinct from the provider's numeric error code
/// because OpenRouter can report different values for them, and streaming
/// errors do not have their own HTTP response.
// -- Conversions to `language_model_core` types --
