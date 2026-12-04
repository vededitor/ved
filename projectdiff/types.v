// SPDX-License-Identifier: GPL-3.0-or-later
module projectdiff

pub enum Action {
	// Shows the diff against the configured diff base: working changes
	// relative to HEAD, or all branch changes relative to the default
	// branch, following the `git.diff_base` setting.
	diff
	// Shows working changes relative to HEAD.
	diff_head
	// Toggles the git diff base between HEAD and the default branch.
	toggle_diff_base
	// Adds files to the git staging area.
	add
	// Opens a new agent thread with the branch diff for review.
	review_diff
	// Compare with a specific branch
	compare_with_branch
	// Shows the diff between the working directory and your default
	// branch (typically main or master).
	deploy_branch_diff
	view_uncommitted_changes
	view_unstaged_changes
	view_staged_changes
	go_to_previous_hunk
	go_to_hunk
	toggle_staged
	stage_and_next
	unstage_and_next
	stage_all
	unstage_all
	commit
	send_review_to_agent
}

pub const branch_diff_action_name = 'git::DiffBranch'
pub const branch_diff_deprecated_alias = 'git::BranchDiff'

pub enum DiffBaseSetting {
	head
	default_branch
}

pub enum DiffBaseKind {
	head
	index
	staged
	merge
}

pub struct DiffBase implements IClone {
pub:
	kind DiffBaseKind
	base_ref string
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path string
}

pub struct GitStatusEntry implements IClone {
pub:
	path ProjectPath
	// The native GitStatusEntry payload belongs to the git-panel adapter.
	payload []u8
}

pub enum HunkSecondaryStatus {
	has_secondary_hunk
	secondary_hunk_addition_pending
	overlaps_with_secondary_hunk
	no_secondary_hunk
	secondary_hunk_removal_pending
}

pub struct ButtonStates {
pub:
	stage bool
	unstage bool
	prev_next bool
	selection bool
	stage_all bool
	unstage_all bool
}

pub struct DiffSnapshot implements IClone {
pub:
	has_hunks bool
	selection bool
	// Returned by Editor::diff_hunks_in_ranges for DiffMultibuffer::selected_ranges.
	selected_hunks []HunkSecondaryStatus
	additions u32
	deletions u32
	review_count u64
	multibuffer_empty bool
	dirty bool
	conflict bool
}

pub struct PanelState {
pub:
	present bool
	can_stage_all bool
	can_unstage_all bool
}

pub enum EditorEventKind {
	selections_changed
	other
}

pub struct EditorEvent implements IClone {
pub:
	kind EditorEventKind
	local bool
	payload []u8
}

pub struct ItemEvent implements IClone {
pub:
	name string
	payload []u8
}

pub struct ProjectItem {
pub:
	entity_id u64
	owner NativeHandle
}

pub struct SaveOptions implements IClone {
pub:
	// The external Workspace::SaveOptions is retained without interpreting it here.
	payload []u8
}

pub enum DiffOperationKind {
	autoscroll
	move_to_entry
	move_to_project_path
	move_to_beginning
	deactivated
	set_nav_history
	added_to_workspace
}

pub struct DiffOperation {
pub:
	kind DiffOperationKind
	entries []GitStatusEntry
	paths []ProjectPath
	owners []NativeHandle
}

pub enum SubscriptionKind {
	editor_event
	observation
}

pub struct CreateDiffSpec {
pub:
	branch_diff NativeHandle
	project NativeHandle
	workspace NativeHandle
	addon_workspace WeakHandle
	read_write bool = true
	empty_message string = 'No uncommitted changes'
	default_diff_hunk_renderer bool = true
	rhs_read_only bool
}

pub struct Task implements Owned {
pub:
	ready bool
	// Pending tasks retain their external cancellation/completion resource.
	native []NativeHandle
}

pub struct ProjectDiff implements Owned {
pub:
	identity NativeHandle
	project NativeHandle
	workspace WeakHandle
	diff NativeHandle
	event_subscription NativeHandle
	observation NativeHandle
}

pub struct WorkspaceState implements Owned {
pub:
	identity NativeHandle
	project NativeHandle
pub mut:
	items []ProjectDiff
	registered_actions []Action
	serializable_registered bool
}

pub struct ProjectDiffToolbar implements Owned {
pub:
	workspace WeakHandle
pub mut:
	project_diff []WeakHandle
}

pub enum ToolbarItemLocation {
	hidden
	primary_right
}

pub struct Button implements IClone {
pub:
	id string
	label string
	icon string
	icon_small bool
	icon_muted bool
	disabled bool
	tooltip string
	action Action
	width_rems f64
	focus []NativeHandle
}

pub enum ToolbarElementKind {
	diff_stat
	divider
	button
}

pub struct ToolbarElement implements IClone {
pub:
	id string
	kind ToolbarElementKind
	button Button
	additions u32
	deletions u32
	margin_left_rem f64
	group int
}

pub struct ToolbarRender {
pub:
	visible bool
	focus []NativeHandle
	elements []ToolbarElement
	margin_y_rem f64 = -0.25
	padding_y_rem f64 = 0.25
	gap_rem f64 = 0.375
	flex_wrap bool = true
	justify_between bool = true
}

pub struct ItemRender {
pub:
	full_size bool = true
	child NativeHandle
}

pub enum ActAsType {
	project_diff
	editor
	splittable_editor
	diff_buffer_list
	other
}

// The host returns a coherent immutable diff-base snapshot. The native owner
// keeps its entity alive; get() borrows the snapshot with a checked lifetime.
pub struct DiffBaseLease implements Owned {
	owner NativeHandle
	value DiffBase
}

pub fn (lease &'a DiffBaseLease) get['a]() &'a DiffBase {
	return &lease.value
}
