# Worktree service translation

This module translates all 31 production functions and their source-local closures from `crates/git_ui_core/src/worktree_service.rs`, Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`, blob `419f00802e44e8c2e953c3a9b4b603d1174f7716`. The production boundary is lines 1–1399; the Rust inline test module begins at line 1400. The source function map and all 99 production comment lines are retained in `worktreeservice_translation.json` and `worktreeservice/source_comments.v`.

## Implemented logic

The V implementation parses remote branch names, computes picker choices and labels, resolves branch bases, and classifies visible worktrees by the deepest containing repository with repository ID as the tie breaker. Git repositories are deduplicated in visible-worktree order; non-git paths retain their original order and multiplicity.

All repository operations start before the corresponding waits. Fetch waits for every started fetch before reporting the first failure. Worktree creation checks existing paths, generates one shared name, creates each unique destination once, and retains a remapping for every contributing source repository. On a creation failure it waits for all attempts, starts removal for every attempted worktree, and falls back to recursive filesystem removal when Git removal cannot be dispatched or fails. Cleanup failures are appended to the original creation error. Created-worktree archival records are attempted after successful creation and remain non-fatal.

Foreground creation transfers the dock structure and remaps open files using the deepest matching root. Equal-depth mappings select the last entry, matching Rust's iterator behavior. Non-git files remain in place, duplicate paths are removed, and the active file is opened last. Background creation keeps a clean checkout and adds a retained workspace tab. Switching activates the existing workspace without creation-only layout transfer or setup hooks. Foreground and background creation both run setup hooks.

Trust propagation retains the global trust-all early exit, weak-source lifetime check, restricted-worktree inheritance, deduplicated destination trust IDs, optional trusted-store availability, and final security-modal refresh. Path-set equality uses component identity, including repeated separators and interior dots; original paths remain available for native operations and display. Non-UTF-8 parent names are omitted from generated-name collision inputs just as Rust OsStr::to_str omits them. The fetch-failure toast retains every style, label, icon, and callback. Retry skips fetching and activates the result, log display retains the complete supplied diagnostic output, and all actions dismiss the toast first.

## Ownership and scheduling

Repository, workspace, filesystem, focus, and task-result identities use `sync.arc.Arc`; callbacks capture `arc.Weak[WorkspaceIdentity]`. Native adapters own the actual external objects represented by these identities. Array and path inputs corresponding to Rust borrows use `&`, host mutation is exclusive through `mut Host`, and the remote-branch pair uses an explicit `RemoteBranchBorrow['a]` with `&'a string` members. Optional current-branch names use `?&string` to preserve the Rust optional borrow.

`CreationJob`, `SwitchJob`, and `OpenPathsJob` own the captures from the original asynchronous closures. `Host.enqueue_*` must enqueue them on the native asynchronous context and call their V `execute` methods; it must not reimplement their orchestration. `CreationTask` contains a shared result cell and cancellation signal. Dropping an attached task cancels queued work; detaching retains scheduled work. Cancellation is checked between native asynchronous stages. The result cell owns ordinary `CreationData` plus an inline mutex initialized at its final Arc address. A module-private `CreationGuard['a]` exclusively borrows the payload and ends with explicit `drop_owned` before return; this preserves one result across the job and task owner and avoids current upstream omissions in `shared` payload destruction and lexical guard cleanup. The custom task destructor is idempotent.

`OperationReceiver` is an owned reference-counted receive endpoint. Its `ReceiveInterest` destructor signals cancellation when the last endpoint owner is released, then drops the atomic owner. Cancellation abandons the receive subscription; it does not claim to terminate Git operations already started by a native adapter. This matches the separation between a Rust oneshot receiver and the operation producing its result. Endpoint clones introduced by V ownership-bearing array traversal keep that receive interest alive until all local users release it.

## Missing external dependencies

`Host` defines typed boundaries only for APIs originating in other modules. `MissingHost` returns an explicit dependency error for every operation. It cannot silently create a worktree, report an operation completed, or open a workspace.

| Boundary | Native responsibility |
| --- | --- |
| Workspace and project snapshots | Read GPUI entities, capture the previous state, update the active-operation label, and resolve the existing MultiWorkspace window |
| Repository operations | Begin list/fetch/create/remove/barrier operations; retain the receive cancellation signal; await the already-started native operation |
| Name generation and destination path | Call the existing worktree-name generator with its RNG and repository path calculation; source-local deduplication and collision checks stay in V |
| Filesystem and archival record | Supply the shared filesystem, remove directories with the supplied options, and call created-worktree recording |
| Workspace opening | Build a PathList, connect using the current active workspace's connection modal, apply the optional dock initializer before panel initialization, and use OpenMode::Add |
| Completion and scans | Resolve opening, dismiss the connection modal, await panel creation and initial scanning, and report repository barriers |
| Trust integration | Query trusted stores and worktree IDs, inherit restrictions, apply the supplied ID set, and refresh the modal |
| Editor and dock interaction | Open the provided paths without immediate focus, report per-item errors, focus the center or active dock panel, activate/add the workspace, and run setup hooks |
| GPUI rendering and credentials | Realize the typed Element tree, connect its V actions, allocate focus handles, show/dismiss toasts, display logs, and present the cancellable AskPass modal |

External error chains should be supplied as full formatted messages; `WorktreeFetchError` separately preserves display and diagnostic output fields. Native path strings preserve byte contents. Component comparisons follow the platform's path separator rules; the portable tests exercise Unix paths, and the Windows branch preserves drive and UNC roots without filesystem canonicalization.

## Validation

Validation uses the unmodified managed upstream V ownership compiler at revision `23a9611d80cba890032708cc9743e115eca3b13e` (`V 0.5.2 23a9611`), invoked directly to avoid concurrent launcher bootstrap/cache writes:

```sh
TMPDIR="$PWD/build/tmp_languages" build/toolchain/v/v_ownership \
  -ownership -nocache -no-parallel -W -no-skip-unused -shared \
  -o build/worktreeservice.so worktreeservice

TMPDIR="$PWD/build/tmp_languages" build/toolchain/v/v_ownership \
  -ownership -nocache -no-parallel -W \
  -o build/worktreeservice_test worktreeservice/behavior_test.v
build/worktreeservice_test
```

Nine focused cases cover branch selection and repository classification; destination deduplication and collision checks; await-all rollback and cleanup diagnostics; deepest-root file remapping and active-file ordering; foreground/background/switch/trust behavior; queued creation with consolidation and fetch-failure retry; cancellation when the returned task is dropped; and cancellation during archival before workspace opening; and exact nested workspace-Arc release when the result cell is destroyed. These tests use typed in-memory native adapters, so they do not claim a running GPUI application or real Git/network integration. Final execution status is recorded in the translation manifest.

Final formatted production passes the full strict shared-library command above, and all nine focused cases compile and pass normally. The same nine cases also pass AddressSanitizer using `-ownership -gc none -cc gcc -g -cflags '-fsanitize=address -fno-omit-frame-pointer' -ldflags '-fsanitize=address'` with `ASAN_OPTIONS=detect_leaks=0`. This checks invalid access and double release; leak detection was deliberately disabled and no leak-free claim is made. An initial optional-Atomic cleanup failure was resolved by giving every opening request an owned non-optional cancellation Atomic. Peer review verified the path-equivalence and cancellation fixes with their regressions.

The nested-owner regression first failed on unmodified upstream `23a9611`: after the final result-cell Arc was released, its nested workspace still had a strong count of two instead of one. The result cell now has no custom destructor, allowing ordinary recursive ownership cleanup to release its optional workspace Arc, error strings, and fetch-error payload. The mutex and non-cloneable guard alone define idempotent destructors. The enabled regression checks counts while the cell and a returned snapshot each retain an owner, then checks that both releases restore the original single owner. No compiler patch or disabled assertion is used.
