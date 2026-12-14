module mcpserverspage

import sync.arc

__global (
	native_next     u64
	native_releases [4096]int
)

fn release_native(id u64) {
	native_releases[id]++
	assert native_releases[id] == 1
}

fn native() arc.Arc[Resource] {
	native_next++
	return resource(native_next, release_native)
}

struct EditorData implements IClone {
	placeholder string
mut:
	text string
}

struct Fixture implements Drop {
mut:
	project       arc.Arc[Resource]
	store         arc.Arc[Resource]
	no_project    bool
	ids           []string
	info          map[string]ServerInfo
	extensions    []ExtensionMatch
	editors       map[u64]EditorData
	url_errors    map[string]string
	writes        []SettingsWrite
	operations    []arc.Arc[Resource]
	uninstall_ids []arc.Arc[string]
	events        []string
	stop_error    bool
	focus         bool
}

fn fixture() Fixture { return Fixture{ project: native(), store: native() } }

fn new_window() SettingsWindow {
	return SettingsWindow{ identity: native(), add_server_focus: native(), original_window: 42 }
}

@[markused]
fn (mut host Fixture) drop() {
	host.writes = []SettingsWrite{}
	host.operations = []arc.Arc[Resource]{}
	host.uninstall_ids = []arc.Arc[string]{}
	host.extensions = []ExtensionMatch{}
	host.project.drop()
	host.store.drop()
}

fn (mut host Fixture) active_project(_ &Resource) []arc.Arc[Resource] {
	return if host.no_project { []arc.Arc[Resource]{} } else { [host.project.clone()] }
}

fn (mut host Fixture) context_server_store(_ &Resource) arc.Arc[Resource] {
	return host.store.clone()
}

fn (mut host Fixture) server_ids(_ &Resource) []string { return host.ids.clone() }

fn (mut host Fixture) server_info(_ &Resource, id &string) ServerInfo {
	return host.info[*id].clone()
}

fn (mut host Fixture) installed_extensions() []ExtensionMatch {
	mut result := []ExtensionMatch{}
	for i in 0 .. host.extensions.len {
		result << ExtensionMatch{ id: host.extensions[i].id.clone(), manifest: host.extensions[i].manifest.clone() }
	}
	return result
}

fn (mut host Fixture) new_editor(placeholder string, initial ?string) arc.Arc[Resource] {
	owner := native()
	host.editors[owner.get().id] = EditorData{ placeholder: placeholder, text: initial or { ''.to_owned() } }
	return owner
}

fn (mut host Fixture) editor_text(editor &Resource) string {
	return host.editors[editor.id].text.clone()
}

fn (mut host Fixture) validate_url(url &string) ! {
	host.events << 'url:${*url}'
	if *url in host.url_errors { return error(host.url_errors[*url]) }
}

fn (mut host Fixture) is_focused(_ &Resource) bool { return host.focus }

fn (mut host Fixture) push_subpage(_ &Resource, title string, parent string, path string, scroll bool, render_id string) {
	host.events << 'push:${title}:${parent}:${path}:${scroll}:${render_id}'
}

fn (mut host Fixture) pop_subpage(_ &Resource) { host.events << 'pop' }

fn (mut host Fixture) notify(_ u64) { host.events << 'notify' }

fn (mut host Fixture) fs() arc.Arc[Resource] { return native() }

fn (mut host Fixture) schedule_settings_write(write SettingsWrite) {
	host.writes << write
	host.events << 'write'
}

fn (mut host Fixture) stop_server(_ &Resource, id &string) ! {
	host.events << 'stop:${*id}'
	if host.stop_error { return error('stop failed') }
}

fn (mut host Fixture) get_server(_ &Resource, id &string) []arc.Arc[Resource] {
	host.events << 'get:${*id}'
	return [native()]
}

fn (mut host Fixture) start_server(_ &Resource, server arc.Arc[Resource]) {
	host.events << 'start'
	assert server.get().id > 0
}

fn (mut host Fixture) logout_server(_ &Resource, id &string) ! { host.events << 'logout:${*id}' }

fn (mut host Fixture) authenticate_server(_ &Resource, id &string) ! {
	host.events << 'auth:${*id}'
}

fn (mut host Fixture) begin_uninstall(id arc.Arc[string]) arc.Arc[Resource] {
	host.events << 'uninstall:${*id.get()}'
	host.uninstall_ids << id
	return native()
}

fn (mut host Fixture) detach_operation(operation arc.Arc[Resource]) { host.operations << operation }

fn (mut host Fixture) activate_application(value bool) { host.events << 'activate:${value}' }

fn (mut host Fixture) activate_window(id u64) ! { host.events << 'window:${id}' }

fn (mut host Fixture) show_context_server_extensions(id u64) ! { host.events << 'extensions:${id}' }

fn (mut host Fixture) log_error(message string) { host.events << 'error:${message}' }

fn (mut host Fixture) set_text(editor &arc.Arc[Resource], text string) {
	host.editors[editor.get().id].text = text
}

