module terminalpersistence

import sync.arc

#include "@VMODROOT/modules/terminal/terminalpersistence/test_support.h"

fn C.tp_reset()
fn C.tp_release(u64, bool)
fn C.tp_released(u64, bool) int
fn C.tp_runtime_release()
fn C.tp_runtime_released() int

struct TestPane implements IClone {
mut:
	items   []ItemSnapshot
	active  ?u64
	pinned  uint
	zoomed  bool
	focused bool
}

struct TestData implements IClone {
mut:
	panes          map[u64]TestPane
	center         []u64
	active         u64 = 10
	next_pane      u64 = 100
	events         []string
	logs           []string
	debug          []string
	start_fail     []u64
	await_fail     []u64
	panel_fail_at  int
	panel_begins   int
	pane_fail      []u64
	shell_fail     bool
	cwd_fail       bool
	dead_panel     bool
	dead_workspace bool
	index_missing  bool
	last_cwd       Paths
	write_error    string
	read_error     string
	queries        []Query
	row            Row
}

struct Harness implements Owned {
mut:
	data shared TestData
}

struct FakeNative implements Owned, Drop {
mut:
	h arc.Arc[Harness] @[required]
}

fn (mut api FakeNative) drop() {
	C.tp_runtime_release()
	api.h.drop()
}

fn (_ &FakeNative) release(_ NativeKind, id u64, weak bool) { C.tp_release(id, weak) }

fn (_ &FakeNative) downgrade(_ NativeKind, id u64) u64 { return id }

fn (api &FakeNative) upgrade(kind NativeKind, id u64) ?u64 {
	h := api.h.get()
	rlock h.data {
		if (kind == .panel && h.data.dead_panel) || (kind == .workspace && h.data.dead_workspace) {
			return none
		}
	}
	return id
}

fn (api &FakeNative) begin_panel_update(_ u64) ! {
	mut h := api.h.get()
	lock h.data {
		h.data.panel_begins++
		if h.data.panel_fail_at > 0 && h.data.panel_fail_at == h.data.panel_begins {
			return error('panel update failed')
		}
	}
}

fn (_ &FakeNative) end_panel_update(_ u64) {}

fn (api &FakeNative) begin_pane_update(pane u64) ! {
	h := api.h.get()
	rlock h.data {
		if pane in h.data.pane_fail { return error('pane update failed') }
	}
}

fn (_ &FakeNative) end_pane_update(_ u64) {}

fn (api &FakeNative) panel_active_pane(_ u64) u64 {
	h := api.h.get()
	rlock h.data {
		return h.data.active
	}
}

fn (api &FakeNative) panel_panes(_ u64) []u64 {
	h := api.h.get()
	rlock h.data {
		return h.data.center.clone()
	}
}

fn (api &FakeNative) pane_snapshot(id u64) PaneSnapshot {
	h := api.h.get()
	rlock h.data {
		p := h.data.panes[id] or { panic('missing pane ${id}') }
		return PaneSnapshot{ items: p.items.clone(), active_item: p.active, pinned_count: p.pinned, zoomed: p.zoomed, focused: p.focused }
	}
}

fn (api &FakeNative) new_terminal_pane(_ u64, _ u64, zoomed bool) u64 {
	mut h := api.h.get()
	lock h.data {
		id := h.data.next_pane
		h.data.next_pane++
		h.data.panes[id] = TestPane{ zoomed: zoomed }
		h.data.events << 'new:${id}:${zoomed}'
		return id
	}
}

fn (api &FakeNative) start_terminal(_ u64, _ u64, _ i64, item u64) !u64 {
	mut h := api.h.get()
	lock h.data {
		h.data.events << 'start:${item}'
		if item in h.data.start_fail { return error('start failed ${item}') }
	}
	return 1000 + item
}

fn (api &FakeNative) await_terminal(job u64) !u64 {
	item := job - 1000
	mut h := api.h.get()
	lock h.data {
		h.data.events << 'await:${item}'
		if item in h.data.await_fail { return error('restore failed ${item}') }
	}
	return item
}

fn (_ &FakeNative) item_id(item u64) u64 { return item }

