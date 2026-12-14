# Switchable headless/windowed example (rank 928)

All ten production functions and nine original comments from
`crates/gpui/examples/toggle_headless.rs` are translated at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The three platform-specific
`display_environment` implementations are separate callable V functions, so
Linux, Windows and other-platform behavior can be tested on one host.

`TodoEntity` uses an Arc-owned todo allocation. Clones share both identity and
address. `message` borrows its owner's string, and `describe_todo` prints the
index, original message, entity identity and address. `Todos` owns the ordered
entity list and optional window identifier; rendering and inspection borrow the
state, while creating a todo consumes its text. The original multilingual sample
cycle, optional custom-message prefix, command split at the first ASCII space,
list output and notification behavior execute locally.

Display parsing preserves Unicode whitespace, explicit empty values, first-equals
splitting, duplicate-variable replacement, the Linux variable allowlist and
Windows unsigned session validation. Empty Linux arguments detect the current
environment, explicit arguments start from an empty environment, and Windows
arguments update a detected environment. Other platforms ignore the arguments.

`run_command` awaits the typed native `request_windowing` adapter before opening
a window. It avoids switching when already in the requested mode, keeps repeated
open idempotent, removes/takes a window before requesting headless mode, activates
the application before activating its window, and prints the resulting mode.
Errors preserve the source's operation ordering, including a taken window being
absent even if native removal fails.

`Runner` owns the command receiver, todo state and window-closed subscription.
`tick` implements the original 25 ms timer/drain loop and logs a command failure
without dropping later queued commands. `window_closed` clears only the matching
window. `StdinPump` owns the sending endpoint, stops after a send failure, and
prints/stops after a read error. `initialize` builds this runtime; `main_example`
moves it into the host's detached background executor. Application options retain
Linux's all-windowing-mode setup, initial headless mode and explicit quit policy.

Native application/window operations, standard-input thread creation, channel
endpoints, executor waits and subscription attachment are explicit `Host`
boundaries. Handles are Arc owners with release callbacks. A window retains the
todo entity identity and subscription; its renderer receives a fresh borrowed
`Todos` value from the UI runtime instead of retaining a raw mutable state
pointer. The host must serialize command/window callbacks on that runtime's UI
thread and retain a passed `TodoWindowFactory`, `StdinPump` or `Runner` for the
corresponding native task's lifetime. `MissingHost` errors or panics explicitly.
These adapters make the translation compile and executable under a test host;
they do not start a native desktop/stdin loop until attached.

Behavior tests cover every platform parser, command creation/listing, stable
entity addresses, rendering, repeated transitions, native failure ordering,
startup, queue draining after errors, window-closed callbacks, stdin failure,
explicit quit and detached ownership. Imported positive, move-rejection and
escaping-message-borrow fixtures exercise the ownership API itself.
