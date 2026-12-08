module acptools

import json2
import sync.arc

struct Observer {
	kind   ObserverKind
	entity arc.Weak[Identity]
	tools  arc.Weak[Core]
	marker arc.Weak[Identity]
}

struct StreamJob {
	callback StreamCallback
	receiver arc.Weak[Identity]
	marker   arc.Weak[Identity]
}

struct MarkdownRecord {
	text   string
	marker arc.Weak[Identity]
}

struct MockHost {
mut:
	serial        u64               = 1000
	project       arc.Arc[Identity] = identity(2)
	store         []arc.Arc[Identity]
	fs            arc.Arc[Identity] = identity(3)
	threads       arc.Arc[Identity] = identity(4)
	syntax        arc.Arc[Identity] = identity(5)
	active        []ActiveConnection
	backlogs      map[u64][]DebugMessage
	unsupported   map[u64]bool
	statuses      map[string]ConnectionStatus
	observers     []Observer
	streams       []StreamJob
	markdown      []MarkdownRecord
	events        []string
	added         []AcpTools
	panel_present bool = true
	json_failure  bool
}

fn (mut host MockHost) next() u64 {
	host.serial++
	return host.serial
}

fn (host &MockHost) workspace_project(_ u64) arc.Arc[Identity] { return host.project.clone() }

fn (host &MockHost) workspace_connection_store(_ u64) ?arc.Arc[Identity] {
	if host.store.len == 0 { return none }
	return host.store[0].clone()
}

fn (host &MockHost) workspace_panel_services(_ u64) ?PanelServices {
	if !host.panel_present || host.store.len == 0 { return none }
	return PanelServices{ fs: host.fs.clone(), thread_store: host.threads.clone(), connection_store: host.store[0].clone() }
}

fn (host &MockHost) active_acp_connections(_ u64) []ActiveConnection { return host.active.clone() }

fn (host &MockHost) connection_status(_ u64, id &string) ConnectionStatus {
	return host.statuses[*id] or { ConnectionStatus.disconnected }
}

fn (host &MockHost) project_languages(project_id u64) arc.Arc[Identity] {
	assert project_id == 2
	return identity(6)
}

fn encode_json(value &JsonValue, pretty bool, depth int) !string {
	match value.kind {
		.null_ { return 'null'.to_owned() }
		.boolean { return value.boolean.str() }
		.number { return value.text.clone() }
		.string_ { return json2.encode(value.text, escape_unicode: false, time_as_unix: true) }
		.array_ {
			if value.array.len == 0 { return '[]'.to_owned() }
			mut parts := []string{}
			for index in 0 .. value.array.len {
				encoded := encode_json(&value.array[index], pretty, depth + 1)!
				parts << if pretty { '  '.repeat(depth + 1) + encoded } else { encoded.clone() }
			}
			if pretty { return '[\n' + parts.join(',\n') + '\n' + '  '.repeat(depth) + ']' }
			return '[' + parts.join(',') + ']'
		}
		.object_ {
			if value.object.len == 0 { return '{}'.to_owned() }
			mut keys := value.object.keys()
			keys.sort()
			mut parts := []string{}
			for key in keys {
				item := value.object[key] or { panic('missing JSON key') }
				encoded := encode_json(&item, pretty, depth + 1)!
				parts << if pretty {
					'  '.repeat(depth + 1) + json2.encode(key,
						escape_unicode: false
						time_as_unix:   true
					) + ': ' + encoded
				} else {
					json2.encode(key, escape_unicode: false, time_as_unix: true) + ':' + encoded
				}
			}
			if pretty { return '{\n' + parts.join(',\n') + '\n' + '  '.repeat(depth) + '}' }
			return '{' + parts.join(',') + '}'
		}
	}
}

fn (host &MockHost) serialize_json(value &JsonValue, pretty bool) !string {
	if host.json_failure { return error('serialization failed') }
	return encode_json(value, pretty, 0)
}

