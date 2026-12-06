// Original production comments retained with their source positions.
module proxyallowlist

// Source line 1
//! Hostname allowlist for the proxy's policy decisions.
// Source line 2
//!
// Source line 3
//! Patterns are either exact hostnames (`github.com`) or leading-`*.`
// Source line 4
//! subdomain wildcards (`*.example.com` matches `a.example.com` and
// Source line 5
//! `a.b.example.com`, but **not** `example.com` itself — that's the
// Source line 6
//! convention for subdomain wildcards). No middle wildcards, no regex,
// Source line 7
//! no port matching.
// Source line 8
//!
// Source line 9
//! Hostnames are matched case-insensitively (DNS hostnames are case-insensitive
// Source line 10
//! per RFC 1035 §2.3.3) with any trailing dot stripped (so `example.com.` and
// Source line 11
//! `example.com` are equivalent). Internationalized domain names supplied as
// Source line 12
//! UTF-8 are auto-converted to A-label (Punycode) form so callers don't have
// Source line 13
//! to think about it.
// Source line 14
//!
// Source line 15
//! IP literals (IPv4 / IPv6 / `localhost`) are rejected when constructing a
// Source line 16
//! `HostPattern` — hostname-based allowlisting cannot meaningfully apply to
// Source line 17
//! them, and accepting them would be a policy footgun.
// Source line 23
/// A hostname pattern accepted by the allowlist.
// Source line 26
/// Matches exactly one hostname (case-insensitive, trailing-dot tolerant).
// Source line 28
/// Matches subdomains of the contained hostname. `*.example.com` matches
// Source line 29
/// `a.example.com` and `a.b.example.com`, but not `example.com` itself.
// Source line 34
/// Renders the pattern back to its canonical user-facing form. The output
// Source line 35
/// round-trips through [`HostPattern::parse`]: `Exact` prints the bare
// Source line 36
/// hostname, `Subdomain` prints the leading-`*.` wildcard form.
// Source line 45
/// Errors returned when parsing a host pattern from a user-provided string.
// Source line 48
/// The pattern was empty after trimming.
// Source line 51
/// The pattern contained an IP literal (IPv4, IPv6) or a local hostname
// Source line 52
/// (`localhost`, `*.localhost`). Hostname-based allowlisting cannot
// Source line 53
/// meaningfully apply to the local machine.
// Source line 58
/// The pattern contained a wildcard somewhere other than as a leading
// Source line 59
/// label. We support `*.foo.com` but not `foo.*.com`, `*.com`, etc.
// Source line 62
/// The pattern was syntactically invalid (e.g., empty labels, contained
// Source line 63
/// characters that no IDN-form hostname could contain).
// Source line 69
/// Parse a host pattern from a user-provided string.
// Source line 70
///
// Source line 71
/// Accepts ASCII hostnames or UTF-8 IDN forms (auto-converted to Punycode),
// Source line 72
/// case-insensitively. A leading `*.` indicates a subdomain wildcard.
// Source line 73
/// Trailing dots are stripped.
// Source line 74
///
// Source line 75
/// Rejects IP literals, middle/trailing wildcards, empty labels, and
// Source line 76
/// hostnames `idna` declines to convert.
// Source line 89
// Reject any further wildcards. `foo.*.com`, `*.foo.*`, etc.
// Source line 94
// Strip a single trailing dot — `example.com.` and `example.com` are
// Source line 95
// the same host. Comment per project convention: hostnames are
// Source line 96
// case-insensitive (RFC 1035 §2.3.3) and trailing-dot tolerant.
// Source line 102
// IDN auto-conversion to Punycode (A-labels). For pure-ASCII inputs
// Source line 103
// this is a no-op; for UTF-8 it produces the `xn--` form that TLS
// Source line 104
// SNI and HTTP `Host:` headers actually carry over the wire.
// Source line 115
// Reject IP literals (v4 and v6) so that hostname-based allowlisting
// Source line 116
// can't be subverted by listing an IP. IPv6 literals in hostname
// Source line 117
// contexts arrive bracketed (`[::1]`); we strip the brackets before
// Source line 118
// checking.
// Source line 126
// Final sanity: no empty labels (`foo..bar`), no leading/trailing
// Source line 127
// dots after our strip-trailing-dot step.
// Source line 135
// `idna` lowercases ASCII labels for us; lowercasing again here is a
// Source line 136
// safety net and a comment that case-insensitive matching is the
// Source line 137
// model.
// Source line 140
// `localhost` (and the whole `.localhost` special-use domain, which
// Source line 141
// resolvers treat as loopback per RFC 6761) isn't an IP literal but
// Source line 142
// is treated like one for the purposes of network policy: nothing
// Source line 143
// about a "hostname allowlist" makes sense for loopback names, and
// Source line 144
// allowing them would punch a hole through the proxy back into the
// Source line 145
// host machine.
// Source line 157
/// Returns true if this pattern matches the given hostname. The hostname
// Source line 158
/// should already be in ASCII (Punycode) form — that's how it arrives in
// Source line 159
/// `CONNECT`/`Host:` lines on the wire.
// Source line 161
// Hostnames are case-insensitive (RFC 1035 §2.3.3) and trailing-dot
// Source line 162
// tolerant.
// Source line 167
// `*.example.com` matches `a.example.com` and `a.b.example.com`
// Source line 168
// but **not** `example.com` itself. Some tools include the
// Source line 169
// bare parent in subdomain wildcards; we don't, by design.
// Source line 178
/// Returns true if granting this pattern subsumes granting `other` — i.e.
// Source line 179
/// every host `other` would permit is also permitted by `self`.
// Source line 180
///
// Source line 181
/// This is the host-pattern analogue of filesystem subtree containment,
// Source line 182
/// used to decide whether an already-granted network permission covers a
// Source line 183
/// newly requested one (so the user isn't re-prompted). Examples:
// Source line 184
///
// Source line 185
/// - `github.com` covers `github.com` (identical).
// Source line 186
/// - `*.github.com` covers `api.github.com` and `*.api.github.com`.
// Source line 187
/// - `*.github.com` does **not** cover `github.com` (the bare parent is
// Source line 188
///   not a subdomain), and a narrower grant never covers a broader one.
// Source line 192
// An exact grant can only cover that one host, never a wildcard.
// Source line 204
/// Whether `host` is a strict subdomain of `parent`. Both are expected to be
// Source line 205
/// in canonical form (lowercase, no trailing dot), as produced by
// Source line 206
/// [`HostPattern::parse`]. `is_subdomain_of("a.example.com", "example.com")`
// Source line 207
/// is true; `is_subdomain_of("example.com", "example.com")` is false.
// Source line 214
/// Set of host patterns. Construct with `Allowlist::from_patterns` or via
// Source line 215
/// `FromIterator<HostPattern>`.
// Source line 219
/// When true, every host is allowed regardless of `patterns`. The proxy
// Source line 220
/// still observes traffic and emits events; it just doesn't deny.
// Source line 225
/// An allowlist that denies everything. Equivalent to `Allowlist::default()`.
// Source line 230
/// An allowlist that allows any host. When used with the proxy, traffic is
// Source line 231
/// still observed, but no host policy check is applied.
// Source line 239
/// Build from an iterator of patterns.
// Source line 247
/// Returns `true` if the host should be allowed through.
// Source line 255
/// Patterns in this allowlist (for diagnostics / system prompt rendering).
// Source line 260
/// Whether this allowlist permits any host without a policy check.
// Source line 265
/// Whether this allowlist denies every host — i.e. it grants nothing,
// Source line 266
/// so no network plumbing is needed at all.
