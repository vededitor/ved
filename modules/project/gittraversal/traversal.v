// SPDX-License-Identifier: GPL-3.0-or-later
module gittraversal

import modules.project.worktree
import modules.project.gitstore

// Walks the worktree entries and their associated git statuses.
// The translated worktree traversal returns owned entry snapshots rather than
// borrowed sum-tree items. Repository snapshots stay borrowed for its lifetime.
pub struct GitTraversal['a] {
 repositories &'a []gitstore.RepositorySnapshot
mut:
 traversal worktree.Traversal
 current_summary ?gitstore.GitSummary
 repo_index int = -1
 status_cursor int
}

pub fn new['a](repositories &'a []gitstore.RepositorySnapshot, traversal worktree.Traversal) GitTraversal['a] {
 mut value := GitTraversal['a]{repositories: repositories, traversal: traversal}
 value.synchronize_statuses(true)
 return value
}

struct RepoLocation {
 index int
 path string
}

// Nested repositories can interrupt a sorted range of paths. Select the
// deepest matching repository ancestor, not a lexical prefix of a sibling.
fn (g &GitTraversal['a]) repo_root_for_path['a](path string) ?RepoLocation {
 mut selected := -1
 mut root_length := -1
 mut relative := ''
 for i in 0 .. g.repositories.len {
  repository := &g.repositories[i]
  if repo_path := repository.abs_path_to_repo_path(path.clone()) {
   if repository.work_directory_abs_path.len > root_length {
    selected = i
    root_length = repository.work_directory_abs_path.len
    relative = repo_path
   }
  }
 }
 if selected == -1 { return none }
 return RepoLocation{index: selected, path: relative}
}

fn (mut g GitTraversal['a]) synchronize_statuses['a](reset bool) {
 g.current_summary = none
 entry := g.traversal.entry() or { return }
 snapshot := g.traversal.snapshot()
 absolute := snapshot.absolutize(entry.path.clone())
 location := g.repo_root_for_path(absolute) or {
  g.repo_index = -1
  return
 }
 // Update our state if we changed repositories or moved backwards.
 if reset || g.repo_index != location.index {
  g.repo_index = location.index
  g.status_cursor = 0
 }
 repository := &g.repositories[location.index]
 mut cursor := g.status_cursor
 for cursor < repository.statuses_by_path.len &&
  worktree.compare_paths(repository.statuses_by_path[cursor].repo_path, location.path) < 0 {
  cursor++
 }
 if entry.is_dir() {
  // A directory uses a temporary cursor and summarizes its descendants.
  mut summary := gitstore.GitSummary{}
  for cursor < repository.statuses_by_path.len {
   status := &repository.statuses_by_path[cursor]
   if !worktree.path_starts_with(status.repo_path, location.path) { break }
   summary.add(status.status.summary())
   cursor++
  }
  g.current_summary = summary
 } else if entry.is_file() {
  // For a file entry, park the cursor on the corresponding status.
  g.status_cursor = cursor
  g.current_summary = if cursor < repository.statuses_by_path.len && repository.statuses_by_path[cursor].repo_path == location.path {
   repository.statuses_by_path[cursor].status.summary()
  } else {
   gitstore.GitSummary{}
  }
 }
}

pub struct GitEntry implements IClone {
pub:
 entry worktree.Entry
 git_summary gitstore.GitSummary
}

pub fn (g &GitTraversal['a]) entry['a]() ?GitEntry {
 entry := g.traversal.entry() or { return none }
 return GitEntry{entry: entry, git_summary: g.current_summary or { gitstore.GitSummary{} }}
}
pub fn (mut g GitTraversal['a]) advance['a]() bool {
 found := g.traversal.advance_by(1)
 g.synchronize_statuses(false)
 return found
}
pub fn (mut g GitTraversal['a]) advance_to_sibling['a]() bool {
 found := g.traversal.advance_to_sibling()
 g.synchronize_statuses(false)
 return found
}
pub fn (mut g GitTraversal['a]) back_to_parent['a]() bool {
 found := g.traversal.back_to_parent()
 g.synchronize_statuses(true)
 return found
}
pub fn (g &GitTraversal['a]) start_offset['a]() int { return g.traversal.start_offset() }
pub fn (g &GitTraversal['a]) end_offset['a]() int { return g.traversal.end_offset() }
pub fn (mut g GitTraversal['a]) next['a]() ?GitEntry {
 item := g.entry() or { return none }
 g.advance()
 return item
}

pub struct ChildEntriesGitIter['a] {
 parent_path string
mut:
 traversal GitTraversal['a]
}
pub fn children['a](repositories &'a []gitstore.RepositorySnapshot, snapshot &worktree.Snapshot, parent_path string) ChildEntriesGitIter['a] {
 mut traversal := new(repositories, snapshot.traverse_from_path(true, true, true, parent_path.clone()))
 traversal.advance()
 return ChildEntriesGitIter['a]{parent_path: parent_path, traversal: traversal}
}
pub fn (mut g ChildEntriesGitIter['a]) next['a]() ?GitEntry {
 item := g.traversal.entry() or { return none }
 if !worktree.path_starts_with(item.entry.path, g.parent_path) { return none }
 g.traversal.advance_to_sibling()
 return item
}
