# Commit context menu (rank 986)

Pinned source: `crates/git_ui/src/commit_context_menu.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (GPL-3.0-or-later).

All three production functions and their captured callbacks execute in V. `Ui2Menu` retains the focus handle, header and ordered entries. It preserves disabled/no-tag, single-tag and fixed-width multiple-tag branches; optional ref copying; tag creation; GitPanel-only graph navigation; the Custom Commands section; and the muted trailing Learn More icon when no tasks resolve.

`git_task_context` upgrades the weak repository, preserves native filename UTF-8 failure, and fills the SHA, short SHA, repository path/name and optional ref variables. The command tag is the existing task inventory's `git-command`. Task lookup requires context, a live workspace and an available inventory. Activation keeps the source's weak-reference checks and error handling: create-tag update failures are logged, scheduled-task update failures are ignored, and clipboard/navigation actions invoke the typed host.

The `Host` adapter provides native Git Oid formatting, repository/workspace identities, task resolution, clipboard, documentation URLs and ui2 event dispatch. Weak handles carry identity and generation; the host must validate both. `Ui2Menu` is a rendering contract for ui2, not a Rust ui/GPUI import. A host renders the tree and calls activate with the selected index/submenu index.

Owned menu labels, tags, tasks and callback snapshots use V ownership. Read methods borrow; independent task copies are explicit clones. Tests cover every tag branch, ref/task variables, weak expiry, docs fallback and graph dispatch. All three source comments are retained. Validation is recorded in `docs/top1000_tail20_commitcontextmenu_validation.json`.
