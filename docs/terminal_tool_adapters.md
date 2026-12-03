# Rank 63: terminal tool adapters and ownership

`terminaltool` translates production lines 1–1108 of `crates/agent/src/tools/terminal_tool.rs` at Zed `1ee5d079e0c70319134f3579db345be210b808bb`: all 23 function bodies, 206 comments, 32 macros, 32 closures, four derives and two background async blocks. The trailing Rust test module is excluded under `top 200.txt`'s scope policy. Exact source comments and declarations are indexed in the companion JSON inventories and `source_comments.v`. This derivative is GPL-3.0-or-later.

## Executable local behavior

Ordinary and sandboxed inputs retain their original wire shapes, defaults, optional fields and compatibility alias. Constructors, tool names, execute kind, restricted-mode exclusion and initial titles preserve the source decisions. `run` and `run_sandboxed` own their input receiver until the final typed input arrives; `run_terminal_tool` starts with an already received input. Each returns a unique owning `Task`. Call `poll_run(mut task)` on the foreground thread until `RunResult.ready` is true. A pending result is not success; immediately ready phases execute in source order within one poll.

The task resolves the working directory before ordinary authorization, snapshots persistent permissions afterward, computes the standing permission floor, and rejects requests that misleadingly try to narrow it. Host validation and platform/project proxy checks precede escalation. Requested write paths are resolved and normalized; Linux requires existing directories before approval. Requested/canonical pairs are retained for verification at enforcement. A failed canonical resolution logs a warning and drops only that path. Escalation requires a nonempty Unicode-trimmed reason. Denial returns the source cancellation text without creating a terminal.

Sandbox construction merges effective grants, checks saved host-specific access, collects writable/protected paths and invokes a background probe. Linux/Windows retain fresh-probe retry, approved unsandboxed fallback and denial. Other platforms fail closed on probe failure. A serialized external `SandboxCreationError` payload accompanies human-readable error and documentation strings, allowing ACP metadata to retain the original reason. Terminal creation receives empty extra environment, original command/directory, optional wrapper and either a 16 KiB byte limit or no limit when line selection is enabled.

Terminal ID publication precedes exit waiting. Only the selected timeout/cancellation branch kills, and then awaits exit. Final cancellation and native-stop queries preserve user-stop precedence over timeout. Output trimming follows Rust Unicode whitespace and `str::lines`, including CRLF, overlapping head/tail selection and its separating blank line. All empty/nonempty success, failure, timeout, interruption, truncation and unexpected-exit messages are retained, including the source's fenced-content byte length and unsandboxed notes.

Working-directory matching uses the project's path style, excludes single-file worktrees from named/absolute matching, normalizes both paths and roots, and checks component containment after joining. Dot/empty directory is ambiguous with multiple worktrees. Write-grant joining instead uses strict host-style normalization and drops relative paths without a base and traversal above the filesystem root. The small permissive `PathStyle::normalize_lexically` leaf follows pinned `crates/path/src/path.rs`; component parsing, comparison and joining reuse `utilpaths`.

## Native and sibling contracts

`Host` requires owned callback service handles or explicit `static_context`. Callbacks borrow `Call`; anything retained beyond the callback must be cloned or retained. Numeric IDs dispatch operations; `Native` carries real ownership. All owned reply fields are cloned into independent snapshots.

