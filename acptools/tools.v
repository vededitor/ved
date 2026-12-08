module acptools

import sync.arc

pub struct Identity implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut value Identity) drop() { value.release(value.id) }

pub fn identity(id u64) arc.Arc[Identity] { return arc.new(Identity{ id: id }) }

pub struct Lease implements Drop {
pub:
	id        u64
	marker    arc.Arc[Identity]
	release   fn (u64) = no_release
	on_detach fn (u64) = no_release
mut:
	detached bool
}

pub fn lease(id u64) Lease { return Lease{ id: id, marker: identity(id) } }

fn (mut value Lease) detach() {
	value.detached = true
	value.on_detach(value.id)
}

fn (mut value Lease) drop() {
	if !value.detached { value.release(value.id) }
	value.marker.drop()
}

pub enum JsonKind {
	null_
	boolean
	number
	string_
	array_
	object_
}

// serde_json::Value is a missing sibling type. Numeric text is kept exact so
// u64/i64 values are never rounded through a floating-point bridge.
pub struct JsonValue implements IClone {
pub:
	kind    JsonKind
	boolean bool
	text    string
	array   []JsonValue
	object  map[string]JsonValue
}

pub fn json_string(text string) JsonValue { return JsonValue{ kind: .string_, text: text } }

pub fn json_number(text string) JsonValue { return JsonValue{ kind: .number, text: text } }

pub struct ProtocolError implements IClone {
pub:
	code    i64
	message string
	data    []JsonValue
}

pub enum ParamsKind {
	absent
	value
	error_
}

pub struct Params implements IClone {
pub:
	kind  ParamsKind
	value JsonValue
	error ProtocolError
}

pub enum RequestIdKind {
	number
	string_
}

// Numeric IDs use canonical decimal text from the protocol decoder, preserving
// its entire integer range and distinguishing numeric IDs from string IDs.
pub struct RequestId implements IClone {
pub:
	kind   RequestIdKind
	number string = '0'
	text   string
}

pub fn (id &RequestId) display() string {
	return if id.kind == .number { id.number.clone() } else { id.text.clone() }
}

fn (id &RequestId) key() string {
	return if id.kind == .number { 'n:${id.number}' } else { 's:${id.text}' }
}

pub enum Direction {
	incoming
	outgoing
	stderr
}

pub enum ContentKind {
	request
	response
	notification
	stderr
}

pub enum MessageType {
	request
	response
	notification
	stderr
}

pub struct DebugMessage implements IClone {
pub:
	direction Direction
	kind      ContentKind
	id        RequestId
	method    string
	params    Params
	line      string
}

pub struct Message implements IClone {
pub:
	name         string
	request_id   []RequestId
	direction    Direction
	message_type MessageType
	params       Params
pub mut:
	collapsed_params_md []arc.Arc[Identity]
	expanded_params_md  []arc.Arc[Identity]
}

pub struct ActiveConnection implements IClone {
pub:
	agent_id   string
	connection arc.Arc[Identity]
}

pub struct DebugSubscription {
pub:
	backlog  []DebugMessage
	receiver arc.Arc[Identity]
}

pub struct StreamCallback implements IClone {
pub:
	tools    arc.Weak[Core]
	agent_id string
}

pub struct StreamTask implements Drop {
pub:
	receiver arc.Arc[Identity]
	lease    Lease
}

fn (mut task StreamTask) drop() {
	task.lease.drop()
	task.receiver.drop()
}

struct WatchedConnection {
	agent_id   string
	connection arc.Arc[Identity]
	list_state arc.Arc[Identity]
	task       StreamTask
mut:
	messages                 []Message
	incoming_request_methods map[string]string
	outgoing_request_methods map[string]string
}

pub enum ConnectionStatus {
	connected
	connecting
	disconnected
}

pub enum ObserverKind {
	workspace
	connection_store
}

pub enum Action {
	none
	open_logs
	select_connection
	restart
	clear
	toggle_message
	render_message
}

struct State {
mut:
	workspace                     arc.Weak[Identity]
	project                       arc.Arc[Identity]
	focus                         arc.Arc[Identity]
	expanded                      map[int]bool
	watched                       []WatchedConnection
	selected_connection           ?string
	connection_store              []arc.Arc[Identity]
	workspace_subscription        []Lease
	connection_store_subscription []Lease
}

