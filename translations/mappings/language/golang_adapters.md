# Go language adapter translation

Rank 161, `crates/languages/src/go.rs`, from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb` is translated into `golang`.
All 23 production function bodies, installer continuations, task definitions,
runnable-selection logic and all 15 production comment lines are included.
The source map and original-comment ledger are adjacent JSON records.

`Host` retains a real `sync.arc.Arc[Native]`. The native handler takes immutable
borrows of the state and typed request and returns an owned reply. Cloning a
host retains the same allocation; `FetchTask` owns its cloned host, directory
and optional version, and `run` consumes the task. Adapter, completion, symbol,
context, capture and JSON inputs are borrowed. Strings retained in labels,
configuration, commands and task variables own independent storage. The regex
version extraction returns an owned copy of its match, so callers do not keep
process-output storage alive after parsing.

The typed native operations replace missing sibling services: filesystem,
process execution, HTTP release lookup, grammar highlights, settings, logging,
notifications and grammar assets. The default host fails explicitly. Service
handlers must return failed command exit status via `Reply.success`, missing
files and settings via `Reply.present`, and actual I/O failures via errors.
The application owns one `NotificationState` for its lifetime; its real atomic
compare-and-swap preserves once-only missing-Go notifications across adapters.
Host calls run when a consuming task is executed; the native application can
schedule that task on its own async executor.

The 13 task templates preserve upstream order and shell escaping. JSON tests
and benchmarks ignore non-string elements. POSIX, Windows drive and UNC file
URLs have explicit path-style conversion. Completion highlighting delegates
syntax parsing while preserving all source offsets, filtering and label text.

Validation uses the latest unmodified upstream V, `94e0969dbedad6922644123ceaf18ee55919e719`
(V 0.5.2), with `-ownership -W -gc none`. The production shared-library gate
uses `-no-skip-unused`; tests compile directly so upstream `vtest` is not rebuilt
under ownership flags. See the batch validation record for executed outcomes.
