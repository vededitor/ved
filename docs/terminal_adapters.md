# Terminal source translation

Source: `crates/terminal/src/terminal.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb` (rank 35).

## Local behavior

The module maps all 161 production function bodies and the 13 action declarations. The two inline test modules and three test-support accessors are excluded. The indexed source ledger retains all 255 production-scope comments, including comments adjacent to excluded instrumentation.

Local V code implements terminal modes and builders; environment preparation; display replacement and output generations; first-event processing and wakeup batching; backend/internal event ordering; clipboard and color response routing; selections, resize coalescing, scrolling and Vi input; startup marker synchronization; paste normalization; hyperlink gestures and throttling; CWD history; process titles; task completion and summaries; process-pipe pumping; PTY release; palette conversion; ANSI handler text/span accumulation; and command-name normalization.

Call `register_actions` while initializing the terminal module in a native host. `TerminalMode` internals and the task completion receiver stay private so the task constructor pairs its channel endpoints.

## Native adapter contract

`Host.call(NativeCall) !NativeReply` is the explicit boundary for missing Alacritty, VTE, PTY/process, GPUI, channel, clock/executor, settings/theme and sibling mapping primitives. `NativeKind` names each leaf operation. The default implementation returns an error naming the missing leaf. Calls do not dispatch the translated source functions back to a host.

Every returned native resource is a `NativeHandle` backed by `sync.arc.Arc[NativeResource]`. The host supplies a release callback. Cloning a lease retains the same native object; its final owner runs the callback once. Do not return bare IDs without resource ownership.

- `create_event_channel` and `create_completion_channel` return exactly two handles, sender then receiver.
- `new_term`, `new_regexes`, `new_output_parser`, `open_pty`, `process_info_from_pty`, `spawn_event_loop`, `capture_signal_mask`, `new_subprocess_reader`, and `begin_subscription` return exactly one handle.
- `snapshot` returns exactly one `Content`; `find_hyperlink` returns zero or one `HyperlinkMatch`.
- `spawn_subprocess` uses null stdin and piped stdout/stderr; it returns child, stdout-reader, and stderr-reader handles in that order.
- `pipe_read` uses `flag` for an available chunk, `closed` for EOF, and `error_text` for a read error. Each stream retains its own parser and CRLF state. `child_status` uses `flag` for a ready result; `error_text` reports status failure. Status checks must not hold the child mutex across an executor wait.
- `parse_ansi` emits VTE `Handler` events. The V handlers implement text output, carriage returns, tabs, foreground/background spans and reset. Parsing ANSI syntax itself belongs to the original external VTE dependency.
- `parse_output` and other Alacritty leaves must honor the grid lock. `sync` acquires and releases that lock around its ordered event drain. Leaves called under that scope must not acquire a second non-reentrant lock. Calls outside `sync` must acquire their own appropriate lock.
- `grid_point_and_side` receives the current display offset, not history size. Position is relative to terminal bounds.
- `send_completion` is a bounded one-shot try-send. Full and closed are intentionally harmless where the Rust code ignored them.
- `delayed_kill` retains its process handle through a 100 ms timer before killing the child.
- `format_clipboard`, `format_color`, and `format_text_area` invoke the supplied callback lease and return its formatted bytes. They execute in the same order as other PTY replies.
- `new_marker_id` returns the next process-wide atomic ID, initially one, with relaxed atomic ordering.

The host installs event delivery in `begin_subscription`, then calls `process_backend_batch` with owned batches. The native receiver uses a four-millisecond batching window. The V function processes the first event immediately, coalesces wakeups, caps the ordinary batch at 101 events, preserves remaining order, validates output generations, and yields between batches. A native subprocess-reader task schedules `poll_subprocess`; it invokes the V pipe and completion state machine until it returns true. Native timers, pipe readiness, runtime scheduling and window/entity access remain adapter work.

`find_matches` retains the grid and consumes the search owner while the host performs the background Alacritty search. `wait_for_completed_task` returns the host's pending/ready channel reply. These are completion boundaries for the surrounding executor.

Optional text and process IDs use `OptionalText` and `OptionalPid`, separating missing values from adapter failures. Zero/one arrays represent optional owned resource handles. Callers must not insert more than one item where the field contract is optional.

## Ownership

Owned Rust strings, vectors, maps, task/channel handles and terminal resources become owning V values. Immutable observations use `&` receivers; mutations use `mut` receivers. Arc clones preserve shared resource identity, including Cell extra storage and hyperlink text. Independent copies use explicit `.clone()`.

`last_content`, `task`, `pid_getter` and `IndexedCell.deref` return borrows tied to their receiver. Render callbacks receive a borrowed cell array; their generic return value is preserved. The temporary snapshot stays alive for the callback, and ownership checking must reject a returned view escaping that scope.

`Terminal.drop` kills its owned subprocess and releases active PTY resources. V custom destructors replace inferred aggregate-field destruction, so the terminal destructor explicitly calls `drop_owned` on its owning fields after its process side effects. `NativeHandle` has no custom destructor and therefore receives inferred cleanup of its Arc field. Explicit PTY release is idempotent and preserves process metadata and the displayed grid. The ownership fixtures test actual API moves and borrowed-reference escapes, with a positive shared-handle control.

## Validation scope

The module is built in `v -ownership -gc none` mode, with every declaration checked by `-no-skip-unused -shared`. Behavior tests exercise local decisions with deterministic native leaves; they do not claim a running Alacritty/GPUI or OS terminal integration. The separately recorded batch CI run is the source of truth for compile and test results.

`BackendEvent.debug_text(host)` preserves the original Rust variant spelling. Its `format_exit_status` leaf supplies the platform-specific standard-library `ExitStatus` display text; the V method adds the original `ChildExit(...)` wrapper. Owned event/search/ANSI result values have explicit `IClone` implementations matching the Rust derives.