pub struct Core implements Drop {
pub:
	id u64
mut:
	state shared State
}

fn (mut core Core) drop() {
	// Shared-state cleanup is explicit: native handles and stream leases must
	// be released when the last actual tools owner (including a toolbar) leaves.
	lock core.state {
		core.state.watched = []WatchedConnection{}
		core.state.connection_store = []arc.Arc[Identity]{}
		core.state.workspace_subscription = []Lease{}
		core.state.connection_store_subscription = []Lease{}
		core.state.selected_connection = none
		core.state.expanded.clear()
		core.state.workspace.drop()
		core.state.project.drop()
		core.state.focus.drop()
	}
}

pub struct AcpTools implements IClone {
pub:
	core arc.Arc[Core]
}

pub struct PanelServices {
pub:
	fs               arc.Arc[Identity]
	thread_store     arc.Arc[Identity]
	connection_store arc.Arc[Identity]
}

pub struct Theme {
pub:
	editor_text_size     f32
	text_style           string
	buffer_font_family   string
	border               u32
	element_background   u32
	selection_background u32
	editor_background    u32
	syntax               arc.Arc[Identity]
}

pub interface Host {
	workspace_project(workspace_id u64) arc.Arc[Identity]
	workspace_connection_store(workspace_id u64) ?arc.Arc[Identity]
	workspace_panel_services(workspace_id u64) ?PanelServices
	active_acp_connections(store_id u64) []ActiveConnection
	connection_status(store_id u64, agent_id &string) ConnectionStatus
	project_languages(project_id u64) arc.Arc[Identity]
	serialize_json(value &JsonValue, pretty bool) !string
	error_json(value &ProtocolError) !JsonValue
	theme() Theme
mut:
	observe_new_workspaces() Lease
	register_workspace_action(workspace_id u64, action Action)
	new_view_id() u64
	new_focus() arc.Arc[Identity]
	observe(entity arc.Weak[Identity], tools arc.Weak[Core], kind ObserverKind) Lease
	add_to_active_pane(workspace_id u64, tools AcpTools, index ?int, focus bool)
	subscribe_debug_messages(connection &ActiveConnection) ?DebugSubscription
	start_debug_stream(receiver &arc.Arc[Identity], callback StreamCallback) Lease
	create_list(count int, alignment string, overdraw_px f32) arc.Arc[Identity]
	list_splice(list_id u64, start int, end int, count int)
	list_reset(list_id u64, count int)
	list_reveal(list_id u64, index int)
	create_markdown(text string, languages arc.Arc[Identity]) arc.Arc[Identity]
	create_agent_server(agent_id string, fs arc.Arc[Identity], threads arc.Arc[Identity]) arc.Arc[Identity]
	restart_connection(store_id u64, agent_id string, server arc.Arc[Identity])
	notify(view_id u64)
	log_error(message string)
}

pub fn initialize(mut host Host) {
	mut subscription := host.observe_new_workspaces()
	subscription.detach()
}

pub fn register_workspace_actions(workspace_id u64, mut host Host) {
	host.register_workspace_action(workspace_id, .open_logs)
}

pub fn open_acp_logs(workspace &arc.Arc[Identity], mut host Host) {
	mut stores := []arc.Arc[Identity]{}
	if store := host.workspace_connection_store(workspace.get().id) { stores << store }
	tools := new_tools(host.new_view_id(), workspace.downgrade(), host.workspace_project(workspace.get().id), stores, mut host)
	host.add_to_active_pane(workspace.get().id, tools, none, true)
}

pub fn new_tools(id u64, workspace arc.Weak[Identity], project arc.Arc[Identity], connection_store []arc.Arc[Identity], mut host Host) AcpTools {
	tools := AcpTools{
		core: arc.new(Core{
			id:    id
			state: State{ workspace: workspace, project: project, focus: host.new_focus() }
		})
	}
	observe_workspace(&tools, mut host)
	set_connection_store(&tools, connection_store, mut host)
	return tools
}

fn observe_workspace(tools &AcpTools, mut host Host) {
	core := tools.core.get()
	lock core.state {
		if workspace := core.state.workspace.upgrade() {
			core.state.workspace_subscription << host.observe(workspace.downgrade(), tools.core.downgrade(), .workspace)
		}
	}
}

