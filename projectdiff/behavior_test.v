// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module projectdiff

fn release_fixture(_ NativeKind, _ u64) {}

fn fixture_handle(id u64, kind NativeKind) NativeHandle {
	return new_native_handle(id, kind, release_fixture)
}

fn test_every_secondary_hunk_status_and_panel_absence() {
	statuses := [
		HunkSecondaryStatus.has_secondary_hunk,
		.secondary_hunk_addition_pending,
		.overlaps_with_secondary_hunk,
		.no_secondary_hunk,
		.secondary_hunk_removal_pending,
	]
	for i, status in statuses {
		snapshot := DiffSnapshot{ has_hunks: true, selected_hunks: [status] }
		states := button_states_from_snapshot(&snapshot, PanelState{
			present: true, can_stage_all: true, can_unstage_all: true
		})
		assert states.stage == (i <= 2)
		assert states.unstage == (i >= 2)
		assert states.prev_next
		assert states.stage_all && states.unstage_all
	}
	mixed := DiffSnapshot{
		selection: true
		selected_hunks: [.has_secondary_hunk, .no_secondary_hunk]
	}
	mixed_states := button_states_from_snapshot(&mixed, PanelState{
		can_stage_all: true, can_unstage_all: true
	})
	assert mixed_states.stage && mixed_states.unstage && mixed_states.selection
	assert !mixed_states.stage_all && !mixed_states.unstage_all
	empty := DiffSnapshot{}
	empty_states := button_states_from_snapshot(&empty, PanelState{})
	assert !empty_states.stage && !empty_states.unstage && !empty_states.prev_next
}

fn find_button(view &ToolbarRender, id &string) ?Button {
	for element in view.elements {
		if element.kind == .button && element.button.id == *id {
			return element.button.clone()
		}
	}
	return none
}

fn test_toolbar_selection_all_actions_review_and_empty_stat() {
	snapshot := DiffSnapshot{ review_count: 3, additions: 10, deletions: 2 }
	view := render_toolbar_snapshot(&snapshot, ButtonStates{
		stage: true, unstage: true, selection: true, unstage_all: true
	}, fixture_handle(3, .focus))
	assert view.visible && view.focus[0].id == 3
	assert view.elements[0].kind == .diff_stat
	stage_id := 'stage'
	stage := find_button(&view, &stage_id) or { panic('missing stage') }
	assert stage.label == 'Toggle Staged' && stage.action == .toggle_staged && !stage.disabled
	unstage_id := 'unstage'
	assert find_button(&view, &unstage_id) == none
	all_id := 'unstage-all'
	all := find_button(&view, &all_id) or { panic('missing unstage all') }
	assert all.width_rems == 5.0 && all.action == .unstage_all
	review_id := 'send-review'
	review := find_button(&view, &review_id) or { panic('missing review') }
	assert review.label == 'Send Review to Agent (3)'
	assert review.icon_small && review.icon_muted && review.action == .send_review_to_agent
	empty := DiffSnapshot{ multibuffer_empty: true }
	empty_view := render_toolbar_snapshot(&empty, ButtonStates{}, fixture_handle(4, .focus))
	assert empty_view.elements[0].kind == .button
	assert find_button(&empty_view, &review_id) == none
	stage_all_id := 'stage-all'
	stage_all_button := find_button(&empty_view, &stage_all_id) or { panic('missing stage all') }
	assert stage_all_button.disabled
	assert empty_view.flex_wrap && empty_view.justify_between
}

fn make_expired_weak() WeakHandle {
	owner := fixture_handle(8, .workspace)
	return owner.downgrade()
}

fn test_native_arc_clone_and_real_weak_expiration() {
	first := fixture_handle(7, .project)
	other := first.clone()
	assert first.strong_count() == 2
	weak := first.downgrade()
	if upgraded := weak.upgrade() {
		assert upgraded.id == other.id && upgraded.strong_count() == 3
	} else {
		assert false
	}
	assert first.strong_count() == 2
	expired := make_expired_weak()
	assert expired.upgrade() == none
}

fn test_toolbar_holds_only_weak_item_ownership() {
	workspace := fixture_handle(11, .workspace)
	mut toolbar := new_toolbar(&workspace)
	assert toolbar_project_diff(&toolbar) == none
	assert set_active_pane_item(mut toolbar, []NativeHandle{}) == .hidden
	item := fixture_handle(12, .project_diff)
	assert set_active_pane_item(mut toolbar, [item.clone()]) == .primary_right
	assert item.strong_count() == 1
	if upgraded := toolbar_project_diff(&toolbar) {
		assert upgraded.id == 12
	} else {
		assert false
	}
	assert set_active_pane_item(mut toolbar, []NativeHandle{}) == .hidden
	assert toolbar_project_diff(&toolbar) == none
}

fn test_diff_base_serde_roundtrip_and_invalid_variants() {
	for kind in [DiffBaseKind.head, .index, .staged] {
		base := DiffBase{ kind: kind }
		encoded := encode_diff_base(&base)
		decoded := decode_diff_base(&encoded) or { panic(err) }
		assert decoded.kind == kind
	}
	merge := DiffBase{ kind: .merge, base_ref: 'feature/"quoted"\\branch\nλ' }
	encoded := encode_diff_base(&merge)
	decoded := decode_diff_base(&encoded) or { panic(err) }
	assert decoded.kind == .merge && decoded.base_ref == merge.base_ref
	for invalid in ['null', '"Unknown"', '{}', '{"Merge":{}}', '{"Merge":{"base_ref":1}}',
		'{"Merge":{"base_ref":"a","base_ref":"b"}}', '{"Merge":{"base_ref":"a"},"Merge":{"base_ref":"b"}}',
		'{"Head":0}', '{"Merge":[]}', '{"Merge":[1]}', '{"Merge":["a","b"]}',
		'{"Merge":{"base_ref":"x"},"Head":{}}'] {
		if _ := decode_diff_base(&invalid) { assert false }
	}
}

