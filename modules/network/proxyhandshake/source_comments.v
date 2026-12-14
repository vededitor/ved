// SPDX-License-Identifier: Apache-2.0
module proxyhandshake

// Original production commentary, retained verbatim.
//! Sans-IO client handshakes for HTTP CONNECT and SOCKS proxies.
//!
//! Speaks the client side of the protocols needed to tunnel a TCP connection
//! through a proxy — HTTP CONNECT (RFC 9110 §9.3.6), SOCKS4/4a, and SOCKS5
//! (RFC 1928, with RFC 1929 username/password authentication) — as a pure
//! state machine that never touches a socket. Callers own all I/O: resolving
//! and connecting to the proxy, wrapping the connection in TLS when the proxy
//! requires it, and pumping bytes between the [`Handshake`] and their
//! transport. The `futures-io` and `tokio` features add ready-made drivers
//! for the corresponding I/O traits.
//!
//! ```
//! use proxy_handshake::{Handshake, ProxySpec, Step, Target, Url};
//!
//! let url: Url = "http://localhost:8888".parse().unwrap();
//! let spec = ProxySpec::parse(&url).unwrap();
//! let target = Target::Domain("example.com".into(), 443);
//! let mut handshake = Handshake::new(&spec, &target).unwrap();
//!
//! // The sans-IO loop: write `Send` bytes to the proxy, feed bytes the proxy
//! // sent back through `advance`, and start using the stream for the
//! // tunneled protocol once `Done` is returned.
//! let Ok(Step::Send(connect_request)) = handshake.advance(&[]) else {
//!     unreachable!()
//! };
//! assert!(connect_request.starts_with(b"CONNECT example.com:443 HTTP/1.1\r\n"));
//! ```
/// How to reach and authenticate with a proxy: the validated interpretation
/// of a proxy [`Url`].
///
/// A raw [`Url`] can hold any scheme, leaves default ports implicit, and
/// carries credentials percent-encoded. Parsing into a `ProxySpec` settles
/// all of that once — unsupported schemes are rejected, scheme-specific
/// default ports are applied, and credentials are decoded — so the handshake
/// and its callers never re-derive them.
/// The proxy's host: a domain name or an IP address literal (without
/// brackets for IPv6).
/// The protocol the proxy speaks, taken from the proxy URL's scheme.
/// An HTTP CONNECT proxy (`http://` or `https://`). `tls` is whether the
/// connection *to the proxy itself* is wrapped in TLS (an `https://`
/// proxy URL); it is independent of any TLS the tunneled protocol layers
/// inside the tunnel.
/// A SOCKS4 proxy (`socks4://` or `socks4a://`).
/// A SOCKS5 proxy (`socks5://` or `socks5h://`).
/// Proxy credentials, percent-decoded from the URL's userinfo component.
/// Redacts both fields so credentials can't leak through debug formatting of
/// any containing type. Implemented manually (rather than leaving `Debug`
/// underived) so a future `#[derive(Debug)]` on this struct is a conscious
/// choice instead of an accident.
/// The destination to tunnel to.
/// An unresolved host name and port: DNS resolution is delegated to the
/// proxy. With SOCKS4 proxies this is encoded using the SOCKS4a
/// extension, which not every SOCKS4 proxy supports.
///
/// The host must be a name, not arbitrary text: strings containing ASCII
/// control bytes are rejected by [`Handshake::new`], since they could
/// otherwise forge protocol structure in the messages the host is
/// embedded in.
/// An already-resolved socket address. Use this when
/// [`ProxySpec::remote_dns`] is false, resolving the host locally first.
/// The size cap on an HTTP CONNECT response head; a proxy that sends more
/// than this before the blank line is misbehaving.
/// Errors from a driver establishing a tunnel: either the proxy conversation
/// failed or the transport did.
/// Parses a proxy URL with an `http`, `https`, `socks4`, `socks4a`,
/// `socks5`, or `socks5h` scheme. Missing ports default by scheme (80,
/// 443, or 1080). Credentials in the userinfo component are
/// percent-decoded, per RFC 3986 §3.2.1.
/// Whether the target should be handed to the proxy as a host name
/// ([`Target::Domain`]) instead of being resolved locally. True for HTTP
/// CONNECT and the `socks4a`/`socks5h` schemes, matching curl's scheme
/// semantics.
/// Whether the connection to the proxy itself must be wrapped in TLS
/// before the handshake starts (an `https://` proxy URL).
/// Decodes one component (username or password) of a URL's userinfo, which
/// RFC 3986 §3.2.1 defines as percent-encoded: the proxy must be sent the
/// decoded form.
/// Matches `host` against a `NO_PROXY`-style exclusion list: comma-separated
/// entries that are `*`, an exact host, or a domain suffix (bare, with a
/// leading dot, or with a leading `*.`). Entries may carry a `:port`, which
/// is ignored — exclusion is by host. CIDR ranges are not supported.
// Bare IPv6 literals also contain colons, so only strip a port
// when there is exactly one colon and the suffix parses as one.
/// Human-readable descriptions of the SOCKS5 reply field's error codes,
/// verbatim from RFC 1928 §6.