fn store_matches(state &State, stores &[]arc.Arc[Identity]) bool {
	if state.connection_store.len != stores.len { return false }
	return state.connection_store.len == 0 || state.connection_store[0].get().id == (*stores)[0].get().id
}

pub fn set_connection_store(tools &AcpTools, connection_store []arc.Arc[Identity], mut host Host) {
	core := tools.core.get()
	lock core.state {
		if store_matches(&core.state, &connection_store) { return }
		core.state.connection_store = connection_store.clone()
		core.state.connection_store_subscription = []Lease{}
		if connection_store.len > 0 {
			core.state.connection_store_subscription << host.observe(connection_store[0].downgrade(), tools.core.downgrade(), .connection_store)
		}
		refresh_state(mut core.state, &tools.core, mut host)
	}
}

pub fn update_connection_store(tools &AcpTools, mut host Host) {
	workspace := workspace_handle(tools)
	mut stores := []arc.Arc[Identity]{}
	if workspace.len > 0 {
		if store := host.workspace_connection_store(workspace[0].get().id) { stores << store }
	}
	set_connection_store(tools, stores, mut host)
}

fn workspace_handle(tools &AcpTools) []arc.Arc[Identity] {
	core := tools.core.get()
	rlock core.state {
		if workspace := core.state.workspace.upgrade() { return [workspace] }
	}
	return []arc.Arc[Identity]{}
}

pub fn observed_change(tools &arc.Weak[Core], kind ObserverKind, mut host Host) {
	owner := tools.upgrade() or { return }
	view := AcpTools{ core: owner }
	match kind {
		.workspace { update_connection_store(&view, mut host) }
		.connection_store { refresh_connections(&view, mut host) }
	}
}

pub fn refresh_connections(tools &AcpTools, mut host Host) {
	core := tools.core.get()
	lock core.state {
		refresh_state(mut core.state, &tools.core, mut host)
	}
}

fn current_connections(state &State, host &Host) []ActiveConnection {
	if state.connection_store.len == 0 { return []ActiveConnection{} }
	return host.active_acp_connections(state.connection_store[0].get().id)
}

fn has_same_connection(active &[]ActiveConnection, watched &WatchedConnection) bool {
	for index in 0 .. active.len {
		if (*active)[index].agent_id == watched.agent_id && arc.ptr_eq(&(*active)[index].connection, &watched.connection) {
			return true
		}
	}
	return false
}

fn watched_index(state &State, agent_id &string) ?int {
	for index in 0 .. state.watched.len {
		if state.watched[index].agent_id == *agent_id { return index }
	}
	return none
}

fn refresh_state(mut state State, owner &arc.Arc[Core], mut host Host) {
	active := current_connections(&state, &host)
	for index := state.watched.len - 1; index >= 0; index-- {
		if !has_same_connection(&active, &state.watched[index]) { state.watched.delete(index) }
	}
	for index in 0 .. active.len {
		if old_index := watched_index(&state, &active[index].agent_id) {
			if arc.ptr_eq(&state.watched[old_index].connection, &active[index].connection) {
				continue
			}
		}
		subscription := host.subscribe_debug_messages(&active[index]) or { continue }
		task := host.start_debug_stream(&subscription.receiver, StreamCallback{ tools: owner.downgrade(), agent_id: active[index].agent_id.clone() })
		mut watched := WatchedConnection{
			agent_id:   active[index].agent_id.clone()
			connection: active[index].connection.clone()
			list_state: host.create_list(0, 'Bottom', 2048)
			task:       StreamTask{ receiver: subscription.receiver.clone(), lease: task }
		}
		for message in subscription.backlog {
			push_stream_message_for_connection(mut watched, &state.project, message.clone(), mut host)
		}
		state.watched << watched
	}
	if selected := selected_agent(&state) {
		if !should_keep_selected(&state, &selected, &host) { state.selected_connection = none }
	}
	if state.selected_connection == none && state.watched.len > 0 {
		state.selected_connection = state.watched[0].agent_id.clone()
	}
	state.expanded.clear()
	host.notify(owner.get().id)
}

fn selected_agent(state &State) ?string {
	if id := state.selected_connection { return id.clone() }
	return none
}

