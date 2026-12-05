// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxpolicy

// Complete source comment corpus; Rust identifiers link back to the mapped source.

// Rust source line 1
//! Policy types.

// Rust source line 2
//!

// Rust source line 3
//! [`SandboxPolicy`] is what callers write: rules can carry [`Handler`]s,

// Rust source line 4
//! which are closures in the caller's process. [`WirePolicy`] is what the

// Rust source line 5
//! supervisor enforces: the same rules with each handler replaced by an id

// Rust source line 6
//! the caller keeps a table of.

// Rust source line 22
/// What a sandbox may do.

// Rust source line 23
///

// Rust source line 24
/// Each resource has its own ordered rule list. Within a list, for each

// Rust source line 25
/// permission, the last rule that matches and sets that permission decides;

// Rust source line 26
/// a permission no matching rule sets is denied. Order between lists means

// Rust source line 27
/// nothing.

// Rust source line 30
/// Filesystem access, by host path.

// Rust source line 31
///

// Rust source line 32
/// - Read means opening a file for its contents. Listing directories,

// Rust source line 33
///   `stat`, `readlink` and `execve` are never restricted.

// Rust source line 34
/// - Write means any modification: creating, deleting, renaming,

// Rust source line 35
///   linking, opening for writing, `chmod`, `truncate`, timestamps,

// Rust source line 36
///   binding a unix socket.

// Rust source line 37
/// - Connect means connecting to a unix socket. Abstract sockets (which

// Rust source line 38
///   have no path) are local to the execution and always allowed.

// Rust source line 39
///

// Rust source line 40
/// Every permission matches paths the same way.

// Rust source line 42
/// Outgoing network access, by destination: TCP connections and UDP

// Rust source line 43
/// flows leaving the execution. Processes of one execution can always

// Rust source line 44
/// reach each other over loopback.

// Rust source line 45
///

// Rust source line 46
/// DNS queries are answered by the sandbox itself; names no rule could

// Rust source line 47
/// allow don't resolve.

// Rust source line 52
/// Every path readable, writable and connectable, every destination

// Rust source line 53
/// reachable.

// Rust source line 67
/// A rule of any resource kind, for handlers that add rules

// Rust source line 68
/// ([`Decision::remember`]).

// Rust source line 78
/// `None`: this rule has no opinion, and earlier rules still apply.

// Rust source line 110
/// Whether connections to `target` on `ports` may be made.

// Rust source line 118
/// Whether a name this rule allows may resolve to a local-network

// Rust source line 119
/// address. Without it, such an address needs a rule of its own, so a

// Rust source line 120
/// granted name can't be pointed at the local network (DNS rebinding).

// Rust source line 121
/// Loopback addresses need a rule of their own either way.

// Rust source line 126
/// A rule for every port, over both TCP and UDP.

// Rust source line 138
/// Lets names this rule allows resolve to local-network addresses, for a

// Rust source line 139
/// host the user knows is on their network.

// Rust source line 160
/// A rule from a destination written `[tcp/|udp/]TARGET[:PORTS]`, for

// Rust source line 161
/// command lines and text fields:

// Rust source line 162
/// - TARGET is `*` (anything), `loopback`, `local` (the local network),

// Rust source line 163
///   an IP address or CIDR block (IPv6 in brackets when followed by

// Rust source line 164
///   ports), or a domain (`*.example.com` for its subdomains);

// Rust source line 165
/// - PORTS is `*` (the default) or a list like `80,443,8000-8999`;

// Rust source line 166
/// - without a protocol prefix, the rule covers TCP and UDP.

// Rust source line 183
// A bare IPv6 address or block.

// Rust source line 223
/// Where a connection goes. A connection to a name (resolved through the

// Rust source line 224
/// sandbox's DNS) only matches [`NetTarget::Domain`] and [`NetTarget::Any`];

// Rust source line 225
/// a connection to a literal address matches the others.

// Rust source line 231
/// Services on the host: `127.0.0.0/8`, `::1` and the unspecified

// Rust source line 232
/// addresses.

// Rust source line 234
/// Private, link-local, carrier-grade NAT and multicast addresses.

// Rust source line 261
/// A host name (`example.com`), or every subdomain of one (`*.example.com`,

// Rust source line 262
/// which doesn't match `example.com` itself). Case-insensitive.

// Rust source line 266
/// Lowercase, without a trailing dot.

// Rust source line 290
/// Whether `name` (normalized) matches.

// Rust source line 301
/// Lowercase, without a trailing dot: how names are compared.

// Rust source line 320
/// A block of addresses in CIDR notation (`10.0.0.0/8`, `fd00::/8`), or a

