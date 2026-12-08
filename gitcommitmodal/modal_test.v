module gitcommitmodal

import sync.arc

struct RecordingBackend {]
	mut:
	modal_open bool
	amend_pending bool
	loaded_message bool
	loaded_committer bool
	opened bool
	restored bool
	restored_index ?int
	restored_open bool
	commit_result bool
	amend_result bool
	commits int
	font int
	skip_hooks bool
	signoff bool
	generated bool
}
fn (mut b RecordingBackend) set_modal_open(open bool) { b.modal_open = open }
fn (mut b RecordingBackend) set_amend_pending(enabled bool) { b.amend_pending = enabled }
fn (mut b RecordingBackend) load_last_commit_message() { b.loaded_message = true }
fn (mut b RecordingBackend) load_local_committer() { b.loaded_committer = true }
fn (mut b RecordingBackend) open_git_panel() { b.opened = true }
fn (mut b RecordingBackend) toggle_modal() {}
fn (mut b RecordingBackend) toggle_amend_pending() { b.amend_pending = !b.amend_pending }
fn (mut b RecordingBackend) restore_dock(_ u64, index ?int, open bool) ! { b.restored = true; b.restored_index = index; b.restored_open = open }
fn (mut b RecordingBackend) commit(_ u64) bool { b.commits++; return b.commit_result }
fn (mut b RecordingBackend) amend(_ u64) bool { return b.amend_result }
fn (mut b RecordingBackend) commit_changes(_ CommitOptions) { b.commits++ }
fn (mut b RecordingBackend) toggle_signoff() { b.signoff = !b.signoff }
fn (mut b RecordingBackend) toggle_skip_hooks() { b.skip_hooks = !b.skip_hooks }
fn (mut b RecordingBackend) change_font_size(direction int) { b.font += direction }
fn (mut b RecordingBackend) generate_commit_message() { b.generated = true }

fn make_modal(dock &arc.Arc[DockIdentity], snapshot &PanelSnapshot, mut backend RecordingBackend) CommitModal {
	return new_modal(arc.new(PanelIdentity{id: 1}), RestoreDock{dock: dock.downgrade() is_open: false active_index: 2}, snapshot, 7, f32(8), mut backend)
}

fn test_properties_width_fallback_padding_and_border_radius() {
	assert new_properties(50, none).modal_width == 460
	properties := new_properties(50, f32(8))
	assert properties.modal_width == 410
	assert properties.editor_border_radius() == 9.5
}

fn test_force_modes_respect_existing_commit_and_restore_dock() {
	mut backend := RecordingBackend{}
	assert !toggle(false, ForceMode.amend, &PanelSnapshot{has_previous_commit: true}, mut backend)
	assert !backend.modal_open
	assert toggle(true, ForceMode.amend, &PanelSnapshot{has_previous_commit: true}, mut backend)
	assert backend.amend_pending && backend.loaded_message && backend.loaded_committer
	assert toggle(true, ForceMode.commit, &PanelSnapshot{amend_pending: true}, mut backend)
	assert !backend.amend_pending
	dock := arc.new(DockIdentity{id: 3})
	mut modal := make_modal(&dock, &PanelSnapshot{}, mut backend)
	assert modal.on_before_dismiss(mut backend)
	assert backend.restored && (backend.restored_index or { -1 }) == 2 && !backend.restored_open
	assert dock.strong_count() == 1
	assert !backend.modal_open
}

fn test_focus_out_and_cancel_amend_preserve_modal_until_second_cancel() {
	mut backend := RecordingBackend{}
	dock := arc.new(DockIdentity{id: 3})
	mut modal := make_modal(&dock, &PanelSnapshot{}, mut backend)
	modal.branch_focused = true
	modal.on_focus_out()
	assert !modal.dismissed
	modal.toggle_branch_selector()
	assert modal.focus_requested
	modal.dismiss(true, mut backend)
	assert !modal.dismissed
	modal.dismiss(false, mut backend)
	assert modal.dismissed
}

fn test_commit_failure_keeps_modal_and_success_emits_correct_event() {
	mut backend := RecordingBackend{}
	dock := arc.new(DockIdentity{id: 3})
	mut modal := make_modal(&dock, &PanelSnapshot{}, mut backend)
	modal.on_commit(true, mut backend)
	assert !modal.dismissed && modal.telemetry.len == 0
	backend.commit_result = true
	modal.on_commit(true, mut backend)
	assert modal.dismissed && modal.telemetry[0] == 'Git Amended:Git Modal'
}

fn test_placeholder_and_title_warning_and_commit_options() {
	mut backend := RecordingBackend{}
	dock := arc.new(DockIdentity{id: 3})
	snapshot := PanelSnapshot{suggested_message: 'Suggested'.to_owned() amend_pending: true signoff_enabled: true skip_hooks_enabled: true has_previous_commit: true can_commit: true}
	mut modal := make_modal(&dock, &snapshot, mut backend)
	assert modal.placeholder == 'Suggested'
	modal.commit_message = 'too long\nbody'
	view := modal.render(20, 3, false, &snapshot, 'Escape')
	assert view.children[0].children.len == 3
	assert view.children[0].children[1].text.contains('3-character limit')
	menu := modal.render_git_commit_menu('menu', true, &snapshot)
	assert menu.disabled && menu.children.len == 3
	footer := modal.render_footer(&snapshot, none)
	assert footer.children[1].children[0].children[0].tooltip.contains('git commit --amend --signoff --no-verify')
}

fn test_ai_dispatch_disabled_and_weak_dock_does_not_keep_it_alive() {
	mut backend := RecordingBackend{}
	mut modal := expired_dock_modal(mut backend)
	assert modal.restore_dock.dock.upgrade() == none
	assert modal.on_before_dismiss(mut backend)
	assert !backend.restored
	modal.dispatch(.generate_message, &PanelSnapshot{}, true, mut backend)
	assert !backend.generated
	modal.dispatch(.generate_message, &PanelSnapshot{}, false, mut backend)
	assert backend.generated
}

fn expired_dock_modal(mut backend RecordingBackend) CommitModal {
	dock := arc.new(DockIdentity{id: 8})
	return make_modal(&dock, &PanelSnapshot{}, mut backend)
}

fn test_menu_amend_and_button_commit_differ_from_keyboard_actions() {
	mut backend := RecordingBackend{}
	dock := arc.new(DockIdentity{id: 3})
	mut modal := make_modal(&dock, &PanelSnapshot{}, mut backend)
	menu := modal.render_git_commit_menu('menu', false, &PanelSnapshot{has_previous_commit: true})
	assert menu.children[0].action == .toggle_amend
	modal.dispatch(menu.children[0].action, &PanelSnapshot{}, false, mut backend)
	assert backend.amend_pending && !modal.dismissed
	assert backend.commits == 0
	modal.dispatch(.click_commit, &PanelSnapshot{}, false, mut backend)
	assert backend.commits == 1 && modal.dismissed
	assert modal.telemetry[0] == 'Git Committed:Git Modal'
}
