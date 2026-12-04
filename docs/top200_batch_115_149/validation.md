# Ten ownership translations from ranks 115–149

Ten previously untranslated files from the first 150 ranks of `top 200.txt` add **544 production functions and 507 production comment entries**. Parallel implementation, source comparison and independent ownership review used Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The [source manifest](source_manifest.json) records each path, pinned Git blob, production section, excluded inline test module and translation map. Completed modules were pushed incrementally to `main`.

The reviewed remote revision is `dc3fac8d58b11d1cac5bc6f096b3c0ca3f7d9c1b`. The final [coverage snapshot](coverage.json) records **186 of 200 sources (93.0%)**. Coverage counts distinct ranked Rust files; reservations and unfinished translations are excluded. Historical coverage snapshots remain intact.

## Source coverage

| Rank | Rust source | V module and guide | Functions | Comments | Behavior groups | Negative / positive ownership |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 115 | `crates/zed/src/main.rs` | [`zedbootstrap`](../zedbootstrap_adapters.md) | 40 | 83 | 14 | 2 / 1 |
| 116 | `crates/vim/src/vim.rs` | [`vimcore`](../vimcore_adapters.md) | 58 | 151 | 17 | 2 / 1 |
| 120 | `crates/extension_host/src/extension_host.rs` | [`extensionhost`](../extensionhost_adapters.md) | 53 | 50 | 20 | 2 / 1 |
| 123 | `crates/repl/src/notebook/notebook_ui.rs` | [`notebookui`](../notebookui_adapters.md) | 78 | 74 | 11 | 3 / 1 |
| 127 | `crates/edit_prediction_ui/src/edit_prediction_button.rs` | [`editpredictionbutton`](../editpredictionbutton_adapters.md) | 24 | 4 | 8 | 2 / 1 |
| 133 | `crates/agent_ui/src/agent_diff.rs` | [`agentdiff`](../agentdiff_adapters.md) | 73 | 13 | 9 | 2 / 1 |
| 139 | `crates/editor/src/code_context_menus.rs` | [`codecontextmenus`](../codecontextmenus_adapters.md) | 66 | 80 | 28 | 2 / 1 |
| 140 | `crates/debugger_ui/src/debugger_panel.rs` | [`debuggerpanel`](../debuggerpanel_adapters.md) | 54 | 8 | 9 | 2 / 1 |
| 145 | `crates/editor/src/display_map/wrap_map.rs` | [`wrapmap`](../wrapmap_adapters.md) | 61 | 32 | 11 | 2 / 1 |
| 149 | `crates/agent_ui/src/inline_assistant.rs` | [`inlineassistant`](../inlineassistant_adapters.md) | 37 | 12 | 13 | 2 / 1 |

Every production function has a source-line-to-V-symbol mapping. Indexed comment ledgers preserve production comments, including comments describing incomplete upstream features or behavior that differs from their wording. Local action listeners, observer bodies, asynchronous continuations and production suffixes are included. Rust inline tests and separately cfg-gated test helpers are excluded consistently by the inventory; focused V tests exercise translated behavior separately. All ten source crates use GPL-3.0-or-later. Derived Rust Unicode data retain their MIT/Apache attribution and the existing Rust MIT license notice.

## Implemented behavior

The guides document exact native contracts and representation changes:

