// SPDX-License-Identifier: Apache-2.0
module cloudllmclient

// Preserved production comments from the pinned Rust source.
/// The name of the header used to indicate which version of Zed the client is running.
/// The name of the header used to indicate which edit prediction experiment should be used.
/// The name of the header used to indicate when a request failed due to an
/// expired LLM token.
///
/// The client may use this as a signal to refresh the token.
/// The name of the header used to indicate when a request failed due to an outdated LLM token.
///
/// A token is considered "outdated" when we can't parse the claims (e.g., after adding a new required claim).
///
/// This is distinct from [`EXPIRED_LLM_TOKEN_HEADER_NAME`] which indicates the token's time-based validity has passed.
/// An outdated token means the token's structure is incompatible with the current server expectations.
/// The name of the header used to indicate the usage limit for edit predictions.
/// The name of the header used to indicate the usage amount for edit predictions.
/// The name of the header used to indicate the minimum required Zed version.
///
/// This can be used to force a Zed upgrade in order to continue communicating
/// with the LLM service.
/// The name of the header used by the client to indicate to the server that it supports receiving status messages.
/// The name of the header used by the client to indicate to the server that it supports receiving a "stream_ended" request completion status.
/// The name of the header used by the server to indicate to the client that it supports sending status messages.
/// The name of the header used by the client to indicate that it supports receiving xAI models.
/// The maximum number of edit predictions that can be rejected per request.
/// Whether the user provided consent for sampling this interaction.
/// Info about the git repository state, only present when can_collect_data is true.
/// The trigger for this request.
/// SHA of git HEAD commit at time of prediction.
/// URL of the remote called `origin`.
/// URL of the remote called `upstream`.
/// New requests were triggered before this one completed
/// No edits returned
/// Edits returned, but none remained after interpolation
/// Edits returned, but could not be interpolated after buffer changes
/// A patch was returned, but could not be applied to the buffer
/// The new prediction was preferred over the current one
/// The current prediction was preferred over the new one
/// The current prediction was discarded
/// The current prediction was explicitly rejected by the user
/// Retry duration in seconds.
/// The cloud sends a StreamEnded message when the stream from the LLM provider finishes.
/// Whether thinking can be turned off entirely for this model, allowing
/// clients to offer an "off" choice alongside `supported_effort_levels`.
/// Some models (e.g. Claude Fable 5) always think and cannot honor an
/// "off" request. Only meaningful when `supports_thinking` is `true`.
/// Only used by OpenAI and xAI.
/// Overrides the model-level `supports_disabling_thinking` capability for
/// this effort level when present.
