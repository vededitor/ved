// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comment corpus for crates/editor/src/runnables.rs.
// Logic comments are also retained beside their translated V behavior.
module editorrunnables

// Rust source line 136:
// We need the column at which the task context evaluation should take place (when we're spawning it via gutter).

// Rust source line 138:
// Values of all named captures, including those starting with '_'

// Rust source line 140:
// Full range of the tagged region. We use it to determine which `extra_variables` to grab for context resolution in e.g. a modal.

// Rust source line 358:
// Try to find a closest, enclosing node using tree-sitter that has a task

// Rust source line 361:
// Or find the task that's closest in row-distance.

// Rust source line 629:
// Ascend to the smallest ancestor that contains the range and has a task.

// Rust source line 635:
// Check if this node contains our offset

// Rust source line 637:
// If it contains offset, check for task

// Rust source line 814:
// Strongest source wins; if we have worktree tag binding, prefer that to

// Rust source line 815:
// global and language bindings;

// Rust source line 816:
// if we have a global binding, prefer that to language binding.
