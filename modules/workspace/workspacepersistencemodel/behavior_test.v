module workspacepersistencemodel

import sync.arc

#include "@VMODROOT/modules/workspace/workspacepersistencemodel/test_support.h"
fn C.wm_reset()
fn C.wm_release(u64, bool)
fn C.wm_released(u64, bool) int
fn C.wm_runtime_release()
fn C.wm_runtime_released() int

struct TestPane implements IClone { mut: items []u64 pinned uint active ?u64 preview ?u64 }
struct TestData implements IClone {
mut:
	panes map[u64]TestPane
	next_pane u64 = 100
	events []string
	logs []string
	await_fail []u64
	workspace_fail_at int
	workspace_begins int
	pane_fail_at int
	pane_begins int
	dead_workspace bool
	dead_panes []u64
	read_fail bool
	index_missing bool
	removed []u64
}
struct Harness implements Owned { mut: data shared TestData }
struct FakeNative implements Owned, Drop { mut: h arc.Arc[Harness] @[required] }
fn (mut api FakeNative) drop() { C.wm_runtime_release(); api.h.drop() }
fn (_ &FakeNative) release(_ NativeKind, id u64, weak bool) { C.wm_release(id, weak) }
fn (_ &FakeNative) downgrade(_ NativeKind, id u64) u64 { return id }
fn (api &FakeNative) upgrade(kind NativeKind, id u64) ?u64 {
	h := api.h.get(); rlock h.data {
		if (kind == .workspace && h.data.dead_workspace) || (kind == .pane && id in h.data.dead_panes) { return none }
	}; return id
}
fn (api &FakeNative) begin_workspace_update(_ u64) ! {
	mut h := api.h.get(); lock h.data {
		h.data.workspace_begins++
		if h.data.workspace_fail_at > 0 && h.data.workspace_begins == h.data.workspace_fail_at { return error('workspace update failed') }
	}
}
fn (_ &FakeNative) end_workspace_update(_ u64) {}
fn (api &FakeNative) add_pane(_ u64) u64 {
	mut h := api.h.get(); lock h.data {
		id := h.data.next_pane; h.data.next_pane++; h.data.panes[id] = TestPane{}
		h.data.events << 'new:${id}'; return id
	}
}
fn (api &FakeNative) force_remove_pane(_ u64, pane u64) {
	mut h := api.h.get(); lock h.data { h.data.removed << pane; h.data.panes.delete(pane) }
}
fn (api &FakeNative) begin_pane_update(_ u64) ! {
	mut h := api.h.get(); lock h.data {
		h.data.pane_begins++
		if h.data.pane_fail_at > 0 && h.data.pane_begins == h.data.pane_fail_at { return error('pane update failed') }
	}
}
fn (_ &FakeNative) end_pane_update(_ u64) {}
fn (api &FakeNative) start_item(kind &string, _ u64, _ u64, _ i64, item u64) u64 {
	mut h := api.h.get(); lock h.data { h.data.events << 'start:${*kind}:${item}' }; return item + 1000
}
fn (api &FakeNative) await_item(job u64) !u64 {
	item := job - 1000; mut h := api.h.get()
	lock h.data { h.data.events << 'await:${item}'; if item in h.data.await_fail { return error('item failed ${item}') } }
	return item
}
fn (_ &FakeNative) item_id(item u64) u64 { return item }
fn (api &FakeNative) set_pinned_count(pane u64, count uint) {
	mut h := api.h.get(); lock h.data {
		mut p := h.data.panes[pane].clone(); p.pinned = count; h.data.panes[pane] = p
		h.data.events << 'pinned:${pane}:${count}'
	}
}
fn (api &FakeNative) add_item(pane u64, item u64, activate bool, focus bool) {
	mut h := api.h.get(); lock h.data {
		mut p := h.data.panes[pane].clone(); p.items << item; if activate { p.active = item }; h.data.panes[pane] = p
		h.data.events << 'add:${pane}:${item}:${activate}:${focus}'
	}
}
fn (api &FakeNative) index_for_item(pane u64, item u64) ?uint {
	h := api.h.get(); rlock h.data {
		if h.data.index_missing { return none }
		for i, id in h.data.panes[pane].items { if id == item { return uint(i) } }
	}; return none
}
fn (api &FakeNative) activate_item(pane u64, index uint, activate_pane bool, focus bool) {
	mut h := api.h.get(); lock h.data {
		mut p := h.data.panes[pane].clone(); p.active = p.items[index]; h.data.panes[pane] = p
		h.data.events << 'activate:${pane}:${index}:${activate_pane}:${focus}'
	}
}
fn (api &FakeNative) set_preview_item_id(pane u64, item u64) {
	mut h := api.h.get(); lock h.data { mut p := h.data.panes[pane].clone(); p.preview = item; h.data.panes[pane] = p }
}
fn (api &FakeNative) pane_items_len(pane u64) !int {
	h := api.h.get(); rlock h.data { if h.data.read_fail { return error('pane read failed') }; return h.data.panes[pane].items.len }
}
fn (api &FakeNative) log_error(message &string) { mut h := api.h.get(); lock h.data { h.data.logs << message.clone() } }
fn harness(data TestData) arc.Arc[Harness] { return arc.new(Harness{data: data}) }
fn make_runtime(h &arc.Arc[Harness]) Runtime { return unsafe { runtime(FakeNative{h: h.clone()}) } }
fn capture_state(h &arc.Arc[Harness]) TestData { cell := h.get(); rlock cell.data { return cell.data.clone() } }
fn native(context &Runtime, kind NativeKind, id u64) Native { return unsafe { admit_native(context, kind, id) } }
fn restore(context &Runtime, group SerializedPaneGroup) []RestoredGroup {
	workspace := native(context, .workspace, 1); project := native(context, .project, 2)
	return group.deserialize(&project, 42, workspace.downgrade(), context.clone()).run()
}

