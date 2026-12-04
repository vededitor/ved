# Filesystem watcher translation

`fswatcher/` translates every production function in `crates/fs/src/fs_watcher.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`: 61 functions and 134 source comments, including all platform branches before the inline test module. `fswatcher_translation_map.json` maps the original source locations to the implementation. `source_comments.v` preserves the indexed comments, including upstream qualifications and TODOs.

## Implemented behavior

The module implements recursive watch coverage, reference counts, descendant promotion when a covering registration is removed, retaining coverage after a failed promotion, lazily initialized native and polling backends, max-watch-limit cooldown, stale-watch invalidation and reinstallation, deduplicated callback dispatch, and the 256-event dispatch batch limit. Registration tasks deduplicate pending paths, retry missing paths, move blocking filesystem operations to the supplied worker service, and cancel when their final task owner is released.

Path handling compares Rust-style components rather than textual prefixes: it retains `..` and an initial `.`, ignores repeated separators and interior `.`, handles Windows drive, UNC, and verbatim prefixes, and performs platform-specific case folding. Linux probing includes filesystem magic values, WSL drive mounts, escaped mountinfo fields, longest-matching virtiofs mounts, environment overrides, and the original interval clamps. macOS case detection follows the original `pathconf` return-value branches. Cached `SystemProbe` clones share the initialization state for poll intervals and watch-limit cooldown, corresponding to the Rust lazy statics; `new_system_probe()` creates this shared cache, while a literal injected probe can intentionally remain uncached.

Pending events implement sorted merge, path-only deduplication, scoped rescans, rescans that subsume older pending rescans, invalidation outside the watched root, and the source's enum ordering when multiple event kinds have the same path. The stream combines signal reception and configured latency before taking pending events. Symlink handling watches the resolved target and, for native watchers, its parent according to the original control flow. Malformed UTF-8 is decoded with Rust-compatible replacement boundaries for diagnostics and mount data.

## External integration points

The unavailable crates and operating-system event loops have typed service interfaces. A host supplies native backend creation, watch/unwatch operations, filesystem metadata/readlink/canonicalize calls, a scheduler, blocking-worker execution, timers, event channels, diagnostics, and telemetry. Each callback receives a real owned native resource through `sync.arc.Arc`. Default fallible service operations report explicit unavailable errors; they do not claim that a path is watched or that a missing filesystem operation succeeded. Nonblocking receive and rescan-diagnostic defaults report their unconnected state and return `none`; diagnostic and telemetry defaults report their unconnected state without inventing an event or result.

`PollJob.run`, `DispatchJob.run`, and `BlockingWork.execute` contain the translated local algorithms. The host scheduler only executes those jobs and supplies waiting, cancellation, and channel operations. `PollJob.poll_once` exposes a single retry step for deterministic tests. Task-release cancellation must be cooperative and nonblocking: a task can remove its own pending-task entry, and shutdown can release task handles while a registry lock is held. A synchronous join in a release callback would violate that contract.

Non-ASCII full Unicode lowercase and macOS NFC normalization require the `PathRules.unicode` callback, since the missing normalization crate has behavior beyond ASCII folding. Missing support returns an error. Windows verbatim-path simplification similarly uses `PathRules.simplify_windows` for the external sanitized-path/dunce operation; the source's direct verbatim-UNC-to-UNC conversion is local. These operations are intentionally not replaced by incomplete Unicode or filesystem approximations.

## Ownership and synchronization

The port uses owning values, consumed job arguments, borrowed receivers, real `sync.arc.Arc`/`Weak` handles, and real mutexes. OS watcher state and backend access have separate mutexes. Callback owners are cloned while the state lock is held and invoked after that lock is released. Registry mutation helpers return indices used inside the enclosing locked operation rather than escaped mutable references.

The final `OsWatcher` owner cancels the dispatch task, releases native backends and channels, and releases the scheduler after dependent resources. The final `FsWatcher` owner cancels pending registrations, extracts registered watches under their lock, and unregisters them outside that lock. Custom `Drop` implementations explicitly release every managed field. Arc fields are released with direct mutable `.drop()` calls, avoiding the current compiler's field-projection clone behavior for `drop_owned(field)`.

Retained streams, event sinks, callback payloads, and job captures own the backing state they require. Pending jobs capture registry owners rather than the `FsWatcher` owner, preventing an owner/task cycle. Optional owning registration payloads remain private and expose an owned cloning accessor; callers do not project an owning optional field from a shared result. Taking pending events creates an owned clone and clears the queued array; this preserves the source ownership transfer with an additional allocation.

## Validation

The shared batch validator compiles every production declaration using the unmodified V compiler with `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`, with a fresh temporary directory for each compiler call. The recorded compiler revision is `369a19248be1d70ae9f36d0c5473496f9df6024f` (V 0.5.2).

Eight behavior groups exercise recursive promotion failures, stale-watch recovery and cooldown, pending registration cancellation and worker dispatch, event/rescan ordering and root filtering, dispatch overflow and callback deduplication, path identity and retained event sinks, platform/environment/mount probes, and symlink/latency behavior. They run with native AddressSanitizer and UndefinedBehaviorSanitizer instrumentation. Negative ownership fixtures require a use-after-move diagnostic for `PendingEvents`; the positive clone fixture is checked, compiled, and run with both sanitizers. Exact commands and results are in `build/top200_batch_110_165/fswatcher_validation.json`.

These tests inject deterministic implementations of external services. They verify the translated local policy and native ownership cleanup, not live OS notification delivery or integration with the rest of Zed.
