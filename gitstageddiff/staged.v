module gitstageddiff

import sync.arc

pub struct Range {
pub:
	start int
	end   int
}

pub struct Hunk {
pub:
	range        Range
	created_file bool
	pending      bool
}

pub struct GitStatusEntry {
pub:
	path string
}

pub struct ProjectIdentity {
pub:
	id u64
}

pub struct WorkspaceIdentity {
pub:
	id u64
}

pub struct DiffIdentity {
pub:
	id          u64
	editor      u64
	rhs_editor  u64
	branch_diff u64
	focus       u64
}

pub struct Snapshot {
pub:
	hunks             []Hunk
	selected_hunks    []Hunk
	selected_ranges   []Range
	selection         bool
	can_unstage_all   bool
	additions         int
	deletions         int
	multibuffer_empty bool
}

pub struct Navigation {
pub:
	data string
}

pub struct SaveOptions {
pub:
	format bool
}

pub struct ProjectItem {
pub:
	id   u64
	path string
}

pub enum ActAsType {
	staged_diff
	diff_multibuffer
	editor
	splittable_editor
	diff_buffer_list
	unsupported
}

pub enum ActionKind {
	previous_hunk
	next_hunk
	unstage
	unstage_all
	commit
}

pub enum ToolbarLocation {
	hidden
	primary_right
}

pub interface DiffBackend {
mut:
	create_diff(project_id u64, workspace_id u64, base string, capability string, empty_text string) DiffIdentity
	configure_editor(diff_id u64, read_only bool, workspace_id u64)
	subscribe_diff(diff_id u64) Subscription
	repo_id(diff_id u64) ?u64
	set_repo(diff_id u64, repo_id u64)
	move_to_entry(diff_id u64, entry GitStatusEntry)
	activate_item(diff_id u64)
	add_item(diff_id u64)
	stage_selected(diff_id u64, stage bool, move_to_next bool)
	stage_hunks(diff_id u64, stage bool, ranges []Range)
	deactivate(diff_id u64)
	navigate(diff_id u64, data Navigation) bool
	project_items(diff_id u64) []ProjectItem
	active_project_path(diff_id u64) ?string
	set_nav_history(diff_id u64, history []string)
	is_dirty(diff_id u64) bool
	has_conflict(diff_id u64) bool
	reload(diff_id u64, project_id u64) !
	added_to_workspace(diff_id u64, workspace_id u64)
	focus(handle u64)
	defer_action(action ActionKind)
	unstage_all(workspace_id u64)
	telemetry(event string, source string)
}

// Owning hook replaces a captured callback so the subscription cannot outlive
// the resources needed to detach it from the native event source.
pub interface ReleaseHook {
	release(id u64)
}

pub struct Subscription implements Drop {
pub mut:
	id   u64
	hook ?ReleaseHook
}

fn (mut subscription Subscription) drop() {
	id := subscription.id
	subscription.id = 0
	if subscription.hook != none && id != 0 { subscription.hook.release(id) }
	subscription.hook = none
}

pub struct HunkControls {
pub:
	visible     bool
	row         u32
	line_height f32
	alpha       f32 = 1
	range       Range
	style       string
}

pub fn render_hunk_controls(row u32, pending bool, hunk_range Range, _ bool, line_height f32, show_buttons bool) HunkControls {
	if !show_buttons { return HunkControls{} }
	return HunkControls{ visible: true, row: row, line_height: line_height, alpha: if pending {
		f32(0.66)
	} else {
		f32(1)
	}, range: Range{hunk_range.start, hunk_range.start}, style: 'row mr-1 gap-1 px-0.5 pb-1 border-x border-b border-variant rounded-bottom-lg editor-background block-mouse-except-scroll shadow-md Unstage-Hunk' }
}

pub fn unstage_control(controls &HunkControls, diff_id u64, mut backend DiffBackend) {
	if controls.visible { backend.stage_hunks(diff_id, false, [controls.range]) }
}

pub struct StagedDiff {
pub:
	diff         arc.Arc[DiffIdentity]
	project      arc.Arc[ProjectIdentity]
	workspace    arc.Weak[WorkspaceIdentity]
	subscription Subscription
}

pub fn register() string { return serialized_item_kind() }

