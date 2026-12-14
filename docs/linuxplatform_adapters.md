# Linux platform translation

## Source and coverage

`linuxplatform` translates rank **138**,
`crates/gpui_linux/src/linux/platform.rs`, from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The source crate is licensed under
**Apache-2.0**. All **108 production functions**, including the nested power
callback slot selector and Linux device-number helpers, appear in
`docs/linuxplatform_translation_map.json`. All **82 production comments** are
retained in the indexed `source_comments.v` ledger. The two inline test modules
are excluded from the production inventory.

The port includes common-state initialization, source registration and idle
callbacks, power event routing, initial and subsequent display connections,
platform methods, background and foreground task bodies, file-picker and
open-URI portal policy, credentials, idle inhibition, XKB key handling, cursor
names, clipboard pipe reads, and sysfs GPU identification. Source-local retries,
filters, callback replacement rules, and transition decisions execute in V.

## Native integration boundary

`Host` is a typed boundary for genuinely external services: calloop and GPUI
executors; Wayland/X11 connection implementations; system D-Bus and portals;
libxkbcommon; process launching and environment lookup; file descriptors and
filesystem reads; oo7 keyring items; notifications; display, window, cursor, and
clipboard objects. `Operation`, `Call`, and `Reply` carry explicit operation
kinds and typed payloads. Native objects are `Resource` owners, not fabricated
integers representing successful results. A disconnected host returns an
operation-specific unavailable error. It does not create a working platform,
open a dialog, fabricate keyring data, or silently complete a job.

`Host.spawn` consumes a `Job` and returns an owning task resource. The executor
must retain that job until completion or cancellation and invoke its `run()`
body in the requested executor context. `run()` implements the translated
source async body, in source order. `Host.invoke` is the bridge for external
native operations and their awaits; it must complete an awaited operation
before returning that operation's reply. `pending` is a task-poll state, not a
completed native await. Scheduling, native future readiness, and timer waiting
are supplied by the integration. The production module supplies no eager fake
executor. The fixture executor stores real owning jobs, drives them explicitly,
and releases them when completed or cancelled.

`Host.install` consumes `SourceRegistration`, retaining the exact common state,
receiver, and loop handle. Its native channel bridge calls `runnable_message`
for foreground messages or `power_message` for power messages; channel-close
notifications do not invoke either method. Foreground messages transfer the
runnable into an owned `IdleJob` through `Host.idle`. The idle body records the
running task, executes the runnable, saves its timing, and only then reads the
current after-runnable callback. This preserves the source's event-loop order.

The process adapter accepts an owning `Command`, including an optional native
builder owner for properties held by the external `open::commands` crate.
Graphical environment application is recorded separately from the builder's
existing environment. The native bridge applies the source environment's three
display variables, including removal of unset variables, while preserving other
builder configuration. The optional activation token is applied afterward.
`OsString` stores raw Unix bytes, so paths and arguments are not forced through
UTF-8 conversion. URI parsing and conversion to Unix file paths are typed
boundaries to the source's external URI/URL libraries.

`Features` represents the source configuration branches: Wayland, X11, screen
capture, and FreeBSD. The platform remains headless until its initial connection
is applied. A missing display backend can fall back to headless only when the
allowed modes permit it. Missing screen-capture support follows the inherited
GPUI trait defaults. The Linux titlebar fallback keeps three optional button
slots on each side, with minimize, maximize, and close on the right, in order.
Power modes retain Unknown, LowPower, Balanced, and HighPower.

## Display connections

The rank 1050 translation in `display_connection.v` selects Wayland first,
then X11. Each backend needs its feature, an allowed mode and a nonempty
display variable. Selection reads the original OS bytes. The host no longer
receives `select_backend` calls.

Windowed calls carry the backend and a retained connection as their last
resource. Headless connections still delegate display enumeration, primary
display lookup, window creation and window counts. The keyboard layout
adapter constructs the headless layout from the supplied name `unknown`.
Headless dialogs have no window identifier to await. With screen capture
enabled, a headless source request returns a task that fails when polled.

## Preserved local decisions

Power events invoke callbacks outside the common-state lock. Repeated reports
of the same power mode do not invoke the callback. Taking a callback temporarily
clears its slot; after invocation, the old callback is restored only if the
callback did not install a replacement. Connection changes apply the same rule
to keyboard-layout and display callbacks. The previous connection is released
after replacing it and outside the state lock.

The startup activation token and inherited Wayland socket are taken before
creating the event loop or executors. An explicit environment token takes
precedence. Startup resources are consumed once, including closing an unused
socket when starting headless. Later connections receive a fresh empty startup
environment. A mode request rejects conflicting requests and invalid mode
changes, wakes the loop, and waits for the loop's completion result. The open
window check occurs when applying the transition, exactly as the source body
does. A failed connection preserves the previous connection. The final platform
owner installs headless state, releases the previous native connection, invokes
the cache-invalidation callbacks, and waits for X11 clipboard handovers.