| Operation | Host responsibility |
|---|---|
| `receive_input` | Await typed `ToolInput::recv`, retaining ordinary/sandboxed input identity and errors. |
| `project_snapshot` | Synchronously read ordered worktrees, absolute paths, names, optional directory roots, path style, locality and sandbox setting. |
| `authorize_command` | Authorize the command title with `ToolPermissionContext("terminal", [command])` for both tool variants. |
| `persistent_permissions` | Return one owned permissions handle for the cloned global policy. |
| `effective_sandbox_request` | Apply the existing stream/persistent policy merge. The first call uses a default request and supplies unsandboxed/fallback thread-grant flags. |
| `authorize_sandbox` | Approve the exact request and trimmed reason. |
| `sandbox_paths` | Return default writable worktrees and protected Git paths. |
| `probe_sandbox` | Run `can_create_sandbox` off the foreground thread. Failure includes user-facing message, Debug text, docs section and complete serialized error payload; absence of that payload is an adapter error. |
| `authorize_fallback` | Present command, current probe failure/docs and retry count, then return retry/run-unsandboxed/deny. |
| `create_terminal` | Invoke the environment with empty extra environment and supplied command/directory/limit/wrapper; return one terminal owner. Preserve alternate anyhow formatting in `pretty_error`. |
| `terminal_id`, `update_fields` | Read native ID, then publish terminal content and sandbox-not-applied metadata. Decode the preserved error payload when rebuilding the original reason. |
| `wait_for_exit` | Obtain one owned shared exit-future handle synchronously. |
| `select_exit` | Select cloned exit future, optional timer and cancellation without bias, retaining unselected branches. |
| `kill`, `await_exit` | Kill synchronously and await the retained future. Ready completion payload is ignored; invocation/poll failures are not exit completion. |
| `was_cancelled_by_user`, `was_stopped_by_user`, `current_output` | Read final flags/output. Native stopped-state errors fall back to false as in Rust. |
| `parse_host` | Exact `http_proxy::HostPattern::parse`, canonical pattern identity and errors. |
| `is_dir`, `canonicalize` | Native directory detection and `sandbox::resolve_canonical`. Enforcement must verify/reopen stored canonical grants rather than re-resolve requested strings. |
| `warn`, `debug_string` | Logging and exact Rust string Debug formatting. |

Only source operations that await accept pending replies. The first pending reply carries exactly one owned receiver; polling resumes it without redispatch. Completion/drop releases it. Synchronous calls reject pending replies. Missing callbacks return named errors or panic for infallible logging/Debug interfaces. No placeholder launches a process or claims sandbox enforcement.

## Ownership and representation

Actual `-ownership` is required. Strings, arrays, inputs, requests, grants and snapshots own storage. Read operations use `&`, state changes use `mut`, by-value APIs consume, and retained snapshots explicitly clone. Scalar options preserve absent versus false/zero; `Text` preserves absent versus present-empty strings. `OutputSelection` is copyable.

`Tool` retains `sync.arc.Arc[Context]` for Rust `Arc<Self>`. Native project/environment/stream/policy/terminal/future handles own independently reference-counted resources with exactly-once release callbacks. Atomic reference counts safely implement the foreground-only `Rc` lifetime contract; polling remains foreground-only. Parent services outlive child callbacks. `WeakNative` does not retain the resource and cannot upgrade after final strong drop. A task cannot clone; it releases futures before terminals, streams and tool contexts. Completion releases captures and request snapshots while preserving the result.

Serde helpers retain required command/directory, optional/null fields, vector defaults, compatibility aliases, sequence input, duplicate-known-key rejection and ignored unknown keys. An already collapsed JSON Value has a separate entry point. Unsigned integer lexemes reject negative zero, fractions and overflow. Counts use the source's 64-bit `usize` domain in this build. Serialization preserves null options and source field names. Schema records retain all source descriptions and platform doc attributes; schema draft/reference presentation remains a generator boundary. Debug helpers provide compact Rust struct/option forms; alternate formatter width/alignment is outside the interface.

## Compiler adaptations and practical limits

The unmodified compiler is pinned to V `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`. A borrowed `Reply{ ...reply }` shared nested owners and produced three double-free diagnostics for a granted request; explicit field-by-field clones removed them. Combined `!?T` returns use a fallible scalar wrapper containing `?T`. Test fixture reset assigns fields separately because whole-global aggregate reassignment produced an unresolved generated cleanup name. No checker suppression or compiler patch is used.

Native shell execution, GPUI scheduling, production permissions and actual sandbox enforcement remain external contracts. Tests use deterministic service fixtures and launch no real terminal commands. Passing ownership compilation and local regressions does not prove full-editor equivalence.
