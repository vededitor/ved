// vtest vflags: -ownership
module gitstageddiff

import sync.arc

struct Backend {
mut:
	created     int
	repo        ?u64
	activated   int
	added       int
	moved_path  string
	staged      int
	next        bool
	restored    []Hunk
	focused     u64
	actions     []ActionKind
	staged_all  bool
	base        string
	read_only   bool = true
	saved       bool
	should_fail bool
	reloaded    bool
}

fn (mut b Backend) create_diff(_ u64, _ u64, base string, _ string, empty_text string) DiffIdentity {
	b.created++
	b.base = base
	assert empty_text == 'No staged changes'
	return DiffIdentity{ id: u64(b.created), editor: 20, rhs_editor: 21, branch_diff: 22, focus: 23 }
}

fn (mut b Backend) configure_editor(_ u64, read_only bool, _ u64) { b.read_only = read_only }

fn (mut b Backend) subscribe_diff(id u64) Subscription { return Subscription{ id: id } }

fn (mut b Backend) repo_id(_ u64) ?u64 { return b.repo }

fn (mut b Backend) set_repo(_ u64, id u64) { b.repo = id }

fn (mut b Backend) move_to_entry(_ u64, entry GitStatusEntry) { b.moved_path = entry.path }

fn (mut b Backend) activate_item(_ u64) { b.activated++ }

fn (mut b Backend) add_item(_ u64) { b.added++ }

fn (mut b Backend) stage_selected(_ u64, stage bool, move_next bool) {
	assert !stage
	b.staged++
	b.next = move_next
}

fn (mut b Backend) restore_selected(_ u64, move_next bool) { b.next = move_next }

fn (mut b Backend) stage_hunks(_ u64, stage bool, ranges []Range) {
	assert !stage
	b.staged += ranges.len
}

fn (mut b Backend) restore_hunks(_ u64, hunks []Hunk) { b.restored = hunks }

fn (mut b Backend) deactivate(_ u64) {}

fn (mut b Backend) navigate(_ u64, data Navigation) bool { return data.data != '' }

fn (mut b Backend) project_items(_ u64) []ProjectItem {
	return [ProjectItem{ id: 1, path: 'file' }]
}

fn (mut b Backend) active_project_path(_ u64) ?string { return 'file' }

fn (mut b Backend) set_nav_history(_ u64, _ []string) {}

fn (mut b Backend) is_dirty(_ u64) bool { return true }

fn (mut b Backend) has_conflict(_ u64) bool { return false }

fn (mut b Backend) save(_ u64, _ SaveOptions, _ u64) ! {
	if b.should_fail { return error('save failed') }
	b.saved = true
}

fn (mut b Backend) reload(_ u64, _ u64) ! { b.reloaded = true }

fn (mut b Backend) added_to_workspace(_ u64, _ u64) {}

fn (mut b Backend) focus(handle u64) { b.focused = handle }

fn (mut b Backend) defer_action(action ActionKind) { b.actions << action }

fn (mut b Backend) unstage_all(_ u64) { b.staged_all = true }

fn (mut b Backend) telemetry(_ string, _ string) {}

fn test_reuses_item_switches_repo_and_configures_readonly() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{ id: 1 })
	project := arc.new(ProjectIdentity{ id: 2 })
	view := deploy_at(none, u64(5), GitStatusEntry{ path: 'src/file' }, project.clone(), &workspace, mut backend)
	assert backend.created == 1 && backend.added == 1 && backend.base == 'staged' && backend.read_only
	assert (backend.repo or { u64(0) }) == 5 && backend.moved_path == 'src/file'
	other := deploy_at(&view, u64(6), none, project.clone(), &workspace, mut backend)
	assert backend.activated == 1 && backend.created == 1 && (backend.repo or { u64(0) }) == 6
	assert arc.ptr_eq(&view, &other)
}

fn test_hunk_controls_collapse_range_and_unstage() {
	mut backend := Backend{}
	controls := render_hunk_controls(4, true, Range{3, 9}, false, 20, true)
	assert controls.range == Range{3, 3} && controls.alpha == f32(0.66)
	assert !render_hunk_controls(4, false, Range{}, true, 20, false).visible
	unstage_control(&controls, 1, mut backend)
	assert backend.staged == 1
}