// Rust source line 321
/// single address.

// Rust source line 423
/// The kind of address a connection goes to, as [`NetTarget::Loopback`]

// Rust source line 424
/// and [`NetTarget::LocalNetwork`] classify it.

// Rust source line 471
/// Defer the decision to `Handler`, each time. The syscall blocks until

// Rust source line 472
/// it responds.

// Rust source line 476
/// Decides requests for access that a rule set to [`Access::Ask`].

// Rust source line 477
///

// Rust source line 478
/// Called on a background thread shared by every sandbox in the context, so

// Rust source line 479
/// it must return promptly: answer through the [`Responder`], from any

// Rust source line 480
/// thread, whenever the decision is made. A panicking handler denies.

// Rust source line 481
///

// Rust source line 482
/// Requests to one handler in one sandbox are asked one at a time. While one

// Rust source line 483
/// is open, an identical request shares its decision, and other requests

// Rust source line 484
/// wait and are then re-checked against the policy (including any rules the

// Rust source line 485
/// decision remembered) before being asked.

// Rust source line 501
/// What one blocked syscall needs. A single decision covers all of it.

// Rust source line 505
/// The thread that made the syscall.

// Rust source line 516
/// A TCP connection, or the first datagram of a UDP flow.

// Rust source line 526
/// The name the command looked up (lowercase, no trailing dot).

// Rust source line 550
/// Connecting to a unix socket.

// Rust source line 558
/// A handler's answer.

// Rust source line 562
/// Rules appended to the sandbox's live policy before the syscall is

// Rust source line 563
/// answered, so later requests they cover don't ask again. They last

// Rust source line 564
/// until the sandbox is dropped or its policy is replaced.

// Rust source line 605
/// The only way to get at a rule's access: every permission is then

// Rust source line 606
/// decided by the same path matching ([`WirePolicy::fs_access`]).

// Rust source line 636
/// Whether a name could be connected to, by any port and protocol.

// Rust source line 640
/// Only after asking.

// Rust source line 645
/// At most this many UDP ports get relay sockets up front.

// Rust source line 678
/// Whether `name` may reach a local-network address it resolves to on

// Rust source line 679
/// `port`: the rule that decides the name allows it, and says so.

// Rust source line 689
/// Approximate: an `Allow` for some ports that a later `Deny` shadows

// Rust source line 690
/// still counts. Only a `Deny` covering every port and protocol hides

// Rust source line 691
/// the rules before it.

// Rust source line 715
/// Whether some rule might allow UDP to `port` (ignoring shadowing).

// Rust source line 722
/// The ports that rules naming explicit UDP ports might allow, so they

// Rust source line 723
/// can be relayed before anything connects to them.

// Rust source line 756
/// Whether every rule about `permission` treats paths beneath `a` exactly

// Rust source line 757
/// as it treats the same relative paths beneath `b`. If so, moving a

// Rust source line 758
/// directory from `a` to `b` can't change `permission` for anything in it.

// Rust source line 766
/// Whether giving the object at `from` the additional or new name `to`

// Rust source line 767
/// would let `permission` reach it where it previously couldn't.

// Rust source line 819
/// An absolute host path pattern. A pattern matches a path and everything

// Rust source line 820
/// beneath it. Components may contain `*` (any run of characters other than

// Rust source line 821
/// `/`) and `?` (one character), and a whole component of `**` matches any

// Rust source line 822
/// number of components.

// Rust source line 867
/// Validate the whole path before a pattern can return early: `/a` must not

// Rust source line 868
/// match `/a/../secret`. Cache typical paths on the stack so each rule needn't

// Rust source line 869
/// split them again. Deep paths use a borrowed iterator, not a heap allocation

// Rust source line 870
/// or a depth limit.

// Rust source line 895
/// Where matching stands after consuming some leading path components.

// Rust source line 898
/// The components so far match, so everything beneath them does too.

// Rust source line 900
/// Segment positions that could still lead to a match (empty: none can).

// Rust source line 927
/// A pattern matching exactly `path` and everything beneath it.

// Rust source line 949
/// Whether `path` (absolute and normalized) is matched by this pattern or

// Rust source line 950
/// lies beneath a match.

// Rust source line 959
// Only the latest `**` needs a bookmark. Earlier ones can stop as

// Rust source line 960
// soon as their suffix reaches this one: extending an earlier `**`

// Rust source line 961
// can't match anything the later one couldn't consume instead.

// Rust source line 965
// A matched pattern also covers every descendant.

// Rust source line 1036
/// Add the positions reachable without consuming a component (`**` may

// Rust source line 1037
/// match zero components).