fn (api &FakeNative) add_item(pane u64, item u64, activate bool, focus bool) {
	mut h := api.h.get()
	lock h.data {
		mut p := h.data.panes[pane].clone()
		p.items << ItemSnapshot{ item_id: item, is_terminal: true }
		if activate || p.active == none { p.active = item }
		h.data.panes[pane] = p
		h.data.events << 'add:${pane}:${item}:${activate}:${focus}'
	}
}

fn (api &FakeNative) index_for_item(pane u64, item u64) ?uint {
	h := api.h.get()
	rlock h.data {
		if h.data.index_missing { return none }
		for i, value in h.data.panes[pane].items { if value.item_id == item { return uint(i) } }
	}
	return none
}

fn (api &FakeNative) activate_item(pane u64, index uint, activate_pane bool, focus bool) {
	mut h := api.h.get()
	lock h.data {
		mut p := h.data.panes[pane].clone()
		if int(index) >= p.items.len { panic('invalid active index') }
		p.active = p.items[index].item_id
		h.data.panes[pane] = p
		h.data.events << 'activate:${pane}:${index}:${activate_pane}:${focus}'
	}
}

fn (api &FakeNative) set_pinned_count(pane u64, count uint) {
	mut h := api.h.get()
	lock h.data {
		mut p := h.data.panes[pane].clone()
		p.pinned = count
		h.data.panes[pane] = p
		h.data.events << 'pinned:${pane}:${count}'
	}
}

fn (api &FakeNative) default_working_directory(_ u64) !Paths {
	h := api.h.get()
	rlock h.data {
		if h.data.cwd_fail { return error('workspace update failed') }
	}
	return Paths{ values: [NativePath{ bytes: '/tmp'.bytes(), display: '/tmp' }] }
}

fn (api &FakeNative) start_shell(_ u64, cwd &Paths) u64 {
	mut h := api.h.get()
	lock h.data {
		h.data.last_cwd = cwd.clone()
		h.data.events << 'shell:start'
	}
	return 2000
}

fn (api &FakeNative) await_shell(_ u64) !u64 {
	mut h := api.h.get()
	lock h.data {
		h.data.events << 'shell:await'
		if h.data.shell_fail { return error('shell failed') }
	}
	return 600
}

fn (api &FakeNative) new_terminal_view(terminal u64, _ u64, workspace_id i64, _ u64) u64 {
	mut h := api.h.get()
	lock h.data {
		h.data.events << 'view:${terminal}:${workspace_id}'
	}
	return 777
}

fn (api &FakeNative) replace_center(_ u64, root &Member, active u64) {
	mut all := []Native{}
	root.collect_panes(mut all)
	mut ids := []u64{}
	for i in 0 .. all.len { ids << all[i].id() }
	drop_owned(all)
	mut h := api.h.get()
	lock h.data {
		h.data.center = ids
		h.data.active = active
		h.data.events << 'replace:${root.kind}:${root.axis}'
	}
}

fn (api &FakeNative) split_right(_ u64, restored u64, interim u64) {
	mut h := api.h.get()
	lock h.data {
		h.data.center << interim
		h.data.events << 'split:${restored}:${interim}:right'
	}
}

fn (api &FakeNative) set_active_pane(_ u64, pane u64) {
	mut h := api.h.get()
	lock h.data {
		h.data.active = pane
	}
}

fn (api &FakeNative) start_write(_ u64, query &Query) u64 {
	mut h := api.h.get()
	lock h.data {
		h.data.queries << query.clone()
	}
	return 3000
}

fn (api &FakeNative) await_write(_ u64) ! {
	h := api.h.get()
	rlock h.data {
		if h.data.write_error.len > 0 { return error(h.data.write_error.clone()) }
	}
}

fn (api &FakeNative) query_row(_ u64, query &Query) !Row {
	mut h := api.h.get()
	lock h.data {
		h.data.queries << query.clone()
		if h.data.read_error.len > 0 { return error(h.data.read_error.clone()) }
		return h.data.row.clone()
	}
}

fn (api &FakeNative) log_error(message &string) {
	mut h := api.h.get()
	lock h.data {
		h.data.logs << message.clone()
	}
}

fn (api &FakeNative) log_debug(message &string) {
	mut h := api.h.get()
	lock h.data {
		h.data.debug << message.clone()
	}
}

