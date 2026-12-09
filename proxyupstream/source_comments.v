module proxyupstream

// Rust line 1
//! Upstream HTTP proxy configuration: URL parsing, auth, and `NO_PROXY` rules.

// Rust line 2
//!

// Rust line 3
//! When the parent process has `HTTPS_PROXY=http://corp.proxy:3128` (etc.)

// Rust line 4
//! in its environment, we propagate that to our in-process proxy as an

// Rust line 5
//! [`UpstreamProxy`]. Outbound connections from our proxy then chain through

// Rust line 6
//! the corporate one — except for hosts that match `NO_PROXY`, which connect

// Rust line 7
//! direct.

// Rust line 8
//!

// Rust line 9
//! Only HTTP upstream proxies are supported (URL scheme must be `http://`).

// Rust line 10
//! HTTPS upstream proxies are rare in practice and would require a TLS

// Rust line 11
//! handshake on our side; out of scope for v1.

// Rust line 12
//!

// Rust line 13
//! `NO_PROXY` matching is delegated to the [`proxyvars`] crate, which

// Rust line 14
//! implements the curl/Go convention (CIDR, hostnames with optional port,

// Rust line 15
//! leading-dot subdomain rules, `*` wildcard, implicit loopback bypass).

// Rust line 23
/// Upstream HTTP proxy used for chaining outbound connections.

// Rust line 24
///

// Rust line 25
/// `Clone` shares the parsed `NoProxy` matcher via `Arc` rather than

// Rust line 26
/// re-parsing the rule list — cloning is essentially free, and the matcher

// Rust line 27
/// itself isn't cheap to construct (CIDR / IpNet / wildcard parsing).

// Rust line 30
/// Hostname of the upstream proxy. Could be a hostname or IP literal —

// Rust line 31
/// the upstream proxy is in the user's trusted environment, so IP

// Rust line 32
/// literals are fine here even though we forbid them in the

// Rust line 33
/// agent-facing allowlist.

// Rust line 35
/// Port of the upstream proxy.

// Rust line 37
/// Optional `user:pass` for `Proxy-Authorization: Basic ...`. Forwarded

// Rust line 38
/// verbatim when chaining.

// Rust line 40
/// Hosts that bypass the upstream and connect direct, parsed from

// Rust line 41
/// `NO_PROXY` / `no_proxy`. `proxyvars::NoProxy` doesn't impl `Clone`,

// Rust line 42
/// so we share via `Arc`.

// Rust line 48
// Include host/port but not creds; the `NoProxy` matcher is opaque

// Rust line 49
// and its `Debug` would just enumerate internal rule variants —

// Rust line 50
// not useful for our log/error output.

// Rust line 59
/// Basic credentials for the upstream proxy.

// Rust line 68
// Don't print credentials, even in Debug output.

// Rust line 77
/// Reads the parent process's environment for `HTTPS_PROXY` / `HTTP_PROXY`

// Rust line 78
/// / `ALL_PROXY` (and their lowercase forms) plus `NO_PROXY` / `no_proxy`.

// Rust line 79
/// Returns `Ok(None)` if no upstream proxy is configured.

// Rust line 80
///

// Rust line 81
/// Thin convenience over [`UpstreamProxy::parse`] — kept tiny so the

// Rust line 82
/// pure function stays the testable surface.

// Rust line 96
/// Pure constructor: parse an `(HTTPS_PROXY, NO_PROXY)` pair into an

// Rust line 97
/// `UpstreamProxy`. Returns `Ok(None)` if `https_proxy` is `None` (no

// Rust line 98
/// upstream configured); `NO_PROXY` is honored either way for callers

// Rust line 99
/// that want to inspect the matcher independently.

// Rust line 100
///

// Rust line 101
/// Accepts `http://[user[:pass]@]host[:port][/path]`. Path is ignored;

// Rust line 102
/// the port defaults to 80 when omitted. A bare `host:port` (no scheme)

// Rust line 103
/// is also accepted as a compatibility concession to common proxy-config

// Rust line 104
/// conventions.

// Rust line 115
// `Url::parse` requires a scheme. Add `http://` if missing — the

// Rust line 116
// bare-`host:port` form is common in proxy configs and we want to

// Rust line 117
// keep accepting it.

// Rust line 137
// Brackets around IPv6 literals are URL syntax, not part of the

// Rust line 138
// address; strip them so the host can be handed to

// Rust line 139
// `ToSocketAddrs` (which rejects bracketed forms).

// Rust line 145
// `Url::port` elides scheme-default ports, so a plain `.port()`

// Rust line 146
// can't distinguish `http://proxy:80` from `http://proxy`; treat

// Rust line 147
// both as port 80.

// Rust line 156
// `Url` returns percent-encoded credentials; decode for the

// Rust line 157
// wire `Basic` token, which expects the raw `user:pass`.

// Rust line 171
/// Whether the given destination should bypass this upstream proxy

// Rust line 172
/// (i.e., connect direct because it matches `NO_PROXY`).

// Rust line 173
///

// Rust line 174
/// Builds a URL from `host:port` and delegates to [`NoProxy::matches`].

// Rust line 175
/// Scheme is fixed to `http://` — `proxyvars` only uses the scheme to

// Rust line 176
/// supply a default port, and we always pass an explicit port, so it

// Rust line 177
/// doesn't actually affect the decision.

// Rust line 179
// Callers pass normalized (bracket-free) hosts; IPv6 literals need

// Rust line 180
// their brackets back to form a valid URL.

// Rust line 209
// Don't print credentials. IPv6 literal hosts (stored bracket-free)

// Rust line 210
// get their URL brackets back.
