# Rules-to-skills migration: ownership and external services

This module translates `crates/prompt_store/src/rules_to_skills_migration.rs` at
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers all
19 production functions, lines 1–620, and all 160 production comment tokens.
The exact original comments remain in `rulesskillsmigration/source_comments.v`.

The migration decisions run in V. `Work.poll` and `Work.accept` are the local
continuation of the Rust async functions. They implement metadata filtering,
deduplication, slug selection, directory suffixes, file formatting, builtin
comparison, AGENTS.md append ordering, failure handling, logging and the ordered
result/done writes. `NativeApi` supplies only services imported by the Rust file.
There is no default filesystem implementation, implicit success, or fallback
`is_dir == false`.

## Native service contract

`new_services` takes owned handles for the runtime, filesystem, KVP store and
application, platform paths, and a typed `NativeApi` implementation. The native
handles are real `sync.arc.Arc[NativeLease]` owners. A last strong release calls
the supplied native release function once. `clone` adds a strong owner;
`downgrade` produces a `sync.arc.Weak` owner. `lease['a]` borrows the lease for the
lifetime of the handle, and cannot escape a local handle under `-ownership`.

The dispatch implementation must not hide borrowed captures in a function
pointer. Native context lives in the owned runtime handle or in an explicitly
owned `NativeApi` implementation. `Services` owns and destroys the dispatch
value along with its handles and paths.

| Required operation | Missing imported service and return contract |
| --- | --- |
| `read_kvp` | Synchronous `GlobalKeyValueStore::read_kvp`; distinguish a missing value from an empty present value. Errors are logged, then become `false` or `none` in the corresponding public read helper. |
| `begin_io` / `poll_io` | One filesystem, prompt-store, directory-stream or KVP operation selected by `IoKind`; retain the entire owned request until completion or cancellation. |
| `metadata` | Infallible `PromptStore` metadata snapshot, in source order, with optional titles and the user/builtin distinction preserved. |
| `builtins` | Infallible `BuiltInPrompt::iter` snapshot, including native IDs, titles and shipped default content in enum order. |
| `parse_skill_body` | `agent_skills::parse_skill_file_content`, returning the parsed body or a parse error. Full-file deduplication is recorded before this call, including when parsing fails. |
| `encode_result` / `decode_result` | The serde JSON representation of `MigrationResult`. Missing result-list fields deserialize as empty lists, matching `#[serde(default)]`. |
| `spawn_worker` | The application executor schedules an owned `MigrationWorker` and returns its owned cancellation handle. The executor drives `worker.poll()` until completion, independently of whether the caller polls the result. |
| `detach_and_log` | Transfer the owned task into the application executor, retain it through completion, consume its result and log any terminal error. This is Rust's explicit task detach operation. |
| `log` | Dispatch the supplied `info`, `warning` or `error` severity and borrowed message synchronously; retain a clone if the logger needs it after return. |

`IoKind` has nine primitive operations: `load_store`, `read_dir`, `next_entry`,
`load_file`, `load_prompt`, `is_dir`, `create_dir`, `write_file` and `write_kvp`.
The adapter returns an owned `IoJob` and later an owned `IoReply`. Successful
store and directory-open replies contain exactly one native handle; directory
iteration replies distinguish an entry, an individual entry error and EOF.
`Fs.is_dir` is infallible in the source and must return its boolean result. A
failed reply for that operation is an adapter contract error, not evidence that
a path is available.

`IoReply.failure` contains the native error-chain text rendered as Rust's
alternate Display (`{err:#}`) for warning branches. Title diagnostics use the
local Rust-compatible quoted-string formatter, including Unicode escaping.
KVP read/write errors use the `error` logging hook; serialization, individual
rule and AGENTS.md failures use the source's `warning` hook.

## Process claim and task lifetime

Create one `MigrationProcess` for the application process and clone that handle
for startup callbacks. Its shared claim is an atomic operation protected by a
V shared lock. It preserves the Rust `AtomicBool::swap` behavior without an
unowned mutable global. Startup checks the persisted done flag first and then
claims the process guard. A failed store load leaves the claim set. Forced
reruns bypass both guards.

`spawn_rules_to_skills_migration` starts `load_store` before calling
`spawn_worker`, preserving the source's `PromptStore::global` call before
`cx.spawn`. The request owns application/runtime captures immediately. Each
later request owns the filesystem, store, directory stream, KVP or runtime
handles needed by that pending operation. Requests also own their path, key,
body and prompt ID strings, so no asynchronous native operation receives a
borrow of a temporary V value.

`MigrationTask` owns a shared task state, scheduler handle and runtime handle.
Ordinary scope exit and `cancel()` both cancel a pending state, destroy its
`Work` continuation and pending job, then release the scheduler and runtime.
Destroying a native job must synchronously cancel its pending operation and
release the captured request. Destroying the scheduler must unregister and
release its owned worker; the worker and task never own the scheduler through
the task state, so they do not form an ownership cycle. Completed results live
in the shared task state until the task consumes them and can outlive the
process handle.

Cancellation does not roll back completed file writes or reset the startup
claim, matching a dropped Rust task. Explicit detachment transfers the task
owner to the executor; simply ignoring or dropping a task does not detach it.

All custom destructors explicitly release their owned fields and collection
storage. Native owner destructors guard repeated destruction and call the
supplied release callback exactly once. Collection drains are
followed by empty replacements, including the task's work buffer, to release
capacity as well as individual elements under the current V ownership backend.

## Preserved migration details

- Only user metadata with a title becomes a rule. Non-default rules become
  skills; customized builtins precede user default rules in AGENTS.md.
- A matching existing body or complete SKILL.md counts as a successful
  migration and reports the original rule title. Duplicate titles and source
  order are retained.
- Candidate directories are the base slug, then suffixes `-2` through `-1000`.
  The decision uses `is_dir`, not generic path existence. Failed writes do not
  add a body to the deduplication sets.
- Existing AGENTS.md sections are compared against the original trimmed file.
  Sections appended during the current run are not used to suppress later
  duplicate entries. A missing or unreadable file starts from empty content.
- An AGENTS.md write failure reports no migrated default/builtin titles. Skill
  successes already collected remain in the result.
- Result serialization and result-KVP failures still proceed to the done-KVP
  write. Result is attempted before done, and each failure logs independently.

## Verification

`behavior_test.v` uses a typed native registry with actual Arc/Weak leases.
The tests check normal migration and failure ordering, exact suffix bounds,
deduplication, result decoding, log severity, concurrent startup claims,
executor-driven completion, and cancellation at each of the nine pending I/O
kinds. Every allocated native ID is checked for exactly one release. Native
filesystem, application, scheduler and shared task-state Weak references are
also checked for expiry. A separate lexical-scope path verifies cancellation
without an explicit `cancel()` call.

The imported ownership fixtures exercise legal cloning/borrowing and require
the compiler to reject reuse of a moved native handle, escape of a local
native lease, and reuse of a moved asynchronous request. The batch9 validator
checks exact diagnostic lines, compiles all production code with
`-ownership -no-skip-unused`, runs the behavior suite normally and under
ASAN/UBSAN, and records the actual compiler revision and input hashes.

This Linux test adapter validates the translation and resource protocol. A
real Zed application still needs implementations of the required native
services above.
