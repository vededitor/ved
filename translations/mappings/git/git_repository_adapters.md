# Git repository: rank 33

`gitrepository` translates the production portion of [`crates/git/src/repository.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/git/src/repository.rs). This modified translation retains the source crate's GPL-3.0-or-later license.

The selected production section is lines 1–4275. Its inventory contains **152 function bodies, 62 trait declarations, 222 comments, 128 macro sites, 93 closures, 29 derives and 65 production async blocks (plus one excluded test-only async site)**. The two explicitly test-only helpers and the trailing inline test module are excluded. `GitRepository` exposes all 68 trait operations, including the six defaults. Each function, macro, closure, derive and async block has a source-to-V map. All original comments appear in `source_comments.v`, and adapted comments accompany their corresponding implementations.

## Implemented behavior

The V implementation constructs Git commands and their configuration, preserves trusted/untrusted repository restrictions, handles worktree and common-directory discovery, parses branches, worktrees, remotes, commits, graph output and file history, resolves objects, reads incremental `cat-file` responses, and builds graph chunks and commit-reader batches. It also implements status routing, diffs, staging, branch and worktree mutations, reset, checkout, stash, commit, fetch, pull, push, hooks, references and archive checkpoints.

Temporary index setup, copy failure tolerance, cleanup on success and failure, staged/unstaged checkpoint parent selection, shallow-boundary behavior, deleted-file content comparison, newline rejection in batch revision queries, stderr suppression for batch reads, background-fetch prompt prevention, SSH-command precedence and askpass cancellation are V control flow. None of these operations is delegated to a generic Git dispatcher.

Native `await` operations become typed blocking calls. Loops remain incremental: graph delivery retains the source chunk size of 1,000, and the commit-data worker gathers at most 64 requests before writing and flushing a batch. The worker callback itself is implemented in V and transferred with its owning `GitBinary` to the scheduler. The main/background executor choice remains part of `Command`.

## External integration contracts

`NativeApi` contains placeholders for services provided by other Rust modules, dependencies or the operating system. Required fallible operations return explicit missing-adapter errors. Required nonfallible parsers fail explicitly. Optional environment values may be absent; release and logging callbacks default to no-ops because default adapters cannot acquire their corresponding resources. An integration that supplies an acquisition callback must also supply its release callback.

| Adapter family | Required behavior |
| --- | --- |
| Process execution | `execute` runs the supplied `Command` with exact argv, cwd, environment additions/removals, standard-stream modes and executor choice. It must not join argv into a shell command. Return independent output buffers and the real exit status. |
| Incremental process I/O | `spawn_process` transfers one process lease. `read_line` returns a complete line including its terminator, or an empty string only at EOF; `read_exact` returns exactly the requested length or fails. Writes, flush, stdin close, wait/poll, kill and lease close are separate primitives. The V code decides when each is used. |
| Filesystem | Metadata honors the follow-symlink argument and reports creation time and mode. A missing file becomes an absent `Bytes`; other failures remain errors. Implement read-link, copy, removal and directory creation with the source filesystem semantics. UUID and home-directory queries are independent primitives. |
| Sibling parsers | Status, raw/tree diffs, stash, numstat and binary-header parsing remain typed contracts for modules outside `repository.rs`. The adapter must preserve the pinned sibling parser's accepted formats, errors and data fields. The selected file's own parsers run in V. |
| Blame | Receives the concrete Git binary configuration and a typed current-content or revision request, including line endings. It represents the sibling blame module. |
| Askpass | `start_askpass` borrows a live delegate and returns owned script/socket/wrapper data and one session lease. Polling distinguishes pending, user cancellation and timeout. The V loop gives cancellation priority over a simultaneously ready process result. `wait_activity` waits for either source without inventing a timeout. |
| Commit channels | `new_commit_queue` creates the requested bounded queue. Requests transfer an owned SHA/reply-channel token. `receive_request` distinguishes waiting from immediate draining and returns absent only when appropriate. Reply callbacks transfer owned commit/error data. Each channel endpoint is closed once. |
| Scheduler | `spawn_reader` owns its `GitBinary` and receiver endpoint and must execute the provided V worker callback. A returned task ID owns cancellation responsibility. Failure to spawn must relinquish the transferred payload; the V caller closes the newly created queue endpoints. |
| Graph channels | `send_graph` consumes an array of Arc-backed commit records; `send_oid` sends a copyable Oid. Failed sends preserve cancellation behavior in the translated streaming loops. |
| Host lifetime | `release` runs when the final Host Arc drops. An adapter must retain any native resource needed by a returned task, process, channel or session until that resource's release callback. Callbacks may borrow V inputs only for their invocation; retained data must be independently owned. |

No real process runner, desktop executor, filesystem service, credential UI or sibling parser is installed by this module. The deterministic fixture supplies narrow native callbacks to exercise translated behavior. Integrators can implement these contracts using the surrounding V port.

## Paths, strings and trait contracts

`RepoPath.new` and `from_proto` preserve `RelPath::from_unix_str`: repeated leading `./` and trailing separators may be trimmed as borrowed slices, but interior empty, current-directory and parent-directory components are rejected. `from_std_path` performs the separate normalizing conversion. The implementation does not add an invented NUL-byte rejection. Path-style primitives follow the pinned `crates/path` dependency, including drive-relative Windows paths. Metadata normalization follows `util::paths::normalize_lexically` and rejects ascent above its lexical root.

Rust `trim`, `trim_start` and whitespace predicates use Unicode White_Space rather than V's ASCII-only `trim_space`. Invalid UTF-8 is rejected where Rust uses `from_utf8`; lossy conversion is used where the source requests it. Source `.lines()` and newline handling are reflected in the individual parsers.

The public `GitRepository` interface allows borrowed dynamic dispatch. V does not support default interface bodies, so `default_load_index_text`, `default_load_committed_text`, `default_remote_url`, `default_head_sha`, `default_check_access` and `default_git_binary_path` expose the translated default implementations separately. `RealGitRepository` implements the whole contract. Owned concrete values retain their normal Drop behavior; interface consumers borrow a repository for the duration of dispatch.

Serde, schemars and Rust debug derives are represented by typed V values, explicit display methods and documented integration contracts. This module does not claim that a Rust-compatible serializer or schema generator exists. `Oid` has copyable fixed storage; owned records use `IClone`. Immutable environment maps move into operations and are cloned into independent child-command environments. No operation mutates its caller's environment.

## Ownership and cleanup

The module requires **V `-ownership`** and is validated with **`-gc none`**. There are no production `unsafe` blocks, compiler patches or ownership-disabling annotations.

`RepoPath`, graph commit records, Host, askpass delegates and the help cache use real `sync.arc.Arc`. Clone methods preserve allocation identity. Trust is a `sync.arc.Atomic[bool]`; help output uses synchronized shared state. The source does not contain Weak ownership. `RepoPath.as_ref` returns an owning Arc clone of the same allocation; `deref` returns an independent immutable `RelPath` snapshot. The public cursor retains its explicitly checked borrow. Text getters return independent strings when returning a scoped view would be unsafe.

`Process`, askpass sessions, channel senders and commit-reader tasks own their host and release their resources through custom Drop implementations. Drop methods are marked used so the compiler retains callbacks reached through generic Arc destruction. An owning askpass choice transfers its delegate into the session. `CommitDataRequest implements Owned` prevents accidental copying of reply ownership. A lexical cleanup guard resets and removes a temporary index even if the callback fails.

The validation fixture checks Arc allocation identity, scoped borrows, exact host/process/askpass release counts and dynamic interface dispatch. Compile-fail fixtures reject use after move for Host, RepoPath, Command, GitBinary, CommitDataRequest and AskPassDelegate, plus moving Host through a live borrow and RepoPath through its live cursor borrow. A returned path snapshot also rejects reuse after a move. These checks use the actual translated types. A separate compile-only probe reconstructs the rejected borrowed-return design and records whether the compiler accepts that unsound move; it is never executed and is not counted as a passing negative fixture.

## Measured compiler adaptations

The pinned unmodified V compiler accepts a move after a reference-returning `RepoPath` method, even with an explicit lifetime. The public API therefore returns an owned immutable snapshot or an owning Arc lease. Snapshot contents equal the source path, while `as_ref` retains allocation identity and increments the strong count. The fixture verifies both can outlive the original wrapper. Its cursor field borrow is checked separately and actually rejects a move.

An owning interface conversion produced invalid C cleanup field accesses, so dynamic consumers borrow the concrete repository. Trim views inside fallible constructor branches also produced out-of-scope cleanup references; small function-scoped parsing helpers retain those views and their backing text together. Neither workaround changes Git decisions or command arguments.

Native callbacks caused the compiler to omit cleanup for some local GitBinary and Process values. Explicit `defer { drop_owned(...) }` guards now bound those resources on successful and failing exits. The positive fixture measures host, delegate, askpass session, stdin and process release counts, including a failed spawn, prompt cancellation and failed temporary-index callback. Generic Arc destruction callbacks use `@[markused]` so pruning preserves them. No source is patched into the compiler and no ownership check is disabled. These checks establish native-resource lifetime behavior; they are not a claim that the experimental compiler has complete heap-allocation accounting for every borrowed temporary.

## Reproduce

From the repository root, select an ownership-capable V compiler through `V_COMPILER`. The check script creates a writable build-local temporary directory automatically.

```sh
python3 scripts/record_git_repository_translation.py /path/to/zed/crates/git/src/repository.rs
V_COMPILER=/path/to/v python3 scripts/check_git_repository_ownership.py
V_COMPILER=/path/to/v bash scripts/build_ranks_29_31_33.sh
```

The shared-library build uses `-no-skip-unused`, checking every declaration rather than just the fixture's call graph. `git_repository_upstream.json` records pinned source and Cargo hashes; inventory, translation map and comment ledger are reproducible from that source. `git_repository_ownership_validation.json` records positive execution and the expected negative diagnostics. Native integration and cross-platform operating-system behavior still require the corresponding adapters and platform validation.