pub fn should_keep_selected_connection(tools &AcpTools, agent_id &string, host &Host) bool {
	core := tools.core.get()
	rlock core.state {
		return should_keep_selected(&core.state, agent_id, host)
	}
}

fn should_keep_selected(state &State, agent_id &string, host &Host) bool {
	if watched_index(state, agent_id) != none { return true }
	return state.connection_store.len > 0 && host.connection_status(state.connection_store[0].get().id, agent_id) != .disconnected
}

pub fn select_connection(tools &AcpTools, agent_id ?string, mut host Host) {
	core := tools.core.get()
	lock core.state {
		if core.state.selected_connection == agent_id { return }
		core.state.selected_connection = agent_id
		core.state.expanded.clear()
		host.notify(core.id)
	}
}

pub fn restart_selected_connection(tools &AcpTools, mut host Host) {
	core := tools.core.get()
	rlock core.state {
		agent_id := selected_agent(&core.state) or { return }
		workspace := core.state.workspace.upgrade() or { return }
		services := host.workspace_panel_services(workspace.get().id) or { return }
		server := host.create_agent_server(agent_id.clone(), services.fs.clone(), services.thread_store.clone())
		host.restart_connection(services.connection_store.get().id, agent_id, server)
	}
}

pub fn selected_connection_status(tools &AcpTools, host &Host) ?ConnectionStatus {
	core := tools.core.get()
	rlock core.state {
		return status_for_state(&core.state, host)
	}
}

fn status_for_state(state &State, host &Host) ?ConnectionStatus {
	selected := selected_agent(state) or { return none }
	if state.connection_store.len == 0 { return none }
	return host.connection_status(state.connection_store[0].get().id, &selected)
}

pub struct ConnectionView implements IClone {
pub:
	core     arc.Arc[Core]
	agent_id string
}

// An owning read view retains the actual state, not a raw reference into an
// array that refresh_connections may resize. Accessors return cloned values.
pub fn selected_watched_connection(tools &AcpTools) ?ConnectionView {
	core := tools.core.get()
	rlock core.state {
		index := selected_index(&core.state) or { return none }
		return ConnectionView{ core: tools.core.clone(), agent_id: core.state.watched[index].agent_id.clone() }
	}
}

fn selected_index(state &State) ?int {
	selected := selected_agent(state) or { return none }
	return watched_index(state, &selected)
}

// This index is used only while the caller holds the state's exclusive lock.
fn selected_watched_connection_mut(state &State) ?int { return selected_index(state) }

pub fn (view &ConnectionView) messages() ?[]Message {
	core := view.core.get()
	rlock core.state {
		index := watched_index(&core.state, &view.agent_id) or { return none }
		return core.state.watched[index].messages.clone()
	}
}

pub fn connection_menu_entries(tools &AcpTools) []string {
	core := tools.core.get()
	rlock core.state {
		return menu_entries(&core.state)
	}
}

fn menu_entries(state &State) []string {
	mut entries := []string{}
	for index in 0 .. state.watched.len { entries << state.watched[index].agent_id.clone() }
	entries.sort()
	return entries
}

pub fn selected_connection_label(tools &AcpTools) string {
	core := tools.core.get()
	rlock core.state {
		return connection_label(&core.state)
	}
}

fn connection_label(state &State) string {
	return selected_agent(state) or { 'No connection selected'.to_owned() }
}

pub struct MarkdownStyle {
pub:
	base_text_style      string
	selection_background u32
	syntax               arc.Arc[Identity]
	overflow_x_scroll    bool
	font_family          string
	font_size            f32
	copy_button          string
	wrap_button          string
	border               bool
}

pub struct Node {
pub:
	kind             string
	id               string
	label            string
	icon             string
	color            string
	icon_size        string
	tooltip          string
	checked          bool
	check_position   string
	disabled         bool
	action           Action
	agent_id         ?string
	message_index    int
	group            string
	styles           []string
	text_size        f32
	border_color     u32
	background       u32
	hover_background u32
	hover_opacity    f32
	visible_on_hover string
	copy_text        string
	processor        []arc.Weak[Core]
	focus            []arc.Arc[Identity]
	markdown         []arc.Arc[Identity]
	markdown_style   []MarkdownStyle
	list_state       []arc.Arc[Identity]
	children         []Node
}

