# Linux sandbox runtime (#529)

The port implements handler registration by shared identity, per-sandbox
retention, prompt cancellation, one-shot responders, control-message routing,
request/response waiting, context teardown, policy conversion ordering,
sandbox/command preparation, temporary-directory ownership, descriptor
duplication and inherited descriptor mappings.

Arc handles retain the same control socket, handler table and context. OwnedFd
is move-only and closes exactly once. Responders send denial before reporting an
unanswered drop. V errors can be handled; V panics abort rather than unwind, so
callback adapters must return errors to preserve the source's keep-reader-alive
behavior. Rust mutex poisoning has no direct counterpart in V's native mutex.

The policy, protocol and process modules are missing sibling integrations.
`PolicyRule`, `AccessData`, `NativeOps`, and `HiddenEntrypoints` explicitly model
those boundaries. AccessData retains the full host-owned access value, with
structural equality implemented by its host type. NativeOps must implement the
wire codec and real process spawning; failures must be errors. The port does
not claim to launch a sandbox without those services.

NativeOps.spawn must apply ProcessSpec.mappings with async-signal-safe dup2
between fork and exec, preserving inherited stdio. Source descriptors are first
duplicated above 64 with CLOEXEC. The source helper/control fd numbers and flags
are preserved. Socket pairs and 0700 temporary directories are actual native
operations. Context shutdown uses SHUT_WR before waiting for the supervisor and
joining the reader, because unanswered responders also retain the socket.

WireFsRule records whether a path is literal. Device defaults precede user
policy; the private temporary directory follows it and cannot be overridden.
WireNetRule.target is the wire policy adapter's serialized target description,
not a local authorization parser. No unconnected adapter grants permissions.

The task's production source functions/comments are mapped in the translation
manifest. Focused tests cover identity reuse, cancellation, reply uniqueness,
denial on responder drop, descriptor separation, and policy ordering.
