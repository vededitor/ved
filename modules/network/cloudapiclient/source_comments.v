// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments retained from crates/cloud_api_client/src/cloud_api_client.rs.
module cloudapiclient

/// 401 — credentials are invalid or expired.

/// No credentials have been set on the client.

/// Connection-level failure: DNS, TCP, TLS, timeout, etc.

/// The HTTP request never received a response.

/// Server returned a non-success HTTP status (other than 401).

/// Failed to read or parse the response body after a successful HTTP status.

/// Failed to build the HTTP request (URL construction, serialization, etc.).

/// This typically indicates a programming error.
