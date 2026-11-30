# Keymap editor: rank 51 Rust → V ownership port

`keymapeditor` translates all production code in `crates/keymap_editor/src/keymap_editor.rs` at Zed `1ee5d079e0c70319134f3579db345be210b808bb`: lines 1–4054, 146 bodies, 57 comments, and 61 macros. The inline tests beginning at line 4055 are excluded by the ranking scope. Original V regressions validate the translation.

The original is 173,913 bytes and 4,539 lines, Git blob `8ea4f82c4db63be7343ea567db2763e89750792e`, SHA-256 `f287122a4b6f62049f78a08c9be79ab36cb0abd31f5b8f32c7d895e599feba51`, licensed GPL-3.0-or-later. Generated inventory, function/macro mapping, and indexed comment files record exact coverage. Pinned supplemental `crates/settings/src/keymap_file.rs` confirms `User < Vim < Base < Default < Unknown` for source precedence.

## Ownership

The module requires `-ownership`; it uses no unsafe block or checker bypass. `NativeHandle` wraps `sync.arc.Arc`, and its last strong release invokes the supplied native destructor once. `WeakHandle` wraps `sync.arc.Weak`. Native callbacks borrow complete inputs and must clone anything retained beyond a call.

Consuming APIs retain their source ownership boundaries: bindings passed to save/remove, catalog completions, requests, language-load workspace handles, and temporary-buffer project/filesystem inputs move into their callees. Unsupported returned loans become owned snapshots. Populated binding information/context lists and request/effect batches use explicit `Owned` wrappers so read-only callers still release retained descendants.

The application backend owns native identities and their associated application state. Callback functions receive current state as a per-call borrow and validate identity. Menu/render models retain needed native descendants. Arguments render models retain editor, focus, buffer, project, language, and directory owners. Worktrees release before directories; argument buffers/effects release before backup directories. Tests check release order and per-scenario/whole-suite native allocation balance.

## Request execution

`Host.start_request` is a scheduling boundary, not a replacement for translated logic. A scheduler retaining a request must clone its payload and invoke the V executor exactly once. Detached work survives the originating UI or observation lease. The telemetry debounce is non-detached; replacing its task cancels the old timer. Native scheduling must not repeat file writes.

| Request | Source-local executor | UI continuation |
| --- | --- | --- |
| Backing directory | `execute_setup_request`: directory → non-visible worktree | `complete_setup_request` |
| Catalog | `execute_catalog_request`: JSON language → context language → raw catalog | `complete_catalog_request` |
| Context input | `execute_context_request`: collect contexts → load language → configure the retained native input, including after modal destruction | `complete_context_request` |
| Arguments | `execute_arguments_buffer_request`: project/filesystem lookup → normalized filename → backing buffer → optional project upgrade → full editor; JSON fallback on errors | `complete_arguments_load` |
| Save/remove | `execute_mutation_request`: load → indentation → operation → telemetry data → update → write → telemetry | `complete_save` / `complete_remove_binding` |

`detach_modal_mutations` and `detach_editor_mutations` transfer queued payloads into owned batches. Mutation execution still writes after its UI dies; only the continuation checks the weak UI lifetime. Save captures filesystem, mapper, aliases, platform, mapping, arguments, and binding, without an extra strong parent editor. The modal owns its parent while alive.

Arguments construction creates the initial read-only/loading input without looking up workspace dependencies. Lookups occur inside execution, so failures use the language fallback instead of escaping synchronously. A weak project clone survives buffer creation; an optional upgraded project is passed to native full-editor configuration and retained afterward.

## Behavior and adapters

The translation preserves binding conversion, later-Unbind suppression, source precedence, user conflicts, normalized predicate equality, asset-derived completion, exact/partial keystroke searches, source/conflict/NoAction filters, selection/scroll restoration, editor/menu/modal callbacks, clipboard operations, JSON/schema validation, repeat-confirm conflict warnings, dynamic argument inputs, completion-aware focus, syntax text, and persistence. Independent fuzzy completions preserve source ordering: current filter/search state is applied when each result arrives. Action-name caching is initialized from the application registry at construction.

Render models encode column widths/resizing, highlights, tooltips, theme roles, platform-default contexts, focus, conditional visibility, and disabled states. Native drawing remains an integration boundary. `adapters.v` supplies typed placeholders for GPUI, action metadata/schema construction, fuzzy matching, languages, assets/keymap parsing, filesystem, project buffers/worktrees, and SQL. Missing adapters report errors or panic for non-fallible unavailable primitives; they do not claim native effects succeeded.

`persistence.v` preserves concrete SQL, including `item_id INTEGER UNIQUE`, composite `(workspace_id, item_id)` primary key, cascading workspace foreign key, and `(item_id, workspace_id)` parameter order. `INSERT OR REPLACE` consequently moves a repeated item identifier between workspaces. Serialization skips absent database IDs; missing-row deserialization errors; cleanup forwards the concrete table and live-item set.

## Validation

```sh
V_COMPILER=/path/to/v_ownership bash scripts/test_keymapeditor.sh
V_COMPILER=/path/to/v_ownership python scripts/check_keymapeditor_ownership.py
/path/to/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -no-skip-unused -path "$PWD|@vlib|@vmodules" -check -shared keymapeditor
/path/to/v fmt -verify keymapeditor
python scripts/record_keymap_editor_translation.py /path/to/pinned/keymap_editor.rs
```

The 16 native regression scenarios cover the behaviors above, populated owning getters/render snapshots, request ordering, failure cleanup, detached mutation execution after UI destruction, backing-resource drop order, asynchronous workspace lookup failure, and retained context-input configuration after modal destruction. Each scenario and the whole suite assert exact native acquisition/final-release balance. The final native and AddressSanitizer runs each balanced **283 acquisitions and 283 final release callbacks**. The public ownership checker passed one compiling control and ten rejection fixtures; it requires intended file/line/error matches, so unrelated failures cannot satisfy negative tests. Full-module native builds and batch integration also passed; see the [recorded validation](ranks_51_53_55_validation.json).
