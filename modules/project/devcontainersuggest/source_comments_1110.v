module devcontainersuggest

// Original source prose, retained for translation review (rank 1110).
// crates/recent_projects/src/dev_container_suggest.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L34: Returns the path used to remember the user's "Don't Show Again" choice for a
// L35: worktree's dev container suggestion. This is keyed on the repository's common
// L36: Git directory rather than the worktree's own path, so that dismissing the
// L37: suggestion in one git worktree also suppresses it in sibling worktrees of the
// L38: same repository. Falls back to the worktree path when it isn't part of a Git
// L39: repository.
// L52: The folder opened in Zed isn't necessarily the repo root; it may be
// L53: a subdirectory of it, e.g. opening `~/code/myrepo/backend` when the
// L54: repo lives at `~/code/myrepo`. So match any repo whose work directory
// L55: contains the folder. Nested repos can produce multiple matches, e.g.
// L56: opening `~/code/myrepo/vendor/lib` where `vendor/lib` is a submodule
// L57: matches both `myrepo` and the submodule; `max_by_key` then picks the
// L58: innermost match (the submodule), which the folder actually belongs to.