fn (host &MockHost) error_json(value &ProtocolError) !JsonValue {
	if value.code == -999 { return error('error cannot be serialized') }
	mut fields := {
		'code':    json_number(value.code.str())
		'message': json_string(value.message.clone())
	}
	if value.data.len > 0 { fields['data'] = value.data[0].clone() }
	return JsonValue{ kind: .object_, object: fields }
}

fn (host &MockHost) theme() Theme {
	return Theme{ editor_text_size: 2.0, text_style: 'native-text-style', buffer_font_family: 'Mono', border: 0x11, element_background: 0x22, selection_background: 0x33, editor_background: 0x44, syntax: host.syntax.clone() }
}

fn (mut host MockHost) observe_new_workspaces() Lease {
	host.events << 'observe-new'
	return lease(host.next())
}

fn (mut host MockHost) register_workspace_action(workspace u64, action Action) {
	host.events << 'register:${workspace}:${action}'
}

fn (mut host MockHost) new_view_id() u64 { return host.next() }

fn (mut host MockHost) new_focus() arc.Arc[Identity] { return identity(host.next()) }

fn (mut host MockHost) observe(entity arc.Weak[Identity], tools arc.Weak[Core], kind ObserverKind) Lease {
	result := lease(host.next())
	host.observers << Observer{ kind: kind, entity: entity, tools: tools, marker: result.marker.downgrade() }
	return result
}

fn (mut host MockHost) add_to_active_pane(workspace u64, tools AcpTools, index ?int, focus bool) {
	assert index == none && focus
	host.events << 'add:${workspace}'
	host.added << tools
}

fn backlog_for(host &MockHost, id u64) []DebugMessage {
	if values := host.backlogs[id] { return values.clone() }
	return []DebugMessage{}
}

fn (mut host MockHost) subscribe_debug_messages(connection &ActiveConnection) ?DebugSubscription {
	if host.unsupported[connection.connection.get().id] { return none }
	return DebugSubscription{ backlog: backlog_for(host, connection.connection.get().id), receiver: identity(host.next()) }
}

fn (mut host MockHost) start_debug_stream(receiver &arc.Arc[Identity], callback StreamCallback) Lease {
	result := lease(host.next())
	host.streams << StreamJob{ callback: callback, receiver: receiver.downgrade(), marker: result.marker.downgrade() }
	return result
}

fn (mut host MockHost) create_list(count int, alignment string, overdraw f32) arc.Arc[Identity] {
	assert count == 0 && alignment == 'Bottom' && overdraw == 2048
	return identity(host.next())
}

fn (mut host MockHost) list_splice(id u64, start int, end int, count int) {
	host.events << 'splice:${id}:${start}:${end}:${count}'
}

fn (mut host MockHost) list_reset(id u64, count int) { host.events << 'reset:${id}:${count}' }

fn (mut host MockHost) list_reveal(id u64, index int) { host.events << 'reveal:${id}:${index}' }

fn (mut host MockHost) create_markdown(text string, languages arc.Arc[Identity]) arc.Arc[Identity] {
	assert languages.get().id == 6
	result := identity(host.next())
	host.markdown << MarkdownRecord{ text: text, marker: result.downgrade() }
	return result
}

fn (mut host MockHost) create_agent_server(agent string, fs arc.Arc[Identity], threads arc.Arc[Identity]) arc.Arc[Identity] {
	assert fs.get().id == 3 && threads.get().id == 4
	host.events << 'server:${agent}'
	return identity(host.next())
}

fn (mut host MockHost) restart_connection(store u64, agent string, _ arc.Arc[Identity]) {
	host.events << 'restart:${store}:${agent}'
}

fn (mut host MockHost) notify(id u64) { host.events << 'notify:${id}' }

fn (mut host MockHost) log_error(message string) { host.events << 'error:${message}' }

fn configured_host() MockHost {
	return MockHost{
		store:    [identity(80)]
		active:   [ActiveConnection{ agent_id: 'Alpha', connection: identity(200) }]
		statuses: {
			'Alpha': ConnectionStatus.connected
		}
	}
}

fn make_tools(workspace &arc.Arc[Identity], mut host MockHost) AcpTools {
	return new_tools(1, workspace.downgrade(), host.project.clone(), host.store.clone(), mut host)
}

