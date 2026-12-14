// vtest vflags: -ownership
module externalagents

fn no_release(_ u64) {}

fn ent(id u64) Entity { return entity(NativeLease{ id: id, release: no_release }) }

struct TestHost {
mut:
	serial            u64 = 100
	created           []WeakEntity
	project           bool = true
	ids               []string
	displays          map[string]string
	sources           map[string]ExternalAgentSource
	icons             map[string]string
	settings          SettingsFile
	has_user_settings bool = true
	texts             map[u64]string
	placeholders      map[u64]string
	focused           u64
	notifies          int
	pops              int
	pages             []DynamicPage
	activations       int
	windows           []u64
	registries        []u64
	urls              []string
	errors            []string
	window_error      bool
	open_error        bool
	parse_error       bool
	edits_error       bool
	polls             int
	pending_polls     int
	opened_is_editor  bool   = true
	opened_text       string = '{}'
	snapshot_text     string = 'your_agent'
	has_singleton     bool   = true
	no_edits          bool
	selected          []BufferRange
	edits_applied     int
	spawned           []AddSettingsEntryTask
	parsed            SettingsFile
}

fn (mut h TestHost) fresh() Entity {
	h.serial++
	value := ent(h.serial)
	h.created << value.downgrade()
	return value
}

fn (mut h TestHost) active_project(_ &Entity) ?Entity {
	return if h.project { ?Entity(h.fresh()) } else { none }
}

fn (mut h TestHost) project_agent_store(_ &Entity) Entity { return h.fresh() }

fn (mut h TestHost) external_agents(_ &Entity) []AgentId {
	mut result := []AgentId{}
	for ix in 0 .. h.ids.len { result << agent_id(h.ids[ix].clone()) }
	return result
}

fn (mut h TestHost) agent_icon(_ &Entity, id &AgentId) ?string {
	return h.icons[id.text()] or { return none }
}

fn (mut h TestHost) agent_display_name(_ &Entity, id &AgentId) ?string {
	return h.displays[id.text()] or { return none }
}

fn (mut h TestHost) agent_source(_ &Entity, id &AgentId) ?ExternalAgentSource {
	return h.sources[id.text()] or { return none }
}

fn (mut h TestHost) unicode_lowercase(text string) string {
	// Fixture results for the imported Rust Unicode lowercase primitive.
	return match text {
		'İ' { 'i\u0307' }
		'ΟΣ' { 'ος' }
		'𐐀a' { '𐐨a' }
		else { text.to_lower() }
	}
}

fn test_unicode_sort_keys_keep_expansion_context_and_supplementary_case_mapping() {
	mut host := TestHost{ ids: ['expansion', 'ascii', 'sigma_suffix', 'sigma', 'supplementary_upper',
		'supplementary_lower'], displays: {
		'expansion':           'İ'
		'ascii':               'iz'
		'sigma_suffix':        'οςa'
		'sigma':               'ΟΣ'
		'supplementary_upper': '𐐀a'
		'supplementary_lower': '𐐨'
	} }
	store := ent(8)
	rows := collect_agents(&store, mut host)
	mut names := []string{}
	for ix in 0 .. rows.len { names << rows[ix].id.text() }
	assert names == ['ascii', 'expansion', 'sigma', 'sigma_suffix', 'supplementary_lower',
		'supplementary_upper']
	assert rows[1].sort_key == 'i\u0307' && rows[2].sort_key == 'ος' && rows[5].sort_key == '𐐨a'
	assert rows[1].display_name == 'İ' && rows[2].display_name == 'ΟΣ'
}

fn (mut h TestHost) user_settings() ?SettingsFile {
	return if h.has_user_settings { ?SettingsFile(h.settings.clone()) } else { none }
}

fn (mut h TestHost) global_fs() Entity { return h.fresh() }

fn (mut h TestHost) update_settings_file(fs Entity, edit SettingsEdit) {
	mut fs_owner := fs
	mut edit_owner := edit
	defer {
		fs_owner.drop()
		edit_owner.release()
	}
	assert fs_owner.id() > 0
	edit_owner.apply(mut h.settings)
}

fn (mut h TestHost) new_single_line_editor() Entity { return h.fresh() }

fn (mut h TestHost) set_placeholder(editor &Entity, value string) {
	h.placeholders[editor.id()] = value
}

fn (mut h TestHost) set_text(editor &Entity, value string) { h.texts[editor.id()] = value }

