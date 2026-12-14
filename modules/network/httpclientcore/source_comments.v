// SPDX-License-Identifier: Apache-2.0
// Original production comments retained with their source positions.
module httpclientcore

// Source line 28
/// Conditionally modify self with the given closure.
// Source line 36
/// Conditionally unwrap and modify self with the given closure, if the given option is Some.
// Source line 47
/// Whether or not to follow redirects
// Source line 50
/// Sets a deadline for the complete HTTP request, including its response body.
// Source line 65
/// A set of pre-validated user-supplied HTTP headers.
// Source line 66
///
// Source line 67
/// Construction (and the per-name validation that goes with it) happens once
// Source line 68
/// at settings load time. Cloning is `Arc`-cheap, so providers can hand a copy
// Source line 69
/// to each outgoing request without re-parsing or re-allocating.
// Source line 99
/// Append every header in `headers` to the request being built.
// Source line 171
/// An [`HttpClient`] that may have a proxy.
// Source line 178
/// Returns a new [`HttpClientWithProxy`] with the given proxy URL.
// Source line 225
/// An [`HttpClient`] that has a base URL.
// Source line 232
/// Returns a new [`HttpClientWithUrl`] with the given base URL.
// Source line 259
/// Returns the base URL.
// Source line 264
/// Sets the base URL.
// Source line 270
/// Builds a URL using the given path.
// Source line 275
/// Builds a Zed API URL using the given path.
// Source line 291
/// Builds a Zed Cloud URL using the given path.
// Source line 304
/// Builds a Zed Cloud URL using the given path and query params.
// Source line 317
/// Builds a Zed LLM URL using the given path.