fn test_timeout_integer_boundaries_and_unicode_whitespace() {
	empty := ''.to_owned()
	zero := '\u2002+0\u3000'.to_owned()
	maximum := '18446744073709551615'.to_owned()
	empty_result := parse_timeout(&empty) or { panic(err) }
	zero_result := parse_timeout(&zero) or { panic(err) }
	max_result := parse_timeout(&maximum) or { panic(err) }
	assert empty_result.value == none
	assert (zero_result.value or { 999 }) == 0
	assert (max_result.value or { 0 }) == ~u64(0)
	for text in ['-1', '1.5', '18446744073709551616', '1 0', '+', 'one'] {
		if _ := parse_timeout(&text) {
			assert false
		} else {
			assert err.msg() == 'Timeout must be a positive whole number of seconds.'
		}
	}
	mut host := fixture()
	built := build_settings_from_values(&McpServerFormValues{ transport: .stdio, name: '\u2003name\u00a0', command: ' cmd ', args: 'one\u2003two\tthree' }, mut host) or { panic(err) }
	assert built.id == 'name'
	assert built.content.command.args == ['one', 'two', 'three']
}

fn test_validation_order_duplicate_keys_and_http_oauth() {
	mut host := fixture()
	host.url_errors['bad'] = 'relative URL without a base'
	if _ := build_settings_from_values(&McpServerFormValues{ name: '', timeout: 'bad' }, mut host) {
		assert false
	} else {
		assert err.msg() == 'Server name is required.'
	}
	if _ := build_settings_from_values(&McpServerFormValues{ name: 'server', timeout: 'bad' }, mut host) {
		assert false
	} else {
		assert err.msg().starts_with('Timeout must')
	}
	if _ := build_settings_from_values(&McpServerFormValues{ name: 'server' }, mut host) {
		assert false
	} else {
		assert err.msg() == 'Command is required.'
	}
	if _ := build_settings_from_values(&McpServerFormValues{ transport: .http, name: 'server', url: 'bad' }, mut host) {
		assert false
	} else {
		assert err.msg() == 'Invalid URL: relative URL without a base'
	}
	rows := [Pair{ key: ' A ', value: '  keep value  ' }, Pair{ key: ' ', value: 'skip' }]
	assert collect_kv(&rows, 'header') or { panic(err) } == {
		'A': '  keep value  '
	}
	duplicates := [Pair{ key: ' A' }, Pair{ key: 'A ' }]
	if _ := collect_kv(&duplicates, 'header') {
		assert false
	} else {
		assert err.msg() == 'Duplicate header "A".'
	}
	built := build_settings_from_values(&McpServerFormValues{ transport: .http, name: ' server ', url: ' https://example.com ', oauth_client_id: ' client ', timeout: '0' }, mut host) or { panic(err) }
	assert built.content.enabled
	assert built.content.url == 'https://example.com'
	assert (built.content.oauth or { panic('oauth') }).client_id == 'client'
	assert built.content.timeout or { 99 } == 0
}

fn test_form_prefills_raw_invalid_settings_and_sorted_rows() {
	mut host := fixture()
	form := new_form(.http, ExistingSettings{
		id:       'old'
		settings: ServerSettings{
			kind:    .http
			url:     'invalid raw URL'
			headers: {
				'z': '2'
				'a': '1'
			}
			timeout: 7
			oauth:   OAuthSettings{ client_id: 'client' }
		}
	}, mut host)
	assert host.editor_text(form.url.get()) == 'invalid raw URL'
	assert host.editor_text(form.name.get()) == 'old'
	assert host.editor_text(form.timeout.get()) == '7'
	assert host.editor_text(form.oauth_client_id.get()) == 'client'
	assert host.editor_text(form.headers[0].key.get()) == 'a'
	assert host.editor_text(form.headers[1].key.get()) == 'z'
	local := new_form(.stdio, ExistingSettings{
		id:       'local'
		settings: ServerSettings{
			kind:    .stdio
			command: ServerCommand{
				path:    '/bin/server'
				args:    [
					'--flag',
					'value',
				]
				env:     {
					'B': 'b'
					'A': 'a'
				}
				timeout: 3
			}
		}
	}, mut host)
	assert host.editor_text(local.args.get()) == '--flag value'
	assert host.editor_text(local.env[0].key.get()) == 'A'
}

fn test_save_rename_collision_and_deferred_write_ownership() {
	mut host := fixture()
	host.ids = ['old', 'occupied']
	mut window := new_window()
	open_mcp_server_form(mut window, .stdio, ExistingSettings{ id: 'old', settings: ServerSettings{ kind: .stdio, command: ServerCommand{ path: 'cmd' } } }, mut host)
	host.set_text(&window.forms[0].name, 'occupied'.to_owned())
	save_mcp_server_form(mut window, mut host)
	assert host.writes.len == 0
	assert window.forms.len == 1
	assert (window.forms[0].error_message or { '' }).contains('already exists')
	host.set_text(&window.forms[0].name, 'new'.to_owned())
	save_mcp_server_form(mut window, mut host)
	assert window.forms.len == 0
	assert host.events[host.events.len - 2..] == ['write', 'pop']
	assert host.writes.len == 1
	fs_id := host.writes[0].fs.get().id
	assert native_releases[fs_id] == 0
	mut project := ProjectSettings{
		servers: {
			'old':      ServerSettings{ kind: .extension }
			'occupied': ServerSettings{ kind: .extension }
		}
	}
	host.writes[0].apply(mut project)
	assert 'old' !in project.servers
	assert 'new' in project.servers
	assert 'occupied' in project.servers
	host.writes = []SettingsWrite{}
	assert native_releases[fs_id] == 1
	occupied := 'occupied'.to_owned()
	assert !name_collides_with_other_server(&occupied, 'occupied'.to_owned(), &host.ids)
}