pub fn connection_menu(tools &AcpTools) Node {
	core := tools.core.get()
	rlock core.state {
		return connection_menu_for_state(&core.state, &tools.core)
	}
}

fn connection_menu_for_state(state &State, owner &arc.Arc[Core]) Node {
	mut nodes := []Node{}
	fill_connection_menu(state, owner, mut nodes)
	return Node{ kind: 'context_menu', children: nodes }
}

fn fill_connection_menu(state &State, owner &arc.Arc[Core], mut nodes []Node) {
	entries := menu_entries(state)
	if entries.len == 0 {
		nodes << Node{ kind: 'entry', label: 'No active connections' }
		return
	}
	for entry in entries {
		nodes << Node{
			kind:           'toggleable_entry'
			label:          entry.clone()
			checked:        state.selected_connection == ?string(entry)
			check_position: 'Start'
			action:         .select_connection
			agent_id:       entry.clone()
			processor:      [owner.downgrade()]
		}
	}
}

pub fn select_menu_connection(token &arc.Weak[Core], agent_id string, mut host Host) {
	owner := token.upgrade() or { return }
	tools := AcpTools{ core: owner }
	select_connection(&tools, agent_id, mut host)
}

pub fn push_stream_message(tools &AcpTools, agent_id &string, message DebugMessage, mut host Host) {
	core := tools.core.get()
	lock core.state {
		index := watched_index(&core.state, agent_id) or { return }
		project := core.state.project.clone()
		push_stream_message_for_connection(mut core.state.watched[index], &project, message, mut host)
		host.notify(core.id)
	}
}

// One native receive step. A closed receiver ends the loop; a failed weak view
// update is logged and the next receive is still allowed, as in the source.
pub fn stream_receive(callback &StreamCallback, message ?DebugMessage, mut host Host) bool {
	value := message or { return false }
	owner := callback.tools.upgrade() or {
		host.log_error('ACP tools view was released'.to_owned())
		return true
	}
	tools := AcpTools{ core: owner }
	push_stream_message(&tools, &callback.agent_id, value.clone(), mut host)
	return true
}

pub fn serialize_observed_messages(tools &AcpTools, host &Host) ?string {
	core := tools.core.get()
	rlock core.state {
		return serialize_state(&core.state, host)
	}
}

fn serialize_state(state &State, host &Host) ?string {
	index := selected_index(state) or { return none }
	mut messages := []JsonValue{}
	fill_serialized_messages(&state.watched[index], host, mut messages)
	value := JsonValue{ kind: .array_, array: messages }
	return host.serialize_json(&value, true) or { none }
}

fn fill_serialized_messages(connection &WatchedConnection, host &Host, mut messages []JsonValue) {
	for message in connection.messages {
		params := match message.params.kind {
			.value { message.params.value.clone() }
			.absent { JsonValue{} }
			.error_ { host.error_json(&message.params.error) or { continue } }
		}
		id := message_id_json(&message)
		messages << JsonValue{
			kind:   .object_
			object: {
				'_direction': json_string(message.direction.str())
				'_type':      json_string(message_type_text(message.message_type).to_lower())
				'id':         id
				'method':     json_string(message.name.clone())
				'params':     params
			}
		}
	}
}

fn message_id_json(message &Message) JsonValue {
	if message.request_id.len == 0 { return JsonValue{} }
	if message.request_id[0].kind == .number {
		return json_number(message.request_id[0].number.clone())
	}
	return json_string(message.request_id[0].text.clone())
}

pub fn clear_messages(tools &AcpTools, mut host Host) {
	core := tools.core.get()
	lock core.state {
		index := selected_watched_connection_mut(&core.state) or { return }
		core.state.watched[index].messages = []Message{}
		host.list_reset(core.state.watched[index].list_state.get().id, 0)
		core.state.watched[index].incoming_request_methods.clear()
		core.state.watched[index].outgoing_request_methods.clear()
		core.state.expanded.clear()
		host.notify(core.id)
	}
}

pub fn toggle_message(tools &AcpTools, index int, mut host Host) {
	core := tools.core.get()
	lock core.state {
		if core.state.expanded[index] {
			core.state.expanded.delete(index)
		} else {
			core.state.expanded[index] = true
			project := core.state.project.clone()
			connection := selected_watched_connection_mut(&core.state) or { return }
			if index < 0 || index >= core.state.watched[connection].messages.len { return }
			languages := host.project_languages(project.get().id)
			expanded(mut core.state.watched[connection].messages[index], &languages, mut host)
			host.list_reveal(core.state.watched[connection].list_state.get().id, index)
		}
		host.notify(core.id)
	}
}