fn (mut h TestHost) editor_text(editor &Entity) string {
	return (h.texts[editor.id()] or { '' }).clone()
}

fn (mut h TestHost) editor_focus(_ &Entity) Entity { return h.fresh() }

fn (mut h TestHost) new_focus() Entity { return h.fresh() }

fn (mut h TestHost) focus(value &Entity) { h.focused = value.id() }

fn (mut h TestHost) is_focused(value &Entity) bool { return h.focused == value.id() }

fn (mut h TestHost) notify() { h.notifies++ }

fn (mut h TestHost) push_dynamic_sub_page(page DynamicPage) { h.pages << page }

fn (mut h TestHost) pop_sub_page() { h.pops++ }

fn (mut h TestHost) activate(value bool) {
	assert value
	h.activations++
}

fn (mut h TestHost) activate_window(window WindowHandle) ! {
	if h.window_error { return error('closed window') }
	h.windows << window.id
}

fn (mut h TestHost) dispatch_acp_registry(window WindowHandle) { h.registries << window.id }

fn (mut h TestHost) open_url(url string) { h.urls << url }

fn (mut h TestHost) log_error(message string) { h.errors << message }

fn (mut h TestHost) window_workspace(_ WindowHandle) !Entity {
	if h.window_error { return error('closed window') }
	return h.fresh()
}

fn (mut h TestHost) settings_file() string { return '/settings.json' }

fn (mut h TestHost) initial_user_settings_content() string { return '{}' }

fn (mut h TestHost) create_and_open_local_file(_ &NativeLease, path string, initial string) !Entity {
	assert path == '/settings.json' && initial == '{}'
	if h.open_error { return error('open failed') }
	return h.fresh()
}

fn (mut h TestHost) poll_open_file(_ &Entity) !OpenFilePoll {
	h.polls++
	if h.open_error { return error('open task failed') }
	if h.polls <= h.pending_polls { return OpenFilePoll{} }
	return OpenFilePoll{ items: [OpenedItem{ entity: h.fresh(), is_editor: h.opened_is_editor }] }
}

fn (mut h TestHost) spawn_settings_entry(task AddSettingsEntryTask) { h.spawned << task }

fn (mut h TestHost) editor_buffer_text(_ &NativeLease) string { return h.opened_text.clone() }

fn (mut h TestHost) parse_user_settings(_ string) !SettingsFile {
	if h.parse_error { return error('parse failed') }
	return h.parsed.clone()
}

fn (mut h TestHost) edits_for_update(_ string, settings &SettingsFile) ![]BufferEdit {
	if h.edits_error { return error('edits failed') }
	h.parsed = settings.clone()
	if h.no_edits { return []BufferEdit{} }
	return [BufferEdit{ range: BufferRange{ start: 0, end: 2 }, replacement: 'replacement' }]
}

fn (mut h TestHost) edit_buffer(_ &NativeLease, edits []BufferEdit) {
	assert edits.len > 0
	h.edits_applied++
}

fn (mut h TestHost) singleton_snapshot(_ &NativeLease) ?BufferSnapshot {
	return if h.has_singleton {
		?BufferSnapshot(BufferSnapshot{ text: h.snapshot_text.clone() })
	} else {
		none
	}
}

fn (mut h TestHost) select_ranges_newest(_ &NativeLease, ranges []BufferRange) {
	h.selected = ranges
}

fn window() SettingsWindow {
	return SettingsWindow{ entity: ent(1), original_window: WindowHandle{ id: 9 }, external_agent_add_focus_handle: ent(2) }
}

fn basic_values() CustomAgentFormValues {
	return CustomAgentFormValues{ name: ' my-agent ', command: '/usr/bin/agent' }
}

