# Remote connections translation

This module translates rank 263, `crates/recent_projects/src/remote_connections.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob `627687a322fec36496481622fc2c10d8dacccaa4`. Production lines 1–539 contain 14 functions and five exact comment tokens. The pinned recent_projects Cargo manifest declares GPL-3.0-or-later. Inline Rust tests are excluded from the production scope.

## Preserved connection flow

`open_remote_project` constructs an owning `OpenTask`. Its `poll` method implements the complete source flow: existing-workspace lookup, reconnection observation and activation, reuse of a live connection, fallback after a dead connection, requested-window reuse, saved window-position loading, initial local-project creation with worktree trust disabled, modal setup, cancellation versus connection selection, connection and workspace-opening retries, error prompts, conditional window removal, trust tracking after the workspace-opening error branch, and final navigation.

The distinction between connection failure and workspace-opening failure is retained. Cancelling the connection-error prompt removes a newly created window and returns without trust tracking. Cancelling after workspace opening fails additionally tracks the initial project's worktree trust. A direct cancellation signal finishes the modal and returns the window without removing it. Retry reuses the same window and starts a fresh cancellation channel, delegate, and connection attempt. Existing-workspace file errors are shown individually; successful items remain aligned with their original path positions.

The source's `futures::select` can poll either branch first. `Host.select_cancel_first` supplies that native polling-order choice; the local task preserves both outcomes when connection and cancellation are simultaneously ready. It does not impose a fixed winner. Tests exercise both orders.

## Resumable jobs and native services

Each source await is represented by an owning resumable operation: saved-position loading, reconnection observation, path existence status, existing-file opening, connection, prompts, and new-workspace opening. `PollState` distinguishes pending, ready and failed results. A pending poll returns control to the executor; it does not block, sleep, or spin. The executor must requeue on native readiness and drop a completed or cancelled task after consuming its result.

`Future[T]` requires `poll` and `drop`; `Job[T]` owns the native future. Native implementations use concrete, non-generic owner structs with `Drop`, retaining their captured state. No native service has a success stub. `Host` is the required bridge to GPUI, workspace/project/database services, the existing remote transports, native processes, path utilities and settings conversions. The transport `RemoteConnection.build_command` remains responsible for constructing the actual remote command. `path_exists` locally supplies `test`, `-e`, the lossy native path, empty environment, absent working directory/timeout, and noninteractive mode, then maps build, spawn and status failures to `false` exactly as the source does.

The compound UI bridge methods have explicit source contracts. `activate_workspace` activates the window and selected workspace under one native window update. `show_connection_modal` activates the window, hides the old modal, toggles the connection modal with the owning options/paths, and returns its optional prompt. `critical_prompt` uses Critical severity and the supplied Retry/Cancel buttons. `open_window` creates the local project, workspace and MultiWorkspace with the passed app state, window bounds, centered layout, and disabled initial worktree trust. These are missing widget/context services; retry, branch selection, cancellation and all other assigned-file decisions remain in this module.

App, workspace, client, delegate and remote-connection values retain native allocation identity through `Arc`. Delegate creation receives a weak prompt identity. `CancellationSender` is a unique owner: sending makes the receiver ready, and dropping it closes the channel. `ReconnectObserver` sends only once when the connection leaves Reconnecting; dropping the observer also wakes its receiver as a closed one-shot channel. The owning subscription survives exactly while `ReconnectTask` waits and is released when the wait finishes or is cancelled.

## Paths, settings and navigation

`Path` owns native bytes/code units with an encoding tag. Required native path services implement UTF-8/lossy conversion, URL-path conversion and the sibling `PathWithPosition` parser. Non-UTF-8 paths remain intact and bypass string parsing. URL paths are converted only after the remote path style is known. A parsed line/column suffix is used only if the original literal path does not exist; literal paths that contain such suffixes remain unchanged.

The local navigation loop consumes optional owning item handles, zips them with borrowed positions, skips missing items/rows and non-editor items, requires a singleton buffer, subtracts one from row/column with saturation, asks the native snapshot to interpret external coordinates, and ignores failed window updates. Surplus item owners are destroyed.

Settings matching compares the formatted host, optional username and optional port exactly, stops at the first match, defaults the upload flag to false, and supplies `Some(args)` even for an empty argument list. SSH/WSL native conversion and host parsing/formatting are typed missing-sibling adapters. DevContainer field conversion is local and always disables upload over Docker exec.

## Compiler adaptations

The current unmodified compiler generated field-wise destruction instead of a concrete generic future's `Drop` when its generic result was itself `Arc[T]`. Exact destructor counters exposed the omitted release callback even though captured Arc fields were freed. `Connected`, a concrete owning result record containing the Arc, now keeps destructor dispatch correct without copying the native connection. The unchanged counter and Weak-expiry controls pass, including from an importing executable. A further imported generic implementation also bypassed its declared destructor. That probe is retained under `compiler_probes` with its actual failing runtime count of zero. Native integrations use concrete owner structs (or concrete facades around generic libraries), as verified by the positive fixture with the same expected count of two and final Weak expiry. The unsupported generic implementation is not counted as a passing check.

Owned array carriers avoid inference that treats a mutable local alias of an incoming array as a borrowed value. Taking helpers move elements into a new container in linear time and leave the source empty for destruction; native elements are not cloned. This adds an array-container allocation to some Rust Vec transfers. Selected settings fields are cloned from the already cloned settings iterator, adding allocations for that one matching entry. Borrowed sum-type clone helpers make the concrete source type explicit to avoid invalid generated C for smart-cast `.clone()`.

The narrow unsafe element addresses are synchronous borrows of checked array positions. No array shape changes while such a view is used; native adapters must not retain it. They do not bypass async lifetime ownership.

## Validation

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch4.py --module remoteconnections
```

Validation uses unmodified V 0.5.2 `929a437`, source revision `929a437f0278ec29a60348bfc04f629b09c28b30`, and `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache`. All-declaration production compilation adds `-no-skip-unused -shared`. The focused suite covers 21 behavioral groups, two genuine moved-owner rejection fixtures, and one imported native-future control with exact native destruction and captured-owner Weak expiry. AddressSanitizer and UndefinedBehaviorSanitizer pass with `ASAN_OPTIONS=detect_leaks=0` and the exact ownership assertions enabled.

The separate toolchain local-reference escape probe remains an accurately recorded compiler limitation, not a claimed passing negative. This module's asynchronous jobs own retained state instead of storing a reference to a caller's local mutable data.

`remoteconnections.Window{}` is suitable for the combined module link smoke test.