fn observed_messages(tools &AcpTools) []Message {
	view := selected_watched_connection(tools) or { return []Message{} }
	return view.messages() or { []Message{} }
}

fn notify_count(host &MockHost, id u64) int { return host.events.filter(it == 'notify:${id}').len }

fn debug_request(direction Direction, id i64, method string) DebugMessage {
	return DebugMessage{ direction: direction, kind: .request, id: RequestId{ number: id.str() }, method: method }
}

fn debug_response(direction Direction, id i64) DebugMessage {
	return DebugMessage{ direction: direction, kind: .response, id: RequestId{ number: id.str() } }
}

fn send(tools &AcpTools, message DebugMessage, mut host MockHost) {
	agent := 'Alpha'
	push_stream_message(tools, &agent, message, mut host)
}

fn expanded_at(tools &AcpTools, index int) bool {
	core := tools.core.get()
	rlock core.state {
		return core.state.expanded[index]
	}
}

fn test_initialization_store_identity_and_workspace_observation() {
	workspace := identity(10)
	mut host := configured_host()
	initialize(mut host)
	register_workspace_actions(10, mut host)
	assert host.events[..2] == ['observe-new', 'register:10:open_logs']
	tools := make_tools(&workspace, mut host)
	assert host.observers.len == 2 && host.observers[0].kind == .workspace && host.observers[1].kind == .connection_store
	assert connection_menu_entries(&tools) == ['Alpha'] && selected_connection_label(&tools) == 'Alpha'
	count := notify_count(&host, 1)
	set_connection_store(&tools, host.store.clone(), mut host)
	assert notify_count(&host, 1) == count && host.observers.len == 2
	host.store = [identity(81)]
	callback := host.observers[0].tools.clone()
	observed_change(&callback, .workspace, mut host)
	assert host.observers.len == 3 && host.observers[1].marker.upgrade() == none
	open_acp_logs(&workspace, mut host)
	assert host.added.len == 1 && host.events.last() == 'add:10'
	assert tab_icon().icon == 'Thread'
	assert focus_handle(&tools).get().id > 1000
}

fn test_connection_pointer_identity_replacement_unsupported_stream_and_retention() {
	workspace := identity(10)
	mut host := configured_host()
	host.backlogs[200] = [debug_request(.outgoing, 1, 'start')]
	tools := make_tools(&workspace, mut host)
	assert observed_messages(&tools).len == 1 && host.streams.len == 1
	refresh_connections(&tools, mut host)
	assert host.streams.len == 1
	host.active = [ActiveConnection{ agent_id: 'Alpha', connection: identity(200) },
		ActiveConnection{ agent_id: 'Beta', connection: identity(300) }]
	host.unsupported[300] = true
	refresh_connections(&tools, mut host)
	assert host.streams.len == 2 && host.streams[0].marker.upgrade() == none && host.streams[0].receiver.upgrade() == none
	assert connection_menu_entries(&tools) == ['Alpha']
	host.unsupported[300] = false
	refresh_connections(&tools, mut host)
	assert connection_menu_entries(&tools) == ['Alpha', 'Beta'] && host.streams.len == 3
	held_view := selected_watched_connection(&tools) or { panic('missing view') }
	set_connection_store(&tools, []arc.Arc[Identity]{}, mut host)
	assert held_view.messages() == none
	assert connection_menu_entries(&tools).len == 0 && selected_connection_label(&tools) == 'No connection selected'
	assert host.streams[1].marker.upgrade() == none && host.streams[2].marker.upgrade() == none
}