pub fn deploy_at(existing ?&arc.Arc[StagedDiff], intended_repo ?u64, entry ?GitStatusEntry, project arc.Arc[ProjectIdentity], workspace &arc.Arc[WorkspaceIdentity], mut backend DiffBackend) arc.Arc[StagedDiff] {
	backend.telemetry('Git Staged Diff Opened', if entry != none { 'Git Panel' } else { 'Action' })
	if previous := existing {
		view := previous.clone()
		backend.activate_item(view.get().diff.get().id)
		finish_deployment(&view, intended_repo, entry, mut backend)
		return view
	}
	view := arc.new(new_staged(project, workspace, mut backend))
	backend.add_item(view.get().diff.get().id)
	finish_deployment(&view, intended_repo, entry, mut backend)
	return view
}

fn finish_deployment(view &arc.Arc[StagedDiff], intended_repo ?u64, entry ?GitStatusEntry, mut backend DiffBackend) {
	if intended := intended_repo {
		current := backend.repo_id(view.get().diff.get().id) or { u64(0) }
		if current != intended { backend.set_repo(view.get().diff.get().id, intended) }
	}
	if selected := entry {
		view.get().move_to_entry(GitStatusEntry{ path: selected.path.clone() }, mut backend)
	}
}

pub fn (view &StagedDiff) move_to_entry(entry GitStatusEntry, mut backend DiffBackend) {
	backend.move_to_entry(view.diff.get().id, entry)
}

pub fn new_staged(project arc.Arc[ProjectIdentity], workspace &arc.Arc[WorkspaceIdentity], mut backend DiffBackend) StagedDiff {
	diff := arc.new(backend.create_diff(project.get().id, workspace.get().id, 'staged', 'read_only', 'No staged changes'))
	backend.configure_editor(diff.get().id, true, workspace.get().id)
	subscription := backend.subscribe_diff(diff.get().id)
	return from_diff(diff, project, workspace, subscription)
}

pub fn from_diff(diff arc.Arc[DiffIdentity], project arc.Arc[ProjectIdentity], workspace &arc.Arc[WorkspaceIdentity], subscription Subscription) StagedDiff {
	return StagedDiff{ diff: diff, project: project, workspace: workspace.downgrade(), subscription: subscription }
}

pub struct ButtonStates {
pub:
	unstage     bool
	prev_next   bool
	selection   bool
	unstage_all bool
}

pub fn (view &StagedDiff) button_states(snapshot &Snapshot) ButtonStates {
	return calculate_button_states(view, snapshot)
}

fn calculate_button_states(view &StagedDiff, snapshot &Snapshot) ButtonStates {
	return ButtonStates{ unstage: snapshot.selected_hunks.len > 0, prev_next: snapshot.hunks.len > 0, selection: snapshot.selection, unstage_all: workspace_is_alive(&view.workspace) && snapshot.can_unstage_all }
}

fn workspace_is_alive(weak &arc.Weak[WorkspaceIdentity]) bool {
	workspace := weak.upgrade() or { return false }
	return workspace.strong_count() > 0
}

pub fn (view &StagedDiff) unstage_selected_staged_hunks(move_to_next bool, mut backend DiffBackend) {
	backend.stage_selected(view.diff.get().id, false, move_to_next)
}

pub fn (view &StagedDiff) focus_handle() u64 { return view.diff.get().focus }

pub fn (view &StagedDiff) tab_icon() ?string { return 'GitBranch:Muted' }

pub fn to_item_events(event int, editor_conversion fn (int) []int, emit fn (int)) {
	for converted in editor_conversion(event) { emit(converted) }
}

pub fn (view &StagedDiff) deactivated(mut backend DiffBackend) {
	backend.deactivate(view.diff.get().id)
}

pub fn (view &StagedDiff) navigate(data Navigation, mut backend DiffBackend) bool {
	return backend.navigate(view.diff.get().id, data)
}

pub fn (view &StagedDiff) tab_tooltip_text() ?string { return 'Staged Changes' }

pub fn (view &StagedDiff) tab_content_text() string { return 'Staged Changes' }

pub fn (view &StagedDiff) telemetry_event_text() ?string { return 'Git Staged Diff Opened' }

pub fn (view &StagedDiff) as_searchable() ?u64 { return view.diff.get().editor }

