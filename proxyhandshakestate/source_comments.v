// SPDX-License-Identifier: Apache-2.0
module proxyhandshakestate

// Rust source line 1
//! The sans-IO proxy handshake state machine.

// Rust source line 22
/// A proxy handshake in progress.

// Rust source line 23
///

// Rust source line 24
/// Sans-IO: the handshake never performs I/O itself. Drive it by calling

// Rust source line 25
/// [`advance`](Self::advance) with bytes received from the proxy and acting

// Rust source line 26
/// on the returned [`Step`]s until it reports [`Step::Done`].

// Rust source line 32
/// What the caller must do next to make progress on the handshake.

// Rust source line 35
/// Write these bytes to the proxy.

// Rust source line 37
/// Read more bytes from the proxy and pass them to the next `advance`.

// Rust source line 39
/// The tunnel is established. `leftover` holds any bytes the proxy sent

// Rust source line 40
/// past the end of the handshake; they belong to the tunneled stream and

// Rust source line 41
/// must be consumed before reading from the transport again.

// Rust source line 59
/// Plans the handshake for tunneling to `target` through the proxy

// Rust source line 60
/// described by `spec`.

// Rust source line 61
///

// Rust source line 62
/// Passing a [`Target::Domain`] delegates DNS resolution to the proxy

// Rust source line 63
/// regardless of scheme (SOCKS4 proxies are sent the 4a extension);

// Rust source line 64
/// resolve the host locally and pass a [`Target::Address`] when

// Rust source line 65
/// [`ProxySpec::remote_dns`] is false, to follow the proxy URL's intent.

// Rust source line 67
// The domain is spliced into protocol messages (the CONNECT request

// Rust source line 68
// line, NUL-terminated SOCKS4a fields), so control bytes would let a

// Rust source line 69
// hostile target string forge protocol structure. No valid host name

// Rust source line 70
// contains them; fail closed rather than trusting the caller to have

// Rust source line 71
// validated.

// Rust source line 120
/// Advances the state machine with bytes newly received from the proxy

// Rust source line 121
/// (empty on the first call, and whenever there is nothing new to feed).

// Rust source line 122
///

// Rust source line 123
/// Callers must not feed the same bytes twice: partial input is buffered

// Rust source line 124
/// internally until it can be parsed.

// Rust source line 151
/// Attempts to parse one expected proxy message from the buffered input.

// Rust source line 152
/// Returns the number of bytes consumed, or `None` when more input is needed.

// Rust source line 172
// RFC 1929: any non-zero status is failure.

// Rust source line 197
// The reply's bound address and port only matter for BIND, so

// Rust source line 198
// they are consumed and discarded.

// Rust source line 222
// The cap applies to complete heads too: a driver that reads in

// Rust source line 223
// large chunks could otherwise hand a well-formed multi-megabyte

// Rust source line 224
// head to a single `advance` and have it accepted.

// Rust source line 250
// `SocketAddr`'s `Display` brackets IPv6 addresses, matching the

// Rust source line 251
// `host:port` form CONNECT requires.

// Rust source line 271
// RFC 1929 subnegotiation version.

// Rust source line 318
// The user id field is NUL-terminated on the wire, so an embedded NUL

// Rust source line 319
// would truncate it and shift the fields that follow.

// Rust source line 333
// SOCKS4a: the invalid destination address 0.0.0.1 signals that

// Rust source line 334
// a host name follows the user id.
