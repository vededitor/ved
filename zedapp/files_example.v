// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// Kept harmless: create_worktree hooks run automatically. Preserve the exact
// example, including the legacy hook alias guard in the calling continuation.
pub const worktree_setup_task_example = '  {\n    // Runs automatically after Zed creates a new git worktree.\n    // \$ZED_WORKTREE_ROOT is the new worktree\'s root directory, and\n    // \$ZED_MAIN_GIT_WORKTREE is the original repository\'s working directory.\n    "label": "Set up new worktree",\n    "command": "echo \\"Setting up \$ZED_WORKTREE_ROOT — edit this command\\"",\n    "cwd": "\$ZED_WORKTREE_ROOT",\n    "hooks": ["create_worktree"]\n  }'