fn test_selection_keeps_connecting_agents_and_clears_expansion_on_refresh() {
	workspace := identity(10)
	mut host := configured_host()
	tools := make_tools(&workspace, mut host)
	host.statuses['Pending'] = .connecting
	select_connection(&tools, 'Pending', mut host)
	refresh_connections(&tools, mut host)
	assert selected_connection_label(&tools) == 'Pending' && tab_content_text(&tools, 0) == 'ACP: Disconnected'
	assert selected_connection_status(&tools, &host) == ?ConnectionStatus(.connecting)
	node := render(&tools, &host)
	assert node.children[1].label == 'Reconnecting to Pending'
	assert node.children[0].children[1].children[0].disabled
	host.statuses['Pending'] = .connected
	refresh_connections(&tools, mut host)
	assert selected_connection_label(&tools) == 'Pending'
	host.statuses['Pending'] = .disconnected
	refresh_connections(&tools, mut host)
	assert selected_connection_label(&tools) == 'Alpha'
	count := notify_count(&host, 1)
	select_connection(&tools, 'Alpha', mut host)
	assert notify_count(&host, 1) == count
	toggle_message(&tools, 30, mut host)
	assert expanded_at(&tools, 30) && notify_count(&host, 1) == count
	refresh_connections(&tools, mut host)
	assert !expanded_at(&tools, 30)
	assert tab_content_text(&tools, 10) == 'ACP: Alpha'
}

fn test_bidirectional_request_ids_response_consumption_and_stderr_filtering() {
	workspace := identity(10)
	mut host := configured_host()
	tools := make_tools(&workspace, mut host)
	send(&tools, debug_request(.incoming, 7, 'inbound'), mut host)
	send(&tools, debug_request(.outgoing, 7, 'outbound'), mut host)
	send(&tools, DebugMessage{ direction: .outgoing, kind: .request, id: RequestId{ kind: .string_, text: '7' }, method: 'string-id' }, mut host)
	send(&tools, debug_response(.incoming, 7), mut host)
	send(&tools, debug_response(.outgoing, 7), mut host)
	send(&tools, debug_response(.incoming, 7), mut host)
	send(&tools, DebugMessage{ direction: .incoming, kind: .response, id: RequestId{ kind: .string_, text: '7' } }, mut host)
	count := notify_count(&host, 1)
	send(&tools, debug_request(.stderr, 9, 'ignored'), mut host)
	send(&tools, debug_response(.stderr, 9), mut host)
	assert notify_count(&host, 1) == count + 2
	send(&tools, DebugMessage{ direction: .stderr, kind: .notification, method: 'notice' }, mut host)
	send(&tools, DebugMessage{ direction: .stderr, kind: .stderr, line: 'failure' }, mut host)
	messages := observed_messages(&tools)
	assert messages.len == 9
	assert messages[3].name == 'outbound' && messages[4].name == 'inbound'
	assert messages[5].name == '[unrecognized response]' && messages[6].name == 'string-id'
	assert messages[7].message_type == .notification && messages[7].request_id.len == 0
	assert messages[8].name == 'stderr' && messages[8].params.value.text == 'failure'
	assert host.events.filter(it.starts_with('splice:')).len == 9
	assert host.events.filter(it.starts_with('splice:')).last().ends_with(':8:8:1')
}

fn test_export_null_ids_error_conversion_filtering_and_serializer_failure() {
	workspace := identity(10)
	mut host := configured_host()
	tools := make_tools(&workspace, mut host)
	send(&tools, debug_request(.outgoing, -9, 'method'), mut host)
	serialized := serialize_observed_messages(&tools, &host) or { panic('missing serialization') }
	assert serialized == '[\n  {\n    "_direction": "outgoing",\n    "_type": "request",\n    "id": -9,\n    "method": "method",\n    "params": null\n  }\n]'
	send(&tools, DebugMessage{ direction: .incoming, kind: .response, id: RequestId{ number: '-9' }, params: Params{ kind: .error_, error: ProtocolError{ code: -32000, message: 'bad', data: [json_string('details')] } } }, mut host)
	send(&tools, DebugMessage{ direction: .incoming, kind: .response, id: RequestId{ number: '5' }, params: Params{ kind: .error_, error: ProtocolError{ code: -999, message: 'unserializable' } } }, mut host)
	send(&tools, DebugMessage{ direction: .stderr, kind: .stderr, line: 'é\nline' }, mut host)
	all := serialize_observed_messages(&tools, &host) or { panic('missing export') }
	assert all.count('"_direction"') == 3 && !all.contains('unserializable')
	assert all.contains('"code": -32000') && all.contains('"data": "details"')
	assert all.contains('"_type": "stderr"') && all.contains('"id": null')
	assert all.contains('é\\nline')
	host.json_failure = true
	assert serialize_observed_messages(&tools, &host) == none
	select_connection(&tools, none, mut host)
	assert serialize_observed_messages(&tools, &host) == none
}