struct TestPaths {}
fn (_ &TestPaths) serialize(paths &PathList) SerializedPathList {
	return SerializedPathList{paths: if paths.paths.len > 0 { paths.paths[0].bytes.bytestr() } else { '' }, order: '0'}
}
fn (_ &TestPaths) deserialize(paths &SerializedPathList) PathList {
	return PathList{paths: [NativePath{bytes: paths.paths.bytes()}], order: [u64(0)]}
}
struct TestStatement implements Owned {
mut:
	values []SqlValue
	indices []i32
	kinds []ColumnKind
	position int
	stride i32 = 1
	fail_at int = -1
}
fn (mut statement TestStatement) bind(value SqlValue, index i32) !i32 {
	if statement.indices.len == statement.fail_at { return error('bind failed') }
	statement.indices << index; statement.values << value; return index + statement.stride
}
fn (mut statement TestStatement) column(kind ColumnKind, index i32) !ColumnValue {
	if statement.position == statement.fail_at { return error('column failed') }
	statement.indices << index; statement.kinds << kind
	value := statement.values[statement.position].clone(); statement.position++
	return ColumnValue{value: value, next_index: index + statement.stride}
}

fn test_project_groups_remote_kinds_defaults_and_arc_string_sharing() {
	for kind in [RemoteConnectionKind.ssh, .wsl, .docker] { assert deserialize_remote_connection_kind(kind.serialize()) or { panic('kind') } == kind }
	assert deserialize_remote_connection_kind('SSH') == none && deserialize_remote_connection_kind('other') == none
	codec := PathListCodec(TestPaths{})
	key := ProjectGroupKey{host: RemoteConnectionOptions{payload: [u8(1), 2]}, paths: PathList{paths: [NativePath{bytes: '/p'.bytes()}], order: [u64(0)]}}
	saved := project_group_from_group(&key, false, &codec)
	assert saved.path_list.paths == '/p' && !saved.expanded
	state := saved.into_restored_state(&codec)
	assert state.key.paths.paths[0].bytes == '/p'.bytes() && !state.expanded
	assert (state.key.host or { panic('host') }).payload == [u8(1), 2]
	local := project_group_from_group(&ProjectGroupKey{}, true, &codec)
	assert local.location.remote == none && project_group_key_from(local, &codec).host == none
	assert default_expanded() && SerializedProjectGroup{}.expanded
	assert MultiWorkspaceState{}.active_workspace_id == none && !MultiWorkspaceState{}.sidebar_open
	item := new_item('Terminal', 100000, false, false); copy := item.clone()
	assert item.kind.strong_count() == 2 && *copy.kind.view() == 'Terminal'
	drop_owned(copy); assert item.kind.strong_count() == 1
	assert item == new_item('Terminal', 100000, false, false)
}

