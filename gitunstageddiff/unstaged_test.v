module gitunstageddiff

import sync.arc

struct Backend {]
	mut:
	created int
	repo ?u64
	activated int
	added int
	moved_path string
	staged int
	next bool
	restored []Hunk
	focused u64
	actions []ActionKind
	staged_all bool
	base string
	read_only bool = true
	saved bool
	should_fail bool
	reloaded bool
}
fn (mut b Backend) create_diff(_ u64, _ u64, base string, _ string, empty_text string) DiffIdentity { b.created++; b.base = base; assert empty_text == 'No unstaged changes'; return DiffIdentity{id: u64(b.created) editor: 20 rhs_editor: 21 branch_diff: 22 focus: 23} }
fn (mut b Backend) configure_editor(_ u64, read_only bool, _ u64) { b.read_only = read_only }
fn (mut b Backend) subscribe_diff(id u64) Subscription { return Subscription{id: id} }
fn (mut b Backend) repo_id(_ u64) ?u64 { return b.repo }
fn (mut b Backend) set_repo(_ u64, id u64) { b.repo = id }
fn (mut b Backend) move_to_entry(_ u64, entry GitStatusEntry) { b.moved_path = entry.path }
fn (mut b Backend) activate_item(_ u64) { b.activated++ }
fn (mut b Backend) add_item(_ u64) { b.added++ }
fn (mut b Backend) stage_selected(_ u64, stage bool, move_next bool) { assert stage; b.staged++; b.next = move_next }
fn (mut b Backend) restore_selected(_ u64, move_next bool) { b.next = move_next }
fn (mut b Backend) stage_hunks(_ u64, ranges []Range) { b.staged += ranges.len }
fn (mut b Backend) restore_hunks(_ u64, hunks []Hunk) { b.restored = hunks }
fn (mut b Backend) deactivate(_ u64) {}
fn (mut b Backend) navigate(_ u64, data Navigation) bool { return data.data != '' }
fn (mut b Backend) project_items(_ u64) []ProjectItem { return [ProjectItem{id: 1 path: 'file'}] }
fn (mut b Backend) active_project_path(_ u64) ?string { return 'file' }
fn (mut b Backend) set_nav_history(_ u64, _ []string) {}
fn (mut b Backend) is_dirty(_ u64) bool { return true }
fn (mut b Backend) has_conflict(_ u64) bool { return false }
fn (mut b Backend) save(_ u64, _ SaveOptions, _ u64) ! { if b.should_fail { return error('save failed') }; b.saved = true }
fn (mut b Backend) reload(_ u64, _ u64) ! { b.reloaded = true }
fn (mut b Backend) added_to_workspace(_ u64, _ u64) {}
fn (mut b Backend) focus(handle u64) { b.focused = handle }
fn (mut b Backend) defer_action(action ActionKind) { b.actions << action }
fn (mut b Backend) stage_all(_ u64) { b.staged_all = true }
fn (mut b Backend) telemetry(_ string, _ string) {}

fn test_deploy_reuses_item_and_switches_intended_repository() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{id: 1})
	project := arc.new(ProjectIdentity{id: 2})
	view := deploy_at(none, u64(5), GitStatusEntry{path: 'src/file'}, project.clone(), &workspace, mut backend)
	assert backend.created == 1 && backend.added == 1
	assert (backend.repo or { u64(0) }) == u64(5) && backend.moved_path == 'src/file'
	assert backend.base == 'index' && !backend.read_only
	other := deploy_at(&view, u64(6), none, project.clone(), &workspace, mut backend)
	assert backend.activated == 1 && backend.created == 1 && (backend.repo or { u64(0) }) == u64(6)
	assert arc.ptr_eq(&view, &other)
}

fn test_hunk_controls_and_restore_do_not_restore_created_files() {
	mut backend := Backend{}
	controls := render_hunk_controls(4, true, Range{3, 9}, false, 20, true)
	assert controls.stage_range == Range{3, 3}
	assert controls.restore_range == Range{3, 9} && controls.stage_alpha == f32(0.66)
	assert !render_hunk_controls(4, false, Range{}, true, 20, false).visible
	assert !render_hunk_as_staged()
	workspace := arc.new(WorkspaceIdentity{id: 1})
	view := arc.new(new_unstaged(arc.new(ProjectIdentity{id: 2}), &workspace, mut backend))
	mut toolbar := new_toolbar(&workspace)
	assert toolbar.set_active_pane_item(&view) == .primary_right
	snapshot := Snapshot{hunks: [Hunk{created_file: true}, Hunk{range: Range{2, 5}}]}
	toolbar.restore_all(&snapshot, mut backend)
	assert backend.restored.len == 1 && !backend.restored[0].created_file
}

