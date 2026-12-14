# Rank 70 Vim command validation

The production translation and its ownership gates passed with the unmodified
ownership compiler pinned by this batch. `vim_command_validation.json` contains
the exact compiler, source, binary and log hashes; `vim_command_v_sources.json`
contains every module and example V source hash.

## Scope and provenance

The source is `crates/vim/src/command.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`, SHA256
`13ec6dffb72a9f707c44edaedcde268d8e6a173a7c1b159f099c3f3c6f020f50`.
Its production section is lines 1–2620 and its license is GPL-3.0-or-later.
The inline Rust test module, lines 2621–3790, is excluded from production.

| Source category | Recorded and checked |
|---|---:|
| Production function bodies | 43 |
| Preserved production comments | 46 |
| Production macro invocations | 33 |
| Registered action callbacks | 17 |
| Closure expressions | 171 |
| Additional parameterless async blocks | 4 |
| Explicit move captures with ownership contracts | 14 |
| Ordered command definitions | 79 |

The source recorder uses all four inventory opt-ins, verifies the entire pinned
source hash, checks declarations and preserved comments, and compares the
literal V registry against the exact Rust `new`/dynamic `str` command order.
The source bodies, nested action handlers and error/cancellation paths were
reviewed against the pinned source. The parent integration independently reviewed
the source and high-risk branches.

## Build and runtime results

The compiler is V `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, binary SHA256
`9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`.
All compilation gates use actual `-ownership`, `-enable-globals`, `-nocache`,
`-no-parallel` and the repository import path. Production also rejects a build
without ownership mode.

| Gate | Result and evidence |
|---|---|
| Complete native module | `-no-skip-unused -shared` passed; `build/vim_command/libvimcommand.so` |
| Native symbol audit | All 96 unique symbols mapped by function/macro/closure/action/registry records are defined; 146 module symbols in total |
| Explicit check mode | Passed; `build/vim_command/check.log` |
| Formatting | Module and example pass `v fmt -verify` |
| Behavior | 29 test groups passed; `build/vim_command/behavior_test` |
| Native final release | 176 acquisitions and 176 final releases, with per-ID equality and duplicate-release assertions |
| AddressSanitizer | The same 29 groups and 176/176 native balance passed; `build/sanitizers/vimcommand_behavior_test` |
| Ownership misuse | Six fixtures rejected at the exact intended file and line |
| Ownership positive control | Compiled and executed successfully; `build/vim_command/ownership/positive` |
| Example | Compiled and ran successfully; `build/vim_command/example` |

The regular and ASan behavior logs are identical. The sanitizer uses GCC,
`-gc none`, frame pointers, no PIE and
`ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`; its gate also rejects V's guarded
duplicate-free diagnostics. Final behavior and sanitizer runs include the last
production adjustment to relative-path failure logging.

The regressions cover saturating numeric parsing and the Rust `u32` to `i32`
cast order, Unicode parsing and UTF8 byte positions, range/mark mapping,
command order and payload defaults, option suggestions, asynchronous filename
completion, save/read failure paths, normal mode and selection history,
deferred range restoration after exact edits, global matching and invalidated
anchors, shell expansion, output ordering, EOF handling, cancellation and
detached stdin ownership.

Native lifetime assertions include destroying the originating Vim, editor or
workspace before pending work completes. A pending partial write retains its
Host executor while its worktree remains a weak target; the Host is released
exactly once after completion. A pending read releases the originating editor
before completion, then releases its retained Host once without a stale edit.
Completion releases the originating workspace while retaining the callback
context through directory and fuzzy phases. Cancelling a shell command prevents
its old output from editing while its independent stdin writer retains its
handle and snapshot through write and flush.

## Practical boundaries

The module contains the command logic and typed adapters for missing GPUI,
project/worktree, regex, fuzzy, action construction, replacement parsing,
editor and process services. Default adapters return explicit errors. Native
adapters must retain started work and obey the documented exact-edit,
selection, weak-target and final-release contracts. This validation does not
execute real shell commands or claim a complete running editor integration.

Owned UTF8 snapshots and linear anchor/edit scans replace Rope/CRDT storage;
continuations model task execution across executor turns. These choices add
copying and linear work relative to the original storage and scheduling.

The pinned compiler accepts a returned borrowed reference in the included
borrow-escape reproducer. It is documented as a measured limitation, not counted
as a negative proof; production getters return owned copies. ASan checks invalid
memory access and frees, with native resource release independently counted.
Allocation leak detection is disabled, so no full heap leak claim is made.
