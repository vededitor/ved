# Upstream HTTP proxy (rank 881)

The selected source's complete environment precedence, constructor, URL/auth
handling, redacted Debug/Display, and bypass delegation are translated.
Input options hold borrowed strings; output records own host and credential
storage. Clones share a single parsed matcher through `sync.arc`, while their
credentials are independent copies. Explicit idempotent drops preserve matcher
release on the current compiler, including URL-construction errors.

`ProxyResult` represents Rust's `Result<Option<UpstreamProxy>>`: a successful
record whose `has_proxy()` is false means no upstream was configured. Its
`take()` method transfers the sole owner from private array-backed storage;
this avoids an observed compiler cleanup hazard when returning an owning
optional field by value. The constructor accepts
bare `host:port`, ignores URL paths, defaults to port 80, removes IPv6 brackets
for socket consumers, and performs lossy UTF-8 percent decoding exactly once.

The unavailable `proxyvars` dependency is supplied by the typed `NoProxy`
adapter. It parses hostname and subdomain rules, optional ports, wildcard rules,
IPv4/IPv6 CIDRs, and implicit localhost/loopback bypass without DNS lookups.
Rule parsing occurs once per constructor and matcher allocation is shared by
clones. Tests exercise rule boundaries and owner counts. This adapter covers
the syntax documented by the selected source; a native proxyvars attachment
could replace it if compatibility with additional undocumented syntax is needed.

URL syntax and IP normalization use current unmodified V standard-library
parsers. Full Rust `url` IDNA and nonstandard IPv4 normalization are not claimed
for these local adapters. The selected source permits only HTTP upstreams;
outbound network connection/TLS/authentication transport belongs to other files.