fn test_toolbar_selection_controls_stage_next_and_keeps_created_hunks_unrestorable() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{id: 1})
	view := arc.new(new_unstaged(arc.new(ProjectIdentity{id: 2}), &workspace, mut backend))
	mut toolbar := new_toolbar(&workspace)
	_ = toolbar.set_active_pane_item(&view)
	snapshot := Snapshot{hunks: [Hunk{created_file: true}]
	selected_hunks: [Hunk{created_file: true}]
	can_stage_all: true additions: 3}
	model := toolbar.render(&snapshot)
	assert model.visible && model.show_diff_stat
	assert !model.buttons[2].disabled && model.buttons[2].move_to_next
	assert model.buttons[3].disabled && model.buttons[5].disabled
	toolbar.activate(&model.buttons[2], &snapshot, mut backend)
	assert backend.staged == 1 && backend.next
	toolbar.dispatch_action(.previous_hunk, mut backend)
	assert backend.focused == 23 && backend.actions == [ActionKind.previous_hunk]
}

fn test_type_views_save_reload_and_metadata_delegate() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{id: 1})
	project := arc.new(ProjectIdentity{id: 2})
	view := new_unstaged(project.clone(), &workspace, mut backend)
	assert view.focus_handle() == 23 && view.can_save() && view.can_split()
	assert view.is_dirty(mut backend) && !view.has_conflict(mut backend)
	alias := view.act_as_type(.editor, 99, none) or { panic('missing editor') }
	assert alias.id == 21
	assert view.act_as_type(.unsupported, 99, none) == none
	view.save(SaveOptions{}, &project, mut backend) or { panic(err) }
	view.reload(&project, mut backend) or { panic(err) }
	assert backend.saved && backend.reloaded
	assert view.tab_content_text() == 'Unstaged Changes'
	assert serialized_item_kind() == 'UnstagedDiff' && !view.should_serialize(0)
}

fn expired_view(mut backend Backend) UnstagedDiff {
	workspace := arc.new(WorkspaceIdentity{id: 1})
	return new_unstaged(arc.new(ProjectIdentity{id: 2}), &workspace, mut backend)
}

fn test_weak_workspace_expiry_prevents_split_and_stage_all() {
	mut backend := Backend{}
	view := expired_view(mut backend)
	assert view.workspace.upgrade() == none
	assert view.clone_on_split(mut backend) == none
	assert !view.button_states(&Snapshot{can_stage_all: true}).stage_all
	weak := view.workspace.clone()
	mut failed := false
	_ := deserialize(arc.new(ProjectIdentity{id: 3}), &weak, mut backend) or { failed = true; UnstagedDiff{diff: arc.new(DiffIdentity{}) project: arc.new(ProjectIdentity{}) workspace: weak.clone() subscription: Subscription{}} }
	assert failed
}

fn test_toolbar_is_weak_and_empty_when_item_closes() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{id: 1})
	mut toolbar := new_toolbar(&workspace)
	attach_temporary(mut toolbar, &workspace, mut backend)
	assert toolbar.unstaged_diff() == none
	assert !toolbar.render(&Snapshot{}).visible
	assert toolbar.set_active_pane_item(none) == .hidden
}

fn attach_temporary(mut toolbar UnstagedDiffToolbar, workspace &arc.Arc[WorkspaceIdentity], mut backend Backend) {
	view := arc.new(new_unstaged(arc.new(ProjectIdentity{id: 2}), workspace, mut backend))
	assert toolbar.set_active_pane_item(&view) == .primary_right
}

fn test_self_type_alias_keeps_the_item_alive() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{id: 1})
	view := arc.new(new_unstaged(arc.new(ProjectIdentity{id: 2}), &workspace, mut backend))
	alias := view.get().act_as_type(.unstaged_diff, 99, &view) or { panic('missing self view') }
	assert alias.self_owner != none && alias.id == 99
	assert view.strong_count() == 2
}

fn test_button_state_inspection_does_not_retain_workspace() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{id: 1})
	view := new_unstaged(arc.new(ProjectIdentity{id: 2}), &workspace, mut backend)
	assert workspace.strong_count() == 1
	assert view.button_states(&Snapshot{can_stage_all: true}).stage_all
	assert workspace.strong_count() == 1
}

fn test_toolbar_operations_release_temporary_strong_owners() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{id: 1})
	mut toolbar := new_toolbar(&workspace)
	exercise_toolbar(mut toolbar, &workspace, mut backend)
	assert toolbar.unstaged_diff() == none
	assert workspace.strong_count() == 1
}
fn exercise_toolbar(mut toolbar UnstagedDiffToolbar, workspace &arc.Arc[WorkspaceIdentity], mut backend Backend) {
	view := arc.new(new_unstaged(arc.new(ProjectIdentity{id: 2}), workspace, mut backend))
	_ = toolbar.set_active_pane_item(&view)
	_ = toolbar.render(&Snapshot{})
	toolbar.dispatch_action(.next_hunk, mut backend)
	toolbar.stage_selected_unstaged_hunks(false, mut backend)
	toolbar.restore_selected_unstaged_hunks(false, mut backend)
	toolbar.stage_all(mut backend)
	toolbar.restore_all(&Snapshot{}, mut backend)
	assert view.strong_count() == 1
}
