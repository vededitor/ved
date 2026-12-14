// vtest vflags: -ownership
module diagnosticsitems

import sync.arc

fn release_subscription(_ u64) {}
struct TestBackend {
mut:
	value Summary
	entries []Entry
	notifications int
	active bool
	next_calls int
	deploy_calls int
	include_warnings bool
	observations int
}
fn (mut backend TestBackend) summary(_ u64) Summary { return backend.value }
fn (mut backend TestBackend) subscribe_project(id u64) Subscription { return Subscription{id: id, release: release_subscription} }
fn (mut backend TestBackend) observe_editor(id u64) Subscription { backend.observations++; return Subscription{id: id, release: release_subscription} }
fn (mut backend TestBackend) diagnostics_at_newest_cursor(_ u64) []Entry { return backend.entries.clone() }
fn (mut backend TestBackend) any_active_diagnostics(_ u64) bool { return backend.active }
fn (mut backend TestBackend) go_to_next_diagnostic(_ u64) { backend.next_calls++ }
fn (mut backend TestBackend) deploy_project_diagnostics(_ u64, warnings bool) { backend.deploy_calls++; if warnings { backend.include_warnings = true } }
fn (mut backend TestBackend) notify() { backend.notifications++ }

fn test_counts_render_and_warning_only_deploy() {
	workspace := arc.new(Workspace{id: 1})
	mut backend := TestBackend{}
	mut indicator := new_indicator(&workspace, mut backend)
	defer { indicator.drop() }
	clean := indicator.render(true, mut backend)
	assert clean.counters[0].icon == 'Check'
	assert clean.aria_label == 'Project diagnostics: no problems'
	assert indicator.render(false, mut backend).hidden
	backend.value = Summary{error_count: 1, warning_count: 2}
	indicator.project_event(.disk_finished, 0, mut backend)
	rendered := indicator.render(true, mut backend)
	assert rendered.aria_label == 'Project diagnostics: 1 error, 2 warnings'
	assert rendered.counters[0].icon == 'XCircle'
	assert rendered.counters[1].count == '2'
	indicator.click_project_diagnostics(mut backend)
	assert backend.deploy_calls == 1 && !backend.include_warnings
	backend.value = Summary{warning_count: 1}
	indicator.project_event(.server_removed, 0, mut backend)
	indicator.click_project_diagnostics(mut backend)
	assert backend.include_warnings
	mut settings := Settings{}
	hide := indicator.hide_setting() or { panic('missing hide action') }
	hide.apply(mut settings)
	assert (settings.diagnostics_button or { true }) == false
}

fn test_summary_updates_are_delayed_and_replaced() {
	workspace := arc.new(Workspace{id: 1})
	mut backend := TestBackend{}
	mut indicator := new_indicator(&workspace, mut backend)
	defer { indicator.drop() }
	indicator.project_event(.disk_started, 0, mut backend)
	assert backend.notifications == 1
	backend.value = Summary{error_count: 3}
	indicator.project_event(.diagnostics_updated, 10, mut backend)
	indicator.project_event(.diagnostics_updated, 25, mut backend)
	indicator.advance(40, mut backend)
	assert indicator.summary().error_count == 0
	backend.value = Summary{error_count: 4}
	indicator.advance(55, mut backend)
	assert indicator.summary().error_count == 4
	assert backend.notifications == 2
	indicator.project_event(.other, 60, mut backend)
	assert backend.notifications == 2
}

fn test_diagnostic_severity_then_span_then_first_tie_and_debounce() {
	workspace := arc.new(Workspace{id: 1})
	editor := arc.new(Editor{id: 2})
	mut backend := TestBackend{entries: [
		Entry{start: 1, end: 1, diagnostic: Diagnostic{severity: .error, message: 'empty'}},
		Entry{start: 0, end: 2, diagnostic: Diagnostic{severity: .warning, message: 'warning'}},
		Entry{start: 0, end: 8, diagnostic: Diagnostic{severity: .error, message: 'wide'}},
		Entry{start: 2, end: 4, diagnostic: Diagnostic{severity: .error, message: 'narrow\nsecond line'}},
		Entry{start: 2, end: 4, diagnostic: Diagnostic{severity: .error, message: 'tie'}},
	]}
	mut indicator := new_indicator(&workspace, mut backend)
	defer { indicator.drop() }
	indicator.set_active_pane_item(editor.clone(), 0, mut backend)
	assert indicator.current() == none
	indicator.advance(49, mut backend)
	assert indicator.current() == none
	indicator.advance(50, mut backend)
	current := indicator.current() or { panic('no diagnostic') }
	assert current.message == 'narrow\nsecond line'
	view := indicator.render(true, mut backend)
	status := view.status or { panic('no status') }
	assert status.message == 'narrow' && status.tooltip == 'Expand Diagnostics'
	backend.active = true
	active := indicator.render(true, mut backend)
	active_status := active.status or { panic('no status') }
	assert active_status.tooltip == 'Next Diagnostic'
	indicator.go_to_next_diagnostic(mut backend)
	assert backend.next_calls == 1
	backend.entries = [Entry{start: 1, end: 3, diagnostic: Diagnostic{message: 'replacement'}}]
	indicator.update(&editor, 60, mut backend)
	backend.entries = [Entry{start: 1, end: 3, diagnostic: Diagnostic{message: 'latest'}}]
	indicator.update(&editor, 80, mut backend)
	indicator.advance(110, mut backend)
	old := indicator.current() or { panic('no diagnostic') }
	assert old.message == 'narrow\nsecond line'
	indicator.advance(130, mut backend)
	latest := indicator.current() or { panic('no diagnostic') }
	assert latest.message == 'latest'
}

fn test_weak_entities_do_not_keep_views_alive() {
	mut workspace := arc.new(Workspace{id: 1})
	mut editor := arc.new(Editor{id: 2})
	mut backend := TestBackend{active: true}
	mut indicator := new_indicator(&workspace, mut backend)
	defer { indicator.drop() }
	indicator.set_active_pane_item(editor.clone(), 0, mut backend)
	assert indicator.any_active_diagnostics(mut backend)
	editor.drop()
	assert !indicator.any_active_diagnostics(mut backend)
	indicator.go_to_next_diagnostic(mut backend)
	assert backend.next_calls == 0
	workspace.drop()
	indicator.click_project_diagnostics(mut backend)
	assert backend.deploy_calls == 0
	indicator.set_active_pane_item(none, 10, mut backend)
	assert indicator.current() == none
}