fn harness(data TestData) arc.Arc[Harness] { return arc.new(Harness{ data: data }) }

fn make_runtime(h &arc.Arc[Harness]) Runtime {
	return unsafe { runtime(FakeNative{ h: h.clone() }) }
}

fn capture_state(h &arc.Arc[Harness]) TestData {
	cell := h.get()
	rlock cell.data {
		return cell.data.clone()
	}
}

fn fresh_data() TestData {
	return TestData{ panes: {
		u64(10): TestPane{}
	}, center: [u64(10)] }
}

fn native(context &Runtime, kind NativeKind, id u64) Native {
	return unsafe { admit_native(context, kind, id) }
}

fn restore(context &Runtime, serialized SerializedTerminalPanel) !uint {
	workspace := native(context, .workspace, 1)
	project := native(context, .project, 2)
	panel := native(context, .panel, 3)
	task := deserialize_terminal_panel(workspace.downgrade(), project, 42, serialized, panel.downgrade(), context.clone())
	return task.run()
}

fn test_axis_and_owned_model_constructors() {
	assert SerializedAxis{.horizontal}.serialize() == 'horizontal'
	assert deserialize_axis('vertical')!.axis == .vertical
	if _ := deserialize_axis('other') {
		assert false
	} else {
		assert err.msg() == "Invalid axis value: 'other'"
	}
	panel := legacy_panel([u64(1), 2], 2)
	assert panel.items.kind == .no_splits && panel.active_item_id == ?u64(2)
	root := split_group(.vertical, [pane_group(SerializedPane{ children: [u64(4)] })], [f32(0.5)])
	copy := root.clone()
	assert copy.axis.axis == .vertical && copy.children[0].pane.pinned_count == 0
	assert copy.children[0].pane.children == [u64(4)]
	assert copy_flexes(&copy) or { []f32{} } == [f32(0.5)]
}

fn test_serialize_filters_tasks_and_nonterminal_active_item_but_preserves_pinned_count() {
	h := harness(TestData{
		panes:  {
			u64(10): TestPane{
				items:  [ItemSnapshot{ item_id: 1, is_terminal: true },
					ItemSnapshot{ item_id: 2, is_terminal: true, is_task: true },
					ItemSnapshot{ item_id: 3 }]
				active: 2
				pinned: 3
			}
		}
		center: [u64(10)]
	})
	context := make_runtime(&h)
	pane := native(&context, .pane, 10)
	group := PaneGroup{ root: member_axis(.vertical, [member_pane(pane.clone())], [f32(2.0)]) }
	serialized := serialize_pane_group(&group, &pane, &context)
	assert serialized.kind == .group && serialized.axis.axis == .vertical
	assert serialized.children[0].pane.children == [u64(1)]
	assert serialized.children[0].pane.active && serialized.children[0].pane.active_item == none
	assert serialized.children[0].pane.pinned_count == 3
}

fn test_legacy_join_starts_all_then_collects_successes_in_order_and_preserves_interim_selection() {
	h := harness(TestData{
		panes:      {
			u64(10): TestPane{ items: [ItemSnapshot{ item_id: 9, is_terminal: true }], active: 9 }
		}
		center:     [u64(10)]
		start_fail: [u64(2)]
		await_fail: [u64(3)]
	})
	context := make_runtime(&h)
	assert restore(&context, legacy_panel([u64(1), 2, 3, 4], 4))! == 2
	state := capture_state(&h)
	assert state.events[..7] == ['start:1', 'start:2', 'start:3', 'start:4', 'await:1', 'await:3',
		'await:4']
	assert state.panes[10].items.map(it.item_id) == [u64(9), 1, 4]
	assert state.panes[10].active == ?u64(9) && state.logs == ['restore failed 3']
	assert 'activate:10:0:false:false' in state.events
}

fn test_populate_empty_selection_last_matching_id_and_missing_interim_index() {
	h := harness(fresh_data())
	context := make_runtime(&h)
	assert restore(&context, legacy_panel([u64(1), 2, 2], 2))! == 3
	assert 'activate:10:2:false:false' in capture_state(&h).events
	h2 := harness(TestData{ panes: {
		u64(10): TestPane{ items: [ItemSnapshot{ item_id: 8 }], active: 8 }
	}, center: [u64(10)], index_missing: true })
	context2 := make_runtime(&h2)
	assert restore(&context2, legacy_panel([u64(1)], 1))! == 1
	assert capture_state(&h2).events.filter(it.starts_with('activate:')).len == 0
}