fn test_dock_columns_null_defaults_order_next_index_and_error_short_circuit() {
	mut statement := TestStatement{stride: 2, values: [SqlValue{}, SqlValue{kind: .text, text: 'Terminal'}, SqlValue{},
		SqlValue{kind: .boolean, boolean: true}, SqlValue{}, SqlValue{kind: .boolean, boolean: true}, SqlValue{}, SqlValue{}, SqlValue{}]}
	docks := dock_structure_column(mut statement, 3)!
	assert docks.next_index == 21 && statement.indices == [i32(3), 5, 7, 9, 11, 13, 15, 17, 19]
	assert !docks.value.left.visible && !docks.value.left.zoom
	assert docks.value.left.active_panel == ?string('Terminal') && docks.value.right.visible && docks.value.right.zoom
	mut bound := TestStatement{stride: 2}
	assert docks.value.bind(mut bound, 4)! == 22 && bound.values.len == 9
	assert bound.values[1].text == 'Terminal' && bound.values[4].kind == .null
	mut failure := TestStatement{fail_at: 1}
	if _ := docks.value.bind(mut failure, 0) { assert false } else { assert err.msg() == 'bind failed' }
	assert failure.values.len == 1
	mut bad_column := TestStatement{values: [SqlValue{}], fail_at: 1}
	if _ := dock_structure_column(mut bad_column, 0) { assert false } else { assert err.msg() == 'column failed' }
	assert bad_column.indices == [i32(0)]
}

fn test_serialized_item_bind_column_and_static_count() {
	item := new_item('Editor', ~u64(0), true, false)
	mut statement := TestStatement{stride: 3}
	assert serialized_item_column_count() == 4 && item.bind(mut statement, 2)! == 14
	assert statement.indices == [i32(2), 5, 8, 11] && statement.values[1].identifier == ~u64(0)
	mut reader := TestStatement{values: statement.values.clone(), stride: 3}
	decoded := serialized_item_column(mut reader, 2)!
	assert decoded.next_index == 14 && decoded.value.item_id == ~u64(0)
	assert *decoded.value.kind.view() == 'Editor' && decoded.value.active && !decoded.value.preview
}

struct Visit implements Owned { mut: ids []u64 }
fn (mut visit Visit) update(mut pane SerializedPane) { for item in pane.children { visit.ids << item.item_id }; pane.active = true }
fn test_merge_removes_opened_ids_corrects_only_replaced_pinned_items_and_traverses_in_order() {
	saved := split_group(.vertical, [pane_group(new_pane([new_item('A', 1, false, false), new_item('B', 2, false, false), new_item('C', 3, false, false)], true, 2)),
		pane_group(new_pane([new_item('D', 4, false, false)], true, 8))], [f32(1), 2])
	opened := pane_group(new_pane([new_item('E', 2, false, false), new_item('F', 4, false, false)], true, 0))
	mut merged := saved.with_panes_opened_while_restoring(opened)
	assert merged.kind == .group && merged.axis.axis == .horizontal && merged.flexes == none
	assert merged.children[0].children[0].pane.children.map(it.item_id) == [u64(1), 3]
	assert merged.children[0].children[0].pane.pinned_count == 1 && !merged.children[0].children[0].pane.active
	assert merged.children[0].children[1].pane.pinned_count == 7
	mut visit := Visit{}; merged.for_each_pane(mut visit)
	assert visit.ids == [u64(1), 3, 2, 4]
}
fn test_merge_empty_opened_tree_does_not_override_saved_active_pane() {
	saved := pane_group(new_pane([new_item('A', 1, false, false)], true, 1))
	merged := saved.with_panes_opened_while_restoring(pane_group(new_pane([]SerializedItem{}, true, 0)))
	assert merged.kind == .pane && merged.pane.active && merged.pane.pinned_count == 1
}

