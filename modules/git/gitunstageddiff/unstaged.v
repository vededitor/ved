module gitunstageddiff

import sync.arc

pub struct Range { pub: start int end int }
pub struct Hunk { pub: range Range created_file bool pending bool }
pub struct GitStatusEntry { pub: path string }
pub struct ProjectIdentity { pub: id u64 }
pub struct WorkspaceIdentity { pub: id u64 }
pub struct DiffIdentity {
pub:
	id u64
	editor u64
	rhs_editor u64
	branch_diff u64
	focus u64
}
pub struct Snapshot {
pub:
	hunks []Hunk
	selected_hunks []Hunk
	selected_ranges []Range
	selection bool
	can_stage_all bool
	additions int
	deletions int
	multibuffer_empty bool
}
pub struct Navigation { pub: data string }
pub struct SaveOptions { pub: format bool }
pub struct ProjectItem { pub: id u64 path string }
pub enum ActAsType { unstaged_diff diff_multibuffer editor splittable_editor diff_buffer_list unsupported }
pub enum ActionKind { previous_hunk next_hunk stage restore stage_all restore_all }
pub enum ToolbarLocation { hidden primary_right }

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
	restore_selected(diff_id u64, move_to_next bool)
	stage_hunks(diff_id u64, ranges []Range)
	restore_hunks(diff_id u64, hunks []Hunk)
	deactivate(diff_id u64)
	navigate(diff_id u64, data Navigation) bool
	project_items(diff_id u64) []ProjectItem
	active_project_path(diff_id u64) ?string
	set_nav_history(diff_id u64, history []string)
	is_dirty(diff_id u64) bool
	has_conflict(diff_id u64) bool
	save(diff_id u64, options SaveOptions, project_id u64) !
	reload(diff_id u64, project_id u64) !
	added_to_workspace(diff_id u64, workspace_id u64)
	focus(handle u64)
	defer_action(action ActionKind)
	stage_all(workspace_id u64)
	telemetry(event string, source string)
}

fn no_release(_ u64) {}
pub struct Subscription implements Drop {
pub:
	id u64
	release fn (u64) = no_release
}
fn (mut subscription Subscription) drop() { if subscription.id != 0 { subscription.release(subscription.id) } }

pub struct HunkControls {
pub:
	visible bool
	row u32
	line_height f32
	stage_alpha f32 = 1
	restore_disabled bool
	stage_range Range
	restore_range Range
	style string
}

pub fn render_hunk_controls(row u32, pending bool, hunk_range Range, is_created_file bool, line_height f32, show_buttons bool) HunkControls {
	if !show_buttons { return HunkControls{} }
	return HunkControls{visible: true row: row line_height: line_height stage_alpha: if pending { f32(0.66) } else { f32(1) } restore_disabled: is_created_file stage_range: Range{hunk_range.start, hunk_range.start} restore_range: hunk_range style: 'row mr-1 gap-1 px-0.5 pb-1 border-x border-b border-variant rounded-bottom-lg editor-background block-mouse-except-scroll shadow-md Stage-Hunk Restore-Hunk'}
}

pub fn render_hunk_as_staged() bool { return false }

pub fn stage_control(controls &HunkControls, diff_id u64, mut backend DiffBackend) {
	if controls.visible { backend.stage_hunks(diff_id, [controls.stage_range]) }
}

pub fn restore_control(controls &HunkControls, diff_id u64, matching_hunks []Hunk, mut backend DiffBackend) {
	if controls.visible && !controls.restore_disabled && matching_hunks.len > 0 { backend.restore_hunks(diff_id, matching_hunks) }
}

pub struct UnstagedDiff {
pub:
	diff arc.Arc[DiffIdentity]
	project arc.Arc[ProjectIdentity]
	workspace arc.Weak[WorkspaceIdentity]
	subscription Subscription
}

pub fn register() string { return serialized_item_kind() }

pub fn deploy_at(existing ?&arc.Arc[UnstagedDiff], intended_repo ?u64, entry ?GitStatusEntry, project arc.Arc[ProjectIdentity], workspace &arc.Arc[WorkspaceIdentity], mut backend DiffBackend) arc.Arc[UnstagedDiff] {
	backend.telemetry('Git Unstaged Diff Opened', if entry != none { 'Git Panel' } else { 'Action' })
	if previous := existing {
		view := previous.clone()
		backend.activate_item(view.get().diff.get().id)
		finish_deployment(&view, intended_repo, entry, mut backend)
		return view
	}
	view := arc.new(new_unstaged(project, workspace, mut backend))
	backend.add_item(view.get().diff.get().id)
	finish_deployment(&view, intended_repo, entry, mut backend)
	return view
}

