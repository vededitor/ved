module projectterminals

// Original production comments from the pinned Rust source.

// Rust source line 110
// Prepare a task for resolving the environment

// Rust source line 114
// Scope the toolchain lookup to the worktree the terminal is being

// Rust source line 115
// spawned in. Previously this iterated the active editor's worktree

// Rust source line 116
// and then every visible worktree, so a Python toolchain persisted

// Rust source line 117
// for worktree A would leak into a terminal opened in worktree B and

// Rust source line 118
// inject (e.g.) `conda activate base` into a shell that has no

// Rust source line 119
// business with conda.

// Rust source line 293
/// Creates a local terminal even if the project is remote.

// Rust source line 294
/// In remote projects: opens in Zed's launch directory (bypasses SSH).

// Rust source line 295
/// In local projects: opens in the project directory (same as regular terminals).

// Rust source line 301
// Remote project: don't use remote paths, let shell use Zed's cwd

// Rust source line 304
// Local project: use project directory like normal terminals

// Rust source line 310
/// Internal method for creating terminal shells.

// Rust source line 311
/// If force_local is true, creates a local terminal even if the project has a remote client.

// Rust source line 312
/// This allows "breaking out" to a local shell in remote projects.

// Rust source line 335
// See create_terminal_task: scope the toolchain lookup to the

// Rust source line 336
// worktree the terminal is opened in, not the active editor's

// Rust source line 337
// worktree or other visible worktrees.

// Rust source line 381
// Prepare a task for resolving the environment

// Rust source line 495
// We cannot clone the task's terminal, as it will effectively re-spawn the task, which might not be desirable.

// Rust source line 496
// For now, create a new shell instead.

// Rust source line 697
// todo: this breaks for remotes to windows

// Rust source line 720
// The /C argument is already a cmd command string from prepare_task_for_spawn.

// Rust source line 721
// Quoting it again for venv activation makes cmd see the quotes as literals.