pub fn (view &StagedDiff) for_each_project_item(mut backend DiffBackend, f fn (u64, &ProjectItem)) {
	for item in backend.project_items(view.diff.get().id) { f(item.id, &item) }
}

pub fn (view &StagedDiff) active_project_path(mut backend DiffBackend) ?string {
	return backend.active_project_path(view.diff.get().id)
}

pub fn (view &StagedDiff) set_nav_history(history []string, mut backend DiffBackend) {
	backend.set_nav_history(view.diff.get().id, history)
}

pub fn (view &StagedDiff) can_split() bool { return true }

pub fn (view &StagedDiff) clone_on_split(mut backend DiffBackend) ?StagedDiff {
	return clone_staged_on_split(view, mut backend)
}

fn clone_staged_on_split(view &StagedDiff, mut backend DiffBackend) ?StagedDiff {
	workspace := view.workspace.upgrade() or { return none }
	return new_staged(view.project.clone(), &workspace, mut backend)
}

pub fn (view &StagedDiff) is_dirty(mut backend DiffBackend) bool {
	return backend.is_dirty(view.diff.get().id)
}

pub fn (view &StagedDiff) has_conflict(mut backend DiffBackend) bool {
	return backend.has_conflict(view.diff.get().id)
}

pub fn (view &StagedDiff) can_save() bool { return false }

// Saving a read-only staged diff is a successful no-op, matching Rust.
pub fn (view &StagedDiff) save() ! {}

pub fn (view &StagedDiff) save_as() ! { panic('unreachable: StagedDiff.save_as is not supported') }

pub fn (view &StagedDiff) reload(project &arc.Arc[ProjectIdentity], mut backend DiffBackend) ! {
	backend.reload(view.diff.get().id, project.get().id)!
}

pub struct EntityView {
pub:
	owner      arc.Arc[DiffIdentity]
	self_owner ?arc.Arc[StagedDiff]
	id         u64
	kind       ActAsType
}

pub fn (view &StagedDiff) act_as_type(kind ActAsType, self_id u64, self_handle ?&arc.Arc[StagedDiff]) ?EntityView {
	if kind == .staged_diff {
		handle := self_handle or { return none }
		return EntityView{ owner: view.diff.clone(), self_owner: handle.clone(), id: self_id, kind: kind }
	}
	identity := view.diff.get()
	id := match kind {
		.staged_diff { self_id }
		.diff_multibuffer { identity.id }
		.editor { identity.rhs_editor }
		.splittable_editor { identity.editor }
		.diff_buffer_list { identity.branch_diff }
		.unsupported { return none }
	}
	return EntityView{ owner: view.diff.clone(), id: id, kind: kind }
}

pub fn (view &StagedDiff) added_to_workspace(workspace &arc.Arc[WorkspaceIdentity], mut backend DiffBackend) {
	backend.added_to_workspace(view.diff.get().id, workspace.get().id)
}

pub fn serialized_item_kind() string { return 'StagedDiff' }

pub fn cleanup() ! {}

pub fn deserialize(project arc.Arc[ProjectIdentity], workspace &arc.Weak[WorkspaceIdentity], mut backend DiffBackend) !StagedDiff {
	strong := workspace.upgrade() or { return error('workspace gone') }
	return new_staged(project, &strong, mut backend)
}

pub fn (view &StagedDiff) serialize() ?bool { return true }

pub fn (view &StagedDiff) should_serialize(_ int) bool { return false }

pub fn (view &StagedDiff) render() arc.Arc[DiffIdentity] { return view.diff.clone() }

pub struct StagedDiffToolbar {
pub:
	workspace arc.Weak[WorkspaceIdentity]
pub mut:
	staged ?arc.Weak[StagedDiff]
}

pub fn new_toolbar(workspace &arc.Arc[WorkspaceIdentity]) StagedDiffToolbar {
	return StagedDiffToolbar{ workspace: workspace.downgrade() }
}

pub fn (toolbar &StagedDiffToolbar) staged_diff() ?arc.Arc[StagedDiff] {
	return upgrade_toolbar_view(toolbar)
}

fn upgrade_toolbar_view(toolbar &StagedDiffToolbar) ?arc.Arc[StagedDiff] {
	weak := toolbar.staged or { return none }
	return weak.upgrade()
}