fn test_markdown_spacing_including_quoted_punctuation_and_fallbacks() {
	mut host := configured_host()
	languages := identity(6)
	value := json_string('é{b}:c,d')
	compact := collapsed_params_md(&value, &languages, mut host)
	assert host.markdown[0].text == '```json\n"é{ b }: c, d"\n```'
	assert compact.strong_count() == 1
	object := JsonValue{
		kind:   .object_
		object: {
			'x': JsonValue{ kind: .array_, array: [json_number('1'), json_number('2')] }
		}
	}
	pretty := expanded_params_md(&object, &languages, mut host)
	assert host.markdown[1].text == '```json\n{\n  "x": [\n    1,\n    2\n  ]\n}\n```'
	assert pretty.strong_count() == 1
	host.json_failure = true
	fallback := collapsed_params_md(&object, &languages, mut host)
	assert host.markdown[2].text == '```json\n\n```' && fallback.strong_count() == 1
}

fn test_message_expansion_regenerates_markdown_and_preserves_render_details() {
	workspace := identity(10)
	mut host := configured_host()
	tools := make_tools(&workspace, mut host)
	send(&tools, DebugMessage{ direction: .outgoing, kind: .notification, method: 'update', params: Params{ kind: .value, value: json_string('hello') } }, mut host)
	row := render_message(&tools, 0, &host)
	assert row.kind == 'v_flex' && row.group == 'message' && row.text_size == 2
	assert row.hover_opacity == 0.5 && row.border_color == 0x11
	assert row.children[0].id == 'acp-log-message-header:0' && row.children[0].action == .toggle_message
	assert row.children[0].children[0].icon == 'ArrowUp' && row.children[0].children[0].color == 'Success'
	assert row.children[0].children[3].visible_on_hover == 'message'
	assert row.children[1].children[0].markdown_style[0].copy_button == 'Hidden'
	toggle_message(&tools, 0, mut host)
	assert expanded_at(&tools, 0) && host.markdown.len == 2
	expanded_row := render_message(&tools, 0, &host)
	style := &expanded_row.children[1].children[0].markdown_style[0]
	assert style.copy_button == 'VisibleOnHover' && style.wrap_button == 'Hidden' && !style.border
	assert style.font_size == f32(1.6) && style.font_family == 'Mono' && style.overflow_x_scroll
	assert style.selection_background == 0x33
	toggle_message(&tools, 0, mut host)
	toggle_message(&tools, 0, mut host)
	assert host.markdown.len == 3 && host.events.filter(it.starts_with('reveal:')).len == 2
	assert render_message(&tools, 999, &host).kind == 'empty'
	send(&tools, DebugMessage{ kind: .response, params: Params{ kind: .error_, error: ProtocolError{ code: -999 } } }, mut host)
	assert host.events.filter(it.starts_with('error:')).len == 0
	toggle_message(&tools, 1, mut host)
	assert 'error:error cannot be serialized' in host.events
}

fn test_clear_selected_only_resets_method_maps_and_missing_selection_behavior() {
	workspace := identity(10)
	mut host := configured_host()
	host.active << ActiveConnection{ agent_id: 'Beta', connection: identity(300) }
	tools := make_tools(&workspace, mut host)
	send(&tools, debug_request(.outgoing, 1, 'before-clear'), mut host)
	select_connection(&tools, 'Beta', mut host)
	other := 'Beta'
	push_stream_message(&tools, &other, debug_request(.incoming, 1, 'keep'), mut host)
	clear_messages(&tools, mut host)
	assert observed_messages(&tools).len == 0
	select_connection(&tools, 'Alpha', mut host)
	assert observed_messages(&tools).len == 1
	clear_messages(&tools, mut host)
	send(&tools, debug_response(.incoming, 1), mut host)
	assert observed_messages(&tools)[0].name == '[unrecognized response]'
	select_connection(&tools, 'Absent', mut host)
	toggle_message(&tools, 7, mut host)
	assert expanded_at(&tools, 7)
	count := notify_count(&host, 1)
	clear_messages(&tools, mut host)
	assert expanded_at(&tools, 7) && notify_count(&host, 1) == count
	assert host.events.filter(it.starts_with('reset:')).len == 2
}

