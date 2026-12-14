// vtest vflags: -ownership
module sandboxsettings

import modules.foundation.utilpaths

// Deterministic sibling adapters supply parser outcomes and external effects.
// Tests below exercise this source's mapping and decisions, not a replacement
// for the http_proxy domain parser or an actual filesystem write.
fn fixture_parse(host &string) !HostPatternResult {
	return match *host {
		'' { HostPatternResult{problem: .empty} }
		'127.0.0.1', 'localhost' { HostPatternResult{problem: .ip_literal} }
		'foo.*.example' { HostPatternResult{problem: .invalid_wildcard} }
		'bad domain' { HostPatternResult{problem: .invalid} }
		'GITHUB.COM.' { HostPatternResult{canonical: 'github.com'} }
		else { HostPatternResult{canonical: host.clone()} }
	}
}

fn fixture_docs(fragment &string) !string {
	assert *fragment == 'persistent-sandbox-permissions'
	return 'https://example.invalid/sandboxing#${*fragment}'
}

fn fixture_persist(user &UserSettings) ! {
	assert user.has_user_content && user.has_agent && user.has_sandbox_permissions
}

fn fixture_open(url &string) ! {
	assert url.starts_with('https://example.invalid/')
}

fn fixture_context() Context {
	return Context{adapters: Adapters{parse_host: fixture_parse, sandboxing_docs: fixture_docs, persist_user_settings: fixture_persist, open_url: fixture_open}}
}

fn current_user(hosts []string, paths []GrantedWritePathContent) UserSettings {
	return UserSettings{has_user_content: true, has_agent: true, has_sandbox_permissions: true, sandbox: PermissionsContent{has_network_hosts: true, network_hosts: hosts, has_write_paths: true, write_paths: paths}}
}

fn unix_path(text string) utilpaths.Path { return utilpaths.path(text, .unix) }

fn confirm_of(row &Element) Action {
	value := row.on_confirm or { panic('missing confirmation') }
	return value.clone()
}

fn click_of(row &Element) Action {
	value := row.on_click or { panic('missing click') }
	return value.clone()
}

fn toggle_of(row &Element) Action {
	value := row.on_toggle or { panic('missing toggle') }
	return value.clone()
}

fn has_validation_error(window &SettingsWindow) bool {
	if _ := window.sandbox_host_validation_error { return true }
	return false
}

fn test_raw_requested_lists_and_missing_projection() {
	eprintln('RUN test_raw_requested_lists_and_missing_projection')
	mut cx := fixture_context()
	cx.user = current_user(['literal.example'], [GrantedWritePathContent{requested: unix_path('/tmp/foo/../bar'), resolved: unix_path('/resolved/bar')}])
	hosts, paths := raw_sandbox_lists(&cx)
	assert hosts == ['literal.example']
	assert paths.len == 1 && paths[0].raw == '/tmp/foo/../bar'
	cx.user.sandbox.network_hosts[0] = 'changed.example'
	assert hosts == ['literal.example']
	cx.user.has_agent = false
	empty_hosts, empty_paths := raw_sandbox_lists(&cx)
	assert empty_hosts.len == 0 && empty_paths.len == 0
}