fn test_toggle_updates_runtime_before_settings_and_disabled_is_inert() {
	mut host := fixture()
	mut window := new_window()
	id := 'server'.to_owned()
	button := render_toggle_switch(&id, &host.store, true, false)
	host.stop_error = true
	dispatch_element(mut window, &button, .indeterminate, mut host)
	assert host.events == ['stop:server', 'error:stop failed', 'write']
	mut project := ProjectSettings{}
	host.writes[0].apply(mut project)
	assert project.servers[id].kind == .extension
	assert !project.servers[id].enabled
	assert !project.servers[id].remote
	host.events = []string{}
	dispatch_element(mut window, &button, .selected, mut host)
	assert host.events == ['get:server', 'start', 'write']
	disabled := render_toggle_switch(&id, &host.store, false, true)
	before := host.events.len
	dispatch_element(mut window, &disabled, .selected, mut host)
	assert host.events.len == before
}

fn test_extension_display_and_uninstall_only_single_purpose_extensions() {
	mut host := fixture()
	id := 'server'.to_owned()
	host.extensions << ExtensionMatch{ id: arc.new('extension'.to_owned()), manifest: arc.new(ExtensionManifest{ name: 'Example MCP Server', context_servers: ['server'] }) }
	assert resolve_extension_display_name(&id, mut host) or { '' } == 'Example'
	uninstall_server(&id, true, mut host)
	assert host.events == ['uninstall:extension', 'write']
	assert host.operations.len == 1
	assert !extension_only_provides_context_server(&ExtensionManifest{
		context_servers: [
			'a',
			'b',
		]
	})
	assert !extension_only_provides_context_server(&ExtensionManifest{ context_servers: ['a'], snippets: 'snippets.json' })
	op := host.operations[0].get().id
	host.operations = []arc.Arc[Resource]{}
	assert native_releases[op] == 1
}

fn test_server_ui_source_validation_and_status_branches() {
	mut host := fixture()
	mut window := new_window()
	id := 'custom'.to_owned()
	host.info[id] = ServerInfo{ status: ServerStatus{ kind: .error, message: 'runtime failure' }, enabled: false, extension_provided: false, settings: ServerSettings{ kind: .http, url: 'bad' } }
	host.url_errors['bad'] = 'invalid'
	store := host.store.clone()
	node := render_context_server(&window, &id, &store, mut host)
	assert 'source:custom' in node.attrs
	assert node.children[0].action == 'configure'
	assert node.children[node.children.len - 1].children[1].text == 'Invalid URL in settings.'
	for kind in [StatusKind.starting, .running, .stopped, .error, .auth_required,
		.client_secret_required, .authenticating] {
		status := ServerStatus{ kind: kind, message: 'error' }
		details := render_status_details(&status, &id, &host.store, true)
		assert details.len == if kind in [.starting, .stopped] { 0 } else { 1 }
	}
	assert render_status_details(&ServerStatus{ kind: .running }, &id, &host.store, false).len == 0
	host.no_project = true
	scroll := native()
	page := render_mcp_servers_page(&window, &scroll, mut host)
	assert page.children[0].children[1].children[0].text.starts_with('No active project')
}

fn test_form_render_and_actions_retain_editor_and_focus_handles() {
	mut host := fixture()
	mut window := new_window()
	scroll := native()
	open_mcp_server_form(mut window, .http, none, mut host)
	editor_id := window.forms[0].name.get().id
	mut page := render_mcp_server_form_page(&window, &scroll)
	assert page.children[0].children.len == 6
	add := Element{ action: 'add-kv', kv_kind: .header }
	dispatch_element(mut window, &add, .selected, mut host)
	assert window.forms[0].headers.len == 1
	key_id := window.forms[0].headers[0].key.get().id
	remove := Element{ action: 'remove-kv', kv_kind: .header, row_index: 0 }
	dispatch_element(mut window, &remove, .selected, mut host)
	assert native_releases[key_id] == 1
	cancel := Element{ action: 'cancel-form' }
	dispatch_element(mut window, &cancel, .selected, mut host)
	assert native_releases[editor_id] == 0
	page.drop()
	assert native_releases[editor_id] == 1
	host.focus = true
	popover := render_add_server_popover(&window, mut host)
	assert 'border-color:border_focused' in popover.attrs
	extension := Element{ action: 'extensions', original_window: 42 }
	dispatch_element(mut window, &extension, .selected, mut host)
	assert host.events[host.events.len - 3..] == ['activate:true', 'window:42', 'extensions:42']
}
