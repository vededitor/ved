# Remote connection prompt and workflow translation

The port maps all production functions and comments from
`crates/remote_connection/src/remote_connection.rs`. It implements password/yes-no
prompt behavior, masking, confirmation and encryption failure handling, prompt
cancellation, modal dismissal, headers and view descriptions, foreground and
background delegates, download context, connection reuse and cancellation races.

## UI and service adapters

`Editor`, `PromptUi`, `PromptEntity`, `ModalUi` and `WorkspaceUi` are the imported
GPUI/editor boundaries. Native implementations serialize entity updates onto the
UI thread, render the typed `PromptView`, `HeaderView` and `ModalView`, and bind the
named confirm/cancel/toggle actions to the corresponding methods. The view
contracts retain key contexts, dimensions, labels, icons, masking tooltips,
selection/font styling, caps-lock warning and rotating status spinner.

`PromptUi.watch_cancellation` schedules a cancellation callback with the prompt
ID and generation. Replacement drops the previous watch task; callbacks call
`cancel_prompt_generation`. Generation checking also rejects stale already-queued
callbacks. `poll_prompt_cancellation` permits a deterministic executor to deliver
the same transition directly.

`PasswordEncryptor` must supply the actual encrypted-password implementation;
this module never substitutes plaintext as a production password. `PasswordSender`
transfers an owned encrypted result to the native one-shot channel. `AutoUpdater`
provides downloads and release URLs. `RemoteRuntime` creates native connection
and client futures; `ConnectTask.poll` implements their sequencing and the race
with prompt cancellation. Native errors propagate.

## Ownership

Cancellation senders are unique owners. Explicit send or destruction signals
the shared atomic receiver. Prompt destruction cancels an outstanding connection
and releases editor/environment/watch resources. Prompt handles and delegates use
`sync.arc`; `WeakPrompt` uses `arc.Weak` so client delegates cannot keep a closed
prompt alive. Successful known-password forwarding clones encrypted storage, as
the Rust delegate does. All response senders and futures move at submission.

For pooled connections, the task owns a cancellation sender until client creation
finishes; this prevents premature cancellation while the pooled connection is
being wrapped. Interactive tasks observe cancellation before polling connection
completion. Dropping a task drops its owned native futures and guards.

## Validation

The receipt records production ownership compilation, prompt masking and
confirmation, destructor cancellation, stale cancellation rejection, encryption
failure cleanup, modal/header state, weak-handle expiry, delegate forwarding and
download error context, pooled reuse and pending cancellation, negative ownership
and positive borrowing controls, and ASAN/UBSAN runs. Native UI rendering, real
password encryption, downloads and remote transports require their adapters.