pub fn render_message(tools &AcpTools, index int, host &Host) Node {
	core := tools.core.get()
	rlock core.state {
		connection := selected_index(&core.state) or { return Node{ kind: 'empty' } }
		if index < 0 || index >= core.state.watched[connection].messages.len {
			return Node{ kind: 'empty' }
		}
		return render_message_node(&core.state.watched[connection].messages[index], index, core.state.expanded[index], &tools.core, host)
	}
}

fn render_message_node(message &Message, index int, is_expanded bool, owner &arc.Arc[Core], host &Host) Node {
	theme := host.theme()
	mut header := []Node{}
	fill_message_header(message, mut header)
	mut content := []Node{}
	content << Node{
		kind:          'h_flex'
		id:            'acp-log-message-header:${index}'
		styles:        ['w_full', 'gap_2', 'flex_shrink_0', 'cursor_pointer']
		action:        .toggle_message
		message_index: index
		processor:     [owner.downgrade()]
		children:      header
	}
	fill_message_markdown(message, is_expanded, &theme, mut content)
	return Node{
		kind:             'v_flex'
		id:               index.str()
		group:            'message'
		styles:           ['font_buffer', 'w_full', 'py_3', 'pl_4', 'pr_5', 'gap_2', 'items_start',
			'border_b_1']
		text_size:        theme.editor_text_size
		border_color:     theme.border
		hover_background: theme.element_background
		hover_opacity:    0.5
		children:         content
	}
}

fn fill_message_header(message &Message, mut children []Node) {
	icon, color := match message.direction {
		.incoming { 'ArrowDown', 'Error' }
		.outgoing { 'ArrowUp', 'Success' }
		.stderr { 'Warning', 'Warning' }
	}
	children << Node{ kind: 'icon', icon: icon, color: color, icon_size: 'Small' }
	children << Node{ kind: 'label', label: message.name.clone(), color: 'Muted', styles: ['buffer_font'] }
	children << Node{ kind: 'div', styles: ['flex_1'] }
	children << Node{ kind: 'div', visible_on_hover: 'message', children: [Node{ kind: 'chip', label: message_type_text(message.message_type) }] }
	if message.request_id.len > 0 {
		children << Node{ kind: 'div', children: [Node{ kind: 'chip', label: message.request_id[0].display() }] }
	}
}

fn fill_message_markdown(message &Message, is_expanded bool, theme &Theme, mut children []Node) {
	// I'm aware using markdown is a hack. Trying to get something working for the demo.
	// Will clean up soon!
	if is_expanded && message.expanded_params_md.len == 0 { return }
	if !is_expanded && message.collapsed_params_md.len == 0 { return }
	markdown := if is_expanded {
		message.expanded_params_md[0].clone()
	} else {
		message.collapsed_params_md[0].clone()
	}
	children << Node{
		kind:     'div'
		styles:   ['pl_6', 'w_full']
		children: [Node{
			kind:           'markdown'
			markdown:       [markdown]
			markdown_style: [MarkdownStyle{
				base_text_style:      theme.text_style.clone()
				selection_background: theme.selection_background
				syntax:               theme.syntax.clone()
				overflow_x_scroll:    true
				font_family:          theme.buffer_font_family.clone()
				font_size:            theme.editor_text_size * 0.8
				copy_button:          if is_expanded { 'VisibleOnHover' } else { 'Hidden' }
				wrap_button:          'Hidden'
				border:               false
			}]
		}]
	}
}

fn take_method(mut methods map[string]string, id &RequestId) string {
	key := id.key()
	if key !in methods { return '[unrecognized response]'.to_owned() }
	method := methods[key].clone()
	methods.delete(key)
	return method
}

