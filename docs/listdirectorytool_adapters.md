# Directory-listing translation

This module translates all six production functions of rank 343, `crates/agent/src/tools/list_directory_tool.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Inline Rust tests are excluded. The original GPL-3.0-or-later comments remain in `source_comments.v`; the function map records each source location.

The project owner is an actual `sync.arc.Arc[ProjectServices]`. A task consumes its Arc, input receiver and uniquely owned event-stream token. Callbacks borrow their arguments; returned snapshots, paths and strings own their storage. A caller may execute `spawn run(...)` with an asynchronous host receiver. The `recv` and service callbacks are the explicit boundaries for GPUI scheduling, project snapshots, filesystem access and authorization.

The production implementation preserves root shortcut filtering, the global-skills fast path and sorting, worktree iterator order, four ordered exclusion/privacy checks, directory validation, symlink authorization before listing, and child filtering. It repeats snapshot and settings retrieval after authorization, as the source does.

## Required host adapters

Connect the fields of `ProjectServices` to the existing project, filesystem and settings modules. `Entry.display` must be the worktree-root-joined path rendered using the worktree path style; `Entry.parent` is its immediate parent. `resolve_project_path` must implement the sibling module's canonicalization and symlink-escape checks. The authorization callback must await the user's decision. Missing effectful callbacks return errors. The optional global-skill resolver defaults to no match.

`markdown_inline_code` additionally adapts Zed's Apache-2.0 inline-code formatter, including Unicode whitespace and backtick fencing. Its upstream attribution is retained beside the implementation; see `LICENSES/Apache-2.0.txt`.

## Validation

Run with the latest unmodified upstream compiler:

```sh
v -ownership -enable-globals -no-parallel -cc gcc -gc none -no-skip-unused -shared listdirectorytool
v -ownership -enable-globals -no-parallel -cc gcc -gc none test listdirectorytool
```

The behavior suite covers root and global-skill branches, sorting versus snapshot order, filtering, symlink denial, input failure, empty formatting, markdown titles and missing adapter errors. Ownership fixtures reject reuse after consuming an input and positively verify shared Arc identity and immutable borrowing. All production declarations, 5 behavior test functions, the negative ownership fixture and the positive control passed with unmodified V 0.5.2 d2f35cf, source revision `d2f35cf92381fa807eb2fb89546d975ba4397d34`. Source/function/comment audit also passed.
