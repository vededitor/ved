# Language-server status button translation

This module translates rank **186**, `crates/language_tools/src/lsp_button.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob `d339bd6a8b8cac5c080c4be30d26329dbdb7393f`). Production lines 1–1478 contain 24 functions and 7 comment lines. The source's trailing inline test module is outside the production selection. `lspbutton_translation.json` maps every production function, including the named V implementations of the source closures. `source_comments.v` preserves every production comment verbatim, with source line numbers; relevant comments are also beside their translated logic.

## Implemented source behavior

The V module executes the five-second process-memory cache, process-parent traversal with cycle detection, server health/binary status transitions, removal of id-keyed server state, and preservation of name-keyed binary status across restarts. Its worktree grouping builds both id and name associations, prefers the active editor's worktrees for name-only association, orders worktree headers by name, and applies the source's precise stop/restart-all availability rules.

The menu builder executes restricted-mode handling, log availability, metadata lookup, binary-versus-health status precedence, and health-versus-binary message precedence. Each submenu constructs the same conditional actions and lazy metadata row. Restart resolves buffers associated with the selected server name, falling back to all registered paths only when that first collection is empty. The message action moves a detached `MessageJob` into the host, which drops it when its borrowed `run` call finishes; this executable continuation creates the same diagnostic text, edits the buffer, marks both buffer and editor read-only, and adds the editor to the active pane. Stop actions pass the same empty buffer list and id selector to the external store API. All-server actions release the state borrow before invoking the external store, permitting a synchronous server-status callback to reenter the state.

Button construction, settings observation, binary/health/registration/removal events, the cancellable 30 ms refresh, menu replacement, active-editor subscriptions and buffer-id tracking, hide-setting mutation, restricted/error/warning/notification render precedence, weak menu lookup, and menu-open telemetry are implemented locally. `RefreshJob.complete` is the complete post-timer continuation. The scheduler owns the job, supplies a live mutable button borrow to `complete`, and drops the job after completion or cancellation; it honors the resource's cancellation; the generation also rejects a stale continuation.

## Ownership representation

`sync.arc.Arc` and `sync.arc.Weak` retain and upgrade actual resource owners. The button owns its state, menu, popover handle, subscriptions and refresh task. Menu actions use strong or weak state handles according to the Rust capture. A lazy submenu/metadata row owns an Arc of the process-memory cell, so cached process data survives as long as a row needs it. Native entity resources, tasks and subscriptions have `Drop` release callbacks. Imported native allocations must supply their real release/cancel operation when constructing a `Resource`.

Cells contain ordinary owned V payloads and an inline mutex initialized after the Arc reaches its final address. A module-private `StateGuard['a]` or `MemoryGuard['a]` borrows its cell and payload for the same checked lifetime. It owns the lock, cannot be cloned, and unlocks on destruction. The narrow `unsafe` expressions in `ownership.v` implement the interior mutability of Rust's `Entity` and `Rc<RefCell<_>>`; payload access is guarded and no public API exposes unchecked mutable Arc access. Explicit `drop_owned` at guard scope boundaries also works around current upstream V's omission of some generated lifetime-guard destruction. Promoted native Arc temporaries have explicit scoped releases where the compiler omits automatic cleanup. Mutex and guard release are idempotent. Neither cell has a custom `Drop`, allowing V's recursive ownership cleanup to release every payload field. V `shared` fields are deliberately not used: the current compiler skips their recursive destruction, which a native-resource release regression detected.

Source keyed maps containing owning values are represented by unique-key arrays, with explicit insertion/replacement/removal. This permits safe `&'a` element views without unchecked addresses of mutable V map entries. `ServerData['a]` borrows the selected health/binary/name data and creates an owned `LspMenuItem` when it leaves that view. Numeric maps remain native V maps. Zero/one arrays represent optional owning resources and Arc/Weak handles; they avoid accidental consumption of an owning option while borrowing its contents. `OptionalText` explicitly preserves the distinction between an absent message and a present empty message. Source clones of owned names/messages become `.clone()`, and resource clones retain an Arc instead of duplicating native state.

The menu construction API takes an exclusive `mut Menu` borrow. Its caller keeps the menu owner and moves the completed result into the native menu Arc. This expresses Rust's consumed-and-returned context-menu builder without cloning menu actions or their captured owners.

## Combined-import compiler compatibility

Arc/Weak generic arguments consistently spell the resource type as `lspbutton.Resource`, including empty arrays and callback return types wrapped in options/results. Current upstream V otherwise registers an unqualified `ArcInner_Resource` when this module is compiled together with other modules that also declare `Resource`; its generated C then refers to an undeclared bare `Resource`. Self-qualification preserves the existing public type and ownership semantics while removing that ambiguous generated specialization. The full ten-module native integration executable is compiled with `-ownership -no-skip-unused` and run alongside the standalone production and behavior gates.

## Typed external boundaries

Every unavailable imported operation is a typed `Host` callback in `adapters.v`. Unbound operations panic with the missing API's name, or return an explicit error for a fallible operation. They do not silently report success. The required groups are:

| Imported subsystem | Adapter responsibility |
| --- | --- |
| GPUI and UI | Entity/resource registration, window routing, subscription retention, cancellable scheduling, native menu/popover realization and notifications. Route callbacks to the V `on_*`, `complete`, `execute`, `run` and render-plan methods. |
| Project, worktree and editor | Supply native snapshots and ownership-bearing entity handles; implement buffer/path/entry lookup, editor downcast represented by `PaneItem.editor`, buffer creation/editing, editor creation/read-only state and pane insertion. |
| LSP store and log viewer | Supply status snapshots and protobuf enum decoding, remote/log availability, restart/stop operations, detached error logging, and opening the existing LSP log view. |
| Path utilities | Preserve native `PathStyle` file names, prefix stripping, `RelPath` validation, home compaction and lexical normalization. Runtime/script selection and the tooltip suffix are V logic. |
| sysinfo and clock | Supply a monotonic millisecond clock, a retained `System`, and the requested memory-only, task-excluding process snapshot. Cache invalidation and descendant summation are V logic. |
| Settings and telemetry | Read global button/edit-prediction settings, observe changes, write telemetry and apply the typed hide-setting mutation. |

The host must keep borrowed arguments local to each call. If a native operation retains work, it receives an owning resource, job, selector list or menu factory. Resource identifiers route operations; Arc/Weak ownership determines lifetime. The host owns the surrounding GPUI entities and must reuse the same Arc allocation when cloning an existing entity.

`Menu`, `ServerSubmenu`, `MetadataRenderPlan` and `RenderPlan` are typed UI construction plans. They preserve the source's labels, ids, warning/restricted layout, icon names and sizes, conditional rows/separators, colors, 240 px message width, 0.8 separator opacity, bottom-left anchor, tab index, ARIA label, tooltip action and telemetry fields. Native rendering consumes these plans using the existing GPUI widget APIs. Native OS/UI integration remains an adapter boundary; the focused fixtures verify the translated decisions and resource lifetimes.

## Validation

Validation uses the latest unmodified upstream ownership compiler at revision `23a9611d80cba890032708cc9743e115eca3b13e`. The direct ownership compiler avoids repeatedly rebuilding the compiler launcher. Each command uses an isolated `TMPDIR` and `-nocache`.

```sh
TMPDIR="$PWD/build/tmp_editor_ui" "$V_COMPILER" -ownership -W -gc none \
  -enable-globals -cc gcc -nocache -no-parallel -no-skip-unused -shared \
  -path "$PWD|@vlib|@vmodules" -o build/liblspbutton.so lspbutton

TMPDIR="$PWD/build/tmp_editor_ui" "$V_COMPILER" -ownership -W -gc none \
  -enable-globals -cc gcc -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/lspbutton_behavior lspbutton/behavior_test.v
./build/lspbutton_behavior
```

Focused tests cover cache expiry and cyclic process ancestry, exact shared/native owner release, restart removal rules, active-worktree grouping, menu/status/metadata construction, debounced events, editor-subscription replacement, render/hide/telemetry behavior, selected-buffer restart and fallback, read-only message creation, and the reentrant all-server action. AddressSanitizer runs the same scenarios with `-g -cflags '-fsanitize=address -fno-omit-frame-pointer' -ldflags '-fsanitize=address'` and `ASAN_OPTIONS=detect_leaks=0`; native-release counters separately check the critical ownership transitions. The JSON manifest records the completed gate status.