fn test_toolbar_selection_unstage_next_and_commit() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{ id: 1 })
	view := arc.new(new_staged(arc.new(ProjectIdentity{ id: 2 }), &workspace, mut backend))
	mut toolbar := new_toolbar(&workspace)
	assert toolbar.set_active_pane_item(&view) == .primary_right
	snapshot := Snapshot{ hunks: [Hunk{}], selected_hunks: [Hunk{}], can_unstage_all: true, additions: 3 }
	model := toolbar.render(&snapshot)
	assert model.visible && model.show_diff_stat && model.buttons.len == 5
	assert !model.buttons[2].disabled && model.buttons[2].move_to_next
	toolbar.activate(&model.buttons[2], mut backend)
	assert backend.staged == 1 && backend.next
	toolbar.activate(&model.buttons[3], mut backend)
	assert backend.staged_all
	toolbar.activate(&model.buttons[4], mut backend)
	assert backend.focused == 23 && backend.actions == [ActionKind.commit]
	selection := Snapshot{ selection: true, selected_hunks: [Hunk{}] }
	selected := toolbar.render(&selection)
	assert !selected.buttons[2].move_to_next && selected.buttons[2].tooltip == 'Unstage Selected Hunks'
}

fn test_item_delegation_noop_save_and_owned_type_views() {
	mut backend := Backend{}
	workspace := arc.new(WorkspaceIdentity{ id: 1 })
	project := arc.new(ProjectIdentity{ id: 2 })
	view := arc.new(new_staged(project.clone(), &workspace, mut backend))
	assert !view.get().can_save() && view.get().can_split()
	view.get().save() or { panic(err) }
	view.get().reload(&project, mut backend) or { panic(err) }
	assert !backend.saved && backend.reloaded
	assert view.get().tab_content_text() == 'Staged Changes' && serialized_item_kind() == 'StagedDiff'
	editor := view.get().act_as_type(.editor, 99, none) or { panic('missing editor') }
	assert editor.id == 21
	alias := view.get().act_as_type(.staged_diff, 99, &view) or { panic('missing self') }
	assert alias.self_owner != none && view.strong_count() == 2
	assert view.get().act_as_type(.unsupported, 99, none) == none
	assert !view.get().should_serialize(1)
}

fn expired_view(mut backend Backend) StagedDiff {
	workspace := arc.new(WorkspaceIdentity{ id: 1 })
	return new_staged(arc.new(ProjectIdentity{ id: 2 }), &workspace, mut backend)
}

fn test_weak_workspace_and_toolbar_release() {
	mut backend := Backend{}
	view := expired_view(mut backend)
	assert view.workspace.upgrade() == none && view.clone_on_split(mut backend) == none
	assert !view.button_states(&Snapshot{ can_unstage_all: true }).unstage_all
	workspace := arc.new(WorkspaceIdentity{ id: 1 })
	mut toolbar := new_toolbar(&workspace)
	exercise_toolbar(mut toolbar, &workspace, mut backend)
	assert toolbar.staged_diff() == none && !toolbar.render(&Snapshot{}).visible
	assert workspace.strong_count() == 1
}

fn exercise_toolbar(mut toolbar StagedDiffToolbar, workspace &arc.Arc[WorkspaceIdentity], mut backend Backend) {
	view := arc.new(new_staged(arc.new(ProjectIdentity{ id: 2 }), workspace, mut backend))
	_ = toolbar.set_active_pane_item(&view)
	_ = toolbar.render(&Snapshot{})
	toolbar.dispatch_action(.next_hunk, mut backend)
	toolbar.unstage_selected_staged_hunks(false, mut backend)
	toolbar.unstage_all(mut backend)
	assert view.strong_count() == 1
}

struct ReleaseToken {}

struct CounterRelease implements Drop {
	counter  arc.Atomic[int]
	lifetime arc.Arc[ReleaseToken]
}

fn (hook &CounterRelease) release(_ u64) { hook.counter.add(1) }

fn (mut hook CounterRelease) drop() {
	hook.lifetime.drop()
	hook.counter.drop()
}

fn drop_subscription(counter arc.Atomic[int]) {
	subscription := Subscription{ id: 1, hook: CounterRelease{ counter: counter, lifetime: arc.new(ReleaseToken{}) } }
	assert subscription.id == 1
}

fn test_subscription_release_exactly_once() {
	counter := arc.new_atomic(0)
	drop_subscription(counter.clone())
	assert counter.load() == 1
}

fn scoped_subscription(counter &arc.Atomic[int]) arc.Weak[ReleaseToken] {
	lifetime := arc.new(ReleaseToken{})
	weak := lifetime.downgrade()
	subscription := Subscription{ id: 1, hook: CounterRelease{ counter: counter.clone(), lifetime: lifetime } }
	assert subscription.id == 1
	return weak
}

fn test_subscription_hook_storage_released_with_owner() {
	counter := arc.new_atomic(0)
	weak := scoped_subscription(&counter)
	assert counter.load() == 1
	assert weak.upgrade() == none
}