fn test_split_restore_first_active_pinned_clamp_interim_focus_and_count_excludes_interim() {
	h := harness(TestData{
		panes:  {
			u64(10): TestPane{ items: [ItemSnapshot{ item_id: 9 }], active: 9, zoomed: true, focused: true }
			u64(11): TestPane{}
		}
		center: [u64(10), 11]
	})
	context := make_runtime(&h)
	serialized := split_panel(split_group(.vertical, [
		pane_group(SerializedPane{ children: [u64(1), 2], active_item: 2, active: true, pinned_count: 8 }),
		pane_group(SerializedPane{ children: [u64(3)], active: true, pinned_count: 1 }),
	], [f32(0.25), 0.75]))
	assert restore(&context, serialized)! == 3
	state := capture_state(&h)
	assert state.center == [u64(100), 101, 10] && state.active == 10
	assert state.panes[100].pinned == 2 && state.panes[101].pinned == 1
	assert state.panes[100].active == ?u64(2) && state.panes[100].zoomed
	assert 'split:100:10:right' in state.events && 'replace:group:vertical' in state.events
	assert state.events.index('await:2') < state.events.index('start:3')
}

fn test_empty_and_single_child_groups_and_failed_pane_creation() {
	h := harness(fresh_data())
	context := make_runtime(&h)
	assert restore(&context, split_panel(split_group(.horizontal, []SerializedPaneGroup{}, none)))! == 0
	h2 := harness(TestData{ panes: {
		u64(10): TestPane{}
	}, center: [u64(10)], panel_fail_at: 1 })
	context2 := make_runtime(&h2)
	root := split_group(.vertical, [
		pane_group(SerializedPane{ children: [u64(1)], active: true }),
		pane_group(SerializedPane{ children: [u64(2)] }),
	], none)
	assert restore(&context2, split_panel(root))! == 1
	state := capture_state(&h2)
	assert state.center == [u64(100)] && state.active == 100
	assert state.logs == ['panel update failed'] && 'replace:pane:horizontal' in state.events
}

fn test_blank_pane_fallback_and_update_failure_are_handled_like_source() {
	h := harness(TestData{ panes: {
		u64(10): TestPane{}
	}, center: [u64(10)], cwd_fail: true })
	context := make_runtime(&h)
	assert restore(&context, split_panel(pane_group(SerializedPane{ pinned_count: 5 })))! == 1
	state := capture_state(&h)
	assert state.last_cwd.values.len == 0 && state.panes[100].pinned == 0
	assert state.panes[100].items[0].item_id == 777 && 'add:100:777:true:false' in state.events
	h2 := harness(TestData{ panes: {
		u64(10): TestPane{}
	}, center: [u64(10)], shell_fail: true })
	context2 := make_runtime(&h2)
	assert restore(&context2, split_panel(pane_group(SerializedPane{})))! == 0
	assert capture_state(&h2).logs == ['shell failed']
	h3 := harness(TestData{ panes: {
		u64(10): TestPane{}
	}, center: [u64(10)], pane_fail: [u64(100)] })
	context3 := make_runtime(&h3)
	assert restore(&context3, split_panel(pane_group(SerializedPane{ children: [u64(2)] })))! == 0
	assert 'shell:start' !in capture_state(&h3).events
}

fn test_top_level_panel_update_error_propagates() {
	h := harness(TestData{ panes: {
		u64(10): TestPane{}
	}, center: [u64(10)], panel_fail_at: 1 })
	context := make_runtime(&h)
	if _ := restore(&context, legacy_panel([u64(1)], none)) {
		assert false
	} else {
		assert err.msg() == 'panel update failed'
	}
	h2 := harness(TestData{ panes: {
		u64(10): TestPane{}
	}, center: [u64(10)], panel_fail_at: 2 })
	context2 := make_runtime(&h2)
	if _ := restore(&context2, split_panel(pane_group(SerializedPane{ children: [u64(1)] }))) {
		assert false
	} else {
		assert err.msg() == 'panel update failed'
	}
}

