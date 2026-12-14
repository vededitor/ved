module opencodecompletion

// Rust line 1
//! Completion dispatch for OpenCode's advertised API protocols.

// Rust line 2
//!

// Rust line 3
//! Callers supply credentials, provider identity, and transport configuration,

// Rust line 4
//! keeping application settings and UI dependencies outside this crate.

// Rust line 25
/// Transport and identity for a completion, independent of application settings.

// Rust line 35
/// Converts a request and streams it using the model's advertised protocol.

// Rust line 36
///

// Rust line 37
/// Errors retain provider details for the caller's presentation and retry policy.

// Rust line 63
// OpenCode's Anthropic endpoint rejects the thinking-binding beta option.

// Rust line 170
/// Keeps DeepSeek's required reasoning field on every assistant message.

// Rust line 171
///

// Rust line 172
/// Empty reasoning is not retained in conversation history, but DeepSeek still

// Rust line 173
/// requires the field when replaying an assistant tool call.
