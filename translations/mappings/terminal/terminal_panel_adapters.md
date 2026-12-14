# Rank 74 terminal panel: translated behavior and adapter contracts

This module translates all 63 production bodies in `crates/terminal_view/src/terminal_panel.rs` from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The production scope is lines 1–1887; the Rust inline test module at 1888–3446 is excluded. The original crate license is **GPL-3.0-or-later**. All 18 production comments are retained verbatim in `terminalpanel/source_comments.v`; the ledgers separately map all 10 macros, 184 closures, two async blocks, and the `IntoElement` derive.

The original source is available at [the pinned Zed revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/terminal_view/src/terminal_panel.rs). Exact hashes, body/comment inventories, symbol mappings, ownership evidence, and final validation are recorded in the adjacent `terminal_panel_*.json` files.

## Public model and ownership

`TerminalPanel` is an Arc owner of local V state. `WeakPanel` is a genuine `sync.arc.Weak` handle. The state owns its active pane, pane group, focus and filesystem resources, stored restoration/serialization tasks, and same-ID deferred tasks. Its workspace link is weak, matching the source. `PanelStorage` uses a shared lock to serialize access; the host must run foreground operations on one UI executor and must not reenter a locked state mutation.

`Native` retains one Arc-backed native release obligation. Cloning retains the same allocation, and `WeakNative` upgrades only while that allocation still has a strong owner. Native IDs identify resources but do not keep them alive. There are two explicit creation contracts:

- `new_hosted_native` retains the service owner required by its release callback. Final destruction invokes the native release first, then releases its service parent. Hosted focus, pane, menu, receiver, terminal and view values can therefore outlive the `TerminalPanel` and `Host` values that created them.
- `new_static_native` creates an independent resource whose release function requires no borrowed callback context. `new_native` is an alias of this explicit independent-resource constructor. A host must use the hosted constructor whenever release requires service state.

`Host.owners` must contain at least one real owner before panel or standalone asynchronous center-terminal construction. Function pointers and `context_id` alone do not satisfy that requirement. A native adapter may itself be static, but the asynchronous panel host still carries an explicit executor/service owner. The deterministic fixture asserts service liveness inside every hosted native final-release callback.

Public getters return retained snapshots or owner collections, including `Natives`, `Texts`, `Panels`, `Tasks`, and `Outcome`. They do not return nested borrowed pointers whose lifetime enforcement depends on a compiler gap. Bind an owning snapshot to a named value before reading its fields; the pinned compiler's temporary-projection cleanup limitation is described in the compiler guide.

## Native and sibling leaves

The module does not implement GPUI, Workspace, PaneGroup, Project, persistence, terminal processes, settings files, or `task::ShellBuilder`. Those are outside the selected Rust file. `Host.call(context_id, &Request)` is a typed operation boundary. Request fields are independently retained or copied; a host that schedules further work must retain an independent request/capture owner. Missing leaves return explicit errors rather than claim that an operation occurred.

| Operation family | Host obligation | Logic retained in V |
| --- | --- | --- |
| Workspace/project/pane/item snapshots | Return current retained native owners and the requested state. A missing weak workspace/project returns an error. `ItemSnapshot.is_terminal` means direct downcast; `acts_as_terminal` additionally supports the source's `act_as` paths. | Terminal support, guest rejection, focus eligibility, task affinity, selection filtering, empty-state predicates, all branch decisions. |
| Pane and PaneGroup operations | Construct/configure panes; retain group members; provide ordered pane lists and directional lookup; perform split/remove/swap/move/activation leaves. Pane snapshots retain focus and both actual context-menu handles. | Clone/empty/move split differences, drag eligibility, fallback focus, source pane retention, current active-pane selection, wrapping navigation and conditional notifications. |
| Terminal factories | `create_terminal` or `Factory.custom` returns the requested local, shell, cloned or task terminal. A pending reply owns its receiver. Terminal/view snapshots must reflect subsequent changes when queried. | Factory selection, cwd and zoom capture, querying a captured view's current terminal when the clone factory starts, view creation, reveal policy and error-item insertion. |
| Native view/item leaves | Construct a view retaining its terminal; add/remove/move items with the supplied activate/focus flags; update a replacement view's terminal. | Modal checks happen after creation, before insertion. Replacement keeps the source's separate reveal behavior, including focusing despite a modal where the Rust replacement path does so. |
| KVP/JSON/persistence | Read/write the key, decode/encode the sibling `SerializedTerminalPanel` representation, deserialize the panel, serialize the pane group, and clean up persisted terminal rows. The encoding request has `active_item_id=None` and split-aware items. | Database-ID precedence, debug-formatted key composition, 50 ms cancellation/debounce, restoration gating, post-cleanup rescan, marking newly created terminals, focus conditions and fallback startup. |
| Task completion/executor | Provide a receiver for `wait_terminal_task`; poll returns pending until the external task actually completes. Timer requests specify milliseconds. | Sorting matches by entity ID, selecting the last match, waiting only the remaining list, starting every wait before polling results, same-ID cancellation, oneshot delivery, provider completion mapping. |
| UI and settings | Install observer/action/split/render callbacks, translate `Element` descriptors to native GPUI elements, wrap search actions, render PaneGroup, dispatch actions, and persist settings mutations through a retained filesystem owner. | Ordered menu entries, every action callback, focus-before-task-modal behavior, button visibility, complete registrar extension, placeholder labels, panel metadata, dock/flexible/button mutations. |
| Exact standard-library/task leaves | `rust_debug_string` implements Rust's `Debug` representation for a string; `shell_build` implements the pinned `ShellBuilder::new`, `command_label`, and `build_no_quote`. | The two quoted key components are composed locally. Task preparation preserves all other fields, including hide/save and all three show flags. Remote shell override is applied only to system-shell command preparation. |