struct TestRow implements Owned, Drop { key u32 id u64 mut: text string }
fn (mut row TestRow) drop() { C.wm_release(row.id, false); unsafe { row.text.free() } }
fn row_key(row &TestRow) u32 { return row.key }
fn path_order(a &NativePath, b &NativePath) int {
	left := a.bytes.bytestr().replace('//', '/'); right := b.bytes.bytestr().replace('//', '/')
	return if left < right { -1 } else if left > right { 1 } else { 0 }
}
fn test_saved_rows_order_path_equivalence_duplicate_suppression_and_moves_without_clone() {
	C.wm_reset()
	mut rows := Rows[TestRow]{}
	rows.insert(shared_path('/a/b'.bytes()), [TestRow{key: 1, id: 801, text: 'old'.clone()}], path_order)
	mut saved := Rows[TestRow]{}
	saved.insert(shared_path('/z'.bytes()), [TestRow{key: 2, id: 805, text: 'last'.clone()}], path_order)
	saved.insert(shared_path('/a//b'.bytes()), [TestRow{key: 1, id: 802, text: 'duplicate'.clone()},
		TestRow{key: 2, id: 803, text: 'new'.clone()}, TestRow{key: 2, id: 804, text: 'again'.clone()}], path_order)
	add_saved_rows(mut rows, saved, row_key, path_order)
	assert rows.path_count() == 2 && rows.entries[0].values.len == 2
	assert rows.entries[0].values[0].text == 'old' && rows.entries[0].values[1].text == 'new'
	assert rows.entries[1].values[0].text == 'last'
	assert C.wm_released(802, false) == 1
	assert C.wm_released(804, false) == 1
	drop_owned(rows)
	for id in [u64(801), 802, 803, 804, 805] { assert C.wm_released(id, false) == 1 }
}

