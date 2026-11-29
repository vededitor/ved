// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Files are keyed by both section and path, because partially staged files have
// two independently selectable rows. Directory marks cover their descendants.
pub struct RowMark implements IClone {
pub:
	key       TreeKey
	directory bool
}

// A live shift-range gesture. Recomputing base + current range allows reversing
// direction to shrink the selection instead of accumulating stale marks.
pub struct MarkRangeGesture implements IClone {
pub:
	anchor_ix        int
	base_files       map[string]bool
	base_directories map[string]bool
}

pub struct MarkedDirectoryCoverage {
pub mut:
	covering_depth ?int
}

// An arena replaces Rust's recursively owned BTreeMap. Child indices never own
// their parent, and each file snapshot has exactly one owning node.
pub struct TreeNode implements IClone {
pub mut:
	name     string
	path     ?string
	children []int
	files    []GitStatusEntry
}

pub struct TreeArena implements IClone {
pub mut:
	nodes []TreeNode
}

pub struct VisibleTreeEntry implements IClone {
pub mut:
	entry   GitListEntry
	visible bool
}

pub struct SectionEntries implements IClone {
pub:
	section Section
	entries []GitStatusEntry
}

pub struct SelectedChange implements IClone {
pub:
	path    string
	section ?Section
}

pub struct CoAuthor implements IClone {
pub:
	name  string
	email string
}

pub struct DraggedSelection implements IClone {
pub:
	active_selection  SelectedEntry
	marked_selections []SelectedEntry
}

pub struct SelectedEntry {
pub:
	worktree_id u64
	entry_id    u64
}

// Owns the captures of one reopen_commit_buffer task. Buffer attachment must
// happen before applying even an already-completed template response.
pub struct CommitBufferLoadState implements IClone {
pub mut:
	repo_id          u64
	buffer_task      u64
	template_task    u64
	buffer_ready     bool
	template_ready   bool
	template_applied bool
	template         ?GitCommitTemplate
	failure          ?string
}