fn push_stream_message_for_connection(mut connection WatchedConnection, project &arc.Arc[Identity], stream DebugMessage, mut host Host) {
	languages := host.project_languages(project.get().id)
	index := connection.messages.len
	mut request_ids := []RequestId{}
	mut method := ''.to_owned()
	mut message_type := MessageType.request
	mut params := Params{}
	match stream.kind {
		.request {
			if stream.direction == .stderr { return }
			if stream.direction == .incoming {
				connection.incoming_request_methods[stream.id.key()] = stream.method.clone()
			} else {
				connection.outgoing_request_methods[stream.id.key()] = stream.method.clone()
			}
			request_ids << stream.id.clone()
			method = stream.method.clone()
			params = stream.params.clone()
		}
		.response {
			if stream.direction == .stderr { return }
			method = if stream.direction == .incoming {
				take_method(mut connection.outgoing_request_methods, &stream.id)
			} else {
				take_method(mut connection.incoming_request_methods, &stream.id)
			}
			request_ids << stream.id.clone()
			message_type = .response
			params = stream.params.clone()
		}
		.notification {
			method = stream.method.clone()
			message_type = .notification
			params = stream.params.clone()
		}
		.stderr {
			method = 'stderr'.to_owned()
			message_type = .stderr
			params = Params{ kind: .value, value: json_string(stream.line.clone()) }
		}
	}
	mut collapsed := []arc.Arc[Identity]{}
	fill_collapsed_params(&params, &languages, mut host, mut collapsed)
	connection.messages << Message{
		name:                method
		request_id:          request_ids
		direction:           stream.direction
		message_type:        message_type
		params:              params
		collapsed_params_md: collapsed
	}
	host.list_splice(connection.list_state.get().id, index, index, 1)
}

fn fill_collapsed_params(params &Params, languages &arc.Arc[Identity], mut host Host, mut output []arc.Arc[Identity]) {
	match params.kind {
		.value { output << collapsed_params_md(&params.value, languages, mut host) }
		.absent {}
		.error_ {
			value := host.error_json(&params.error) or { return }
			output << collapsed_params_md(&value, languages, mut host)
		}
	}
}

pub fn expanded(mut message Message, language_registry &arc.Arc[Identity], mut host Host) {
	mut params_md := []arc.Arc[Identity]{}
	fill_expanded_params(&message.params, language_registry, mut host, mut params_md)
	message.expanded_params_md = params_md.clone()
}

fn fill_expanded_params(params &Params, languages &arc.Arc[Identity], mut host Host, mut output []arc.Arc[Identity]) {
	match params.kind {
		.value { output << expanded_params_md(&params.value, languages, mut host) }
		.error_ {
			value := host.error_json(&params.error) or {
				host.log_error(err.msg())
				return
			}
			output << expanded_params_md(&value, languages, mut host)
		}
		.absent {}
	}
}

pub fn collapsed_params_md(params &JsonValue, language_registry &arc.Arc[Identity], mut host Host) arc.Arc[Identity] {
	json := host.serialize_json(params, false) or { '' }
	mut spaced := []rune{cap: json.len + json.len / 4}
	for ch in json.runes() {
		match ch {
			`{` {
				spaced << `{`
				spaced << ` `
			}
			`}` {
				spaced << ` `
				spaced << `}`
			}
			`:` {
				spaced << `:`
				spaced << ` `
			}
			`,` {
				spaced << `,`
				spaced << ` `
			}
			else { spaced << ch }
		}
	}
	return host.create_markdown('```json\n${spaced.string()}\n```', language_registry.clone())
}

pub fn expanded_params_md(params &JsonValue, language_registry &arc.Arc[Identity], mut host Host) arc.Arc[Identity] {
	json := host.serialize_json(params, true) or { '' }
	return host.create_markdown('```json\n${json}\n```', language_registry.clone())
}

pub fn message_type_text(kind MessageType) string {
	return match kind {
		.request { 'Request'.to_owned() }
		.response { 'Response'.to_owned() }
		.notification { 'Notification'.to_owned() }
		.stderr { 'Stderr'.to_owned() }
	}
}

pub fn tab_content_text(tools &AcpTools, _ int) string {
	core := tools.core.get()
	rlock core.state {
		if index := selected_index(&core.state) {
			return 'ACP: ${core.state.watched[index].agent_id}'
		}
		return 'ACP: Disconnected'.to_owned()
	}
}

pub fn tab_icon() Node { return Node{ kind: 'icon', icon: 'Thread' } }

pub fn focus_handle(tools &AcpTools) arc.Arc[Identity] {
	core := tools.core.get()
	rlock core.state {
		return core.state.focus.clone()
	}
}