fn test_database_migrations_binding_order_nulls_and_errors() {
	assert domain_name == 'TerminalDb' && domain_dependencies() == ['WorkspaceDb']
	versions := migrations()
	assert versions.len == 4 && versions[0].contains('item_id INTEGER UNIQUE')
	assert !versions[1].contains('UNIQUE') && versions[1].contains('DROP TABLE terminals')
	assert versions[2].contains('CAST(working_directory AS TEXT)') && versions[3].contains('custom_title TEXT')
	h := harness(fresh_data())
	context := make_runtime(&h)
	db := terminal_db(native(&context, .connection, 5))
	db.update_workspace_id(8, 7, 6).run()!
	db.save_working_directory(6, 8, NativePath{ bytes: [u8(47), 255], display: '/�' }).run()!
	db.save_custom_title(6, 8, 'title').run()!
	db.save_custom_title(6, 8, none).run()!
	state := capture_state(&h)
	assert state.queries[0].sql == update_workspace_sql
	assert state.queries[0].bindings[0].integer == 8 && state.queries[0].bindings[1].integer == 7 && state.queries[0].bindings[2].identifier == 6
	assert state.queries[1].sql == save_directory_sql && state.queries[1].bindings.len == 4
	assert state.queries[1].bindings[2].bytes == [u8(47), 255] && state.queries[1].bindings[3].text == '/�'
	assert state.queries[2].bindings[2].text == 'title' && state.queries[3].bindings[2].kind == .null
	assert state.debug.len == 3
	h2 := harness(TestData{ write_error: 'bind index 3 failed' })
	context2 := make_runtime(&h2)
	db2 := terminal_db(native(&context2, .connection, 5))
	if _ := db2.save_custom_title(1, 2, 'bad').run() {
		assert false
	} else {
		assert err.msg() == 'bind index 3 failed'
	}
}

fn test_database_reads_legacy_blob_nullable_titles_and_propagates_read_errors() {
	h := harness(TestData{ row: Row{ found: true, columns: [SqlValue{ kind: .blob, bytes: [
		u8(47),
		255,
	], text: '/�' }] } })
	context := make_runtime(&h)
	db := terminal_db(native(&context, .connection, 5))
	result := db.get_working_directory(7, 8)!
	path := result.value or { panic('missing path') }
	assert path.bytes == [u8(47), 255] && path.display == '/�'
	assert capture_state(&h).queries[0].sql == get_directory_sql
	h2 := harness(TestData{ row: Row{ found: true, columns: [SqlValue{ kind: .text, text: 'title' }] } })
	context2 := make_runtime(&h2)
	db2 := terminal_db(native(&context2, .connection, 5))
	assert db2.get_custom_title(7, 8)!.value or { '' } == 'title'
	h3 := harness(TestData{ row: Row{ found: true, columns: [SqlValue{}] } })
	context3 := make_runtime(&h3)
	db3 := terminal_db(native(&context3, .connection, 5))
	assert db3.get_custom_title(7, 8)!.value == none && db3.get_working_directory(7, 8)!.value == none
	h4 := harness(TestData{ read_error: 'query failed' })
	context4 := make_runtime(&h4)
	db4 := terminal_db(native(&context4, .connection, 5))
	if _ := db4.get_custom_title(1, 2) {
		assert false
	} else {
		assert err.msg() == 'query failed'
	}
}

fn test_arc_clones_task_captures_and_final_native_release_are_exact() {
	C.tp_reset()
	h := harness(fresh_data())
	context := make_runtime(&h)
	project := native(&context, .project, 700)
	copy := project.clone()
	weak := project.downgrade()
	weak_copy := weak.clone()
	assert project.strong_count() == 2
	drop_owned(project)
	assert C.tp_released(700, false) == 0
	drop_owned(copy)
	assert C.tp_released(700, false) == 1
	drop_owned(weak)
	assert C.tp_released(700, true) == 0
	drop_owned(weak_copy)
	assert C.tp_released(700, true) == 1
	workspace := native(&context, .workspace, 701)
	panel := native(&context, .panel, 702)
	project2 := native(&context, .project, 703)
	task := deserialize_terminal_panel(workspace.downgrade(), project2.clone(), 1, legacy_panel([u64(1)], none), panel.downgrade(), context.clone())
	assert project2.strong_count() == 2
	drop_owned(task)
	assert project2.strong_count() == 1
	drop_owned(workspace)
	drop_owned(panel)
	drop_owned(project2)
	assert C.tp_released(701, false) == 1 && C.tp_released(701, true) == 1
	assert C.tp_released(702, false) == 1 && C.tp_released(702, true) == 1 && C.tp_released(703, false) == 1
	drop_owned(context)
	assert C.tp_runtime_released() == 1
}

