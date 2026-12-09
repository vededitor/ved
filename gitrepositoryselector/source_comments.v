// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments from crates/git_ui/src/repository_selector.rs.
// Rust documentation code is retained as provenance; equivalent V examples are exercised by the module tests.
module gitrepositoryselector

// Source line 80
// //pub(crate) fn filtered_repository_entries(

// Source line 81
// //    git_store: &GitStore,

// Source line 82
// //    cx: &App,

// Source line 83
// //) -> Vec<Entity<Repository>> {

// Source line 84
// //    let repositories = git_store

// Source line 85
// //        .repositories()

// Source line 86
// //        .values()

// Source line 87
// //        .sorted_by_key(|repo| {

// Source line 88
// //            let repo = repo.read(cx);

// Source line 89
// //            (

// Source line 90
// //                repo.dot_git_abs_path.clone(),

// Source line 91
// //                repo.worktree_abs_path.clone(),

// Source line 92
// //            )

// Source line 93
// //        })

// Source line 94
// //        .collect::<Vec<&Entity<Repository>>>();

// Source line 95
// //

// Source line 96
// //    repositories

// Source line 97
// //        .chunk_by(|a, b| a.read(cx).dot_git_abs_path == b.read(cx).dot_git_abs_path)

// Source line 98
// //        .flat_map(|chunk| {

// Source line 99
// //            let has_non_single_file_worktree = chunk

// Source line 100
// //                .iter()

// Source line 101
// //                .any(|repo| !repo.read(cx).is_from_single_file_worktree);

// Source line 102
// //            chunk.iter().filter(move |repo| {

// Source line 103
// //                // Remove any entry that comes from a single file worktree and represents a repository that is also represented by a non-single-file worktree.

// Source line 104
// //                !repo.read(cx).is_from_single_file_worktree || !has_non_single_file_worktree

// Source line 105
// //            })

// Source line 106
// //        })

// Source line 107
// //        .map(|&repo| repo.clone())

// Source line 108
// //        .collect()

// Source line 109
// //}

