# Tasks UI orchestration translation

`tasksui` translates the complete production section of `crates/tasks_ui/src/tasks_ui.rs`, lines 1–537, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its full-file source blob is `a50f175831f3298c280fad99d1fa1a16f55fd3d9`. The map includes all 10 function signatures and 12 production comment tokens; the GPL-3.0-or-later license is retained. Inline Rust tests are excluded by the selected top400 policy, and focused V tests exercise the translated production behavior.

## JSON insertion

`insert_task_json_into_editor` retains both exact tree-sitter queries. Native parser and query-cursor methods are typed leaf boundaries: they report query matches and first-capture end offsets, while the V code iterates all object matches to find the last captured object. It appends after that object, inserts before the first array's closing bracket, or prefixes a new array when neither query matches. The existing-array match with no capture deliberately produces no edit and leaves the cursor offset at zero, matching Rust.

`EditCommand.apply` performs the edit, converts the resulting offset using the post-edit snapshot, and moves to the singleton-buffer point. The native `transact_task_edit` implementation must call this method inside one editor transaction. The edit remains unsaved. Parser setup errors propagate; a missing parse tree returns `could not parse tasks file`. Native query cursors retain the exact content/tree owners and release them on completion. Captured offsets are byte offsets.

## Actions, reruns and filtered tasks

`init` installs an invokable typed workspace observer, which registers the translated spawn and rerun handlers. Debugger providers take precedence over name, tag and modal routing. Name and tag matching are owned `NamedFilter` implementations of the mutable predicate interface. The interface requires a concrete destructor, so native or user captures are destroyed when the job completes, fails or is canceled.

A rerun without context reevaluation changes only the requested concurrency/terminal scalars and schedules immediately. Reevaluation owns the original template, source, action and context task; after awaiting contexts it upgrades the workspace, checks schedulability, chooses the source's context or a local default, resolves the original template, applies overrides and schedules. Missing history follows the ordinary modal route.

`FilterTask` separately awaits context collection and task inventory. Inventory receives the context's buffer, language at its start anchor, and worktree. Missing inventory yields an empty list. Each candidate is tested in original order, reveal overrides are applied before context selection and scheduling, and successful predicates count as matching even if the native schedule operation declines the task. No matches invoke the normal modal route, preserving debugger precedence and the reveal override. The mutable predicate's state is preserved across candidates.

`ToggleTask` declines collaboration projects before starting context collection. Otherwise it owns the task store, Weak workspace and pending contexts. Completion sends an owned `ModalFactory` to the native workspace toggle operation. `ModalFactory.build` explicitly calls the translated `taskmodal.new_modal` with `is_modal=true`; its typed captures are released whether the native workspace opens a modal or closes an existing modal without invoking the factory. No mutable UI borrow crosses a wait.

## Context collection

The active project-path worktree is selected only when it is a visible directory. Otherwise the first visible directory in the workspace's supplied visible-worktree order is used. An indexed snapshot lookup keeps these scans linear overall. A project editor still supplies file variables, location, LSP sources and latest selection when its path belongs to a single-file or invisible worktree. An editor with no project path contributes none of these values.

Location construction remains local: obtain the selection and multibuffer snapshot, map its head into a buffer offset, create an anchor before that offset, look up the actual buffer by remote ID, and form a zero-length anchor range. Failed offset mapping or buffer lookup omits the location while preserving the editor context. The latest selection uses a separate fresh editor snapshot, and LSP-source collection passes the original two false flags.

The context task captures only visible directory paths. An external item's editor context keeps exactly `ZED_FILE`, `ZED_FILENAME`, `ZED_STEM`, `ZED_DIRNAME`, `ZED_ROW`, `ZED_COLUMN`, `ZED_SELECTED_TEXT`, `ZED_SYMBOL`, `ZED_RUNNABLE_SYMBOL` and `ZED_LANGUAGE`. It then sets `ZED_WORKTREE_ROOT` and native cwd to the selected project root and clears the old project environment. Filtering in place preserves the retained strings' original byte allocations; it does not copy those values. Relative, Git and custom language-derived variables are removed.

The active worktree is removed from the captured map before collecting other worktree contexts. The single-remaining-worktree fallback is preserved. Each worktree context contains only native cwd, its lossy display root variable and an empty project environment. Native path leases preserve non-UTF-8 OS bytes; lossy conversion is confined to the source's display variable boundary.

## Ownership and native integration

The shared `taskmodal` contracts retain full task/template/terminal values from `tasktemplate`, native source metadata, exact paths, anchors and entity handles. `ContextChoice` selects an existing borrowed context; `TaskContexts.context` has an explicit apostrophe lifetime, and the borrowed reference is used only during synchronous resolution or scheduling. Async continuations own their captures and native wait leases. Weak workspace upgrades are short-lived, and pending cancellation drops the native task before releasing its captures.

`NativeRelease`, `TaskPredicate` and `WorkspaceWork` require explicit destructor dispatch. Concrete destructors are marked and idempotent where needed, drain nested owners and free backing storage. The imported positive control crosses `tasksui` → `taskmodal` and checks exact native counts, one captured-predicate destruction and final Weak expiry under ordinary compiler reachability.

The compiler's cleanup limitations required explicit one-shot draining of mutable command arrays and scalar-only updates under exclusive wrapper borrows. The latter use narrowly scoped `unsafe` writes because the existing sibling value types expose immutable fields. They change only booleans or reveal-target enums, preserving every owned string/map/array/native payload. Runtime tests assert unchanged command-string byte identity. Native map-value references are scoped before any map removal, and no borrowed map reference escapes.

Required host operations are existing editor/parser/query, workspace/project/inventory, task resolution/scheduling, debugger and GPUI services. All source selection, filtering, override, fallback, await ordering and constructor logic lives in V. The host must retain each passed owner, cancel pending work on lease release, and run each one-shot callback at most once. There are no production success substitutes for those services.

## Validation

The complete focused gate passed on unmodified V `0.5.2 929a437` (`929a437f0278ec29a60348bfc04f629b09c28b30`). Run:

```sh
V_COMPILER=$PWD/build/toolchain/v/v python3 scripts/validate_top400_batch4.py --module tasksui
```

The gate covers exact source and comment identity, every production declaration, 18 behavior groups, a precise moved-predicate negative fixture and an imported positive ownership control. The behavior tests cover both asynchronous waits, native cancellation, Weak expiry, stateful predicate cleanup, native path/context transfer, all JSON edit branches, rerun routing and source-specific filtering. The final layout passed AddressSanitizer and UndefinedBehaviorSanitizer for all 18 behavior groups with exit status 0 and `ASAN_OPTIONS=detect_leaks=0`. Exact native release, stateful predicate capture, pointer-identity and Weak-expiry assertions remained enabled. The moved-value negative specifically identifies `predicate.value`. The imported positive passed without `-no-skip-unused`, and every recorded module-file digest matches the validated layout.