The `task` and macro contracts were checked against pinned sibling sources: `crates/task/src/task.rs`, `task_template.rs`, `crates/gpui/src/action.rs`, and `crates/gpui_macros/src/derive_action.rs`. Unit actions ignore their JSON value, have no JSON schema or deprecation aliases, and preserve the source names, defaults, clone/equality, debug names, and documentation. The V `PanelAction` variants distinguish the two source unit types for equality and registration.

`Host.monotonic_ns` defaults to the monotonic clock. Deserialization records its start immediately before the deserialize operation, then logs the elapsed duration when it completes. `duration_debug` formats integer nanoseconds with Rust's unit and trailing-zero conventions without floating-point conversion.

### Reply rules

Synchronous leaves return `ReplyState.ready` or fail through the callback's `!Reply` error. Async-producing leaves may return a ready reply, `failed` with an owned error string, or `pending` with **exactly one Native of kind receiver**. Polling a pending receiver does not surrender ownership. The continuation retains its receiver until completion or cancellation. A successful terminal factory reply contains exactly one terminal owner.

The host's leaf-specific payload contracts are explicit in the request types: `workspace_snapshot` returns `workspace`, `project_snapshot` returns `project`, `pane_snapshot` returns `pane`, and `item_snapshot` returns `item`. Ordered pane lists use `handles`. KVP absence uses an empty `texts` array; a present serialized value uses one string. Deserialization returns its restored terminal count in `integer`. Completion status uses the copyable `exit_status` option. `ExitStatus` carries the complete 32-bit raw status and an explicit Unix/Windows platform tag; the adapter preserves the native raw bits without interpreting a signal or exit code as a plain success value. The source provider forwards this opaque status unchanged.

## Executor and cancellation

`Task` owns its future state. `Runtime` queues weak task references, so dropping the final task owner cancels that future. `detach` transfers a strong task owner to the runtime. A poll runs one foreground executor turn; tasks created by that poll run on a later turn. It is the host's responsibility to keep calling `poll_runtime` while work is pending. The runtime never invents a completion for a pending receiver.

A counted terminal task increments and notifies at creation. Normal completion disarms its cancellation path, performs one saturating decrement, notifies, and serializes successful terminal creation. Final task destruction schedules an owned cancellation callback for the next executor turn if it was still armed; that callback performs the same decrement. The shared cancellation scheduler owns its WeakPanel and Host captures until execution. A released panel makes weak cleanup a safe no-op. Tests cover cancellation, failure, success, and completion after the panel has gone away.

The deferred task map owns the sender task. Replacing a task with the same ID cancels its old future. Its returned receiver owns a separate `Delivery` cell: a value already delivered survives destruction or replacement of the sender, while dropping the final sender before delivery records cancellation. The implementation uses real Arc owners for both the sender and delivery cell.

The provider owns a strong panel throughout spawn and exit-status waiting. Ordinary startup/replacement/split tasks keep weak panel targets. Serialization upgrades its panel only after the debounce timer, then retains that strong panel through the background write, as in the Rust future. Executor shutdown cancels queued futures and releases that temporary panel/task retention before removing its weak queue; this prevents stranded native owners when a headless host shuts its executor down with a write still pending.

## UI descriptors

The headless renderer returns owned `Element` descriptors. The tab-bar API returns `kind: none` when both source children are absent; otherwise the left source child remains absent and the returned element is the right child. The menu order is New Terminal, Spawn Task, optional Inline Assist, four directional split actions, then the zoom control. The registered renderer calls `render_tab_bar_buttons_with_assistant` with the boolean captured when `apply_tab_bar_buttons` installed it, preserving an older callback's captured value. The actual popup/menu handles are retained in the relevant descriptor, and click/tooltip bindings retain their required focus contexts.

The panel render clones and extends the complete search-action registrar. It preserves every original field, capture, child and action binding, then appends pane content, optional restore/start placeholder and the 17 panel action bindings. This is essential for existing search shortcuts and native lifetime. `InlineAssistTabBarButton` is consumed by its RenderOnce/IntoElement lowering; its click and tooltip receive separately retained focus handles.

## Validation scope and integration limits

The normal tests and GCC AddressSanitizer run deterministic native/sibling fixtures. No terminal process, GPUI window, key-value database, actual settings write, or ShellBuilder process invocation is performed during validation. They exercise local decisions and continuations, retained owners, exact native final release and service liveness. Typed missing leaves remain explicit integration work for the corresponding sibling/native modules.

The full production library is compiled with `-no-skip-unused -shared`; the final map audit checks every mapped native symbol. Seven negative ownership fixtures require their exact diagnostic file, line and reason, and a positive program is compiled and executed. ASan checks invalid accesses/frees with leak detection disabled; exact native counts are separate evidence and are not a claim that all V standard-library allocations are deterministically freed.

Repeated owning snapshots, Arc retains and explicit foreground polling add allocation and synchronization work relative to the GPUI Rust implementation. They preserve source decisions and lifetime semantics on the pinned ownership compiler. UI rendering, real terminal startup timing and native integration performance have not been benchmarked.
