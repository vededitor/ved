module debuggerpersistence

import sync.arc

struct MemoryStore {
mut:
	values map[string]string
	fail_read bool
	errors []string
}
fn (mut store MemoryStore) write_kvp(key string, value string) ! { store.values[key] = value }
fn (store &MemoryStore) read_kvp(key &string) !StoredValue {
	if store.fail_read { return error('read unavailable') }
	if value := store.values[*key] { return StoredValue{found: true, text: value.clone()} }
	return StoredValue{}
}
fn (mut store MemoryStore) log_error(message &string) { store.errors << message.clone() }

fn layout() SerializedLayout {
	return SerializedLayout{dock_axis: .vertical, panes: SerializedPaneLayout{is_group: true, axis: .horizontal,
		flexes: [f32(0.4), 0.6], children: [
		SerializedPaneLayout{pane: SerializedPane{children: [.console, .variables], active_item: .variables}},
		SerializedPaneLayout{pane: SerializedPane{children: [.memory_view], active_item: none}},
	]}}
}

fn test_rust_json_round_trip_and_storage_key() {
	value := layout()
	encoded := encode_layout(&value)
	assert encoded.contains('"Group":{"axis":"Horizontal"')
	assert encoded.contains('"Pane":{"children":["Console","Variables"],"active_item":"Variables"}')
	decoded := decode_layout(&encoded) or { panic(err) }
	assert encode_layout(&decoded) == encoded
	mut store := MemoryStore{}
	serialize_pane_layout('test-adapter', layout(), mut store) or { panic(err) }
	assert 'debugger_panel_-test-adapter' in store.values
	name := 'test-adapter'
	loaded := get_serialized_layout(&name, mut store) or { panic('missing persisted layout') }
	assert loaded.panes.children.len == 2
	store.values['debugger_panel_-test-adapter'] = '{broken'
	assert get_serialized_layout(&name, mut store) == none
	store.fail_read = true
	assert get_serialized_layout(&name, mut store) == none
	assert store.errors == ['read unavailable']
}

fn test_capabilities_names_and_malformed_layout() {
	assert all().len == 8
	assert !DebuggerPaneItem.modules.is_supported(&Capabilities{})
	assert DebuggerPaneItem.modules.is_supported(&Capabilities{supports_modules_request: true})
	assert DebuggerPaneItem.console.is_supported(&Capabilities{})
	assert DebuggerPaneItem.breakpoint_list.to_shared_string() == 'Breakpoints'
	assert from_item(.loaded_sources) == 'Sources'
	assert DebuggerPaneItem.memory_view.tab_tooltip() == 'Allows inspection of memory contents'
	bad := '{"dock_axis":"Horizontal","panes":{"Pane":{"children":["bogus"]}}}'
	if _ := decode_layout(&bad) { assert false } else { assert err.msg().contains('invalid debugger pane item') }
}

struct TestPaneHost {
mut:
	next_id u64 = 1
	added []DebuggerPaneItem
	constructors []SubViewConstructor
	active []int
	focus_requests []u64
}
fn (mut host TestPaneHost) new_debugger_pane(workspace arc.Weak[WorkspaceIdentity], project arc.Arc[ProjectIdentity]) arc.Arc[PaneIdentity] {
	assert workspace.upgrade() != none
	assert project.get().id == 2
	id := host.next_id
	host.next_id++
	return arc.new(PaneIdentity{id: id})
}
fn (_ &TestPaneHost) subscribe_pane(id u64) Subscription { return subscription(id, empty_release) }
fn (mut host TestPaneHost) focus_handle(id u64) u64 { host.focus_requests << id; return id + 100 }
fn (mut host TestPaneHost) new_sub_view(request SubViewRequest) arc.Arc[SubViewIdentity] {
	host.constructors << request.constructor
	assert request.pane.upgrade() != none
	assert request.running.upgrade() != none
	return arc.new(SubViewIdentity{id: request.entity.get().id, kind: request.kind})
}
fn (mut host TestPaneHost) add_item(_ u64, view arc.Arc[SubViewIdentity], activate bool, focus bool) {
	assert !activate && !focus
	host.added << view.get().kind
}
fn (mut host TestPaneHost) activate_item(_ u64, index int, focus bool, local bool) {
	assert !focus && !local
	host.active << index
}
fn views() Views {
	return Views{frames: arc.new(ViewIdentity{id: 1}), variables: arc.new(ViewIdentity{id: 2}),
		breakpoints: arc.new(ViewIdentity{id: 3}), modules: arc.new(ViewIdentity{id: 4}),
		loaded_sources: arc.new(ViewIdentity{id: 5}), console: arc.new(ViewIdentity{id: 6}),
		terminal: arc.new(ViewIdentity{id: 7}), memory: arc.new(ViewIdentity{id: 8})}
}

fn test_deserialization_inverts_groups_collapses_empty_children_and_restores_active_item() {
	workspace := arc.new(WorkspaceIdentity{id: 1})
	weak_workspace := workspace.downgrade()
	project := arc.new(ProjectIdentity{id: 2})
	running := arc.new(RunningIdentity{id: 3})
	weak_running := running.downgrade()
	all_views := views()
	mut subscriptions := map[u64]Subscription{}
	mut host := TestPaneHost{}
	serialized := layout()
	member := deserialize_layout(serialized, true, &weak_workspace, &project, &weak_running,
		&all_views, mut subscriptions, mut host) or { panic('missing layout') }
	assert member.is_group && member.axis == .vertical && member.members.len == 2
	assert subscriptions.len == 2
	assert host.added == [.console, .variables, .memory_view]
	assert host.active == [1, 0]
	assert host.constructors == [.console, .generic, .generic]
	assert host.focus_requests == [u64(2), 8]
	empty := SerializedPaneLayout{is_group: true}
	assert deserialize_pane_layout(empty, false, &weak_workspace, &project, &weak_running,
		&all_views, mut subscriptions, mut host) == none
	single := SerializedPaneLayout{is_group: true, children: [SerializedPaneLayout{is_group: true}, SerializedPaneLayout{}]}
	collapsed := deserialize_pane_layout(single, false, &weak_workspace, &project, &weak_running,
		&all_views, mut subscriptions, mut host) or { panic('missing single pane') }
	assert !collapsed.is_group
}

struct TestPaneReader {}
fn (_ TestPaneReader) read_pane(_ u64) PaneSnapshot {
	return PaneSnapshot{items: [?DebuggerPaneItem(.console), none, ?DebuggerPaneItem(.frames)], active_item: .frames}
}
fn test_serialization_excludes_unrelated_pane_items() {
	member := Member{pane: pane_handle(arc.new(PaneIdentity{id: 1}))}
	reader := TestPaneReader{}
	serialized := build_serialized_layout(&member, .horizontal, &reader)
	assert serialized.panes.pane.children == [.console, .frames]
	assert (serialized.panes.pane.active_item or { panic('missing active') }) == .frames
}