fn test_completed_legacy_restore_releases_runtime_and_every_native_lease() {
	C.tp_reset()
	h := harness(fresh_data())
	context := make_runtime(&h)
	assert restore(&context, legacy_panel([u64(1), 2], 2))! == 2
	drop_owned(context)
	assert C.tp_runtime_released() == 1
	assert C.tp_released(1001, false) == 1 && C.tp_released(1002, false) == 1
	assert C.tp_released(10, false) == 1
}

fn test_completed_split_restore_releases_runtime_and_retained_tree_clones() {
	C.tp_reset()
	h := harness(fresh_data())
	context := make_runtime(&h)
	assert restore(&context, split_panel(split_group(.horizontal, [
		pane_group(SerializedPane{ children: [u64(3)], active: true }),
		pane_group(SerializedPane{ children: [u64(4)] }),
	], none)))! == 2
	drop_owned(context)
	assert C.tp_runtime_released() == 1
	assert C.tp_released(1003, false) == 1 && C.tp_released(1004, false) == 1
	assert C.tp_released(100, false) == 1 && C.tp_released(101, false) == 1
	h2 := harness(TestData{
		panes:  {
			u64(10): TestPane{
				items:   [ItemSnapshot{ item_id: 9 }]
				active:  9
				focused: true
			}
		}
		center: [u64(10)]
	})
	context2 := make_runtime(&h2)
	assert restore(&context2, split_panel(pane_group(SerializedPane{ children: [u64(5)], active: true })))! == 1
	assert capture_state(&h2).active == 10
	drop_owned(context2)
	assert C.tp_runtime_released() == 2
}

fn test_failed_and_empty_restoration_releases_all_completed_captures() {
	for mode in 0 .. 8 {
		C.tp_reset()
		mut data := fresh_data()
		match mode {
			0 { data.dead_panel = true }
			1 { data.panel_fail_at = 1 }
			2 { data.pane_fail = [u64(10)] }
			3 { data.panel_fail_at = 2 }
			4 { data.dead_panel = true }
			5 { data.pane_fail = [u64(100)] }
			6 { data.await_fail = [u64(1)] }
			else { data.shell_fail = true }
		}
		h := harness(data)
		context := make_runtime(&h)
		if mode <= 2 || mode == 6 {
			if count := restore(&context, legacy_panel([u64(1)], none)) {
				assert mode == 6 && count == 0
			} else {
				assert mode <= 2
			}
		} else {
			children := if mode == 7 { []u64{} } else { [u64(1)] }
			if count := restore(&context, split_panel(pane_group(SerializedPane{ children: children }))) {
				assert mode != 3 && count == 0
			} else {
				assert mode == 3
			}
		}
		drop_owned(context)
		assert C.tp_runtime_released() == 1
	}
}

fn test_completed_database_writes_release_captures_on_success_and_error() {
	C.tp_reset()
	h := harness(fresh_data())
	context := make_runtime(&h)
	db := terminal_db(native(&context, .connection, 5))
	db.save_custom_title(1, 42, 'saved').run()!
	drop_owned(db)
	drop_owned(context)
	assert C.tp_runtime_released() == 1
	assert C.tp_released(5, false) == 1 && C.tp_released(3000, false) == 1
	h2 := harness(TestData{ write_error: 'write failed' })
	context2 := make_runtime(&h2)
	db2 := terminal_db(native(&context2, .connection, 6))
	if _ := db2.save_custom_title(1, 42, none).run() {
		assert false
	}
	drop_owned(db2)
	drop_owned(context2)
	assert C.tp_runtime_released() == 2
	assert C.tp_released(6, false) == 1 && C.tp_released(3000, false) == 2
}