fn test_validation_unicode_arguments_environment_and_advanced_values() {
	if _ := build_settings_from_values(CustomAgentFormValues{ name: ' \u00a0', command: 'exe' }) {
		assert false
	} else {
		assert err.msg() == 'Agent name is required.'
	}
	if _ := build_settings_from_values(CustomAgentFormValues{ name: 'agent', command: '\u2003' }) {
		assert false
	} else {
		assert err.msg() == 'Command is required.'
	}
	if _ := collect_kv([KeyValue{ key: ' FOO', value: '1' }, KeyValue{ key: 'FOO ', value: '2' }], 'environment variable') {
		assert false
	} else {
		assert err.msg() == 'Duplicate environment variable "FOO".'
	}
	built := build_settings_from_values(CustomAgentFormValues{
		name:                          '\u00a0my-agent\u2003'
		command:                       ' /usr/bin/agent '
		args:                          '--flag\u00a0value  "two words"'
		env:                           [KeyValue{ key: ' KEY ', value: ' VALUE ' },
			KeyValue{ key: 'EMPTY' }, KeyValue{ key: ' ', value: 'ignored' }]
		default_mode:                  'ask'
		default_config_options:        {
			'id':   AgentConfigOptionValue('value')
			'flag': AgentConfigOptionValue(true)
		}
		favorite_config_option_values: {
			'id': ['one', 'two']
		}
	}) or { panic(err) }
	assert built.id.text() == 'my-agent' && built.original_id == none
	assert built.content.path == '/usr/bin/agent'
	assert built.content.args == ['--flag', 'value', '"two', 'words"']
	assert built.content.env == {
		'KEY':   ' VALUE '
		'EMPTY': ''
	}
	assert built.content.default_mode == ?string('ask')
	assert (built.content.default_config_options['flag'] or { panic('missing flag') }) == AgentConfigOptionValue(true)
	assert built.content.favorite_config_option_values['id'] == ['one', 'two']
}

fn test_collisions_and_stale_source_settings_updates() {
	existing := [agent_id('foo'), agent_id('bar')]
	id := agent_id('foo')
	assert name_collides_with_other_agent(&id, none, existing)
	assert !name_collides_with_other_agent(&id, agent_id('foo'), existing)
	assert name_collides_with_other_agent(&id, agent_id('bar'), existing)
	mut file := SettingsFile{
		has_agent_servers: true
		agent_servers:     {
			'foo': CustomAgentServerSettings{ source: .registry }
			'bar': CustomAgentServerSettings{ path: 'old' }
		}
	}
	SettingsEdit{ kind: .remove, id: agent_id('foo'), source: .custom }.apply(mut file)
	assert 'foo' in file.agent_servers
	SettingsEdit{ kind: .remove, id: agent_id('foo'), source: .registry }.apply(mut file)
	assert 'foo' !in file.agent_servers
	SettingsEdit{ kind: .save, id: agent_id('new'), original_id: agent_id('bar'), content: CustomAgentServerSettings{ path: 'new' } }.apply(mut file)
	assert 'bar' !in file.agent_servers && file.agent_servers['new'].path == 'new'
}

fn test_raw_form_prefill_order_registry_fields_and_save() {
	mut host := TestHost{}
	mut settings := window()
	open_custom_agent_form(mut settings, ExistingAgent{
		id:       agent_id('old')
		settings: CustomAgentServerSettings{
			path:                          'broken path'
			args:                          [
				'--foo',
				'bar',
			]
			env:                           {
				'Z': 'z'
				'A': 'a'
			}
			default_mode:                  'ask'
			default_config_options:        {
				'flag': AgentConfigOptionValue(false)
			}
			favorite_config_option_values: {
				'flag': ['false']
			}
		}
	}, mut host)
	assert host.pages[0].title == 'Configure External Agent'
	assert host.editor_text(&settings.custom_agent_form[0].name) == 'old'
	assert host.editor_text(&settings.custom_agent_form[0].command) == 'broken path'
	assert host.editor_text(&settings.custom_agent_form[0].args) == '--foo bar'
	assert host.editor_text(&settings.custom_agent_form[0].env[0].key) == 'A'
	host.set_text(&settings.custom_agent_form[0].name, 'new')
	save_custom_agent_form(mut settings, mut host)
	assert settings.custom_agent_form.len == 0 && host.pops == 1
	assert (host.settings.agent_servers['new'].default_config_options['flag'] or { panic('missing flag') }) == AgentConfigOptionValue(false)
	assert host.settings.agent_servers['new'].favorite_config_option_values['flag'] == ['false']
	open_custom_agent_form(mut settings, ExistingAgent{
		id:       agent_id('registry')
		settings: CustomAgentServerSettings{
			source:       .registry
			env:          {
				'X': 'x'
			}
			default_mode: 'plan'
		}
	}, mut host)
	assert host.editor_text(&settings.custom_agent_form[0].command) == ''
	assert settings.custom_agent_form[0].default_mode == ?string('plan')
	assert settings.custom_agent_form[0].env.len == 1
}