pub fn render(tools &AcpTools, host &Host) Node {
	core := tools.core.get()
	rlock core.state {
		return render_state(&core.state, &tools.core, host)
	}
}

fn render_state(state &State, owner &arc.Arc[Core], host &Host) Node {
	mut has_messages := false
	if index := selected_index(state) { has_messages = state.watched[index].messages.len > 0 }
	mut can_restart := false
	if status := status_for_state(state, host) { can_restart = status != .connecting }
	copied := serialize_state(state, host) or { ''.to_owned() }
	theme := host.theme()
	return Node{
		kind:       'v_flex'
		styles:     ['track_focus', 'size_full']
		focus:      [state.focus.clone()]
		background: theme.editor_background
		children:   [
			Node{
				kind:         'h_flex'
				styles:       ['w_full', 'px_3', 'py_2', 'items_center', 'justify_between', 'gap_2',
					'border_b_1']
				border_color: theme.border
				children:     [
					Node{ kind: 'dropdown', id: 'acp-connection-selector', label: connection_label(state), styles: ['Subtle'], disabled: state.watched.len == 0, children: [connection_menu_for_state(state, owner)] },
					Node{
						kind:     'h_flex'
						styles:   ['gap_2']
						children: [
							Node{ kind: 'icon_button', id: 'restart_connection', icon: 'RotateCw', icon_size: 'Small', tooltip: 'Restart Connection', disabled: !can_restart, action: .restart, processor: [owner.downgrade()] },
							Node{ kind: 'copy_button', id: 'copy-all-messages', copy_text: copied, tooltip: 'Copy All Messages', disabled: !has_messages },
							Node{ kind: 'icon_button', id: 'clear_messages', icon: 'Trash', icon_size: 'Small', tooltip: 'Clear Messages', disabled: !has_messages, action: .clear, processor: [owner.downgrade()] },
						]
					},
				]
			},
			render_connection_content(state, owner, host),
		]
	}
}

fn centered_message(label string) Node {
	return Node{ kind: 'h_flex', styles: ['size_full', 'justify_center', 'items_center'], label: label }
}

fn render_connection_content(state &State, owner &arc.Arc[Core], host &Host) Node {
	if index := selected_index(state) {
		if state.watched[index].messages.len == 0 {
			return centered_message('No messages recorded yet')
		}
		return Node{
			kind:       'div'
			styles:     ['size_full', 'flex_grow_1', 'vertical_scrollbar']
			list_state: [state.watched[index].list_state.clone()]
			children:   [Node{ kind: 'list', styles: ['Auto', 'size_full'], list_state: [state.watched[index].list_state.clone()], action: .render_message, processor: [owner.downgrade()] }]
		}
	}
	if status := status_for_state(state, host) {
		if status == .connecting {
			return centered_message('Reconnecting to ${connection_label(state)}')
		}
	}
	return centered_message('No active connection')
}

pub fn activate(token &arc.Weak[Core], action Action, index int, mut host Host) {
	owner := token.upgrade() or { return }
	tools := AcpTools{ core: owner }
	match action {
		.restart { restart_selected_connection(&tools, mut host) }
		.clear { clear_messages(&tools, mut host) }
		.toggle_message { toggle_message(&tools, index, mut host) }
		else {}
	}
}

pub struct Toolbar {
pub mut:
	acp_tools []AcpTools
}

pub fn new_toolbar() Toolbar { return Toolbar{} }

pub fn render_toolbar(_ &Toolbar) Node { return Node{ kind: 'empty' } }

pub enum ToolbarLocation {
	hidden
}

pub struct ActivePaneItem implements IClone {
pub:
	is_acp_tools bool
	tools        []AcpTools
}

pub fn set_active_pane_item(mut toolbar Toolbar, item &ActivePaneItem, toolbar_id u64, mut host Host) ToolbarLocation {
	if item.is_acp_tools && item.tools.len > 0 {
		toolbar.acp_tools = [item.tools[0].clone()]
		host.notify(toolbar_id)
		return .hidden
	}
	had_tools := toolbar.acp_tools.len > 0
	toolbar.acp_tools = []AcpTools{}
	if had_tools { host.notify(toolbar_id) }
	return .hidden
}
