# Prediction progress and terminal rendering

Port of rank 638, `crates/edit_prediction_cli/src/progress.rs`, pinned to Zed `1ee5d079e0c70319134f3579db345be210b808bb`. The translation map accounts for all 31 production functions, 651 production lines, both platform width branches, and all 11 source comment tokens.

## Preserved behavior

The module implements the global initialization slot, shared progress counters, task replacement and step matching, task and example scope completion, synchronized status rendering, sorted ten-task display, overflow count, warning styles, logging dividers and filtering, final failure summary, and the worker tick/finish/join protocol. COLOR takes precedence over NO_COLOR; a valid NO_COLOR suppresses terminal detection. The terminal-width fallback remains 80. Names retain the source byte-width rule; ANSI visible width counts Unicode scalar values, not grapheme display columns.

Elapsed time comes from a monotonic nanosecond adapter. The 500 ms output threshold compares nanoseconds before formatting floors to milliseconds. This preserves sub-millisecond boundaries. Logging follows Rust lines semantics, including CRLF and omitted final empty line. The source retains a completed ticker handle until finalize; this deliberately also prevents a new worker starting before that finalize. A stale step handle updates a task by name, but its completion cannot remove a replacement with a different step.

## Ownership

`Progress`, `Runtime`, and the worker use upstream `sync.arc` owners. `ExampleProgress` and `StepProgress` implement Drop: they complete their scope once, then release their captured owner and owned name. The process integration retains one `GlobalProgress` owner, which provides the OnceLock identity and initialization rules; tests use isolated slots. A private mutex guards inline state, and its final owner destroys the mutex allocation. The join handle moves out of the lock before joining, so the worker can acquire the lock to finish. A native scheduler must enqueue rather than synchronously execute a tick while registration holds the progress mutex.

`truncate_to_visible_width` returns a named-lifetime borrowed slice. `CowText` owns its text and its named-lifetime view borrows that owner. The current compiler does not reject every escape of a reference nested inside a returned aggregate, so the short-text arm conservatively clones the source rather than retaining an unchecked reference. This changes allocation behavior, not rendered content. Its byte-prefix truncation retains Rust's panic at a non-UTF-8 character boundary. No borrowed strings or state views are retained by native methods. The private completed vector exposes no slices, allowing its obsolete growth buffers to be released.

## Missing integrations

`RuntimeApi` is the typed boundary for monotonic clock, environment lookup, stderr and terminal size, process logger installation, native worker scheduling/join/detach, and the sibling RUN_DIR path. Its erased retained implementation enters through an explicit unsafe factory whose contract requires ownership of every capture; all other native arguments are synchronous borrows. `environment_present` means Rust `env::var(name).is_ok()`, including valid Unicode. Logger installation and stderr failures are intentionally ignored, matching the source. `UnavailableRuntime` compiles all declarations and fails explicitly if an unconnected operation is invoked. No terminal, thread, filesystem, or process logger implementation is claimed by this port.

## Validation

Nine behavior groups exercise exact output, initialization identity, native last-owner release, weak expiration, RAII scope counts, the nanosecond threshold, overwritten-task handling, COLOR precedence, tick lifetime and joining, sorted overflow output, substatus and warning rendering, Unicode/ANSI and byte-width truncation, line handling, duration boundaries, and failure percentages. The focused gate compiles every production declaration with unmodified upstream V ownership mode, runs behavior and imported positive controls normally and under ASan/UBSan, and checks real-API direct slice and Cow-view escape, moved Runtime reuse, and native admission failures. Sanitizers run with leak detection disabled; the receipt does not assert global leak freedom for V standard-library internals.
