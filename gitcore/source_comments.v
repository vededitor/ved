// SPDX-License-Identifier: GPL-3.0-or-later
module gitcore

// Preserved production comments from the pinned Rust source.
// per-hunk
/// Toggles the staged state of the hunk or status entry at cursor.
/// Stage status entries between an anchor entry and the cursor.
/// Stages the current hunk and moves to the next one.
/// Unstages the current hunk and moves to the next one.
/// Restores the selected hunks to their original state.
/// Restores the selected hunks to their original state and moves to the
/// next one.
// per-file
/// Shows git blame information for the current file.
/// Shows the git history for the selected file, folder, or project.
/// Opens a permalink for the selected file on its Git hosting provider.
/// Copies a permalink for the selected file on its Git hosting provider.
/// Opens the selected file in the editor without a diff view.
/// Stages the current file.
/// Unstages the current file.
// per-section
/// Stages every entry in the section containing the selected entry.
/// Unstages every entry in the section containing the selected entry.
// repo-wide
/// Stages all changes in the repository.
/// Unstages all changes in the repository.
/// Stashes all changes in the repository, including untracked files.
/// Stashes tracked changes in the repository, leaving untracked files in place.
/// Stashes staged changes in the repository, leaving unstaged changes in place.
/// Pops the most recent stash.
/// Apply the most recent stash.
/// Restores all tracked files to their last committed state.
/// Moves all untracked files to trash.
/// Undoes the last commit, keeping changes in the working directory.
/// Pushes commits to the remote repository.
/// Pushes commits to a specific remote branch.
/// Force pushes commits to the remote repository.
/// Pulls changes from the remote repository.
/// Pulls changes from the remote repository with rebase.
/// Fetches changes from the remote repository.
/// Fetches changes from a specific remote.
/// Creates a new commit with staged changes.
/// Runs the next commit with `git commit --no-verify`.
/// Amends the last commit with staged changes.
/// Enable the --signoff option.
/// Cancels the current git operation.
/// Expands the commit message editor.
/// Toggles whether the commit message editor fills all the available
/// vertical space within the git panel.
/// Toggles whether the commit message editor is shown in the git panel.
/// Generates a commit message using AI.
/// Initializes a new git repository.
/// Opens all modified files in the editor.
/// Opens the current file in a solo diff view.
/// Clones a repository.
/// Adds a file to .gitignore.
/// Adds a file to the repository's .git/info/exclude.
/// Copies the current branch name to the clipboard.
/// Creates a tag at HEAD.
/// Renames a git branch.
/// The branch to rename.
///
/// Default: the current branch.
/// Trim. Then replace ` `  with `-`.
/// Restores a file to its last committed state, discarding local changes.
/// The length of a Git short SHA.
/// Returns this [`Oid`] as a short SHA.