fn test_restore_keeps_failed_slots_and_pins_successful_prefix_before_adds() {
	h := harness(TestData{await_fail: [u64(2)]}); context := make_runtime(&h)
	root := pane_group(new_pane([new_item('A', 1, false, true), new_item('A', 2, true, false), new_item('A', 3, true, true), new_item('A', 4, false, false)], true, 3))
	result := restore(&context, root)
	assert result.len == 1 && result[0].items.len == 4 && result[0].items[1].values.len == 0 && result[0].active[0].id() == 100
	state := capture_state(&h)
	assert state.events[1..9] == ['start:A:1', 'start:A:2', 'start:A:3', 'start:A:4', 'await:1', 'await:2', 'await:3', 'await:4']
	assert state.panes[100].pinned == 2 && state.panes[100].items == [u64(1), 3, 4]
	assert state.panes[100].active == ?u64(3) && state.panes[100].preview == ?u64(3)
	assert state.events.index('pinned:100:2') < state.events.index('add:100:1:true:true')
	assert state.logs == ['item failed 2']
}
fn test_failed_last_active_and_preview_keep_native_defaults_without_fallback() {
	h := harness(TestData{await_fail: [u64(2)]}); context := make_runtime(&h)
	result := restore(&context, pane_group(new_pane([new_item('A', 1, true, true), new_item('A', 2, true, true), new_item('A', 3, false, false)], false, 99)))
	assert result.len == 1
	state := capture_state(&h)
	assert state.panes[100].active == ?u64(3) && state.panes[100].preview == none && state.panes[100].pinned == 2
	assert state.events.filter(it.starts_with('activate:')).len == 0
}
fn test_recursive_groups_await_children_in_order_skip_empty_panes_and_keep_first_active() {
	h := harness(TestData{await_fail: [u64(1), 3]}); context := make_runtime(&h)
	root := split_group(.vertical, [pane_group(new_pane([new_item('A', 1, false, false)], true, 0)),
		pane_group(new_pane([new_item('A', 2, false, false), new_item('A', 3, false, false)], true, 0)),
		pane_group(new_pane([new_item('A', 4, false, false)], true, 0))], [f32(1), 2, 3])
	result := restore(&context, root)
	assert result.len == 1 && result[0].member.kind == .group && result[0].member.axis == .vertical
	assert result[0].active[0].id() == 101 && result[0].items.len == 3 && result[0].items[1].values.len == 0
	state := capture_state(&h)
	assert state.removed == [u64(100)] && state.events.index('await:3') < state.events.index('start:A:4')
	h2 := harness(TestData{}); context2 := make_runtime(&h2)
	collapsed := restore(&context2, split_group(.vertical, [pane_group(new_pane([new_item('A', 8, false, false)], false, 0))], none))
	assert collapsed[0].member.kind == .pane
	assert restore(&context2, split_group(.horizontal, []SerializedPaneGroup{}, none)).len == 0
}
fn test_start_update_failure_cancels_started_jobs_and_context_is_preserved() {
	C.wm_reset(); h := harness(TestData{pane_fail_at: 2}); context := make_runtime(&h)
	result := restore(&context, pane_group(new_pane([new_item('A', 1, false, false), new_item('A', 2, false, false)], false, 0)))
	assert result.len == 0
	state := capture_state(&h)
	assert state.events == ['new:100', 'start:A:1'] && state.logs == ['Could not deserialize pane): pane update failed']
	assert C.wm_released(1001, false) == 1
}
fn test_creation_read_removal_and_post_join_update_failures() {
	h := harness(TestData{workspace_fail_at: 1}); context := make_runtime(&h)
	assert restore(&context, pane_group(SerializedPane{})).len == 0 && capture_state(&h).logs == ['workspace update failed']
	h2 := harness(TestData{read_fail: true}); context2 := make_runtime(&h2)
	assert restore(&context2, pane_group(new_pane([new_item('A', 1, false, false)], false, 0))).len == 0
	assert capture_state(&h2).logs == ['pane read failed']
	h3 := harness(TestData{workspace_fail_at: 2}); context3 := make_runtime(&h3)
	assert restore(&context3, pane_group(SerializedPane{})).len == 0 && capture_state(&h3).logs == ['workspace update failed']
	h4 := harness(TestData{pane_fail_at: 3}); context4 := make_runtime(&h4)
	assert restore(&context4, pane_group(new_pane([new_item('A', 1, false, false)], false, 0))).len == 0
	assert capture_state(&h4).events == ['new:100', 'start:A:1', 'await:1', 'pinned:100:0']
}
fn test_source_borrowed_pane_future_and_native_task_release() {
	C.wm_reset(); h := harness(TestData{panes: {u64(100): TestPane{}}}); context := make_runtime(&h)
	workspace := native(&context, .workspace, 701); project := native(&context, .project, 702); pane := native(&context, .pane, 100)
	weak := pane.downgrade()
	serialized := new_pane([new_item('A', 5, true, false)], true, 1)
	future := serialized.deserialize_to(&project, &weak, 42, workspace.downgrade(), context.clone())
	assert project.strong_count() == 2
	items := future.run()!
	assert items.len == 1 && capture_state(&h).panes[100].pinned == 1
	group_task := pane_group(SerializedPane{}).deserialize(&project, 1, workspace.downgrade(), context.clone())
	assert project.strong_count() == 2
	drop_owned(group_task); assert project.strong_count() == 1
	drop_owned(items); drop_owned(weak); drop_owned(pane); drop_owned(workspace); drop_owned(project)
	assert context.inner.strong_count() == 1
	assert C.wm_released(5, false) == 1 && C.wm_released(1005, false) == 1
	drop_owned(context)
	assert C.wm_runtime_released() == 1
	assert C.wm_released(702, false) == 1
	h2 := harness(TestData{}); context2 := make_runtime(&h2)
	completed := restore(&context2, split_group(.horizontal, [
		pane_group(new_pane([new_item('A', 8, false, false)], true, 0)),
		pane_group(new_pane([new_item('A', 9, false, false)], false, 0))], none))
	assert completed.len == 1
	drop_owned(completed)
	assert context2.inner.strong_count() == 1
	drop_owned(context2)
	assert C.wm_runtime_released() == 2
}
