# Pinned host translation

Rank 933 translates the complete production portion of `crates/http_proxy/src/pinned_host.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`. The original inline test module is excluded from source accounting; the V behavior suite covers its cases and filter boundaries.

`PinnedHost` privately owns its deduplicated numeric socket endpoints and untrusted display text. Construction resolves exactly once, filters every endpoint and preserves the distinction between resolution failure, an empty answer, and an answer containing only forbidden addresses. The unfiltered constructor and `Allowlist.allows_any()` retain the original unrestricted-egress behavior. IPv4-mapped IPv6 addresses use the IPv4 rules. Multicast and other ranges not blocked by this particular Rust source remain unchanged.

Owned values move into consumers; `clone()` makes independent storage. The display accessor returns `&'a string`, and `SocketAddrs['a]` borrows the private array. Endpoint values are scalar copies and contain no hostname. Imported controls check accepted borrowing and cloning, use after move, and a display borrow escaping its owner.

The external standard DNS resolver is represented by `Dns`; `NativeDns` implements it using V's `net.resolve_addrs` and numeric IP parsing via libc `inet_pton`. Returned IPv6 scope IDs are retained. `Allowlist` is a structural interface for the sibling allowlist's `allows_any` operation, avoiding an unnecessary native IDNA dependency in this module. Tests inject DNS answers without any live hostname resolution. Numeric-literal tests exercise the native path. No network connection is made by this module.

Original production comment tokens are retained in `source_comments.v`, with current V ownership details beside the implementation. The source map lists every translated production function.
