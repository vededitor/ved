module darwincommand

// Original production comments retained from the pinned Rust source.

// Rust source line 19
/// A new pipe should be arranged to connect the parent and child processes.

// Rust source line 22
/// The child inherits from the corresponding parent descriptor.

// Rust source line 24
/// This stream will be ignored (redirected to `/dev/null`).

// Rust source line 177
// Optimization: if no environment modifications were requested, pass None

// Rust source line 178
// to spawn_posix so it uses the `environ` global directly, avoiding a

// Rust source line 179
// full copy of the environment. This matches std::process::Command behavior.

// Rust source line 303
// posix_spawnp resolves programs against the parent's cwd/PATH, not the child's.

// Rust source line 399
// The Rust runtime sets SIGPIPE to SIG_IGN before `main`, and ignored

// Rust source line 400
// dispositions survive exec, so without this children would never die

// Rust source line 401
// from writing to a closed pipe. Reset it to SIG_DFL, like std does

// Rust source line 402
// (rust-lang/rust#101077). Like std, we don't touch the signal mask,

// Rust source line 403
// so deliberately blocked signals (e.g. via `nohup`) stay blocked.

// Rust source line 431
// With POSIX_SPAWN_CLOEXEC_DEFAULT, any fd without a file action is

// Rust source line 432
// closed in the child, so inheriting a stdio fd requires an explicit

// Rust source line 433
// addinherit_np action; without one the child's fd 0/1/2 would start

// Rust source line 434
// out closed and could be silently reused by its first open().

// Rust source line 517
// Set close-on-exec on both ends of the pipe.

// Rust source line 518
//

// Rust source line 519
// Without this, unrelated spawns elsewhere in the process (e.g.

// Rust source line 520
// `smol::process` or `async_process`, which on Apple platforms use

// Rust source line 521
// `posix_spawn` *without* `POSIX_SPAWN_CLOEXEC_DEFAULT`) would inherit

// Rust source line 522
// these file descriptors and keep the pipes open even after we drop our

// Rust source line 523
// side.

// Rust source line 542
// Set close-on-exec for this pipe, for the same reason as in `create_pipe`.

// Rust source line 555
/// Zero means `Ok()`, all other values are treated as raw OS errors. Does not look at `errno`.

// Rust source line 556
/// Mirrored after Rust's std `cvt_nz` function.
