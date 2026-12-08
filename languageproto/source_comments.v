// SPDX-License-Identifier: GPL-3.0-or-later
module languageproto

// Complete pinned production comment inventory.

//! Handles conversions of `language` items to and from the [`rpc`] protocol.

/// Deserializes a `[text::LineEnding]` from the RPC representation.

/// Serializes a [`text::LineEnding`] to be sent over RPC.

/// Serializes a [`crate::Operation`] to be sent over RPC.

/// Serializes an [`EditOperation`] to be sent over RPC.

/// Serializes an entry in the undo map to be sent over RPC.

/// Splits the given list of operations into chunks.

/// Serializes selections to be sent over RPC.

/// Serializes a [`Selection`] to be sent over RPC.

/// Serializes a [`CursorShape`] to be sent over RPC.

/// Deserializes a [`CursorShape`] from the RPC representation.

/// Serializes a list of diagnostics to be sent over RPC.

/// Serializes an [`Anchor`] to be sent over RPC.

/// Deserializes an [`Range<Anchor>`] from the RPC representation.

// This behavior is currently copied in the collab database, for snapshotting channel notes

/// Deserializes an [`crate::Operation`] from the RPC representation.

/// Deserializes an [`EditOperation`] from the RPC representation.

/// Deserializes an entry in the undo map from the RPC representation.

/// Deserializes a [`Selection`] from the RPC representation.

/// Deserializes a list of diagnostics from the RPC representation.

/// Deserializes an [`Anchor`] from the RPC representation.

/// Returns a `[clock::Lamport`] timestamp for the given [`proto::Operation`].

/// Serializes a [`Transaction`] to be sent over RPC.

/// Deserializes a [`Transaction`] from the RPC representation.

/// Serializes a [`clock::Lamport`] timestamp to be sent over RPC.

/// Deserializes a [`clock::Lamport`] timestamp from the RPC representation.

/// Serializes a range of [`FullOffset`]s to be sent over RPC.

/// Deserializes a range of [`FullOffset`]s from the RPC representation.

/// Deserializes a clock version from the RPC representation.

/// Serializes a clock version to be sent over RPC.
