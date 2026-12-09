# Collaboration server CLI (rank 999)

Source: `crates/collab/src/main.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb` (GPL-3.0-or-later).
The translation map covers all six production functions; both HTTP tracing
closures and panic formatting execute in additional local helpers. The four
Windows signal comments are translated in place and retained in the ledger.

`run` receives arguments after the program name. It preserves dotenv warning
behavior, version output, service-mode parsing and both original usage strings,
configuration/tracing/panic setup, root/health routes, listener setup, database
notification initialization, RPC server creation/start, API routes, periodic
extension refresh, shared state, HTTP traces, and graceful shutdown.

## Host runtime

`Host` is the typed boundary for the source's external dotenv, envy, tracing,
TCP, database, AppState, RPC, extension, signal and HTTP functions. A host blocks
only at corresponding Rust await points. `start_*` calls retain running tasks;
they do not imply those tasks have completed. `wait_for_signal_or_server_exit`
selects the interrupt future against HTTP completion. Unix installs SIGTERM
and SIGINT; Windows installs CTRL_BREAK and CTRL_C, preserving the source's
CTRL_CLOSE limitation. Interrupt handling logs, tears down the retained RPC
server if present, starts graceful shutdown, then awaits HTTP completion.

`RouterPlan` names root/health routes and the sibling route collections. The
native host must bind `handle_root`, `handle_liveness_probe`, `make_http_span`,
and `trace_http_response` to those routes/middleware and preserve socket-address
connection information. Cloudflare country extraction supplies the typed
request snapshot. A health probe queries the database only when state exists.

Configuration snapshots own the fields accessed by this source. Their
`native_config_id` retains the other `collab::Config` fields in the host; creating
AppState must use that same full configuration and Production executor.
`begin_scope`/`end_scope` bound native listener/state/task resources to the run,
including failures. Temporary setup databases are released with `defer` after
notification initialization, including its failure path. Native panic hooks
must force-capture the backtrace before calling `panic_trace` and emit the
result at error level. Native initialization failures that panic in Rust are
reported as contextual V errors at this library boundary.

`MissingHost` is a compileable disconnected implementation. It implements CLI
stdout/stderr and returns missing-adapter errors for external operations. Its
release-only methods panic if reached without a valid host, preventing silent
resource loss. No server, database, tracing subscriber or signal handler is
reported as running by this placeholder.

V inputs are borrowed, independent configuration snapshots clone, router plans
move into the HTTP host, and native cleanup follows lexical `defer` scope.
Compile/test with `python3 scripts/validate_top1000_tail20.py --module collabcli`.
It compiles test files directly in ownership mode, avoiding the upstream
`vtest` helper's own ownership errors. Native server integration is a separate
host responsibility.