fn test_restart_resolves_current_workspace_services_and_root_render_choices() {
	workspace := identity(10)
	mut host := configured_host()
	tools := make_tools(&workspace, mut host)
	root := render(&tools, &host)
	assert root.background == 0x44 && root.focus.len == 1
	assert root.children[0].children[0].id == 'acp-connection-selector' && !root.children[0].children[0].disabled
	assert root.children[1].label == 'No messages recorded yet'
	assert root.children[0].children[1].children[1].disabled && root.children[0].children[1].children[2].disabled
	host.store = [identity(81)]
	restart_selected_connection(&tools, mut host)
	assert host.events[host.events.len - 2..] == ['server:Alpha', 'restart:81:Alpha']
	host.panel_present = false
	count := host.events.len
	restart_selected_connection(&tools, mut host)
	assert host.events.len == count
	send(&tools, debug_request(.incoming, 1, 'method'), mut host)
	with_message := render(&tools, &host)
	assert with_message.children[1].children[0].kind == 'list'
	assert with_message.children[1].list_state[0].get().id == with_message.children[1].children[0].list_state[0].get().id
	assert !with_message.children[0].children[1].children[1].disabled
	assert with_message.children[0].children[1].children[1].copy_text.contains('"method": "method"')
	set_connection_store(&tools, []arc.Arc[Identity]{}, mut host)
	empty := render(&tools, &host)
	assert empty.children[0].children[0].disabled && empty.children[1].label == 'No active connection'
	assert connection_menu(&tools).children[0].label == 'No active connections'
}

fn retained_view(workspace &arc.Arc[Identity], mut toolbar Toolbar, mut host MockHost) (ConnectionView, arc.Weak[Core]) {
	tools := make_tools(workspace, mut host)
	send(&tools, debug_request(.outgoing, 1, 'retained'), mut host)
	item := ActivePaneItem{ is_acp_tools: true, tools: [tools.clone()] }
	assert set_active_pane_item(mut toolbar, &item, 90, mut host) == .hidden
	view := selected_watched_connection(&tools) or { panic('missing view') }
	return view, tools.core.downgrade()
}

fn drop_view(view ConnectionView) {
	assert view.core.strong_count() == 1
}

fn test_retained_state_toolbar_read_views_stream_callbacks_and_release() {
	workspace := identity(10)
	mut host := configured_host()
	mut toolbar := new_toolbar()
	view, weak := retained_view(&workspace, mut toolbar, mut host)
	assert view.core.strong_count() == 2 && host.project.strong_count() == 2
	assert view.messages() or { []Message{} }.len == 1
	assert render_toolbar(&toolbar).kind == 'empty'
	empty := ActivePaneItem{}
	set_active_pane_item(mut toolbar, &empty, 90, mut host)
	assert view.core.strong_count() == 1
	count := notify_count(&host, 90)
	set_active_pane_item(mut toolbar, &empty, 90, mut host)
	assert notify_count(&host, 90) == count
	drop_view(view)
	assert weak.upgrade() == none && host.project.strong_count() == 1
	assert host.streams[0].marker.upgrade() == none && host.streams[0].receiver.upgrade() == none
	assert host.observers[0].marker.upgrade() == none && host.observers[1].marker.upgrade() == none
	callback := host.streams[0].callback.clone()
	assert !stream_receive(&callback, none, mut host)
	assert stream_receive(&callback, debug_response(.incoming, 1), mut host)
	assert host.events.last() == 'error:ACP tools view was released'
	select_menu_connection(&weak, 'stale', mut host)
}
