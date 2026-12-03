# Terminal core — rank 35

This module translates the production sections of `crates/terminal/src/terminal.rs`
at `1ee5d079e0c70319134f3579db345be210b808bb`. The complete source has 6,510
lines; production sections are 1–554 and 609–3673. The source inventory maps
161 production function bodies and excludes three test-only inspection helpers,
the early `domain_tests` module and the final `tests` module. All 255 production
comments survive verbatim in `source_comments.v` and have adapted counterparts
next to the mapped V implementation.

## Ownership

Compile with `-ownership -W`; the module rejects ordinary mode. `Terminal`, builders,
parsed text, task state and events own their dynamic data. Immutable helpers use
borrowed receivers/parameters. `last_content_view`, `IndexedCell.deref` and
`task` return independent owned snapshots: the current compiler does not always
retain returned-field loans through a subsequent owner move. The local renderable-cell callback
consumes an owning snapshot that it can retain. `StyledAnsiTextHandler.finish`
consumes the handler.

`NativeHandle` and `Host` use `sync.arc`. Native resources retain their runtime;
cloning a handle increments its reference count, while `downgrade`/`upgrade`
provide genuine weak ownership. Native resources are released once, by the last
strong owner. A detached delayed-kill continuation owns a process-info clone, so
it can terminate a process 100ms after the terminal relinquishes its live PTY
sender. Formatter callbacks in backend events likewise own retained handles.

`CompletionSender`/`CompletionReceiver` model the bounded, capacity-one channel
used by task completion and startup handshakes. Sending enqueues one status while the channel is empty;
dropping the last sender closes the channel and wakes a polling receiver;
dropping the last receiver closes it to further sends. Receiving clears the slot so a later exit notification can be queued. The task
mode constructor creates its paired endpoints together. A completed-task waiter
consumes the channel's queued status, matching the source's receiver semantics.

The current compiler accepts some closures that retain references to a local
stack owner after returning. The production host API therefore requires a
`StaticHostCallbacks` wrapper whose fields are private. Only the explicitly
unsafe `static_host_callbacks` constructor accepts bare function values. It
requires static named trampolines; captured native state is owned by the Host
runtime identified by its id. The current compiler only warns when an unsafe function is called outside an
unsafe block. The supported builds enable `-W` to reject that call; the
validation report separately records the default warning-only behavior.
`adopt_formatter` is the corresponding native ownership-transfer boundary for a
new formatter resource. No translated terminal-state logic uses unsafe blocks.

Owning handle scopes use explicit `defer { drop_owned(owner) }` where the
current compiler does not emit cleanup for a returned/option-bound local.
This preserves Rust scope cleanup on normal and error exits without changing
the compiler. Custom destructors explicitly clear all owned fields because V
does not automatically recurse into fields after invoking a custom Drop.

## Missing sibling/native dependencies

`NativeRequest`/`NativeReply` provide typed contracts for the unported Alacritty
grid and parser, PTY creation/event loop, process inspection and signals, GPUI
clipboard/events, key/mouse mappings, clocks, and native path resolution. These
are dependency calls already present in the Rust source; they do not perform the
terminal's control flow. `missing_host` returns a descriptive error for every
unimplemented call and panics if asked to schedule work. It does not report a
successful PTY spawn or fabricate terminal output.

A host must honor the following contracts:

- Newly returned resource IDs transfer one native resource into V. A final
  `release_resource` releases it. Multiple strong V handles share that one
  resource, rather than releasing the same ID independently.
- `lock_term` returns a guard resource and holds the emulator mutex for the
  current dispatch batch. Grid operations on that thread use the active guard;
  releasing the guard unlocks it. `parse_output` serializes writes from both
  subprocess pipes against the same mutex.
- Native calls borrow their request only for the duration of the call. They must
  clone any value they retain. The scheduler consumes a `BackgroundTask` and must
  retain/poll it until completion or cancellation.
- Process, PTY, parser, receiver, task and formatter IDs have distinct kinds.
  `spawn_subprocess` returns child/stdout/stderr IDs and uses null stdin with
  piped stdout and stderr. `read_pipe` is nonblocking, returns at most 8,192 bytes,
  distinguishes pending from EOF, and reports read failures via `!NativeReply`.
- `spawn_event_loop` receives sender, emulator, and receiver IDs, in that order,
  and drains pending output before reporting child exit. Signal-mask capture
  occurs before `BuildTask.run` is moved to a background executor.
- `current_process` returns normalized OS-path strings; on Unix the host should
  use the same lossy conversion for non-UTF-8 process paths as upstream.
- `poll_event` may wait up to its supplied timeout. GUI hosts should wake
  `Terminal.poll_event_loop` on receiver activity, using their own foreground
  entity ownership to keep the terminal alive during the call.

## Async adaptation

`TerminalBuilder.new` returns an owning `BuildTask`; the host executor calls its
consuming `run` method in the background. The foreground `subscribe` consumes the
builder and stores the event receiver in the terminal. The foreground scheduler
then calls `poll_event_loop`: it processes the first event immediately, batches
subsequent events for four milliseconds or more than 100 non-wakeup events,
coalesces wakeups, and preserves wakeup-before-other-event dispatch order.

`find_matches` returns a `MatchTask` retaining the emulator. Startup/task waiters
return `PendingCompletion` state machines. `BackgroundTask.poll` handles detached
100ms process kills and subprocess output. The two pipe states retain separate
parsers and CRLF carry flags; both pipes must close before child-status polling,
and pending status checks are spaced 20ms apart. Cancellation releases retained
owners through normal V ownership cleanup.

## ANSI text and snapshots

The styled/plain handlers preserve UTF-8 byte span offsets and their distinct
carriage-return behavior. The local text-only ANSI tokenizer recognizes SGR
named/indexed/RGB colors, OSC/DCS strings, CSI tab controls and ordinary control
characters. Full terminal emulation remains the external Alacritty/VTE parser
contract; this helper is not a replacement for the complete grid emulator.
`with_renderable_cells` moves an owned cell snapshot into its callback and
returns the callback result without exposing an unlocked native grid pointer. `pid_getter` similarly returns a retained process-info lease rather
than a reference into a dropped terminal.

## Validation scope

`examples/terminal_core` is a deterministic native-contract fixture, not an
actual PTY or GUI. All native resource counts return to zero, including failed
PTY construction, and all eight Host runtime owners release. This is resource
and payload ownership validation, not a claim that every compiler/standard-library
wrapper allocation is reclaimed under `-gc none`; the current V runtime can
retain some such storage, including shared-state wrappers. It checks the translated state transitions, output/summary
ordering, gesture suppression, bounded completion channels, and native lifetime
accounting. `scripts/check_terminal_core_ownership.py` also compiles all module
declarations with `-no-skip-unused -shared`, compiles negative move/borrow/static
registration probes, and records the accepted compiler callback and
returned-field escape probes separately. Those probes are never executed. The generated validation JSON records what was actually run.
