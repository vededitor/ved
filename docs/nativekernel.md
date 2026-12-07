# nativekernel

This module translates `crates/repl/src/kernels/native_kernel.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`, rank 770 in `top800.txt`. The JSON translation map records every production function and comment.

## Native and sibling integration

Host supplies existing util::process, GPUI executor, Jupyter runtime/data paths, UUID, ZeroMQ sockets, peer identity, start_kernel_tasks, Python invocation, logging and ephemeral OS port reservations. Each reservation releases its native listener before returning, matching the documented Jupyter port race.

Filesystem, ProcessApi, KernelSession and MessageSink preserve native/shared service state through typed interfaces. The adapter may block an executor worker where Rust awaits; discovery output remains in original data-directory order and failures are skipped as upstream does.

## Ownership

All tasks retain the same native process, filesystem and session services. Mutable status notifications go through the live session, without snapshots.

Kernel kill cancels the status task, closes both shared channels and kills the process. Drop first removes its connection file then kills. A process resource closes when its last task/kernel owner is released.

Getters return receiver-bound borrows. The optional reply is represented by a zero-or-one owned array; setters consume and replace replies.

Kernel creation consumes its inputs and transfers all four sockets to start_kernel_tasks. Filesystem discovery returns owned specs; command construction borrows and clones only its owned output.

Native owners use zero-or-one arrays to take opaque interface payloads during cleanup. Custom `Drop` methods release native handles and their retained interface storage explicitly; moved tasks retain resources through completion or cancellation.

## Validation

The focused batch validator compiles every declaration with unmodified upstream V in `-ownership` mode, runs behavior tests, checks a rejecting ownership fixture and a positive control, and records the actual compiler revision. Native tests use in-memory services and resource counters; the OS/GPUI adapters remain explicit integration boundaries.
