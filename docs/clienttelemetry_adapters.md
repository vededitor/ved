# Client telemetry translation

Rank 384 translates `crates/client/src/telemetry.rs` at source revision
`1ee5d079e0c70319134f3579db345be210b808bb`, blob
`a15ed91a672ed61d28f1eb05c24cda177b33e41f`. The manifest maps all 26 production
functions and all 30 production comment tokens. The two cfg-only test helpers
and the source test module are excluded.

## Implemented behavior

The module implements settings and authentication gates, identifier ownership,
one-day elapsed-time saturation, five/fifty-event debug/release thresholds and
one-second/five-minute timers. Threshold flushing requires an installation ID;
timed flushing does not. Flush resets the timestamp, drains the queue and clears
the pending timer before checking for an empty batch. It writes JSON log lines
before sending the HTTP request. Write errors discard the already-drained
batch, preserving source behavior. Non-200 statuses are logged; construction
and send errors propagate into the asynchronous wrapper's error logger.

The request reuses the supplied byte buffer and computes SHA-256 of seed, body,
seed. `EventWrapper` retains the flattened `type: "Flexible"` wire format.
Remote ingestion parses a bare flexible event, attaches remote metadata and
then follows normal ingestion, which sets `event_source` to `zed`. A small
number-aware decoding tree preserves integer precision beyond f64's exact
range. Wrapper timestamps require an integer token fitting i64. Known duplicate struct
fields are rejected; duplicate keys inside arbitrary property maps retain the
last value, as in serde. Optional body
fields preserve null-versus-omitted serialization. Release display names match
the pinned sibling: `Zed`, `Zed Preview`, `Zed Nightly`, and `Zed Dev`.

History is loaded before live registration; queue snapshots and subscriber
registration happen under the lock. Closed senders are pruned during the next
event. Parsing uses the final 5 MiB, skips a partial initial line, validates
UTF-8, ignores blank lines, and counts malformed records. Project detection,
sorted types and per-worktree deduplication are local. The client passes its
clock reading to `eventcoalescer`, which applies the twenty-second timeout
and one-millisecond single-event duration before the shared ten-minute
try-lock throttle. All platform OS-name/version branches are retained.

## Required native adapter contracts

`Host` has no default successful implementations. Its typed methods stand in
for absent native services and sibling modules.

| Boundary | Required implementation |
| --- | --- |
| `config`, `settings` | Native platform, architecture, release/app version, desktop/compositor metadata, build mode and settings snapshots. |
| Environment configuration | Resolve checksum seed and minidump endpoint once per process. `choose_environment_value` gives the compiled value precedence over the runtime value, including an empty string. Convert the selected checksum string to bytes. Supply runtime `ZED_GENERATE_MINIDUMPS` to `should_install_crash_handler`. |
| Clock methods | Own the native clock and supply the system/monotonic nanosecond values used by the source. |
| `edit_throttle` | Return a clone of one process-wide `Arc[EditThrottle]`, matching Rust's static mutex. |
| Job scheduling methods | Retain the owned job and run it on the appropriate executor. Scheduling must not invoke the job inline while the caller holds the state lock. |
| Task leases, `detach_task` | Final release cancels pending work and releases captures; detachment transfers execution to the native executor. Completed jobs release captures. |
| `observe_settings` | Retain the observer and call `update` after global settings changes. It retains state alone. |
| `register_quit_forever` | Retain the callback until shutdown and invoke on quit. Its intentional strong telemetry owner matches the leaked Rust subscription. |
| Channel methods | Bind unbounded channels. Receive waits for an event or channel closure. Subscriber sends return false when closed. |
| Filesystem methods | Preserve create/truncate, owned byte loads, and complete writes. The module applies the parsing cap after loading, as Rust does. |
| HTTP methods | Build the Zed endpoint and send the owned POST request; return numeric status or an error. |
| OS methods | Bind process/Windows APIs, text-file reading and sibling `util::parse_os_release`. Local code selects fallback paths and normalizes platform strings. |
| Event/log methods | Bind the telemetry macro/channel and logging. Tracing also occurs when metrics are disabled. |

Native services use actual `Arc[NativeHandle]` allocations. Each handle owns a
required `Release` context that releases the resource and captured context
exactly once. Numeric identities alone do not represent ownership.

## Ownership and synchronization

Telemetry owns a real Arc lifetime. Its separate `Arc[StateCell]` contains the
owned state and initialized `sync.Mutex`. Initialization and settings callbacks
retain state directly. The event loop captures Weak Telemetry; timers, flush
jobs and the intentionally persistent quit callback retain strong Telemetry.
Jobs explicitly consume their captures on every run exit. Channel endpoints
clone into their destination owners before the temporary aggregate drops.

Clock adapters preserve nanosecond ticks until after duration subtraction,
matching Instant precision at millisecond and strict timeout boundaries.
Every mutable shared-state access is locked; the process edit throttle has its
own mutex and uses `try_lock`. No borrowed state escapes a lock. Identifier
getters return retained Arc owners. Limited unsafe blocks provide interior
mutability behind these mutexes and free the owned native mutex allocation.
They do not bypass ownership checking for event/request/job transfers.

OS branches use separate helper functions to avoid the latest compiler's
duplicate cleanup path for borrowed local strings in `match` returns. No
compiler patches, disabled ownership checks or garbage collector are used.

## Validation scope

The compiler is unmodified V revision
`929a437f0278ec29a60348bfc04f629b09c28b30`, explicit `v_ownership`, with
`-ownership -nocache -no-parallel -cc gcc -gc none`. Full production validation
uses `-no-skip-unused -shared`; the batch gate also runs AddressSanitizer and
UndefinedBehaviorSanitizer, with leak detection disabled for runtime/native and
intentional persistent subscriptions.

Fifteen behavior groups exercise wire shape/precision, remote overrides,
settings/IDs, thresholds/timing, logging/checksum/order, error paths,
subscriptions/history, UTF-8/read cap, projects, editing throttle, platform
metadata, duplicate struct fields and callback lifetimes. Two negative fixtures check request moves and
an actual shared-state accessor escaping its local owner; a positive control
checks retained ownership and weak expiration.

These checks validate the isolated module and explicit adapter contracts.
Live GPUI, filesystem, executor, channel and HTTP integration requires native
Host implementations and is not claimed by this translation.
