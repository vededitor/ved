# Rank 70 Vim command adapters

`vimcommand` translates the production portion of
`crates/vim/src/command.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. All 43 source bodies,
17 action registrations, 79 ordered command definitions and their local
callbacks are implemented in V. The exact source inventory, comment ledger,
macro/closure map and ordered command list are adjacent JSON files. The source
inline test module, lines 2621–3790, is excluded from production translation.
The mapping separately records 171 closure expressions, four async blocks
without closure parameters, and every one of the 14 explicit move captures,
including its owned values, weak entity target and continuation lifetime.

## Ownership and execution

Build with the actual V `-ownership` compiler. `Action`, `Command`, editor
state, completion results and continuations own their strings and arrays.
Readers borrow whole owners. Consuming private Rust builders are consuming V
functions; independent clones preserve the builder result while avoiding the
pinned compiler's partial-transfer cleanup defects.

Rust action boxes are flattened owned action chains. Wrappers precede their
inner action, and cloning makes independent strings, arrays and payloads.
`WrappedAction` equality compares the represented action payload; its dereference
accessor returns an independent retained action because the pinned compiler does
not enforce every returned-reference lifetime. The 79 source command definitions
retain source order, dynamic action names, bang variants, filename/argument
handlers, range handlers, optional save intents, close-pinned flags and sort's
whole-buffer default. An App can retain the immutable `Commands` owner; the
`commands` accessor produces an owned copy rather than an unsafe global borrow.

Native resources use actual `sync.arc` owners with final-release callbacks.
`WeakLease` never keeps an entity alive. `Host.owners` and optional
`Resolver.owners` retain the native callback context; function pointers and IDs
alone do not own that context. Asynchronous work rejects a Host without an
executor owner. Continuation layout releases captures and receivers before its
Host, so the callback context also remains alive during native teardown.

Keep `Runtime` in the App executor, separately from a `Vim`. Call
`poll_runtime` once per UI turn. Tasks added during a poll run on a later turn,
which preserves `defer_in` selection restoration and transaction completion.
`poll_detached` drains work after the originating Vim has gone away. A partial
write weakly targets its worktree; a read/save-as/global task weakly targets its
editor; normal-command and selection-restoration tasks weakly target Vim.
Completion owns directory/fuzzy receivers and its copied query/registry state.
A native receiver remains owned while its reply is pending.

Shell commands store a cancel-on-final-release control owner in Vim. Replacing
or clearing it invalidates the old continuation's weak control before it may
edit. The independently detached stdin writer owns its own stdin handle and
input snapshot; cancelling the outer command does not prematurely release that
writer. Process factory errors intentionally only log, matching the source's
retained highlight/control; spawn and output failures cancel and clear them.

## Native boundary contract

`Host.request(context_id, NativeRequest)` and `Host.poll(context_id, receiver)`
are typed placeholders for missing sibling/native operations. Defaults return
explicit errors. Normal native operation failures are returned as
`NativeReply{state: .failed, text: message}`; an error return (`!`) reports a
missing or malformed integration contract. Pending starts must return exactly
one owning receiver lease. Polling a ready operation returns its owned payload.
Native adapters must never retain a pointer into a consumed request: retain
leases or copy values needed after returning.

The boundary groups are:

| Requests / callbacks | Missing sibling responsibility | Local V decisions retained |
|---|---|---|
| `register_actions`, `dispatch`, `switch_mode`, `prompt`, `palette`, `set_option`, `copy_ranges`, `delete_mark`, notifications | GPUI, editor/Vim helpers, SettingsStore and command palette | All 17 handlers, mode/selection sequencing, count repetition, atomic mark validation and option changes |
| `relative_path`, `entry_exists`, `save_active`, `save_as`, `write_file`, `split_path`, `open_path`, `load_file` | RelPath/PathStyle and project/worktree services | First-worktree choice, path rejection, overwrite prompts, range slicing, encoding/BOM/line-ending capture, weak target checks and read newline/cursor behavior |
| `list_directory`, `fuzzy_matches` | Project listing and `fuzzy::match_strings` | Directory prefix/parent selection, invalid-entry fallback, separator suffix, retained initial suggestion, 100-result limit, case-sensitive=false/smart-case=true, byte-position offsets and completion reparse |
| `Resolver.build`, `Resolver.replacement` | App action construction and the sibling `Replacement::parse` | Interceptor precedence, substitute-prefix scan, default ranges, action wrapping and source-order fallback |
| `regex_compile`, `regex_match`, `show_search`, `search` | Rust-compatible regex and search-bar leaf operations | Vim regex parenthesis conversion, nested global flattening, inversion, chunk accumulation, synthetic final newline, all-regex predicate, validity filtering and deferred transaction end |
| `Editor.active_row_mapping` and `resolve_anchor` | MultiBuffer's active-buffer/anchor mapping and anchor validity after asynchronous edits | Optional/nonlinear mapping success/fallback, signed offsets, local mark validation, sorted inclusive ranges, invalid global-match filtering |
| `parse_keystroke`, `send_keystrokes` | OS-specific Keystroke parsing and Workspace key delivery | Character iteration, normal-mode setup, override-row precedence, async completion, NormalBefore dispatch, selection collapse and undo/redo history |
| `exec_in_shell`, `spawn_process`, `write_stdin`, `flush_stdin`, `process_output`, `spawn_terminal`, `task_control` | Native process/task/terminal leaves | Expansion/escaping, stdin/stdout/stderr choices, cancellation, detached writer lifetime, stdout-then-stderr lossy UTF8, newline policy, cursor placement and status reporting |
| `motion_range`, `object_range` | Missing sibling Motion/Object computations, represented by consuming native leases | Stop-recording order, optional range fallback, selection movement, motion-only end-row adjustment and command-palette text |

`relative_path` returns `accepted=false` for ordinary invalid relative paths,
its normalized display text in `text`, and Rust `Debug` string formatting in
`debug_text` when an overwrite prompt needs that representation. This keeps
platform/Unicode Debug behavior in the existing path dependency rather than
substituting a different quoting language. File presence is explicit and does
not depend on whether the display string happens to be empty.

Save/write/open/split requests carry the source error-prompt label or logging
policy at the native boundary. Their adapters implement the missing
`detach_and_prompt_err`/`detach_and_log_err` sibling wrapper and must own the
started native work until it finishes. Native errors must not manufacture
successful writes. The module itself performs no shell execution, network IO or
filesystem mutation merely to satisfy compilation.

## Editor synchronization and coordinates

`Editor.text` is an owned UTF8 model; Point columns are UTF8 bytes. Its local
anchor/edit history handles insertions and deletions between a captured range
and completion. Points beyond the final row clip to the actual maximum point,
including the final column. `active_row_mapping` returns both presence and a
mapped row, so nonlinear multi-buffer mapping and unmappable points retain the
source's distinct branches.

An action/keystroke native reply may contain exact `edits`, replacement
`editor_text`, `selections` with an explicit presence flag, and an optional mode.
Use exact edit records for partial edits that must preserve saved anchors;
`editor_text` means a genuine complete replacement. Replies are applied before
normal-command postprocessing and after NormalBefore dispatch. `resolve_anchor`
returns `accepted=false` for a removed excerpt/buffer. For a valid anchor it can
supply the resolved native point; an empty point list requests the local edit
history's resolution. Native UI adapters must apply the selected model ranges
and report subsequent changes through these contracts.

The local model uses linear text/anchor scans and owned snapshots in place of
Rope/CRDT storage and background snapshot sharing. These are documented storage
and scheduling costs; tests compare the local source algorithms, not overall
editor throughput or a complete running GPUI application. Sibling regex, fuzzy,
process and editor integrations remain typed native boundaries.
