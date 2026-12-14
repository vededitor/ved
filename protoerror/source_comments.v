// SPDX-License-Identifier: GPL-3.0-or-later
module protoerror

// /// Some helpers for structured error handling.
// ///
// /// The helpers defined here allow you to pass type-safe error codes from
// /// the collab server to the client; and provide a mechanism for additional
// /// structured data alongside the message.
// ///
// /// When returning an error, it can be as simple as:
// ///
// /// `return Err(Error::Forbidden.into())`
// ///
// /// If you'd like to log more context, you can set a message. These messages
// /// show up in our logs, but are not shown visibly to users.
// ///
// /// `return Err(Error::Forbidden.message("not an admin").into())`
// ///
// /// If you'd like to provide enough context that the UI can render a good error
// /// message (or would be helpful to see in a structured format in the logs), you
// /// can use .with_tag():
// ///
// /// `return Err(Error::WrongReleaseChannel.with_tag("required", "stable").into())`
// ///
// /// When handling an error you can use .error_code() to match which error it was
// /// and .error_tag() to read any tags.
// ///
// /// ```ignore
// /// use proto::{ErrorCode, ErrorExt};
// ///
// /// match err.error_code() {
// ///   ErrorCode::Forbidden => alert("I'm sorry I can't do that."),
// ///   ErrorCode::WrongReleaseChannel =>
// ///     alert(format!("You need to be on the {} release channel.", err.error_tag("required").unwrap())),
// ///   ErrorCode::Internal => alert("Sorry, something went wrong"),
// /// }
// /// ```
// ///
// /// ErrorCodeExt provides some helpers for structured error handling.
// ///
// /// The primary implementation is on the proto::ErrorCode to easily convert
// /// that into an anyhow::Error, which we use pervasively.
// ///
// /// The RpcError struct provides support for further metadata if needed.
// /// Return an anyhow::Error containing this.
// /// (useful in places where .into() doesn't have enough type information)
// /// Add a message to the error (by default the error code is used)
// /// Add a tag to the error. Tags are key value pairs that can be used
// /// to send semi-structured data along with the error.
// /// ErrorExt provides helpers for structured error handling.
// ///
// /// The primary implementation is on the anyhow::Error, which is
// /// what we use throughout our codebase. Though under the hood this
// /// error_code() returns the ErrorCode (or ErrorCode::Internal if there is none)
// /// error_tag() returns the value of the tag with the given key, if any.
// /// to_proto() converts the error into a crate::Error
// /// Clones the error and turns into an [anyhow::Error].
// /// RpcError is a structured error type that is returned by the collab server.
// /// In addition to a message, it lets you set a specific ErrorCode, and attach
// /// small amounts of metadata to help the client handle the error appropriately.
// ///
// /// This struct is not typically used directly, as we pass anyhow::Error around
// /// in the app; however it is useful for chaining .message() and .with_tag() on
// /// ErrorCode.
// /// Returns the raw server-provided error message without any RPC framing
// /// (e.g. without the "RPC request X failed: " prefix that `Display` adds).
// /// from_proto converts a crate::Error into an anyhow::Error containing
// /// an RpcError.