fn empty_database(sql &string, item u64, workspace u64) ![]string {
	assert *sql == get_diff_base_sql && item == 5 && workspace == 9
	return []string{}
}

fn write_database(sql &string, item u64, workspace u64, value &string) ! {
	assert *sql == save_diff_base_sql && item == 5 && workspace == 9
	expected := '"Staged"'
	assert *value == expected
}

fn invalid_database(_ &string, _ u64, _ u64) ![]string {
	return ['{"Merge":{"base_ref":false}}']
}

fn test_persistence_default_write_and_decode_error_context() {
	host := Host{ database_read: empty_database, database_write: write_database }
	default_base := get_project_diff_base(5, 9, &host) or { panic(err) }
	assert default_base.kind == .head
	task := save_project_diff_base(5, 9, DiffBase{ kind: .staged })
	complete_save_project_diff_base(task, &host) or { panic(err) }
	invalid_host := Host{ database_read: invalid_database }
	if _ := get_project_diff_base(5, 9, &invalid_host) {
		assert false
	} else {
		assert err.msg().starts_with('deserializing diff base')
	}
}

fn create_list_fixture(project &NativeHandle, base DiffBase) !NativeHandle {
	assert project.kind == .project && base.kind == .head
	return fixture_handle(21, .diff_buffer_list)
}

fn create_diff_fixture(spec CreateDiffSpec) !NativeHandle {
	assert spec.read_write && !spec.rhs_read_only && spec.default_diff_hunk_renderer
	assert spec.empty_message == 'No uncommitted changes'
	assert spec.addon_workspace.upgrade() != none
	return fixture_handle(22, .diff_multibuffer)
}

fn create_item_fixture(project &NativeHandle, workspace &NativeHandle, diff &NativeHandle) !NativeHandle {
	assert project.kind == .project && workspace.kind == .workspace && diff.kind == .diff_multibuffer
	return fixture_handle(23, .project_diff)
}

fn subscribe_fixture(diff &NativeHandle, target &WeakHandle, kind SubscriptionKind) !NativeHandle {
	assert diff.id == 22 && target.id == 23 && target.upgrade() != none
	return fixture_handle(if kind == .editor_event { 24 } else { 25 }, .subscription)
}

fn base_fixture(_ &NativeHandle) !DiffBase {
	return DiffBase{ kind: .merge, base_ref: 'changed-native-base' }
}

fn constructor_host() Host {
	return Host{
		create_diff_buffer_list: create_list_fixture
		create_diff: create_diff_fixture
		create_item: create_item_fixture
		subscribe: subscribe_fixture
		diff_base: base_fixture
	}
}

fn make_base_lease() !DiffBaseLease {
	host := constructor_host()
	workspace := fixture_handle(20, .workspace)
	view := new_project_diff(fixture_handle(19, .project), workspace.clone(), &host)!
	return diff_base(&view, &host)
}

fn test_construction_live_base_and_borrow_lifetime() {
	lease := make_base_lease() or { panic(err) }
	assert lease.get().kind == .merge
	assert lease.get().base_ref == 'changed-native-base'
}

fn test_deserialize_requires_live_workspace() {
	host := constructor_host()
	task := deserialize(fixture_handle(19, .project), make_expired_weak())
	if _ := complete_deserialize(task, &host) {
		assert false
	} else {
		assert err.msg() == 'workspace gone'
	}
}

fn test_missing_adapters_report_errors_and_static_item_policies() {
	host := Host{}
	if _ := new_project_diff(fixture_handle(1, .project), fixture_handle(2, .workspace), &host) {
		assert false
	} else {
		assert err.msg().contains('DiffBufferList')
	}
	assert can_save() && can_split()
	assert tab_content_text(100) == 'Uncommitted Changes'
	assert telemetry_event_text() == 'Project Diff Opened'
	assert serialized_item_kind() == 'ProjectDiff'
	assert cleanup(1, []u64{}).ready
	event := EditorEvent{}
	assert !should_serialize(&event)
}

fn test_diff_base_toggle_reduces_current_file_value() {
	assert toggle_setting(.head) == .default_branch
	assert toggle_setting(.default_branch) == .head
}

fn test_serde_alternate_unit_and_struct_sequence_representations() {
	for text in ['{"Head":null}', '{"\\u0048ead":null}', ' "Head" '] {
		base := decode_diff_base(&text) or { panic(err) }
		assert base.kind == .head
	}
	sequence := '{"Merge":["main"]}'
	base := decode_diff_base(&sequence) or { panic(err) }
	assert base.kind == .merge && base.base_ref == 'main'
	unknown := '{"Merge":{"unknown":{"a":[1,{"b":"comma,quote\\""}]},"base_ref":"main","unknown":false}}'
	known := decode_diff_base(&unknown) or { panic(err) }
	assert known.base_ref == 'main'
	escaped_duplicate := '{"Merge":{"base_ref":"a","base_\\u0072ef":"b"}}'
	if _ := decode_diff_base(&escaped_duplicate) { assert false }
}
