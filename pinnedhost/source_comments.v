// SPDX-License-Identifier: GPL-3.0-or-later
// Original pinned Rust production comments; V ownership details are beside translated logic.
module pinnedhost

// Source line 1
// //! A resolved-and-vetted network destination, pinned to the exact IP addresses

// Source line 2
// //! that were checked.

// Source line 3
// //!

// Source line 4
// //! DNS rebinding / SSRF is a time-of-check-to-time-of-use hazard: code that

// Source line 5
// //! resolves a hostname, decides it's safe, and then hands the *hostname* back to

// Source line 6
// //! something that resolves it *again* has checked one answer and used another. A

// Source line 7
// //! hostname that the sandbox distrusts can exploit that window to point a

// Source line 8
// //! "granted" host at loopback, the LAN, or a cloud metadata endpoint.

// Source line 9
// //!

// Source line 10
// //! [`PinnedHost`] closes that window the way [`sandbox::HostFilesystemLocation`]

// Source line 11
// //! does for filesystem paths: construction resolves the name and vets every

// Source line 12
// //! address *once*, and the resulting value carries the checked addresses by

// Source line 13
// //! value. The type is deliberately opaque — it never hands back the hostname for

// Source line 14
// //! re-resolution — so the only way to "use" it is to connect to an address it

// Source line 15
// //! already vetted. Re-deriving a destination from the hostname requires reaching

// Source line 16
// //! for [`PinnedHost::untrusted_host_display`], whose name flags it as

// Source line 17
// //! display-only, so the type system nudges callers away from reintroducing the

// Source line 18
// //! TOCTOU.

// Source line 19
// //!

// Source line 20
// //! One `PinnedHost` describes **one** hostname's resolved addresses. A redirect

// Source line 21
// //! chain that visits several hosts produces one `PinnedHost` per hop, each

// Source line 22
// //! resolved and vetted independently at the moment its hop runs.

// Source line 28
// /// Why pinning a host failed.

// Source line 31
// /// DNS resolution itself failed (or the host is malformed).

// Source line 38
// /// The host resolved, but to no addresses at all.

// Source line 41
// /// Every resolved address was in loopback / private / link-local space, so

// Source line 42
// /// there is nothing safe to connect to (DNS-rebinding protection).

// Source line 50
// /// A hostname whose DNS has been resolved and whose addresses have been vetted

// Source line 51
// /// against the forbidden-IP policy, pinned to those exact addresses.

// Source line 52
// ///

// Source line 53
// /// Construct with [`PinnedHost::resolve`] (applies the forbidden-IP filter) or

// Source line 54
// /// [`PinnedHost::resolve_allowing_any`] (skips it, for the "allow any host"

// Source line 55
// /// grant that means unrestricted egress). Use the pinned addresses via

// Source line 56
// /// [`PinnedHost::socket_addrs`]; the hostname is available only via

// Source line 57
// /// [`PinnedHost::untrusted_host_display`], which must never be fed back into a

// Source line 58
// /// resolver.

// Source line 61
// /// The vetted addresses, deduplicated. A set rather than a list because DNS

// Source line 62
// /// order carries no meaning here and duplicate answers (or duplicates across

// Source line 63
// /// A/AAAA records) should collapse — what matters is the set of endpoints we

// Source line 64
// /// concluded are safe to reach.

// Source line 66
// /// The requested host, kept **only** for display in errors/UI. Never

// Source line 67
// /// consulted to connect — treat it as untrusted, attacker-influenced text.

// Source line 72
// /// Resolve `host:port` and pin the subset of addresses that pass the

// Source line 73
// /// forbidden-IP filter. Fails if resolution fails, yields no addresses, or

// Source line 74
// /// yields only forbidden ones.

// Source line 79
// /// Resolve `host:port` and pin **every** resolved address without applying

// Source line 80
// /// the forbidden-IP filter.

// Source line 81
// ///

// Source line 82
// /// This is for the "allow any host" grant (`allow_all_hosts` /

// Source line 83
// /// [`Allowlist::allows_any`]), which is unrestricted egress by definition —

// Source line 84
// /// including the local network and metadata endpoints. Callers that don't

// Source line 85
// /// hold such a grant must use [`PinnedHost::resolve`].

// Source line 90
// /// Resolve against an [`Allowlist`], choosing the filtered or unfiltered path

// Source line 91
// /// based on whether the allowlist grants arbitrary egress.

// Source line 138
// /// The vetted addresses to connect to. Connecting to one of these — rather

// Source line 139
// /// than re-resolving the hostname — is what keeps the check and the use

// Source line 140
// /// pinned to the same answer.

// Source line 145
// /// The requested host, for **display only** (errors, UI). This intentionally

// Source line 146
// /// returns the untrusted, as-requested hostname — never a vetted address. Do

// Source line 147
// /// not feed the result back into a resolver as if it identified this

// Source line 148
// /// destination.

// Source line 154
// /// Whether a resolved address is in loopback / private / link-local space —

// Source line 155
// /// destinations a hostname allowlist must never reach. The OS sandbox already

// Source line 156
// /// blocks them for direct connections from the sandbox; code running outside the

// Source line 157
// /// sandbox (the proxy, the fetch tool) must not reopen them.

// Source line 167
// // Link-local (fe80::/10) and unique-local (fc00::/7); the

// Source line 168
// // dedicated `is_unicast_link_local` / `is_unique_local`

// Source line 169
// // methods are not yet stable.

// Source line 180
// // includes 169.254.169.254 cloud metadata

// Source line 183
// // Shared address space (RFC 6598, 100.64.0.0/10): CGNAT, and notably

// Source line 184
// // Tailscale-style overlay networks.