- [zedbootstrap](../zedbootstrap_adapters.md) implements helper-mode precedence, startup component ordering, identity migration, settings callbacks, window restoration, open requests, theme/language watches and concurrent font/channel work. Its coroutine journal preserves order, deadlines, cancellation and completed results across suspension.
- [vimcore](../vimcore_adapters.md) contains workspace/editor actions, activation and settings observation, input/operator handling, counts and recording, mode/selection transitions, undo grouping, key contexts and all four Helix jump behaviors. Deferred actions retain weak entity captures and execute after the current update.
- [extensionhost](../extensionhost_adapters.md) implements compatibility/dependency policy, discovery, installation/staging, registration/removal, debounced reloads and remote retry/reconnect behavior. Required-language failures cancel sibling reads; the executor distinguishes pending work, completed replies and stream completion.
- [notebookui](../notebookui_adapters.md) owns cell order, selection, edit mode, dirtiness, save/reload, kernel transitions, request routing and executable UI listeners. Source quirks remain: save marks cells saved before serialization/I/O; reload retains selection, kernel and subscriptions; changing versus restarting kernels treats request routing differently.
- [editpredictionbutton](../editpredictionbutton_adapters.md) preserves provider/account precedence, privacy explanations, settings transformations, menu captures, animation and settings-editor continuations. Pending native settings work remains a task until its adapter reports completion.
- [agentdiff](../agentdiff_adapters.md) implements pane reuse, excerpts and hunk review, grouped rejection/undo, multi-workspace review coordination and toolbar actions. Cursor and next-file behavior retain exact source boundary and iterator rules.
- [codecontextmenus](../codecontextmenus_adapters.md) implements completion construction, navigation, filtering and label rematching, snippet ordering/deduplication, group headers, documentation resolution/cache policy, and code-action/task menus. Asynchronous filtering retains the original provider owner through result installation. Unicode word boundaries, uppercase tests and first-scalar lowercase conversion follow the pinned Rust 1.100.0 Unicode 18 tables. Native tests compare all 1,114,112 code points to the independently evaluated source-table digest. Sorting preserves stable ties, LSP-only snippet classification and reversed OrderedFloat NaN ordering.
- [debuggerpanel](../debuggerpanel_adapters.md) implements session topology, startup/restart/child sequencing, prompts, active-session selection, controls, history menus and scenario-file navigation. Failure output retains redaction and shutdown ordering.
- [wrapmap](../wrapmap_adapters.md) implements wrapping, incremental interpolation and patch composition, pending-version handling, coordinate projection, clipping, row metadata and chunk iteration. Retained snapshots protect iterator lifetimes; its linear transform cursor has different complexity from Rust's sum tree.
- [inlineassistant](../inlineassistant_adapters.md) preserves target precedence, selection normalization, linked groups, shared prompt buffers, history, focus/scroll behavior, review/finish, highlight coalescing and deleted-line rendering. Authentication, dialogs and codegen events retain their actual continuation boundaries.

## Ownership and missing services

Production code uses current apostrophe lifetimes, consumed owning requests/jobs, real `sync.arc.Arc` and `Weak` payloads, and concrete destructors for native resources, subscriptions, tasks and mutexes. Shared mutable state uses a live owner plus synchronization or the documented serialized UI-update contract. Retained views and snapshots own backing storage; borrowed accessors tie their lifetimes to the real owner.

Current V requires caller-side adaptations. Optional owning payloads use safe cloning accessors or zero-or-one owning containers where direct option projection has incorrect cleanup. Fallible owning replies are bound to named locals before field projection; unused replies are consumed and explicitly destroyed. Bootstrap also checks that a native operation is evaluated once. Vim's independent probe improved from zero of nine returned native replies released to nine of nine, and its regression covers void, scalar and early-return cleanup. Custom destructors release actual Arc fields directly. Construction scopes clean up earlier resources when later adapters fail. These choices can add copies/refcount operations or retain a service bundle longer than Rust's narrower closure capture. The guides identify those costs and changed scheduling boundaries. No compiler source or generated C is patched; ownership checking stays enabled.

Missing GPUI/editor, filesystem, networking, persistence, kernel/DAP, model, text-system and sibling-module services use typed adapter requests and owned native results. Required disconnected operations return explicit unavailable errors. Native callbacks borrow requests for the call and must clone anything retained afterward. Tests inject fixtures at those boundaries. A complete native Zed application still requires those services and event-loop integration; source-local policy remains implemented within the translated modules.

## Verification and reproduction

Validation records unmodified **V 0.5.2, revision `23293ee891d89a0355bf73c5c7255b38773e0be7`**. All production declarations compile using `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`. Final gates cover **140 behavior groups, 21 marked ownership rejection fixtures and 10 native positive controls**, plus the executable importing all ten modules. Negative cases must fail at the expected line and ownership diagnostic. Behavior and positive controls run with both AddressSanitizer and UndefinedBehaviorSanitizer.

General leak detection is disabled because current standard-library ownership handling retains some allocations under `-gc none`. Independent exact native-release and Arc-count assertions verify documented resources, retained captures, cancellation, early errors and final-owner destruction. This is targeted ownership evidence, not a claim of process-wide leak freedom. Each compiler invocation gets a fresh `TMPDIR`; records retain actual flags, outcomes and module fingerprints, preventing stale passing builds from being attributed to newer bytes.

From the repository root, refresh the current unmodified compiler and run:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/audit_top200_batch_115_149.py /path/to/pinned/zed
python3 scripts/validate_top200_batch_115_149.py --sanitizers
```

Use `--module notebookui` (repeatable) for an individual module, or `--combined-only --sanitizers` for the combined executable. Refreshing upstream may select a newer compiler than the recorded revision; new results must report that revision. The [source audit](source_audit.json) and [machine-readable validation](validation.json) preserve module fingerprints and the combined executable source hash. The [combined example](../../examples/top200_batch_115_149/main.v) compiles every declaration and exercises retained owners, local policy, Unicode and explicit missing-service errors.
