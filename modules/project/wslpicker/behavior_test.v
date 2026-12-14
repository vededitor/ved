// SPDX-License-Identifier: GPL-3.0-or-later
module wslpicker

import modules.project.recentprojects as projects

struct FakeRegistry {
mut:
	keys []string
	fail bool
	calls int
	errors []string
}

fn (mut r FakeRegistry) subkeys(path string) ![]string {
	assert path == r'Software\Microsoft\Windows\CurrentVersion\Lxss'
	r.calls++
	if r.fail { return error('failed to get lxss wsl key') }
	return r.keys.clone()
}

fn (mut r FakeRegistry) distribution_name(key &string) !projects.Text {
	if *key == 'broken' { return error('cannot open') }
	if *key == 'missing' { return projects.Text{} }
	return projects.Text{present: true, value: key.clone()}
}

fn (mut r FakeRegistry) log_error(message string) { r.errors << message }

fn test_retry_and_cache_empty_registry() {
	mut r := FakeRegistry{fail: true}
	mut d := new_delegate()
	empty := ''
	d.update_matches(&empty, mut r)
	assert r.errors == ['failed to get lxss wsl key']
	assert d.match_count() == 0
	r.fail = false
	d.update_matches(&empty, mut r)
	d.update_matches(&empty, mut r)
	assert r.calls == 2
	assert d.selected_index() == 0
	assert d.selected_distro() == none
	assert d.confirm(false) == none
	assert d.render_match(0, false) == none
}

fn test_display_order_score_ties_and_highlights() {
	mut r := FakeRegistry{keys: ['broken', 'Ubuntu-22', 'missing', 'Ubuntu', 'Ubuntu', 'Debian']}
	mut d := new_delegate()
	assert d.name() == 'WSL-distor-picker'
	assert d.placeholder_text() == 'Enter WSL distro name'
	empty := ''
	d.update_matches(&empty, mut r)
	assert r.errors == ['failed to open subkey for distro: cannot open']
	assert d.match_count() == 4
	assert d.selected_distro()? == 'Ubuntu-22'
	query := '  \tUbu'
	d.update_matches(&query, mut r)
	assert r.calls == 1
	assert d.match_count() == 3
	assert d.selected_index() == 1
	assert d.selected_distro()? == 'Ubuntu'
	row := d.render_match(0, false)?
	assert row.text == 'Ubuntu-22'
	assert row.positions == [0, 1, 2]
	assert row.inset && row.sparse && !row.selected && row.icon == .linux
	assert d.render_match(1, true)?.selected
	missing := 'zzz'
	d.update_matches(&missing, mut r)
	assert d.selected_index() == 0
	assert d.match_count() == 0
}

fn test_limit_before_display_sort() {
	mut r := FakeRegistry{}
	for i in 0 .. 110 { r.keys << 'Distro-${i}' }
	r.keys << 'Distro'
	mut d := new_delegate()
	query := 'Distro'
	d.update_matches(&query, mut r)
	assert d.match_count() == 100
	assert d.selected_index() == 99
	assert d.selected_distro()? == 'Distro'
	assert d.render_match(100, true) == none
}

struct FakeHost {
	projects_host projects.Host
mut:
	events []string
	operations []projects.Operation
}

fn (mut h FakeHost) embedded_uniform_picker() projects.PickerIdentity {
	return projects.PickerIdentity{picker: 23, focus: 42}
}

fn (mut h FakeHost) notify(picker u64) {
	assert picker == 23
	h.events << 'notify'
}

fn (mut h FakeHost) app_state() projects.Entity {
	h.events << 'capture'
	return projects.retain_entity(&h.projects_host, .app_state, 17) or { panic(err) }
}

fn (mut h FakeHost) dismiss() { h.events << 'dismiss' }

fn (mut h FakeHost) detach_open_remote(operation projects.Operation) {
	h.events << 'open'
	h.operations << operation
}

fn fake_host() FakeHost {
	return FakeHost{
		projects_host: projects.new_host(1, projects.NativeApi{
			release_host: fn (_ u64) {}
			retain_entity: fn (_ u64, _ projects.EntityKind, _ u64) ! {}
			release_entity: fn (_ u64, _ projects.EntityKind, _ u64) {}
		})
	}
}

fn test_modal_selection_focus_and_window_modes() {
	for create_new in [false, true] {
		for secondary in [false, true] {
			mut h := fake_host()
			request := projects.ExternalModal{
				kind: .wsl_paths
				create_new_window: create_new
				workspace: projects.invalid_workspace(&h.projects_host)
				paths: [projects.path('/mnt/c/a b'), projects.path('/mnt/d/src')]
			}
			mut m := from_request(&request, mut h)
			view := m.render()
			assert view.picker == 23 && m.focus_handle() == 42
			assert view.width_rems == 34 && view.elevation == 3 && view.flex == 1
			assert view.overflow_hidden && view.dismiss_on_mouse_down_out && view.cancel_action
			mut r := FakeRegistry{keys: ['Ubuntu', 'Debian']}
			query := ''
			m.delegate.update_matches(&query, mut r)
			m.set_selected_index(1, mut h)
			m.confirm(secondary, u64(7), mut h)
			assert h.events == ['notify', 'capture', 'dismiss', 'open']
			assert h.operations.len == 1
			op := &h.operations[0]
			assert op.kind == .open_remote
			assert op.connection.kind == .wsl && op.connection.distro_name == 'Debian'
			assert !op.connection.user.present
			assert op.paths == request.paths
			assert op.captures[0].id() == 17
			assert op.window? == 7
			assert op.create_new_window == if secondary { !create_new } else { create_new }
		}
	}
}

fn test_invalid_selection_and_cancellation() {
	mut h := fake_host()
	mut m := new([]projects.Path{}, false, mut h)
	m.set_selected_index(9, mut h)
	m.confirm(true, none, mut h)
	assert h.events == ['notify']
	m.dismissed(mut h)
	assert h.events == ['notify', 'dismiss']
	assert h.operations.len == 0
}