Open-file dialogs choose the source title, modal flag, optional accept label,
multiple-selection flag, and directory flag. Successful responses filter
invalid/non-file URIs; a successful empty list remains a successful empty list.
Save-file dialogs inspect only the first URI. They do not skip an invalid first
URI to select a later one. Missing portal implementations receive the source's
specific error message. Response errors produce an absent result, while other
native errors propagate. A build without graphical backends returns an absent
result immediately.

Credentials create and unlock the keyring, use the exact `zed-github-account`
label and URL/username attributes, and request replacement on writes. Reads and
deletes skip label failures and unrelated labels, then stop at the first
matching item. A matching item without a username is an error. Passwords cross
the source's non-zeroizing API boundary as owned byte arrays; no stronger
zeroization guarantee is claimed.

Idle inhibition spawns acquisition independently from the receiver-versus-timer
wait. Acquisition errors retain their source context. The timer duration is ten
seconds. An abandoned sender has its own error, and a guard delivered after the
receiver has timed out is released. The guard's last owner schedules the native
request's close operation. A test fixture uses real owned channel endpoints and
late delivery to check this release path.

Opening a URI tries each desktop launcher in order and stops after the first
successful exit. Spawn failures, wait failures, and unsuccessful exits follow
the source logging branches. The portal is attempted after every launcher
fails, and user cancellation is ignored. Revealing a path opens the file first,
tries the open-directory portal without asking for its response, and falls back
to the directory itself or its lexical parent. Restart builds the source shell
script and supplies PID, executable path, and all arguments as positional
arguments; dynamic values are never interpolated into the script.

The XKB logic preserves named keys, keypad-name stripping, control-letter
mapping, the digit exception, physical-key fallback for non-Latin layouts,
shift removal for single symbols, and the control/DEL filter for `key_char`.
The source's unusual shifted mappings for physical keycodes 59 and 60 are kept.
Dead-key strings preserve the doubled combining characters present in the
source. Compose tables try `LC_CTYPE` first, then `C`. Context creation disables
default include paths and rejects a null native context. Cursor names retain
their source fallback order.

Pipe reads set nonblocking mode, poll before every read, retry interruptions and
would-block reads, append chunks of at most 8192 bytes, and return on EOF. Each
poll receives the complete timeout again, so slow progress resets the deadline.
The timeout text retains Rust duration formatting. Linux device major/minor
extraction, Unicode whitespace trimming, lowercase `0x` stripping, checked
32-bit hexadecimal parsing, sysfs paths, and GPU-hint logging are implemented
locally.

## Ownership and API adaptations

`Resource` owns `sync.arc.Arc[NativeResource]`, with a concrete final native
release function. Common and platform state have real Arc owners and mutex
allocations. `WeakPlatform` uses an actual weak Arc; loop-iteration callbacks
cannot keep a destroyed platform alive. `NativeResource.get`, keystroke text
views, and other direct borrows use apostrophe lifetimes. Jobs, callbacks,
registrations, commands, task replies, activity guards, and snapshots of menu
state retain their actual native captures.

Callbacks are temporarily retained by explicit clones while their stored slot
is cleared. This adds reference-count operations to the source's take-and-restore
flow without changing callback selection or replacement policy. Native
connection replacement uses the same temporary-owner technique so the final
native release occurs outside the lock. Every custom `Drop` explicitly cleans
its owned fields. Void native calls bind and destroy the entire reply, including
unexpected additional owned reply payloads; tests inject such payloads to check
that cleanup rather than assuming void replies are empty.

Optional owning objects use zero-or-one arrays or a presence-bearing owner
container. In particular, `ResourceList` keeps the distinction between absent
and present-but-empty window stacks. Operations that always return `Some` in
Rust, such as menus and button layout, expose the contained value directly.
Scalar options remain ordinary V options. Returned native task values are
owned and consumed; callers should use clone accessors when retaining data
beyond an owning reply's lifetime.

The generated Rust debug-character table is MIT-licensed, shared with the
existing profiler translation, and records its Rust 1.100.0 / Unicode 18 source
in `debug_unicode.v`. The associated license is
`docs/rust_unicode_LICENSE-MIT`. All translated Linux platform logic remains
Apache-2.0.

## Validation

The module uses the current unmodified managed compiler, **V 0.5.2** revision
`e35f54e0b45fc5cfdd5300b29e91a4e329649269`. The full production build includes
`-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`.
All 30 focused behavior groups, both exact-line ownership rejection fixtures,
and the native positive ownership control pass. Behavior and the positive
ownership control use AddressSanitizer
and UndefinedBehaviorSanitizer. Leak detection is disabled by the shared runner;
explicit native allocation/release counts, retained callback counts, channel
endpoint cleanup, and weak-owner expiration supply the concrete release checks.
Marked negative fixtures require errors at the exact line reusing a consumed
owner or returning a native borrow from a local owner.

```sh
python3 scripts/audit_top200_batch_111_143.py ../zed-upstream --module linuxplatform
python3 scripts/validate_top200_batch_111_143.py --module linuxplatform --sanitizers
```

The validator uses a fresh temporary directory for each compiler invocation.
Exact commands, diagnostics, native results, compiler identity, and the final
module fingerprint are recorded in
`build/top200_batch_111_143/linuxplatform_validation.json` and the accompanying
`build/top200_batch_111_143/linuxplatform/` artifacts.