fn finish_deployment(view &arc.Arc[UnstagedDiff], intended_repo ?u64, entry ?GitStatusEntry, mut backend DiffBackend) {
	if intended := intended_repo {
		current := backend.repo_id(view.get().diff.get().id) or { u64(0) }
		if current != intended { backend.set_repo(view.get().diff.get().id, intended) }
	}
	if selected := entry { view.get().move_to_entry(GitStatusEntry{path: selected.path.clone()}, mut backend) }
}

pub fn (view &UnstagedDiff) move_to_entry(entry GitStatusEntry, mut backend DiffBackend) { backend.move_to_entry(view.diff.get().id, entry) }

pub fn new_unstaged(project arc.Arc[ProjectIdentity], workspace &arc.Arc[WorkspaceIdentity], mut backend DiffBackend) UnstagedDiff {
	diff := arc.new(backend.create_diff(project.get().id, workspace.get().id, 'index', 'read_write', 'No unstaged changes'))
	backend.configure_editor(diff.get().id, false, workspace.get().id)
	subscription := backend.subscribe_diff(diff.get().id)
	return from_diff(diff, project, workspace, subscription)
}

pub fn from_diff(diff arc.Arc[DiffIdentity], project arc.Arc[ProjectIdentity], workspace &arc.Arc[WorkspaceIdentity], subscription Subscription) UnstagedDiff {
	return UnstagedDiff{diff: diff project: project workspace: workspace.downgrade() subscription: subscription}
}

pub struct ButtonStates {
pub:
	stage bool
	restore bool
	restore_all bool
	prev_next bool
	selection bool
	stage_all bool
}

pub fn (view &UnstagedDiff) button_states(snapshot &Snapshot) ButtonStates { return calculate_button_states(view, snapshot) }

fn calculate_button_states(view &UnstagedDiff, snapshot &Snapshot) ButtonStates {
	mut restore := false
	mut restore_all := false
	for hunk in snapshot.selected_hunks { if !hunk.created_file { restore = true; break } }
	for hunk in snapshot.hunks { if !hunk.created_file { restore_all = true; break } }
	workspace_alive := workspace_is_alive(&view.workspace)
	return ButtonStates{stage: snapshot.selected_hunks.len > 0 restore: restore restore_all: restore_all prev_next: snapshot.hunks.len > 0 selection: snapshot.selection stage_all: workspace_alive && snapshot.can_stage_all}
}

fn workspace_is_alive(weak &arc.Weak[WorkspaceIdentity]) bool {
	workspace := weak.upgrade() or { return false }
	return workspace.strong_count() > 0
}


pub fn (view &UnstagedDiff) stage_selected_unstaged_hunks(move_to_next bool, mut backend DiffBackend) { backend.stage_selected(view.diff.get().id, true, move_to_next) }
pub fn (view &UnstagedDiff) restore_selected_unstaged_hunks(move_to_next bool, mut backend DiffBackend) { backend.restore_selected(view.diff.get().id, move_to_next) }
pub fn (view &UnstagedDiff) focus_handle() u64 { return view.diff.get().focus }
pub fn (view &UnstagedDiff) tab_icon() ?string { return 'GitBranch:Muted' }
pub fn to_item_events(event int, editor_conversion fn (int) []int, emit fn (int)) { for converted in editor_conversion(event) { emit(converted) } }
pub fn (view &UnstagedDiff) deactivated(mut backend DiffBackend) { backend.deactivate(view.diff.get().id) }
pub fn (view &UnstagedDiff) navigate(data Navigation, mut backend DiffBackend) bool { return backend.navigate(view.diff.get().id, data) }
pub fn (view &UnstagedDiff) tab_tooltip_text() ?string { return 'Unstaged Changes' }
pub fn (view &UnstagedDiff) tab_content_text() string { return 'Unstaged Changes' }
pub fn (view &UnstagedDiff) telemetry_event_text() ?string { return 'Git Unstaged Diff Opened' }
pub fn (view &UnstagedDiff) as_searchable() ?u64 { return view.diff.get().editor }
pub fn (view &UnstagedDiff) for_each_project_item(mut backend DiffBackend, f fn (u64, &ProjectItem)) {
	for item in backend.project_items(view.diff.get().id) { f(item.id, &item) }
}
pub fn (view &UnstagedDiff) active_project_path(mut backend DiffBackend) ?string { return backend.active_project_path(view.diff.get().id) }
pub fn (view &UnstagedDiff) set_nav_history(history []string, mut backend DiffBackend) { backend.set_nav_history(view.diff.get().id, history) }
pub fn (view &UnstagedDiff) can_split() bool { return true }
pub fn (view &UnstagedDiff) clone_on_split(mut backend DiffBackend) ?UnstagedDiff { return clone_unstaged_on_split(view, mut backend) }

