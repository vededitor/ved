module sandboxsettingspage

fn test_host_canonicalization_and_errors() {
	assert canonical_input(' GitHub.COM. ') or { panic(err) } == 'github.com'
	assert canonical_input('*.NPMJS.ORG') or { panic(err) } == '*.npmjs.org'
	assert canonical_input('bücher.example') or { panic(err) } == 'xn--bcher-kva.example'
	cases := {
		'':          'Domain cannot be empty.'
		'127.0.0.1': "IP addresses and local domains aren't allowed; enter a domain like github.com."
		'localhost': "IP addresses and local domains aren't allowed; enter a domain like github.com."
		'a.*.com':   'Wildcards are only allowed as a leading label, e.g. *.github.com.'
		'bad..com':  'Not a valid domain. Use a domain like github.com or *.npmjs.org.'
	}
	for input, expected in cases {
		if _ := canonicalize_host(&input) {
			assert false
		} else {
			assert err.msg() == expected
		}
	}
}

fn test_host_add_update_remove_and_boolean_inversion() {
	mut store := SettingsStore{}
	add_network_host('a.example', mut store)
	add_network_host('b.example', mut store)
	add_network_host('a.example', mut store)
	update_network_host('a.example', 'b.example', mut store)
	hosts, _ := raw_sandbox_lists(&store)
	assert hosts == ['a.example', 'b.example']
	update_network_host('a.example', 'c.example', mut store)
	remove_network_host('b.example', mut store)
	updated, _ := raw_sandbox_lists(&store)
	assert updated == ['c.example']
	set_sandbox_enabled(true, mut store)
	set_allow_all_hosts(true, mut store)
	set_allow_fs_write_all(false, mut store)
	set_warn_confusable_unicode(false, mut store)
	perms := store.raw_permissions or { panic('permissions') }
	assert perms.allow_unsandboxed or { true } == false
	assert perms.allow_all_hosts or { false }
	assert perms.allow_fs_write_all or { true } == false
	assert perms.warn_confusable_unicode or { true } == false
}

fn test_raw_requested_paths_and_literal_row_removal() {
	mut store := SettingsStore{
		raw_permissions: Permissions{
			write_paths: [
				GrantedWritePath{ requested: '/repo/a/../b', resolved: '/real/b' },
				GrantedWritePath{ requested: '/elsewhere', resolved: '/real/other' },
			]
		}
	}
	_, paths := raw_sandbox_lists(&store)
	assert paths == ['/repo/a/../b', '/elsewhere']
	// Reading the lists twice must not consume the user settings.
	_, again := raw_sandbox_lists(&store)
	assert again == paths
	remove_write_path('/repo/a/../b', mut store)
	_, remaining := raw_sandbox_lists(&store)
	assert remaining == ['/elsewhere']
	perms := store.raw_permissions or { panic('permissions') }
	entries := perms.write_paths or { panic('paths') }
	assert entries[0].resolved or { '' } == '/real/other'
}

fn test_subtree_normalization_and_boundary_matching() {
	mut store := SettingsStore{}
	add_write_path('/repo/a/./b/../c', mut store)
	add_write_path('/repo/ab', mut store)
	add_write_path('/repo/a', mut store)
	add_write_path('/repo/a/child', mut store)
	_, paths := raw_sandbox_lists(&store)
	assert paths == ['/repo/ab', '/repo/a']
	writes := store.writes
	add_write_path('/../bad', mut store)
	assert store.writes == writes
	update_write_path('/repo/ab', '/repo/new/../newer', mut store)
	_, updated := raw_sandbox_lists(&store)
	assert updated == ['/repo/a', '/repo/newer']
}

