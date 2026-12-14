// SPDX-License-Identifier: GPL-3.0-or-later
// Original production documentation and rationale from crates/agent/src/tools/fetch_tool.rs.
// V implementations and adapter contracts preserve the referenced behavior.
module fetchtool

// Original source line 26
/// The maximum number of HTTP redirects the fetch tool will follow. Each hop is

// Original source line 27
/// re-authorized against the shared network grants before being followed.

// Original source line 30
/// The outcome of a single (non-redirect-following) HTTP request.

// Original source line 32
/// The server responded with a redirect to this absolute URL. Its host must

// Original source line 33
/// be authorized before the redirect is followed.

// Original source line 35
/// A terminal response was received and converted to Markdown.

// Original source line 39
/// Prepends `https://` when the URL has no explicit HTTP(S) scheme, matching the

// Original source line 40
/// behavior the fetch tool has always had for user/model-supplied URLs.

// Original source line 49
/// Fetches a URL and returns the content as Markdown.

// Original source line 50
///

// Original source line 51
/// This tool is not run inside the terminal OS sandbox, but it still refuses to

// Original source line 52
/// reach any host that hasn't been granted network access. It shares the same

// Original source line 53
/// per-host grants as the `terminal` tool: approving a host for one authorizes

// Original source line 54
/// it for the other, whether the grant is for this thread or saved permanently.

// Original source line 55
/// HTTP redirects are followed one hop at a time, and each hop's host must be

// Original source line 56
/// granted the same way, so a granted host can't redirect the request to a host

// Original source line 57
/// that hasn't been approved.

// Original source line 58
/// When unsandboxed access has been granted, these restrictions are lifted

// Original source line 59
/// entirely, matching the terminal, which is also how loopback and IP-literal

// Original source line 60
/// hosts (which can't be granted individually) become reachable.

// Original source line 63
/// The URL to fetch.

// Original source line 76
/// Performs a single HTTP GET *without* following redirects, so the tool can

// Original source line 77
/// re-authorize each hop against the shared network grants before following

// Original source line 78
/// it. Returns the redirect target when the server responds with a 3xx, or

// Original source line 79
/// the final content converted to Markdown otherwise.

// Original source line 169
/// Resolve the host of `url` and confirm it doesn't point into loopback /

// Original source line 170
/// private / link-local space, applying the same forbidden-IP policy the

// Original source line 171
/// terminal sandbox's proxy uses. Returns an error (including "resolves only to

// Original source line 172
/// forbidden addresses") that aborts the fetch.

// Original source line 173
///

// Original source line 174
/// DNS resolution blocks, so callers should run this off the foreground thread.

// Original source line 175
/// See the caller for why this is a gate rather than a full resolve-to-connect

// Original source line 176
/// pin.

// Original source line 184
// Default to the scheme's port when the URL omits one; resolution needs a

// Original source line 185
// port but the value doesn't affect which IPs a host resolves to.

// Original source line 194
/// Extracts the host from a fetch URL as a [`http_proxy::HostPattern`] so it can

// Original source line 195
/// be matched against the shared network grants. Mirrors the scheme handling in

// Original source line 196
/// [`normalize_url`] (defaulting to `https://` when none is given).

// Original source line 249
// First, the standard tool-permission gate (honors the fetch tool's

// Original source line 250
// allow/deny/confirm rules).

// Original source line 268
// Then, unless unsandboxed access is already in effect, the per-host

// Original source line 269
// network grant shared with the terminal tool. If the host isn't

// Original source line 270
// already granted (for this thread or in saved settings) the user is

// Original source line 271
// shown the same escalation prompt the terminal uses; a denial

// Original source line 272
// aborts the fetch. This tool never runs inside the OS sandbox, so

// Original source line 273
// the grant is only consulted to decide whether the request may

// Original source line 274
// proceed. When unsandboxed access has been granted the terminal

// Original source line 275
// already runs without isolation, so we drop fetch's restrictions

// Original source line 276
// too — including reaching hosts that can't be granted individually

// Original source line 277
// (loopback and IP literals).

// Original source line 278
//

// Original source line 279
// Crucially, this authorization is applied to every redirect hop as

// Original source line 280
// well as the initial URL, so a granted host can't 30x-redirect the

// Original source line 281
// fetch to a host the user never approved. We disable the HTTP

// Original source line 282
// client's own redirect following and re-run the grant for each hop

// Original source line 283
// before requesting it.

// Original source line 284
//

// Original source line 285
// When the sandboxing feature flag is off the terminal isn't

// Original source line 286
// sandboxed either, so gating fetch by host would provide no

// Original source line 287
// isolation; skip it entirely (the pre-sandboxing behavior).

// Original source line 312
// Authorizing the *hostname* is not enough: a granted host

// Original source line 313
// (or a redirect to one) whose DNS points into loopback /

// Original source line 314
// private / link-local space would otherwise let the model

// Original source line 315
// reach the local machine or LAN (SSRF / DNS rebinding).

// Original source line 316
// Resolve and vet the host now, applying the same

// Original source line 317
// forbidden-IP policy the terminal sandbox's proxy enforces.

// Original source line 318
//

// Original source line 319
// NOTE: this is a gate, not a full pin. `HttpClientWithUrl`

// Original source line 320
// resolves the hostname again when it connects, so a DNS

// Original source line 321
// answer that flips between this check and that connect could

// Original source line 322
// still slip through. Closing that residual window would

// Original source line 323
// require the HTTP client to connect to a pre-vetted IP

// Original source line 324
// (`PinnedHost::socket_addrs`) rather than re-resolving;

// Original source line 325
// until then this blocks the realistic case of a stably

// Original source line 326
// resolving host that points at forbidden space.