fn test_toggles_enqueue_create_defaults_and_invert_enabled() {
	eprintln('RUN test_toggles_enqueue_create_defaults_and_invert_enabled')
	mut cx := fixture_context()
	set_sandbox_enabled(true, mut cx)
	set_allow_all_hosts(true, mut cx)
	set_allow_fs_write_all(false, mut cx)
	set_warn_confusable_unicode(true, mut cx)
	assert !cx.user.has_agent && cx.pending.len == 4 && cx.notifications == 0
	flush_updates(mut cx) or { panic(err) }
	assert (cx.user.sandbox.allow_unsandboxed or { panic('missing boolean') }) == false
	assert (cx.user.sandbox.allow_all_hosts or { panic('missing boolean') }) == true
	assert (cx.user.sandbox.allow_fs_write_all or { panic('missing boolean') }) == false
	assert (cx.user.sandbox.warn_confusable_unicode or { panic('missing boolean') }) == true
	assert !cx.user.sandbox.has_network_hosts && !cx.user.sandbox.has_write_paths
	set_sandbox_enabled(false, mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert (cx.user.sandbox.allow_unsandboxed or { panic('missing boolean') }) == true
}

fn test_hosts_duplicate_update_and_remove_all_occurrences() {
	eprintln('RUN test_hosts_duplicate_update_and_remove_all_occurrences')
	mut cx := fixture_context()
	cx.user = current_user(['one.example', 'two.example', 'one.example'], [])
	add_network_host('two.example', mut cx)
	update_network_host('one.example', 'two.example', mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.network_hosts == ['one.example', 'two.example', 'one.example']
	update_network_host('one.example', 'three.example', mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.network_hosts == ['three.example', 'two.example', 'one.example']
	remove_network_host('one.example', mut cx)
	add_network_host('two.example', mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.network_hosts == ['three.example', 'two.example']
	cx.user.sandbox.network_hosts << 'two.example'
	remove_network_host('two.example', mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.network_hosts == ['three.example']
}

fn test_absent_list_option_rules_and_latest_queued_state() {
	eprintln('RUN test_absent_list_option_rules_and_latest_queued_state')
	mut cx := fixture_context()
	remove_network_host('unknown', mut cx)
	remove_write_path(unix_path('/unknown'), mut cx)
	update_write_path(unix_path('/old'), unix_path('/new'), mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert !cx.user.sandbox.has_network_hosts && !cx.user.sandbox.has_write_paths
	update_network_host('unknown', 'new.example', mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.has_network_hosts && cx.user.sandbox.network_hosts.len == 0
	add_network_host('one.example', mut cx)
	add_network_host('one.example', mut cx)
	update_network_host('one.example', 'two.example', mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.network_hosts == ['two.example']
}

fn test_subtree_coverage_component_boundary_and_resolved_metadata() {
	eprintln('RUN test_subtree_coverage_component_boundary_and_resolved_metadata')
	mut paths := [GrantedWritePathContent{requested: unix_path('/repo/child'), resolved: unix_path('/real/child')}, GrantedWritePathContent{requested: unix_path('/repository')}]
	insert_write_path_subtree(mut paths, unix_path('/repo'))
	assert paths.len == 2
	assert paths[0].requested.raw == '/repository'
	assert paths[1].requested.raw == '/repo' && paths[1].resolved == none
	insert_write_path_subtree(mut paths, unix_path('/repo/deeper'))
	assert paths.len == 2
	insert_write_path_subtree(mut paths, unix_path('/repo'))
	assert paths.len == 2
}

fn test_path_normalization_raw_edit_and_failed_normalization() {
	eprintln('RUN test_path_normalization_raw_edit_and_failed_normalization')
	mut cx := fixture_context()
	cx.user = current_user([], [GrantedWritePathContent{requested: unix_path('/root/old/../a'), resolved: unix_path('/canonical/a')}, GrantedWritePathContent{requested: unix_path('/other')}])
	update_write_path(unix_path('/root/old/../a'), unix_path('/root/./b/../new'), mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.write_paths.len == 2
	assert cx.user.sandbox.write_paths[0].requested.raw == '/other'
	assert cx.user.sandbox.write_paths[1].requested.raw == '/root/new'
	assert cx.user.sandbox.write_paths[1].resolved == none
	add_write_path(unix_path('/../../escape'), mut cx)
	update_write_path(unix_path('/other'), unix_path('../escape'), mut cx)
	assert cx.pending.len == 0
	// The original function delegates to normalize_lexically and does not add
	// an is_absolute guard, despite the description recommending absolute paths.
	add_write_path(unix_path('relative/./path'), mut cx)
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.write_paths[2].requested.raw == 'relative/path'
}

fn test_domain_error_mapping_and_canonical_output() {
	eprintln('RUN test_domain_error_mapping_and_canonical_output')
	cx := fixture_context()
	for pair in [['', 'Domain cannot be empty.'], ['localhost', "IP addresses and local domains aren't allowed; enter a domain like github.com."], ['foo.*.example', 'Wildcards are only allowed as a leading label, e.g. *.github.com.'], ['bad domain', 'Not a valid domain. Use a domain like github.com or *.npmjs.org.']] {
		if _ := canonicalize_host(&pair[0], &cx.adapters) { assert false } else { assert err.msg() == pair[1] }
	}
	input := 'GITHUB.COM.'
	assert canonicalize_host(&input, &cx.adapters) or { panic(err) } == 'github.com'
	missing := Adapters{}
	if _ := canonicalize_host(&input, &missing) { assert false } else { assert err.msg().contains('adapter is not connected') }
}

fn test_page_conditions_order_and_global_flags() {
	eprintln('RUN test_page_conditions_order_and_global_flags')
	mut cx := fixture_context()
	cx.user = current_user(['literal.example'], [GrantedWritePathContent{requested: unix_path('/raw/./path')}])
	cx.global_permissions = CompiledPermissions{allow_all_hosts: true, warn_confusable_unicode: true}
	cx.settings_window.sandbox_host_validation_error = 'bad domain'
	border := Hsla{h: 0.2, s: 0.3, l: 0.4, a: 0.5}
	page := render_sandbox_settings_page(&cx.settings_window, 42, border, &cx) or { panic(err) }
	assert page.id == 'sandbox-settings-page' && page.scroll_handle == 42
	assert page.children.len == 8
	assert page.children[0].id == 'sandbox-enabled' && page.children[0].state
	assert page.children[1].kind == .h_flex
	assert page.children[2].kind == .banner
	assert page.children[3].children[1].id == 'sandbox-allow-all-hosts'
	assert page.children[3].children[1].state
	assert page.children[4].kind == .divider
	assert page.children[5].children[2].children[2].children[0].children[0].text == '/raw/./path'
	assert page.children[7].children[1].state
	docs_action := click_of(&page.children[1].children[0])
	dispatch_click(&docs_action, mut cx) or { panic(err) }
	enable_action := toggle_of(&page.children[0])
	dispatch_toggle(&enable_action, false, mut cx) or { panic(err) }
	flush_updates(mut cx) or { panic(err) }
	assert (cx.user.sandbox.allow_unsandboxed or { panic('missing boolean') }) == true
	cx.global_permissions = CompiledPermissions{allow_unsandboxed: true}
	disabled := render_sandbox_settings_page(&cx.settings_window, 0, border, &cx) or { panic(err) }
	assert disabled.children.len == 2 && !disabled.children[0].state
}

fn test_list_empty_state_rows_and_input_controls() {
	eprintln('RUN test_list_empty_state_rows_and_input_controls')
	cx := fixture_context()
	border := Hsla{a: 1.0}
	empty := render_list_section('T', 'D', [], render_add_host_input(&cx), border)
	assert empty.children[2].children.len == 2
	assert empty.children[2].children[0].children[0].text == 'Nothing configured'
	assert (empty.children[2].children[0].border_color or { panic('missing border') }) == border
	assert empty.children[2].children[1].id == 'sandbox-host-new'
	assert 'clear_on_confirm' in empty.children[2].children[1].styles
	row := render_host_row(4, 'literal.example', &cx)
	assert row.id == 'sandbox-host-4' && row.text == 'literal.example' && row.tab_index == 0
	assert row.action_slot[0].id == 'sandbox-host-delete-4'
	assert row.action_slot[0].tooltip == 'Remove Domain'
	path_row := render_path_row(5, unix_path('/root/./raw'), &cx)
	assert path_row.text == '/root/./raw' && path_row.action_slot[0].tooltip == 'Remove Path'
	assert render_add_path_input(&cx).id == 'sandbox-path-new'
}

fn test_host_confirm_trim_noop_errors_dismiss_and_duplicates() {
	eprintln('RUN test_host_confirm_trim_noop_errors_dismiss_and_duplicates')
	mut cx := fixture_context()
	cx.user = current_user(['old.example', 'github.com'], [])
	row := render_host_row(0, 'old.example', &cx)
	action := confirm_of(&row)
	dispatch_confirm(&action, none, mut cx) or { panic(err) }
	dispatch_confirm(&action, '   ', mut cx) or { panic(err) }
	dispatch_confirm(&action, ' old.example ', mut cx) or { panic(err) }
	assert cx.pending.len == 0 && cx.notifications == 0
	dispatch_confirm(&action, 'bad domain', mut cx) or { panic(err) }
	assert cx.pending.len == 0 && cx.notifications == 1
	assert has_validation_error(&cx.settings_window)
	dismiss := Action{kind: .dismiss_error, window: cx.weak_window()}
	dispatch_click(&dismiss, mut cx) or { panic(err) }
	assert !has_validation_error(&cx.settings_window) && cx.notifications == 2
	dispatch_confirm(&action, ' GITHUB.COM. ', mut cx) or { panic(err) }
	assert cx.notifications == 3 && cx.pending.len == 1
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.network_hosts == ['old.example', 'github.com']
	new_row := render_add_host_input(&cx)
	add := confirm_of(&new_row)
	dispatch_confirm(&add, ' new.example ', mut cx) or { panic(err) }
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.network_hosts == ['old.example', 'github.com', 'new.example']
	dispatch_confirm(&add, '\u00a0\u2003unicode.example\u3000', mut cx) or { panic(err) }
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.network_hosts[3] == 'unicode.example'
}

fn test_expired_weak_window_host_and_path_ordering() {
	eprintln('RUN test_expired_weak_window_host_and_path_ordering')
	mut cx := fixture_context()
	host_row := render_add_host_input(&cx)
	path_row := render_add_path_input(&cx)
	host_action := confirm_of(&host_row)
	path_action := confirm_of(&path_row)
	cx.window_alive = false
	dispatch_confirm(&host_action, 'one.example', mut cx) or { panic(err) }
	assert cx.pending.len == 0 && cx.logged_errors.len == 1
	dispatch_confirm(&path_action, '/root', mut cx) or { panic(err) }
	assert cx.pending.len == 1 && cx.logged_errors.len == 2 && cx.notifications == 0
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.write_paths[0].requested.raw == '/root'
	cx.window_alive = true
	cx.window_generation++
	dispatch_confirm(&host_action, 'two.example', mut cx) or { panic(err) }
	assert cx.pending.len == 0 && cx.logged_errors.len == 3
}

fn test_path_confirm_component_equality_before_normalization() {
	eprintln('RUN test_path_confirm_component_equality_before_normalization')
	mut cx := fixture_context()
	cx.user = current_user([], [GrantedWritePathContent{requested: unix_path('/raw/a/../b')}])
	row := render_path_row(0, unix_path('/raw/a/../b'), &cx)
	action := confirm_of(&row)
	dispatch_confirm(&action, ' /raw/./a/../b ', mut cx) or { panic(err) }
	assert cx.pending.len == 0 && cx.notifications == 0
	dispatch_confirm(&action, ' /raw/b ', mut cx) or { panic(err) }
	assert cx.pending.len == 1 && cx.notifications == 1
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.write_paths.len == 1 && cx.user.sandbox.write_paths[0].requested.raw == '/raw/b'
	dispatch_confirm(&action, '../escape', mut cx) or { panic(err) }
	assert cx.pending.len == 0 && cx.notifications == 2
}

fn test_click_capture_preserves_raw_path_and_invalid_utf8_display() {
	eprintln('RUN test_click_capture_preserves_raw_path_and_invalid_utf8_display')
	mut cx := fixture_context()
	cx.user = current_user(['one.example', 'one.example'], [GrantedWritePathContent{requested: unix_path('/raw/a/../b')}, GrantedWritePathContent{requested: unix_path('/raw/b')}])
	row := render_path_row(1, unix_path('/raw/a/../b'), &cx)
	delete := click_of(&row.action_slot[0])
	dispatch_click(&delete, mut cx) or { panic(err) }
	host_row := render_host_row(0, 'one.example', &cx)
	host_delete := click_of(&host_row.action_slot[0])
	dispatch_click(&host_delete, mut cx) or { panic(err) }
	flush_updates(mut cx) or { panic(err) }
	assert cx.user.sandbox.write_paths.len == 1 && cx.user.sandbox.write_paths[0].requested.raw == '/raw/b'
	assert cx.user.sandbox.network_hosts.len == 0
	invalid := [u8(`/`), 0xff].bytestr()
	invalid_row := render_path_row(0, unix_path(invalid), &cx)
	assert invalid_row.text == '/�'
}

fn test_missing_adapters_fail_and_failed_write_keeps_raw_snapshot() {
	eprintln('RUN test_missing_adapters_fail_and_failed_write_keeps_raw_snapshot')
	mut cx := Context{}
	set_sandbox_enabled(true, mut cx)
	if _ := flush_one(mut cx) { assert false } else { assert err.msg().contains('adapter is not connected') }
	assert cx.pending.len == 0 && !cx.user.has_user_content
	if _ := render_sandbox_settings_page(&cx.settings_window, 0, Hsla{}, &cx) { assert false } else { assert err.msg().contains('sandboxing_docs') }
	mut render_failed := false
	cx.adapters.render(Element{kind: .label, text: 'test'}) or {
		render_failed = true
		assert err.msg().contains('renderer')
	}
	assert render_failed
	url := 'https://example.invalid/'
	mut open_failed := false
	cx.adapters.open_url(&url) or {
		open_failed = true
		assert err.msg().contains('open_url')
	}
	assert open_failed
}