fn clone_unstaged_on_split(view &UnstagedDiff, mut backend DiffBackend) ?UnstagedDiff {
	workspace := view.workspace.upgrade() or { return none }
	return new_unstaged(view.project.clone(), &workspace, mut backend)
}

pub fn (view &UnstagedDiff) is_dirty(mut backend DiffBackend) bool { return backend.is_dirty(view.diff.get().id) }
pub fn (view &UnstagedDiff) has_conflict(mut backend DiffBackend) bool { return backend.has_conflict(view.diff.get().id) }
pub fn (view &UnstagedDiff) can_save() bool { return true }
pub fn (view &UnstagedDiff) save(options SaveOptions, project &arc.Arc[ProjectIdentity], mut backend DiffBackend) ! { backend.save(view.diff.get().id, options, project.get().id)! }
pub fn (view &UnstagedDiff) save_as() ! { panic('unreachable: UnstagedDiff.save_as is not supported') }
pub fn (view &UnstagedDiff) reload(project &arc.Arc[ProjectIdentity], mut backend DiffBackend) ! { backend.reload(view.diff.get().id, project.get().id)! }

pub struct EntityView {
pub:
	owner arc.Arc[DiffIdentity]
	self_owner ?arc.Arc[UnstagedDiff]
	id u64
	kind ActAsType
}

pub fn (view &UnstagedDiff) act_as_type(kind ActAsType, self_id u64, self_handle ?&arc.Arc[UnstagedDiff]) ?EntityView {
	if kind == .unstaged_diff {
		handle := self_handle or { return none }
		return EntityView{owner: view.diff.clone() self_owner: handle.clone() id: self_id kind: kind}
	}
	identity := view.diff.get()
	id := match kind {
		.unstaged_diff { self_id }
		.diff_multibuffer { identity.id }
		.editor { identity.rhs_editor }
		.splittable_editor { identity.editor }
		.diff_buffer_list { identity.branch_diff }
		.unsupported { return none }
	}
	return EntityView{owner: view.diff.clone() id: id kind: kind}
}
pub fn (view &UnstagedDiff) added_to_workspace(workspace &arc.Arc[WorkspaceIdentity], mut backend DiffBackend) { backend.added_to_workspace(view.diff.get().id, workspace.get().id) }
pub fn serialized_item_kind() string { return 'UnstagedDiff' }
pub fn cleanup() ! {}
pub fn deserialize(project arc.Arc[ProjectIdentity], workspace &arc.Weak[WorkspaceIdentity], mut backend DiffBackend) !UnstagedDiff {
	strong := workspace.upgrade() or { return error('workspace gone') }
	return new_unstaged(project, &strong, mut backend)
}
pub fn (view &UnstagedDiff) serialize() ?bool { return true }
pub fn (view &UnstagedDiff) should_serialize(_ int) bool { return false }
pub fn (view &UnstagedDiff) render() arc.Arc[DiffIdentity] { return view.diff.clone() }

pub struct UnstagedDiffToolbar {
pub:
	workspace arc.Weak[WorkspaceIdentity]
pub mut:
	unstaged ?arc.Weak[UnstagedDiff]
}

pub fn new_toolbar(workspace &arc.Arc[WorkspaceIdentity]) UnstagedDiffToolbar { return UnstagedDiffToolbar{workspace: workspace.downgrade()} }
pub fn (toolbar &UnstagedDiffToolbar) unstaged_diff() ?arc.Arc[UnstagedDiff] { return upgrade_toolbar_view(toolbar) }

fn upgrade_toolbar_view(toolbar &UnstagedDiffToolbar) ?arc.Arc[UnstagedDiff] {
	weak := toolbar.unstaged or { return none }
	return weak.upgrade()
}

pub fn (toolbar &UnstagedDiffToolbar) dispatch_action(action ActionKind, mut backend DiffBackend) { dispatch_toolbar_action(toolbar, action, mut backend) }

fn dispatch_toolbar_action(toolbar &UnstagedDiffToolbar, action ActionKind, mut backend DiffBackend) {
	if view := toolbar.unstaged_diff() { backend.focus(view.get().focus_handle()) }
	backend.defer_action(action)
}

pub fn (toolbar &UnstagedDiffToolbar) stage_selected_unstaged_hunks(move_to_next bool, mut backend DiffBackend) { stage_toolbar_selection(toolbar, move_to_next, mut backend) }

fn stage_toolbar_selection(toolbar &UnstagedDiffToolbar, move_to_next bool, mut backend DiffBackend) {
	if view := toolbar.unstaged_diff() { view.get().stage_selected_unstaged_hunks(move_to_next, mut backend) }
}