fn test_save_errors_collision_and_no_active_project() {
	mut host := TestHost{ ids: ['same'] }
	mut settings := window()
	open_custom_agent_form(mut settings, none, mut host)
	save_custom_agent_form(mut settings, mut host)
	assert settings.custom_agent_form[0].error == ?string('Agent name is required.')
	host.set_text(&settings.custom_agent_form[0].name, 'same')
	host.set_text(&settings.custom_agent_form[0].command, 'exe')
	save_custom_agent_form(mut settings, mut host)
	assert settings.custom_agent_form[0].error == ?string('An agent named "same" already exists.')
	assert host.notifies == 2 && host.pops == 0
	host.project = false
	save_custom_agent_form(mut settings, mut host)
	assert settings.custom_agent_form.len == 0 && host.pops == 1
}

fn test_render_states_order_source_and_live_configure_callback() {
	mut host := TestHost{
		ids:      ['z', 'a', 'fallback']
		displays: {
			'z': 'Beta'
			'a': 'alpha'
		}
		sources:  {
			'z': .registry
		}
		icons:    {
			'z': '/icon.svg'
		}
	}
	mut settings := window()
	scroll := ent(8)
	page := render_external_agents_page(&settings, &scroll, mut host)
	assert page.id == 'external-agents-page' && page.style.overflow_y_scroll
	list := &page.children[2]
	assert list.children.len == 5 && list.children[1].kind == .divider
	assert list.children[0].text == 'alpha' && list.children[2].text == 'Beta'
	assert list.children[0].children.len == 2 && list.children[2].children.len == 1
	assert list.children[2].external_svg == ?string('/icon.svg')
	assert list.children[2].status == 'Stopped'
	host.settings = SettingsFile{
		has_agent_servers: true
		agent_servers:     {
			'a': CustomAgentServerSettings{ path: 'changed-after-render' }
		}
	}
	list.children[0].children[0].handlers[0].get().fire(mut settings, mut host)
	assert host.editor_text(&settings.custom_agent_form[0].command) == 'changed-after-render'
	host.ids = []string{}
	empty := render_external_agents_page(&settings, &scroll, mut host)
	assert empty.children[2].children[0].text.contains('No external agents')
	host.project = false
	missing := render_external_agents_page(&settings, &scroll, mut host)
	assert missing.children[2].children[0].text.contains('No active project')
}

fn test_popover_menu_and_form_event_callbacks() {
	mut host := TestHost{ focused: 2 }
	mut settings := window()
	popover := render_add_agent_popover(&settings, mut host)
	assert popover.style.border_color == .border_focused
	assert popover.children[0].children[0].style.tab_stop
	menu := open_add_agent_menu(&popover.children[0].menus[0])
	assert menu.children.len == 5
	assert menu.children[0].handlers[0].get().fire_global(mut host)
	assert host.registries == [u64(9)] && host.activations == 1
	assert menu.children[4].handlers[0].get().fire_global(mut host)
	assert host.urls == ['https://agentclientprotocol.com/']
	menu.children[1].handlers[0].get().fire(mut settings, mut host)
	scroll := ent(8)
	form_page := render_custom_agent_form_page(&settings, &scroll, mut host)
	env := &form_page.children[0].children[3].children[0]
	env.children[0].handlers[0].get().fire(mut settings, mut host)
	assert settings.custom_agent_form[0].env.len == 1 && host.focused != 2
	with_row := render_env_section(&settings, settings.custom_agent_form[0].env, mut host)
	remove := &with_row.children[0].children[0].children[1].children[1]
	remove.handlers[0].get().fire(mut settings, mut host)
	remove.handlers[0].get().fire(mut settings, mut host)
	assert settings.custom_agent_form[0].env.len == 0 && host.notifies == 3
	actions := render_form_actions(&settings, &settings.custom_agent_form[0], mut host)
	actions.children[0].children[0].handlers[0].get().fire(mut settings, mut host)
	assert settings.custom_agent_form.len == 0 && host.pops == 1
}

