# File diff view and toolbar

This module translates rank 515, `crates/git_ui_core/src/file_diff_view.rs`, from
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its map covers all 26
production functions and four production comment tokens. The inline Rust UI
tests are excluded from the production inventory. The source is licensed under
GPL-3.0-or-later.

## Translated logic

`open` creates an owning asynchronous job. Running it upgrades the workspace,
opens the old and new local buffers in order, builds their diff, constructs the
view, and inserts it into the active pane. Optional target navigation happens
after insertion and converts external row/column input before navigating the
right-hand editor. Tracing spans and propagated native errors are explicit.
The initial workspace upgrade is released after obtaining its project. The
workspace is upgraded again after the asynchronous buffer/diff operations, so
closing it during loading does not keep it alive or insert a late pane item.

`new_view` creates a singleton multibuffer, adds the diff, uses the global diff
view style, installs the hidden-unstaged-hunk renderer, and sets the right-hand
breadcrumb header. Root names are included only when more than one visible
worktree exists. The default title is the pinned MultiBuffer value, `untitled`.

The new buffer's language callback holds a weak base-text-buffer handle. Only
language changes trigger asynchronous propagation. Both buffer subscriptions
notify the watch channel on edits, language changes, and reparses. Their native
subscription handles are detached and released explicitly.
Both callback kinds carry the weak view relationship supplied implicitly by
GPUI's subscription context; late callbacks do nothing after the view dies.

The recalculate job waits for a watch notification and then repeatedly races a
fresh 250 ms timer against another notification. The timer branch has priority
when both are ready. A notification restarts the debounce; a timer completion
takes fresh old/new snapshots and awaits replacement of the diff's base text.
The outer loop ends when the receiver closes. Weak view upgrades, snapshot
errors, timer release, and start/finish tracing are preserved.

`build_buffer_diff` carries the new snapshot's text, language, and language
registry into the native diff constructor, selects restore operations, and
awaits the initial base-text update. Tab content uses filenames, while tooltips
use compact full paths. Focus, item events, deactivation, type conversion,
searchability, project items, navigation, breadcrumbs, workspace attachment,
saving, and rendering delegate to the same editor or right-hand editor as the
Rust implementation.
Save options preserve `format = true`, `force_format = false`, and
`autosave = false`. Opaque retained native font and highlight-style values keep
their complete sibling data across breadcrumb forwarding.

The toolbar holds a weak view. Its location depends on whether an active item
was recognized as a file diff; rendering upgrades the weak view and produces
either the diff-style controls or an empty element after expiration. The
translated controls retain their editor owner.

## Ownership and native contracts

V `-ownership` checks moved paths, jobs, handles, and returned elements. Shared
entities use `sync.arc.Arc`, and callbacks/jobs use `Weak` where the source does.
Leaf `NativeLease` values implement idempotent `Drop`; generated cleanup remains
responsible for surrounding V fields. Timer and tracing cleanup is explicit at
control-flow boundaries. The selected source's strong and weak relationships
are represented in V, including cancellation when the view releases its native
task lease.
Callback-returned handles, snapshots, paths, and temporary editor owners use
explicit same-local Arc finalizers where generated cleanup would otherwise
omit a borrowed or heap-promoted local. Those finalizers also cover open and
snapshot failures.

The `Host` interface is the typed placeholder for GPUI, editor, project, buffer,
diff, path, tracing, and watch services. Its await-style methods must settle the
corresponding native operation before returning. Its scheduler retains the
owning recalculate job until completion or cancellation; subscriptions retain
their callbacks after detachment. For an existing entity, hosts must return
clones of its shared `Handle` so weak references track that entity's actual
owner. Native release callbacks must implement the appropriate resource release
or task cancellation. These contracts do not pretend to provide a GUI or native
executor themselves.

`Snapshot.languages` and the toolbar's private weak-view storage use zero-or-one
containers for optional owning values; public behavior retains the source's
optional semantics. This avoids extracting an owning optional payload during a
borrowed read with the current V compiler.

The toolbar render description specifies a horizontal row, 0.125 rem left
padding, and a 0.25 rem gap. These are the pinned GPUI macro definitions of
`pl_0p5` and `gap_1`, rather than unscaled spacing-token numbers.

The map's public function targets call local helpers where necessary to give
temporary owners ordinary lexical cleanup. `OpenJob.run` delegates to
`run_open_job`; tab text uses `tab_content_for_buffers`, `title_text`, and
`paired_title`; tooltip text uses `tab_tooltip_for_buffers`, `tooltip_path`, and
`paired_title`; active toolbar selection uses `active_item_weak`. Breadcrumb
construction also uses `paired_title`, and language propagation uses
`optional_language`. These helper bodies remain in the mapped V source files
and are included by the all-declarations production build.

## Verification

The batch validator compiles every production declaration, checks the pinned
Rust function/comment inventory, runs behavioral tests normally and with
ASan/UBSan, and verifies an imported shared/weak ownership control plus an
exact-line moved-job rejection. Native resource probes exercise ownership and
teardown independently of ASan's global leak scanner. The final module receipt
records the actual results and exact source/compiler fingerprints.