pub fn (toolbar &StagedDiffToolbar) dispatch_action(action ActionKind, mut backend DiffBackend) {
	dispatch_toolbar_action(toolbar, action, mut backend)
}

fn dispatch_toolbar_action(toolbar &StagedDiffToolbar, action ActionKind, mut backend DiffBackend) {
	if view := toolbar.staged_diff() { backend.focus(view.get().focus_handle()) }
	backend.defer_action(action)
}

pub fn (toolbar &StagedDiffToolbar) unstage_selected_staged_hunks(move_to_next bool, mut backend DiffBackend) {
	unstage_toolbar_selection(toolbar, move_to_next, mut backend)
}

fn unstage_toolbar_selection(toolbar &StagedDiffToolbar, move_to_next bool, mut backend DiffBackend) {
	if view := toolbar.staged_diff() {
		view.get().unstage_selected_staged_hunks(move_to_next, mut backend)
	}
}

pub fn (toolbar &StagedDiffToolbar) unstage_all(mut backend DiffBackend) {
	unstage_toolbar_all(toolbar, mut backend)
}

fn unstage_toolbar_all(toolbar &StagedDiffToolbar, mut backend DiffBackend) {
	if workspace := toolbar.workspace.upgrade() { backend.unstage_all(workspace.get().id) }
}

pub fn (mut toolbar StagedDiffToolbar) set_active_pane_item(view ?&arc.Arc[StagedDiff]) ToolbarLocation {
	if active := view {
		toolbar.staged = active.downgrade()
		return .primary_right
	}
	toolbar.staged = none
	return .hidden
}

pub fn (mut toolbar StagedDiffToolbar) pane_focus_update(_ bool) {}

pub struct ToolbarButton {
pub:
	id           string
	label        string
	icon         string
	disabled     bool
	tooltip      string
	width        int
	action       ActionKind
	move_to_next bool
}

pub struct ToolbarView {
pub:
	visible        bool
	show_diff_stat bool
	additions      int
	deletions      int
	style          string
	buttons        []ToolbarButton
}

pub fn (toolbar &StagedDiffToolbar) render(snapshot &Snapshot) ToolbarView {
	return render_toolbar(toolbar, snapshot)
}

fn render_toolbar(toolbar &StagedDiffToolbar, snapshot &Snapshot) ToolbarView {
	view := toolbar.staged_diff() or { return ToolbarView{} }
	states := view.get().button_states(snapshot)
	// n.b. the only reason these arrows are here is because we don't
	// support "undo" for staging so we need a way to go back.
	return ToolbarView{
		visible:        true
		show_diff_stat: !snapshot.multibuffer_empty
		additions:      snapshot.additions
		deletions:      snapshot.deletions
		style:          'row my-minus-1 py-1 gap-1.5 wrap justify-between vertical-dividers'
		buttons:        [
			ToolbarButton{ id: 'up', icon: 'ArrowUp', disabled: !states.prev_next, tooltip: 'Go to Previous Hunk', action: .previous_hunk },
			ToolbarButton{ id: 'down', icon: 'ArrowDown', disabled: !states.prev_next, tooltip: 'Go to Next Hunk', action: .next_hunk },
			ToolbarButton{ id: 'unstage', label: 'Unstage', disabled: !states.unstage, tooltip: if states.selection {
				'Unstage Selected Hunks'
			} else {
				'Unstage and Go to Next Hunk'
			}, action: .unstage, move_to_next: !states.selection },
			ToolbarButton{ id: 'unstage-all', label: 'Unstage All', disabled: !states.unstage_all, tooltip: 'Unstage All Changes', width: 80, action: .unstage_all },
			ToolbarButton{ id: 'commit', label: 'Commit', tooltip: 'Commit', action: .commit },
		]
	}
}

pub fn (toolbar &StagedDiffToolbar) activate(button &ToolbarButton, mut backend DiffBackend) {
	if button.disabled { return }
	match button.action {
		.previous_hunk, .next_hunk, .commit { toolbar.dispatch_action(button.action, mut backend) }
		.unstage { toolbar.unstage_selected_staged_hunks(button.move_to_next, mut backend) }
		.unstage_all { toolbar.unstage_all(mut backend) }
	}
}
