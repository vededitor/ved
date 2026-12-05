# ACP terminal translation adapters

`acpterminal` translates the complete production portion (lines 1–998) of
`crates/acp_thread/src/terminal.rs` from Rust revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Its manifest maps all 41 functions and
191 source comment tokens to the V implementation. Rust-only test modules are
excluded from that production inventory; the V suite exercises the translated
behavior through a deterministic typed host.

## Imported services

`Host` describes the functions supplied by the untranslated GPUI, terminal,
project, Markdown, sandbox, settings, environment, shell-builder and protocol
modules. It is an explicit integration contract; this port does not pretend to
provide an OS terminal or an OS sandbox. Every owned argument belongs to the
receiver, every borrowed argument expires when the call returns, and a returned
`Entity` is a cancellable owning native lease. Host clones retain the same shared
application state. `Entity` and `WeakEntity` use real `sync.arc.Arc` and
`sync.arc.Weak`; the native release callback runs at final-owner destruction.

Filesystem capture must retain the exact imported `HostFilesystemLocation` with
its pinned canonical target. Reopening an approved grant must verify its stored
canonical target using that module's implementation. Normalization must use the
imported canonical minimal-cover algorithm. The local translation preserves
failures for approved writable locations and best-effort capture only for
protected locations, with no filesystem creation. Probe failures retain their
structured variants. Policy creation supplies all empty lists and network flags
used by the source.

`new_sandbox`, `begin_sandbox_wrap` and `poll_sandbox_wrap` must perform the native
sandbox work. A request owns any state needed while pending. `PrepareSandboxTask`
keeps the sandbox owner alive across every poll, moves it into the completed
command, and releases both request and sandbox on error or cancellation. The
native sandbox lease's release callback must implement the imported Sandbox Drop
behavior; explicit terminal cleanup additionally uses `drop_sandbox_background`
for GPUI background teardown. Dropping the last terminal task lease cancels its
pending completion callback. The host runs `ReleaseHandler.handle` when the GPUI
entity is released, and applies `CompletionUpdate` only after successfully
upgrading the supplied weak identity.

`begin_directory_environment`/`poll_environment` and
`begin_terminal`/`poll_terminal` preserve both asynchronous boundaries.
`CreateTerminalTask` owns the project and each native request until completion or
cancellation. Environment failures deliberately use an empty environment, then
apply pager defaults and finally caller overrides. The imported shell builder
receives the selected remote/default shell, the project's Windows flag and
stdin redirection request.

`update_metadata` is the imported ACP `MetadataUpdate` merge operation, including
its undefined/null/value semantics. Wire decoding, validation, schema
serialization and platform-specific signal names belong to their original
modules. `SandboxNotAppliedReason.serialized_variant` retains the persisted
`ErrorLinuxWsl` name. The native protocol adapter encodes the typed payload.

## Ownership representation

Owned Rust vectors/maps/strings become V values; explicit `clone()` calls retain
shared resources or snapshot data when the Rust source clones it. Shared exit
futures retain one cancellable task and a mutex-protected Arc result. All terminal
mutations take exclusive mutable borrows. Borrowed getters use apostrophe
lifetimes and scope-ending Drop guards, with imported positive and negative
fixtures covering moves, conflicting borrows and escaping a local owner.

Optional native resources are zero-or-one arrays. This avoids an upstream V
option-payload destruction issue without weakening ownership checks. The source
contracts still allow at most one value. Tests use a named consuming helper for a
native sandbox argument because the current compiler omits cleanup of that
otherwise-unused owned parameter on the mock's result-returning path. No compiler
patch or unsafe ownership bypass is used. Weak-expiry assertions verify both
successful sandbox transfer and failed-request cleanup.