fn test_scaffold_unique_names_exhaustion_and_source_search_algorithm() {
	mut settings := SettingsFile{}
	assert insert_scaffold(mut settings) == ?string('your_agent')
	assert insert_scaffold(mut settings) == ?string('your_agent_1')
	assert settings.agent_servers['your_agent'].path == 'path_to_executable'
	for i in 2 .. 255 { settings.agent_servers['your_agent_${i}'] = CustomAgentServerSettings{} }
	assert insert_scaffold(mut settings) == none
	assert settings.agent_servers.len == 255
	assert find_text_in_buffer('abc', 2, &BufferSnapshot{ text: 'xxabcxx' }) == ?BufferRange(BufferRange{ start: 2, end: 5 })
	assert find_text_in_buffer('aab', 0, &BufferSnapshot{ text: 'aaab' }) == none
	assert find_text_in_buffer('é', 2, &BufferSnapshot{ text: 'xxé' }) == ?BufferRange(BufferRange{ start: 2, end: 3 })
	assert find_text_in_buffer('', 3, &BufferSnapshot{ text: 'abc' }) == ?BufferRange(BufferRange{ start: 3, end: 3 })
}

fn test_async_scaffold_pending_workspace_closure_and_selection() {
	mut host := TestHost{
		pending_polls: 1
		snapshot_text: 'your_agent_1'
		parsed:        SettingsFile{
			has_agent_servers: true
			agent_servers:     {
				'your_agent': CustomAgentServerSettings{}
			}
		}
	}
	mut workspace := ent(8)
	mut task := add_custom_agent_settings_entry(workspace.downgrade())
	assert !task.poll(mut host)!
	assert task.stage == .waiting
	workspace.drop()
	assert task.poll(mut host)!
	assert task.stage == .complete && host.edits_applied == 1
	assert host.selected == [BufferRange{ start: 0, end: 12 }]
	assert 'your_agent_1' in host.parsed.agent_servers
	assert task.poll(mut host)! && host.polls == 2
	for ix in 0 .. host.created.len {
		assert host.created[ix].upgrade() == none, 'completed task retained native entity ${ix}'
	}
}

fn test_async_scaffold_errors_non_editor_no_edits_and_cancellation() {
	mut host := TestHost{}
	mut workspace := ent(8)
	mut closed := add_custom_agent_settings_entry(workspace.downgrade())
	workspace.drop()
	closed.poll(mut host) or { assert err.msg() == 'workspace has been dropped' }
	assert host.polls == 0
	for mode in 0 .. 5 {
		owner := ent(10)
		mut task := add_custom_agent_settings_entry(owner.downgrade())
		mut h := TestHost{ opened_is_editor: mode != 0, parse_error: mode == 1, edits_error: mode == 2, no_edits: mode == 3, has_singleton: mode != 4 }
		assert task.poll(mut h)!
		assert h.selected.len == 0
		if mode == 1 || mode == 2 {
			assert h.errors.len == 1
		}
	}
	mut cancel_host := TestHost{ pending_polls: 99 }
	{
		owner := ent(11)
		mut task := add_custom_agent_settings_entry(owner.downgrade())
		assert !task.poll(mut cancel_host)!
	}
	assert cancel_host.created.len == 1
	assert cancel_host.created[0].upgrade() == none
}

fn exercise_native_lifetimes(mut host TestHost) WeakEntity {
	mut settings := SettingsWindow{ entity: host.fresh(), external_agent_add_focus_handle: host.fresh() }
	weak := settings.entity.downgrade()
	open_custom_agent_form(mut settings, none, mut host)
	{
		scroll := host.fresh()
		page := render_custom_agent_form_page(&settings, &scroll, mut host)
		assert page.children.len == 1
		popover := render_add_agent_popover(&settings, mut host)
		menu := open_add_agent_menu(&popover.children[0].menus[0])
		assert menu.children.len == 5
	}
	settings.custom_agent_form = []CustomAgentForm{}
	return weak
}

fn test_native_editor_focus_tree_and_weak_capture_lifetimes() {
	mut host := TestHost{}
	weak := exercise_native_lifetimes(mut host)
	assert weak.upgrade() == none
	for ix in 0 .. host.created.len {
		assert host.created[ix].upgrade() == none, 'retained native entity ${ix}'
	}
	assert host.created.len > 10
}

fn test_shared_id_survives_form_snapshot_then_expires_after_save() {
	mut host := TestHost{}
	mut settings := window()
	id := agent_id('original')
	weak := id.owner.downgrade()
	open_custom_agent_form(mut settings, ExistingAgent{ id: id, settings: CustomAgentServerSettings{ path: 'exe', default_mode: 'ask' } }, mut host)
	save_custom_agent_form(mut settings, mut host)
	assert settings.custom_agent_form.len == 0
	assert weak.upgrade() == none
}