fn test_render_uses_global_and_raw_settings() {
	mut window := new_window(5)
	window.sandbox_host_validation_error = 'Bad domain'
	store := SettingsStore{ raw_permissions: Permissions{ network_hosts: ['example.com'], write_paths: [GrantedWritePath{ requested: '/a/../b' }] } }
	page := render_sandbox_settings_page(&window, &store, 'https://zed.dev/docs/sandbox')
	assert page.sandbox_enabled
	assert page.switches.len == 4
	assert page.switches[0].selected
	assert page.switches[0].mutation == .sandbox_enabled
	assert page.switches[1].mutation == .allow_hosts
	assert page.switches[2].mutation == .allow_writes
	assert page.switches[3].mutation == .warn_unicode
	assert page.section_headers == ['Network', 'File System', 'Escalation Prompts']
	assert page.sections.len == 2
	assert page.sections[1].rows[0].initial_text or { '' } == '/a/../b'
	assert page.validation_error or { '' } == 'Bad domain'
	assert page.warning_dismiss_id == 'dismiss-sandbox-host-error'
	assert page.warning_dismiss_style == 'Tinted(Warning)'
	assert page.sections[0].add_input.clear_on_confirm
	assert page.docs_id == 'sandbox-docs-link'
	assert page.docs_tooltip == 'Opens https://zed.dev/docs/sandbox'
	assert page.dividers == 2
	assert page.padding_horizontal_rems == 2
	disabled := SettingsStore{ global_permissions: CompiledPermissions{ allow_unsandboxed: true } }
	hidden := render_sandbox_settings_page(&window, &disabled, 'docs')
	assert !hidden.controls_visible
	assert hidden.switches.len == 1
	assert !hidden.switches[0].selected
	assert hidden.section_headers.len == 0
	assert hidden.sections.len == 0
	assert hidden.validation_error == none
	assert hidden.dividers == 0
	mut edited := SettingsStore{}
	page.switches[0].change(false, mut edited)
	assert (edited.raw_permissions or { panic('permissions') }).allow_unsandboxed or { false }
	empty_store := SettingsStore{}
	empty_page := render_sandbox_settings_page(&window, &empty_store, 'docs')
	assert (empty_page.sections[0].empty_state or { panic('empty state') }).border_dashed
	window.dismiss_validation_error()
	assert !has_validation_error(&window)
	assert window.notifications == 1
}

fn test_row_confirmation_validates_hosts_and_preserves_paths() {
	mut window := new_window(1)
	mut store := SettingsStore{}
	input := render_add_host_input(&window)
	input.confirm('localhost', mut window, mut store)
	assert window.owner.strong_count() == 1
	assert has_validation_error(&window)
	assert store.writes == 0
	input.confirm(' GitHub.COM ', mut window, mut store)
	assert window.owner.strong_count() == 1
	assert !has_validation_error(&window)
	hosts, _ := raw_sandbox_lists(&store)
	assert hosts == ['github.com']
	row := render_host_row(0, 'github.com', &window)
	row.confirm('github.com', mut window, mut store)
	assert store.writes == 1
	row.delete(mut window, mut store)
	assert window.owner.strong_count() == 1
	remaining, _ := raw_sandbox_lists(&store)
	assert remaining.len == 0
	mut path_store := SettingsStore{ raw_permissions: Permissions{ write_paths: [GrantedWritePath{ requested: '/a//b' }] } }
	path_row := render_path_row(0, '/a//b', &window)
	notifications := window.notifications
	path_row.confirm('/a/./b/', mut window, mut path_store)
	assert path_store.writes == 0
	assert window.notifications == notifications
	_, preserved_paths := raw_sandbox_lists(&path_store)
	assert preserved_paths == ['/a//b']
	path_row.confirm('/a/c', mut window, mut path_store)
	assert window.owner.strong_count() == 1
	assert path_store.writes == 1
}

fn orphaned_row() InputRow {
	window := new_window(99)
	return render_add_host_input(&window)
}

fn test_weak_host_callbacks_do_not_update_different_window() {
	row := orphaned_row()
	mut window := new_window(100)
	mut store := SettingsStore{}
	row.confirm('example.com', mut window, mut store)
	assert store.writes == 0
	assert window.notifications == 0
}

fn canonical_input(input string) !string { return canonicalize_host(&input) }

fn has_validation_error(window &SettingsWindow) bool {
	return window.sandbox_host_validation_error != none
}