pub fn (toolbar &UnstagedDiffToolbar) restore_selected_unstaged_hunks(move_to_next bool, mut backend DiffBackend) { restore_toolbar_selection(toolbar, move_to_next, mut backend) }

fn restore_toolbar_selection(toolbar &UnstagedDiffToolbar, move_to_next bool, mut backend DiffBackend) {
	if view := toolbar.unstaged_diff() { view.get().restore_selected_unstaged_hunks(move_to_next, mut backend) }
}

pub fn (toolbar &UnstagedDiffToolbar) stage_all(mut backend DiffBackend) { stage_toolbar_all(toolbar, mut backend) }

fn stage_toolbar_all(toolbar &UnstagedDiffToolbar, mut backend DiffBackend) {
	if workspace := toolbar.workspace.upgrade() { backend.stage_all(workspace.get().id) }
}

pub fn (toolbar &UnstagedDiffToolbar) restore_all(snapshot &Snapshot, mut backend DiffBackend) { restore_toolbar_all(toolbar, snapshot, mut backend) }

fn restore_toolbar_all(toolbar &UnstagedDiffToolbar, snapshot &Snapshot, mut backend DiffBackend) {
	view := toolbar.unstaged_diff() or { return }
	mut hunks := []Hunk{}
	for hunk in snapshot.hunks { if !hunk.created_file { hunks << hunk } }
	if hunks.len > 0 { backend.restore_hunks(view.get().diff.get().id, hunks) }
}

pub fn (mut toolbar UnstagedDiffToolbar) set_active_pane_item(view ?&arc.Arc[UnstagedDiff]) ToolbarLocation {
	if active := view { toolbar.unstaged = active.downgrade(); return .primary_right }
	toolbar.unstaged = none
	return .hidden
}
pub fn (mut toolbar UnstagedDiffToolbar) pane_focus_update(_ bool) {}

pub struct ToolbarButton {
pub:
	id string
	label string
	icon string
	disabled bool
	tooltip string
	width int
	action ActionKind
	move_to_next bool
}
pub struct ToolbarView {
pub:
	visible bool
	show_diff_stat bool
	additions int
	deletions int
	style string
	buttons []ToolbarButton
}
pub fn (toolbar &UnstagedDiffToolbar) render(snapshot &Snapshot) ToolbarView { return render_toolbar(toolbar, snapshot) }

fn render_toolbar(toolbar &UnstagedDiffToolbar, snapshot &Snapshot) ToolbarView {
	view := toolbar.unstaged_diff() or { return ToolbarView{} }
	states := view.get().button_states(snapshot)
	// n.b. the only reason these arrows are here is because we don't
	// support "undo" for staging so we need a way to go back.
	return ToolbarView{visible: true show_diff_stat: !snapshot.multibuffer_empty additions: snapshot.additions deletions: snapshot.deletions style: 'row my-minus-1 py-1 gap-1.5 wrap justify-between vertical-dividers' buttons: [
		ToolbarButton{id: 'up' icon: 'ArrowUp' disabled: !states.prev_next tooltip: 'Go to Previous Hunk' action: .previous_hunk},
		ToolbarButton{id: 'down' icon: 'ArrowDown' disabled: !states.prev_next tooltip: 'Go to Next Hunk' action: .next_hunk},
		ToolbarButton{id: 'stage' label: 'Stage' disabled: !states.stage tooltip: if states.selection { 'Stage Selected Hunks' } else { 'Stage and Go to Next Hunk' } action: .stage move_to_next: !states.selection},
		ToolbarButton{id: 'restore' label: 'Restore' disabled: !states.restore tooltip: 'Restore Selected Hunks' action: .restore},
		ToolbarButton{id: 'stage-all' label: 'Stage All' disabled: !states.stage_all tooltip: 'Stage All Changes' width: 80 action: .stage_all},
		ToolbarButton{id: 'restore-all' label: 'Restore All' disabled: !states.restore_all tooltip: 'Restore All Changes' width: 80 action: .restore_all},
	]}
}


pub fn (toolbar &UnstagedDiffToolbar) activate(button &ToolbarButton, snapshot &Snapshot, mut backend DiffBackend) {
	if button.disabled { return }
	match button.action {
		.previous_hunk, .next_hunk { toolbar.dispatch_action(button.action, mut backend) }
		.stage { toolbar.stage_selected_unstaged_hunks(button.move_to_next, mut backend) }
		.restore { toolbar.restore_selected_unstaged_hunks(button.move_to_next, mut backend) }
		.stage_all { toolbar.stage_all(mut backend) }
		.restore_all { toolbar.restore_all(snapshot, mut backend) }
	}
}
