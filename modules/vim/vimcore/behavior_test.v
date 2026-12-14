// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

#include "@VMODROOT/modules/vim/vimcore/fixture_counts.h"

fn C.zed_v_vc_reset()
fn C.zed_v_vc_count(int) int
fn C.zed_v_vc_hit(int) int
fn C.zed_v_vc_alloc(uint) voidptr
fn C.zed_v_vc_free(voidptr)

fn reset() {
	unsafe { C.zed_v_vc_reset() }
}

fn hit(id int) int { return unsafe { C.zed_v_vc_hit(id) } }

fn resource_count(id int) int { return unsafe { C.zed_v_vc_count(id) } }

fn fixture_release(resource &NativeResource) { _ = hit(1200 + int(resource.id)) }

fn fixture_handle(id u64, kind ResourceKind) Handle {
	_ = hit(1000 + int(id))
	return handle(NativeResource{ id: id, kind: kind, state: 'real heap-backed native resource'.repeat(2), release: fixture_release })
}

struct Call implements Owned, IClone {
	kind          RequestKind
	target        u64
	text          string
	name          string
	flag          bool
	flag2         bool
	optional_flag ?bool
	count         u64
	amount        f32
	axis          Axis
	transaction   ?u64
	motion        Motion
	first         rune
	second        rune
	action        ActionKind
	mode          Mode
}

struct FixtureState implements Owned, Drop {
mut:
	data               SnapshotData
	characters         []CharacterInsertion
	insertions         []CharacterInsertion
	calls              []Call
	point_calls        []PointQuery
	addon              []SharedVim
	bindings           []ActionBinding
	deferred           []DeferredBinding
	observers          []SettingsObserver
	workspace_bindings []WorkspaceBinding
	document           ModeSettingsDocument
	fail               ?RequestKind
	pane_focus         bool = true
	search_open        bool
	pane_bounds        bool = true
	width              f32  = 800
	height             f32  = 600
	advance            ?f32 = f32(8)
	active_index       u64  = 2
	item_count         u64  = 5
	with_addon         bool = true
	with_editor        bool = true
	owning_replies     bool
	next_id            u64 = 1000
}

@[markused]
fn (mut state FixtureState) drop() {
	state.data.drop()
	state.characters = []CharacterInsertion{}
	state.insertions = []CharacterInsertion{}
	state.calls = []Call{}
	state.point_calls = []PointQuery{}
	state.addon = []SharedVim{}
	state.bindings = []ActionBinding{}
	state.deferred = []DeferredBinding{}
	state.observers = []SettingsObserver{}
	state.workspace_bindings = []WorkspaceBinding{}
}

fn fixture_state(resource &NativeResource) &FixtureState {
	return unsafe { &FixtureState(voidptr(resource.id)) }
}

fn runtime_release(resource &NativeResource) {
	unsafe {
		mut state := fixture_state(resource)
		state.drop()
		C.zed_v_vc_free(state)
	}
	_ = hit(900)
}

struct Rig implements Owned, Drop {
mut:
	host      Host
	editor    Handle
	workspace Handle
	pane      Handle
}

fn new_rig() Rig {
	data := SnapshotData{ editor_id: 1, full_mode: true, selections: [selection(0, 0, 0, 0)], point_selections: [selection(0, 0, 0, 0)], anchors: [anchor_selection(0, 0, 0, 0)] }
	value := unsafe { &FixtureState(C.zed_v_vc_alloc(uint(sizeof(FixtureState)))) }
	unsafe { *value = FixtureState{ data: data } }
	runtime := handle(NativeResource{ id: u64(voidptr(value)), kind: .runtime, state: 'fixture state owner'.repeat(2), release: runtime_release })
	return Rig{ host: Host{ runtime: runtime, window_id: 9, editor: fixture_editor, snapshot: fixture_snapshot, point: fixture_point, sibling: fixture_sibling, allocate_vim_id: fixture_id, notify: fixture_notify }, editor: fixture_handle(1, .editor), workspace: fixture_handle(2, .workspace), pane: fixture_handle(3, .pane) }
}

@[markused]
fn (mut rig Rig) drop() {
	rig.host.drop()
	rig.editor.drop()
	rig.workspace.drop()
	rig.pane.drop()
}

fn (rig &Rig) state() &FixtureState { return fixture_state(rig.host.runtime.resource()) }

fn fixture_notify(_ u64) { _ = hit(901) }

fn fixture_id(resource &NativeResource) !u64 {
	mut state := unsafe { fixture_state(resource) }
	state.next_id++
	return state.next_id
}

fn fixture_point_value(row u32, column u32) Point { return Point{ row: row, column: column } }

fn anchor(row u32, column u32) Anchor {
	return Anchor{ id: u64(row) * 1000 + column, buffer_id: 1 }
}

fn selection(sr u32, sc u32, er u32, ec u32) Selection {
	return Selection{ id: 1, start: fixture_point_value(sr, sc), end: fixture_point_value(er, ec) }
}

fn anchor_selection(sr u32, sc u32, er u32, ec u32) AnchorSelection {
	return AnchorSelection{ id: 1, start: anchor(sr, sc), end: anchor(er, ec) }
}

fn fixture_snapshot(resource &NativeResource, _ u64) !Snapshot {
	return snapshot(fixture_state(resource).data.clone())
}

fn fixture_point(resource &NativeResource, _ &Snapshot, query &PointQuery) !PointReply {
	mut state := unsafe { fixture_state(resource) }
	state.point_calls << *query
	match query.operation {
		.move_right, .motion_right {
			return PointReply{ point: fixture_point_value(query.point.row, query.point.column + 1) }
		}
		.move_left {
			return PointReply{
				point: fixture_point_value(query.point.row, if query.point.column > 0 {
					query.point.column - 1
				} else {
					0
				})
			}
		}
		.clip_point, .clip_at_line_end {
			return PointReply{
				point: fixture_point_value(query.point.row, if query.point.column > 79 {
					79
				} else {
					query.point.column
				})
			}
		}
		.previous_line_boundary {
			return PointReply{ point: fixture_point_value(query.point.row, 0) }
		}
		.anchor_to_display, .anchor_to_point {
			return PointReply{ point: fixture_point_value(u32(query.anchor.id / 1000), u32(query.anchor.id % 1000)) }
		}
		.buffer_to_display, .display_to_buffer { return PointReply{ point: query.point } }
		.anchor_before { return PointReply{ anchor: anchor(query.point.row, query.point.column) } }
		.buffer_character_at {
			assert query.bias == .left
			for item in state.characters {
				if item.point == query.point { return PointReply{ character: item.character } }
			}
			return PointReply{}
		}
		.compare_anchors {
			return PointReply{
				ordering: if query.anchor.id < query.other_anchor.id {
					-1
				} else if query.anchor.id > query.other_anchor.id {
					1
				} else {
					0
				}
			}
		}
	}
}

fn log_call(mut state FixtureState, request &Request) {
	state.calls << Call{ kind: request.kind, target: request.target_id, text: request.text.clone(), name: request.name.clone(), flag: request.flag, flag2: request.flag2, optional_flag: request.optional_flag, count: request.count, amount: request.amount, axis: request.axis, transaction: request.transaction, motion: request.motion.clone(), first: rune(int(request.first_char)), second: rune(int(request.second_char)), action: request.action.kind, mode: request.mode }
}

fn fixture_editor_body(resource &NativeResource, request &Request) !Reply {
	mut state := unsafe { fixture_state(resource) }
	log_call(mut state, request)
	if state.fail == ?RequestKind(request.kind) {
		return error('deliberate native adapter failure')
	}
	match request.kind {
		.observe_keystrokes, .subscribe_editor {
			return Reply{ handles: [fixture_handle(10 + u64(request.kind), .subscription)] }
		}
		.register_action {
			state.bindings << request.bindings.clone()
			return Reply{ handles: [fixture_handle(50 + u64(request.action_kind), .subscription)] }
		}
		.install_addon { state.addon = request.vims.clone() }
		.remove_addon { state.addon = []SharedVim{} }
		.observe_settings { state.observers << request.observers.clone() }
		.register_workspace_action { state.workspace_bindings << request.workspace_bindings }
		.defer_vm { state.deferred << request.deferred.clone() }
		.workspace_for_window { return Reply{ handles: [fixture_handle(2, .workspace)] } }
		.focused_pane, .active_pane { return Reply{ handles: [fixture_handle(3, .pane)] } }
		.pane_contains_focus { return Reply{ flag: state.pane_focus } }
		.pane_active_editor {
			return Reply{
				handles: if state.with_editor {
					[fixture_handle(1, .editor)]
				} else {
					[]Handle{}
				}
			}
		}
		.editor_addon {
			return Reply{ vims: if state.with_addon { state.addon.clone() } else { []SharedVim{} } }
		}
		.search_bar_open { return Reply{ flag: state.search_open } }
		.pane_size {
			return Reply{ flag: state.pane_bounds, width: state.width, height: state.height }
		}
		.font_metrics {
			return Reply{ font_size: 16, line_height: 1.5, advance_width: state.advance }
		}
		.tab_info { return Reply{ active_index: state.active_index, item_count: state.item_count } }
		.update_settings_file {
			edit := request.mode_edit or { panic('missing local settings closure') }
			edit.apply(mut state.document)
		}
		.insert_characters { state.insertions = request.insertions.clone() }
		.select_display {
			state.data.selections = request.selections.clone()
			sync_fixture_selections(mut state)
		}
		.select_anchors {
			state.data.selections = []Selection{}
			for item in request.anchor_selections {
				state.data.selections << Selection{ id: item.id, start: fixture_point_value(u32(item.start.id / 1000), u32(item.start.id % 1000)), end: fixture_point_value(u32(item.end.id / 1000), u32(item.end.id % 1000)), reversed: item.reversed, goal: item.goal }
			}
			sync_fixture_selections(mut state)
		}
		.select_anchor_ranges {
			state.data.selections = []Selection{}
			for item in request.ranges {
				mut selection := Selection{ id: 1 }
				selection.set_head_tail(fixture_point_value(u32(item.end.id / 1000), u32(item.end.id % 1000)), fixture_point_value(u32(item.start.id / 1000), u32(item.start.id % 1000)), SelectionGoal{})
				state.data.selections << selection
			}
			sync_fixture_selections(mut state)
		}
		.set_pending_anchor { state.data.pending = request.pending }
		else {}
	}
	return Reply{}
}

fn sync_fixture_selections(mut state FixtureState) {
	state.data.anchors = []AnchorSelection{}
	for item in state.data.selections {
		state.data.anchors << AnchorSelection{ id: item.id, start: anchor(item.start.row, item.start.column), end: anchor(item.end.row, item.end.column), reversed: item.reversed, goal: item.goal }
	}
	state.data.point_selections = state.data.selections.clone()
	state.data.first_index = 0
	state.data.oldest_index = 0
	state.data.newest_index = state.data.selections.len - 1
}

fn fixture_sibling_body(resource &NativeResource, mut vim Vim, mut _ Globals, request &Request) !Reply {
	mut state := unsafe { fixture_state(resource) }
	log_call(mut state, request)
	if state.fail == ?RequestKind(request.kind) {
		return error('deliberate sibling adapter failure')
	}
	if request.kind == .read_register {
		return Reply{ registers: [RegisterData{ text: 'contents of register ${request.first_char}', clipboard_selections: ['selection metadata'] }] }
	}
	if request.kind == .cancel_running_command { vim.running_command = []Handle{} }
	return Reply{}
}

fn set_selections(rig &Rig, selections []Selection) {
	mut state := unsafe { rig.state() }
	state.data.selections = selections
	sync_fixture_selections(mut state)
}

fn clear_calls(rig &Rig) {
	mut state := unsafe { rig.state() }
	state.calls = []Call{}
	state.point_calls = []PointQuery{}
}

fn calls(rig &Rig, kind RequestKind) []Call {
	mut result := []Call{}
	for item in rig.state().calls { if item.kind == kind { result << item.clone() } }
	return result
}

fn one(rig &Rig, kind RequestKind) Call {
	items := calls(rig, kind)
	assert items.len == 1
	return items[0].clone()
}

fn drain(rig &Rig, mut globals Globals) ! {
	mut state := unsafe { rig.state() }
	mut pending := state.deferred.clone()
	defer { pending = []DeferredBinding{} }
	state.deferred = []DeferredBinding{}
	for item in pending { item.run(mut globals, &rig.host)! }
}

fn new_fixture_vim(rig &Rig, globals &Globals) !SharedVim {
	return new_vim(&rig.editor, globals, &rig.host)!
}

fn assert_resources_released() {
	for id in 1 .. 181 {
		assert resource_count(1000 + id) == resource_count(1200 + id), 'resource ${id}: ${resource_count(1000 + id)} created / ${resource_count(1200 + id)} released'
	}
	assert resource_count(900) == 1
}

fn test_cursor_settings_key_context_and_mode_predicates() {
	mut globals := Globals{ settings: VimSettings{ cursor_shape: CursorShapeSettings{ normal: .hollow, replace: .bar, visual: .underline } }, editor_cursor: .underline }
	mut vim := released_editor_vim()
	assert enabled(&globals) == false
	globals.helix_enabled = true
	assert enabled(&globals)
	globals.helix_enabled = false
	assert vim.cursor_shape(&globals) == .hollow
	for kind in [OperatorKind.find_forward, .find_backward, .mark, .jump, .register, .record_register,
		.replay_register] {
		vim.operator_stack = [Operator{ kind: kind }]
		assert vim.cursor_shape(&globals) == .block
	}
	vim.operator_stack = [Operator{ kind: .change }]
	assert vim.cursor_shape(&globals) == .underline
	vim.operator_stack = [Operator{ kind: .helix_jump }]
	assert vim.cursor_shape(&globals) == .hollow
	assert !vim.expects_character_input()
	vim.mode = .insert
	vim.operator_stack = []Operator{}
	assert vim.cursor_shape(&globals) == .underline
	assert vim.editor_input_enabled()
	assert vim.expects_character_input()
	vim.last_mode = .visual_block
	assert !vim.should_autoindent()
	vim.operator_stack = [Operator{ kind: .digraph }]
	assert !vim.editor_input_enabled()
	assert vim.expects_character_input()
	vim.mode = .helix_normal
	vim.operator_stack = [Operator{ kind: .helix_next, around: true }]
	globals.post_count = 3
	mut context := KeyContext{}
	vim.extend_key_context(mut context, &globals)
	assert context.values['vim_mode'] == 'waiting'
	assert context.values['vim_operator'] == 'helix_next'
	assert 'helix_mode' in context.tags
	assert 'VimControl' !in context.tags
	assert 'VimCount' in context.tags
	vim.mode = .normal
	vim.operator_stack = []Operator{}
	context = KeyContext{}
	globals.pre_count = 4
	vim.extend_key_context(mut context, &globals)
	assert context.values['vim_mode'] == 'normal'
	assert context.tags['VimControl']
	assert vim.clip_at_line_ends()
	vim.mode = .replace
	assert !vim.clip_at_line_ends()
	assert vim.cursor_shape(&globals) == .bar
	assert vim.render() == .empty
	assert action_name(&Action{ kind: .toggle_vim_mode }) == 'workspace::ToggleVimMode'
	assert action_name(&Action{ kind: .paste }) == 'editor::Paste'
	assert action_name(&Action{ kind: .push_helix_surround_add }) == 'vim::PushHelixSurroundAdd'
}

fn test_settings_conversion_all_fields_and_option_presence() {
	content := SettingsContent{
		vim: VimSettingsContent{
			default_mode:                         .insert
			toggle_relative_line_numbers:         true
			use_system_clipboard:                 .on_yank
			use_smartcase_find:                   true
			use_regex_search:                     true
			gdefault:                             true
			custom_digraphs:                      {
				'ab': shared_text('α')
			}
			highlight_on_yank_duration:           42
			cursor_shape:                         CursorSettingsContent{ normal: .block, replace: .underline, visual: .hollow, insert: .inherit }
			show_edit_predictions_in_normal_mode: true
		}
	}
	settings := from_settings(&content)
	assert settings.default_mode == .insert
	assert settings.toggle_relative_line_numbers
	assert settings.gdefault
	assert settings.use_regex_search
	assert settings.use_smartcase_find
	assert settings.use_system_clipboard == .on_yank
	assert settings.highlight_on_yank_duration == 42
	assert *settings.custom_digraphs['ab'].text() == 'α'
	assert settings.show_edit_predictions_in_normal_mode
	for value in [InsertCursorSetting.bar, .block, .underline, .hollow] {
		converted := insert_cursor_from(value)
		assert !converted.inherit
	}
	assert insert_cursor_from(.inherit).inherit
	mut document := ModeSettingsDocument{ helix_mode: true }
	ModeSettingsEdit{ enabled: true }.apply(mut document)
	assert document.vim_mode == ?bool(true)
	assert document.helix_mode == ?bool(false)
	mut empty := ModeSettingsDocument{}
	ModeSettingsEdit{ helix: true, enabled: false }.apply(mut empty)
	assert empty.vim_mode == none
	assert empty.helix_mode == ?bool(false)
}

fn test_counts_overflow_take_recording_and_forced_motion() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		mut vim := released_editor_vim()
		vim.push_count_digit(3, mut globals, &rig.host)!
		vim.push_count_digit(4, mut globals, &rig.host)!
		assert globals.pre_count == ?u64(34)
		vim.operator_stack = [Operator{ kind: .delete }]
		vim.push_count_digit(2, mut globals, &rig.host)!
		assert globals.post_count == ?u64(2)
		globals.dot_recording = true
		assert take_count(mut globals) == ?u64(68)
		assert globals.recording_count == ?u64(68)
		assert globals.pre_count == none && globals.post_count == none
		assert take_count(mut globals) == none
		globals.dot_replaying = true
		globals.recorded_count = 9
		globals.pre_count = 5
		assert take_count(mut globals) == ?u64(9)
		assert globals.pre_count == ?u64(5)
		globals.dot_replaying = false
		globals.forced_motion = true
		assert take_forced_motion(mut globals)
		assert !take_forced_motion(mut globals)
		max := u64(9223372036854775807)
		assert checked_digit(max / 10, 7, true) == max / 10
		assert checked_digit(u64(-1), 1, false) == u64(-1)
		workspace_action(&rig.workspace, &Action{ kind: .number, number: 9 }, mut globals, &rig.host)!
		assert globals.pre_count == ?u64(59)
	}
	assert_resources_released()
}

fn test_lifecycle_register_action_subscriptions_and_exact_release() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{ vim_enabled: true }
		init(&rig.host)!
		register_workspace(&rig.workspace, &rig.host)!
		assert workspace_actions().len == 16
		assert editor_actions().len == 51
		assert sibling_modules().len == 11
		assert rig.state().workspace_bindings.len == 16
		mut value := activate(&rig.editor, mut globals, &rig.host)!
		defer { value.drop() }
		assert value.mode() == .normal
		assert rig.state().addon.len == 1
		assert rig.state().bindings.len == 55
		assert calls(&rig, .register_sibling_module).len == 11
		assert value.owner.strong_count() == 2
		assert value.owner.get().values[0].subscriptions.len == 57
		unsafe {
			mut cell := value.owner.get()
			cell.values[0].set_status_label('label'.repeat(3), &rig.host)
		}
		before := resource_count(901)
		value.dispatch_action(&Action{ kind: .push_forced_motion }, mut globals, &rig.host)!
		assert globals.forced_motion
		assert value.owner.get().values[0].status_label.len == 0
		assert resource_count(901) == before + 1
		unsafe {
			mut cell := value.owner.get()
			cell.values[0].set_status_label('retained during replay', &rig.host)
		}
		globals.dot_replaying = true
		value.dispatch_action(&Action{ kind: .push_forced_motion }, mut globals, &rig.host)!
		assert value.owner.get().values[0].status_label.len == 1
		globals.dot_replaying = false
		mut weak := value.downgrade()
		defer { weak.drop() }
		deactivate(&rig.editor, mut globals, &rig.host)!
		assert rig.state().addon.len == 0
		value.drop()
		assert weak.upgrade() == none
		for id in [u64(10) + u64(RequestKind.observe_keystrokes),
			u64(10) + u64(RequestKind.subscribe_editor)] {
			assert resource_count(1000 + int(id)) == resource_count(1200 + int(id))
		}
		assert rig.state().bindings[0].dispatch(&Action{ kind: .switch_to_normal_mode }, mut globals, &rig.host)! == false
	}
	assert_resources_released()
}

fn test_workspace_dispatch_counts_bounds_glyphs_tabs_and_settings() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		globals.pre_count = 3
		workspace_action(&rig.workspace, &Action{ kind: .menu_select_next }, mut globals, &rig.host)!
		assert calls(&rig, .dispatch_action).len == 3
		assert take_count(mut globals) == none
		clear_calls(&rig)
		globals.pre_count = 2
		workspace_action(&rig.workspace, &Action{ kind: .toggle_project_panel_focus }, mut globals, &rig.host)!
		assert calls(&rig, .dispatch_action).len == 0
		workspace_action(&rig.workspace, &Action{ kind: .toggle_project_panel_focus }, mut globals, &rig.host)!
		assert one(&rig, .dispatch_action).name == 'project_panel::ToggleFocus'
		clear_calls(&rig)
		globals.pre_count = 5
		unsafe {
			mut state := rig.state()
			state.pane_bounds = false
		}
		workspace_action(&rig.workspace, &Action{ kind: .maximize_pane }, mut globals, &rig.host)!
		assert globals.pre_count == ?u64(5)
		unsafe {
			mut state := rig.state()
			state.pane_bounds = true
		}
		workspace_action(&rig.workspace, &Action{ kind: .maximize_pane }, mut globals, &rig.host)!
		assert one(&rig, .resize_pane).amount == f32(-480)
		assert globals.pre_count == none
		clear_calls(&rig)
		workspace_action(&rig.workspace, &Action{ kind: .maximize_pane }, mut globals, &rig.host)!
		assert one(&rig, .resize_pane).amount == f32(9400)
		clear_calls(&rig)
		globals.pre_count = 3
		globals.forced_motion = true
		unsafe {
			mut state := rig.state()
			state.advance = none
		}
		workspace_action(&rig.workspace, &Action{ kind: .resize_pane_left }, mut globals, &rig.host)!
		assert !globals.forced_motion && globals.pre_count == none
		assert calls(&rig, .resize_pane).len == 0
		unsafe {
			mut state := rig.state()
			state.advance = f32(8)
		}
		for kind in [ActionKind.resize_pane_right, .resize_pane_left, .resize_pane_up,
			.resize_pane_down] {
			clear_calls(&rig)
			globals.pre_count = 2
			workspace_action(&rig.workspace, &Action{ kind: kind }, mut globals, &rig.host)!
			assert one(&rig, .resize_pane).amount == match kind {
				.resize_pane_right { f32(16) }
				.resize_pane_left { f32(-16) }
				.resize_pane_up { f32(48) }
				else { f32(-48) }
			}
		}
		clear_calls(&rig)
		globals.pre_count = 0
		globals.forced_motion = true
		workspace_action(&rig.workspace, &Action{ kind: .go_to_tab }, mut globals, &rig.host)!
		assert one(&rig, .dispatch_action).count == 0
		assert !globals.forced_motion
		clear_calls(&rig)
		globals.pre_count = 4
		workspace_action(&rig.workspace, &Action{ kind: .go_to_previous_tab }, mut globals, &rig.host)!
		assert one(&rig, .dispatch_action).count == 3
		clear_calls(&rig)
		unsafe {
			mut state := rig.state()
			state.item_count = 0
		}
		globals.pre_count = 2
		workspace_action(&rig.workspace, &Action{ kind: .go_to_previous_tab }, mut globals, &rig.host)!
		assert calls(&rig, .dispatch_action).len == 0
		workspace_action(&rig.workspace, &Action{ kind: .go_to_previous_tab }, mut globals, &rig.host)!
		assert one(&rig, .dispatch_action).name.ends_with('ActivatePreviousItem')
		unsafe {
			mut state := rig.state()
			state.document = ModeSettingsDocument{ helix_mode: true }
		}
		workspace_action(&rig.workspace, &Action{ kind: .toggle_vim_mode }, mut globals, &rig.host)!
		assert rig.state().document.vim_mode == ?bool(true)
		assert rig.state().document.helix_mode == ?bool(false)
		clear_calls(&rig)
		workspace_action(&rig.workspace, &Action{ kind: .open_default_keymap }, mut globals, &rig.host)!
		assert one(&rig, .open_bundled_keymap).text == 'JSON'
	}
	assert_resources_released()
}

fn test_mode_selection_transitions_pending_extension_and_transactions() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		set_selections(&rig, [selection(0, 5, 0, 5)])
		cell.values[0].switch_mode(.visual, false, mut globals, &rig.host)!
		assert rig.state().data.selections[0].end.column == 6
		cell.values[0].switch_mode(.normal, false, mut globals, &rig.host)!
		assert rig.state().data.selections[0].start.column == 5 && rig.state().data.selections[0].is_empty()
		assert calls(&rig, .create_visual_marks).len == 1
		cell.values[0].mode = .visual_block
		set_selections(&rig, [selection(0, 1, 0, 4), selection(1, 5, 1, 8)])
		cell.values[0].switch_mode(.normal, false, mut globals, &rig.host)!
		assert rig.state().data.selections.len == 1
		assert rig.state().data.selections[0].start == fixture_point_value(1, 7)
		cell.values[0].mode = .insert
		cell.values[0].last_mode = .visual_block
		cell.values[0].current_tx = 42
		set_selections(&rig, [selection(0, 2, 0, 4), selection(1, 2, 1, 4)])
		cell.values[0].switch_mode(.normal, false, mut globals, &rig.host)!
		assert rig.state().data.selections.len == 1
		assert rig.state().data.selections[0].start == fixture_point_value(0, 4)
		assert one(&rig, .group_until_transaction).transaction == ?u64(42)
		assert rig.state().deferred.len == 1
		drain(&rig, mut globals)!
		assert calls(&rig, .refresh_selection_anchors).len == 1
		unsafe {
			mut state := rig.state()
			state.data.pending = AnchorSelection{ id: 77, start: anchor(0, 1), end: anchor(0, 5), reversed: true }
		}
		cell.values[0].mode = .normal
		cell.values[0].switch_mode(.visual, false, mut globals, &rig.host)!
		assert cell.values[0].extended_pending_selection_id == ?u64(77)
		assert (rig.state().data.pending or { panic('pending') }).end == anchor(0, 6)
		cell.values[0].switch_mode(.normal, true, mut globals, &rig.host)!
		cell.values[0].switch_mode(.visual, false, mut globals, &rig.host)!
		assert (rig.state().data.pending or { panic('pending') }).end == anchor(0, 6)
		cell.values[0].temp_mode = true
		cell.values[0].switch_mode(.normal, true, mut globals, &rig.host)!
		assert cell.values[0].mode == .insert
		assert !cell.values[0].temp_mode
		globals.helix_enabled = true
		clear_calls(&rig)
		cell.values[0].switch_mode(.normal, true, mut globals, &rig.host)!
		assert cell.values[0].mode == .helix_normal
		assert one(&rig, .set_clip).flag
	}
	assert_resources_released()
}

fn test_recorded_selection_action_transfer_and_native_replayer_release() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		defer { globals.drop() }
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		cell.values[0].mode = .visual
		cell.values[0].selected_register = `a`
		set_selections(&rig, [selection(0, 2, 0, 8)])
		cell.values[0].start_recording(mut globals, &rig.host)!
		assert globals.recorded_selection == RecordedSelection{ kind: .single_line, cols: 6 }
		assert globals.recording_register_for_dot == ?rune(`a`)
		cell.values[0].temp_mode = true
		globals.recording_count = 4
		cell.values[0].stop_recording_immediately(Action{ kind: .clear_operators, payload: 'owned action content'.repeat(3) }, mut globals)
		assert globals.recorded_actions.len == 1
		assert globals.recording_actions.len == 0
		assert globals.recorded_count == ?u64(4)
		assert cell.values[0].exit_temporary_mode
		assert !globals.dot_recording
		set_selections(&rig, [selection(1, 3, 4, 9)])
		cell.values[0].start_recording(mut globals, &rig.host)!
		assert globals.recorded_selection == RecordedSelection{ kind: .visual, rows: 3, cols: 9 }
		cell.values[0].mode = .visual_line
		cell.values[0].start_recording(mut globals, &rig.host)!
		assert globals.recorded_selection == RecordedSelection{ kind: .visual_line, rows: 3 }
		cell.values[0].mode = .visual_block
		set_selections(&rig, [selection(5, 8, 5, 9), selection(2, 3, 2, 4)])
		cell.values[0].start_recording(mut globals, &rig.host)!
		assert globals.recorded_selection == RecordedSelection{ kind: .visual_block, rows: 3, cols: 4 }
		globals.dot_replaying = true
		globals.recorded_selection = RecordedSelection{}
		cell.values[0].start_recording(mut globals, &rig.host)!
		assert globals.recorded_selection.kind == .none
		globals.replayer = [fixture_handle(9, .replayer)]
		cell.values[0].stop_replaying(mut globals, &rig.host)!
		assert !globals.dot_replaying
		assert globals.replayer.len == 0
		assert resource_count(1209) == 1
		assert one(&rig, .stop_replayer).target == 9
		cell.values[0].record_current_action(mut globals, &rig.host)!
		assert globals.dot_recording && globals.stop_recording_after_next_action
	}
	assert_resources_released()
}

fn test_ignored_input_find_sneak_literal_replace_and_register_dispatch() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{ settings: VimSettings{ use_smartcase_find: true } }
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		mut text := shared_text('αβ')
		defer { text.drop() }
		for kind in [OperatorKind.find_forward, .find_backward] {
			clear_calls(&rig)
			cell.values[0].operator_stack = [Operator{ kind: kind, before: true, after: true, multiline: true }]
			cell.values[0].input_ignored(&text, mut globals, &rig.host)!
			motion := one(&rig, .motion).motion
			assert motion.char == `α` && motion.smartcase && motion.multiline
			assert globals.last_find != none
		}
		for kind in [OperatorKind.sneak, .sneak_backward, .digraph] {
			clear_calls(&rig)
			cell.values[0].operator_stack = [Operator{ kind: kind }]
			cell.values[0].input_ignored(&text, mut globals, &rig.host)!
			assert (cell.values[0].active_operator() or { panic('operator') }).first_char == ?rune(`α`)
			cell.values[0].input_ignored(&text, mut globals, &rig.host)!
			if kind == .digraph {
				assert one(&rig, .insert_digraph).second == `α`
			} else {
				assert one(&rig, .motion).motion.first_char == `α`
			}
		}
		clear_calls(&rig)
		cell.values[0].operator_stack = [Operator{ kind: .literal, prefix: OptionalText{ present: true, text: 'u' } }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert one(&rig, .handle_literal_input).name == 'u'
		for mode in [Mode.normal, .visual, .visual_line, .visual_block, .helix_normal, .helix_select,
			.insert, .replace] {
			clear_calls(&rig)
			cell.values[0].mode = mode
			cell.values[0].operator_stack = [Operator{ kind: .replace }]
			cell.values[0].input_ignored(&text, mut globals, &rig.host)!
			expected := match mode {
				.normal { RequestKind.normal_replace }
				.visual, .visual_line, .visual_block { .visual_replace }
				.helix_normal, .helix_select { .helix_replace }
				else { .set_cursor }
			}
			assert calls(&rig, expected).len == 1
		}
		clear_calls(&rig)
		cell.values[0].mode = .insert
		cell.values[0].operator_stack = [Operator{ kind: .register }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert one(&rig, .do_paste).text == 'contents of register α'
		assert !one(&rig, .do_paste).flag
		assert cell.values[0].operator_stack.len == 0
		cell.values[0].mode = .normal
		cell.values[0].operator_stack = [Operator{ kind: .register }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert cell.values[0].selected_register == none
		mut single := shared_text('界')
		defer { single.drop() }
		cell.values[0].operator_stack = [Operator{ kind: .register }]
		cell.values[0].input_ignored(&single, mut globals, &rig.host)!
		assert cell.values[0].selected_register == ?rune(`界`)
		for kind in [OperatorKind.mark, .record_register, .replay_register, .jump] {
			clear_calls(&rig)
			cell.values[0].operator_stack = [Operator{ kind: kind, line: true }]
			cell.values[0].input_ignored(&single, mut globals, &rig.host)!
			expected := match kind {
				.mark { RequestKind.create_mark }
				.record_register { .record_register }
				.replay_register { .replay_register }
				else { .jump }
			}
			assert calls(&rig, expected).len == 1
		}
		clear_calls(&rig)
		cell.values[0].operator_stack = []Operator{}
		cell.values[0].mode = .replace
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert one(&rig, .multi_replace).text == 'αβ'
		clear_calls(&rig)
		cell.values[0].mode = .normal
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert calls(&rig, .accept_edit_prediction).len == 1
	}
	assert_resources_released()
}

fn test_surround_state_machines_preserve_targets_and_extend_helix_selection() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		mut text := shared_text('(')
		defer { text.drop() }
		cell.values[0].operator_stack = [Operator{ kind: .add_surrounds }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert calls(&rig, .add_surrounds).len == 0
		assert cell.values[0].operator_stack.len == 1
		cell.values[0].operator_stack = [Operator{ kind: .add_surrounds, surround_target: [SurroundTarget{ encoded: 'selection' }] }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert calls(&rig, .add_surrounds).len == 1
		assert cell.values[0].operator_stack.len == 0
		cell.values[0].operator_stack = [Operator{ kind: .change_surrounds, object_target: [ObjectTarget{ encoded: 'word' }], opening: true, bracket_anchors: [AnchorPair{ present: true, opening: anchor(0, 1), closing: anchor(0, 3) }] }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert one(&rig, .change_surrounds).flag
		cell.values[0].operator_stack = [Operator{ kind: .delete_surrounds }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert calls(&rig, .delete_surrounds).len == 1
		cell.values[0].mode = .helix_select
		set_selections(&rig, [selection(0, 2, 0, 2)])
		cell.values[0].operator_stack = [Operator{ kind: .helix_surround_add }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert one(&rig, .helix_surround_add).text == '('
		assert rig.state().data.selections[0].end.column == 3
		assert cell.values[0].mode == .helix_normal
		assert cell.values[0].operator_stack.len == 0
		cell.values[0].operator_stack = [Operator{ kind: .helix_surround_replace }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert (cell.values[0].active_operator() or { panic('operator') }).replaced_char == ?rune(`(`)
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert one(&rig, .helix_surround_replace).first == `(`
		cell.values[0].operator_stack = [Operator{ kind: .helix_surround_delete }]
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		assert one(&rig, .helix_surround_delete).first == `(`
	}
	assert_resources_released()
}

fn released_editor_vim() Vim {
	mut editor := handle(NativeResource{ state: 'real editor already closed'.repeat(2) })
	defer { editor.drop() }
	return Vim{ editor_ref: editor.downgrade() }
}

fn test_helix_jump_labels_overlay_lifecycle_and_four_selection_behaviors() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		label := HelixJumpLabel{ label: [`Q`, `W`]!, range: AnchorRange{ start: anchor(0, 8), end: anchor(0, 12) } }
		assert cell.values[0].apply_helix_jump_ui([NavigationOverlay{ label: 'QW', range: label.range }], &rig.host)!
		assert rig.state().calls[rig.state().calls.len - 2].kind == .clear_navigation_overlays
		cell.values[0].operator_stack = [Operator{ kind: .helix_jump, behaviour: .move, labels: [label] }]
		mut first_text := shared_text('q')
		defer { first_text.drop() }
		cell.values[0].input_ignored(&first_text, mut globals, &rig.host)!
		op := cell.values[0].active_operator() or { panic('operator') }
		assert op.first_char == ?rune(`q`)
		mut second_text := shared_text('w')
		defer { second_text.drop() }
		cell.values[0].input_ignored(&second_text, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.len == 0
		assert rig.state().data.selections[0].start.column == 8
		assert rig.state().data.selections[0].end.column == 12
		clear_calls(&rig)
		cell.values[0].operator_stack = [Operator{ kind: .helix_jump, labels: [label] }]
		cell.values[0].handle_helix_jump_input(cell.values[0].active_operator() or { panic('operator') }, `z`, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.len == 0
		assert calls(&rig, .clear_navigation_overlays).len == 1
		cell.values[0].finish_helix_jump(label, .move_to_word_start, &rig.host)!
		assert rig.state().data.selections[0].is_empty() && rig.state().data.selections[0].start.column == 8
		set_selections(&rig, [selection(0, 2, 0, 4)])
		cell.values[0].finish_helix_jump(label, .extend_to_word_start, &rig.host)!
		assert rig.state().data.selections[0].start.column == 2 && rig.state().data.selections[0].end.column == 9
		set_selections(&rig, [selection(0, 2, 0, 4)])
		cell.values[0].finish_helix_jump(label, .extend, &rig.host)!
		assert rig.state().data.selections[0].end.column == 12
		set_selections(&rig, [selection(0, 20, 0, 24)])
		cell.values[0].finish_helix_jump(label, .extend, &rig.host)!
		assert rig.state().data.selections[0].start.column == 8 && rig.state().data.selections[0].end.column == 24 && rig.state().data.selections[0].reversed
		mut closed := released_editor_vim()
		assert !closed.apply_helix_jump_ui([NavigationOverlay{ label: 'owned overlay'.repeat(3) }], &rig.host)!
	}
	assert_resources_released()
}

fn test_keystroke_pending_ime_temporary_mode_and_editor_event_order() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		cell.values[0].exit_temporary_mode = true
		value.observe_keystrokes(&KeystrokeEvent{ action: Action{ kind: .temporary_normal } }, mut globals, &rig.host)!
		assert !cell.values[0].exit_temporary_mode && cell.values[0].mode == .normal
		cell.values[0].operator_stack = [Operator{ kind: .change }]
		value.observe_keystrokes(&KeystrokeEvent{ pending_keystrokes: true }, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.len == 1
		value.observe_keystrokes(&KeystrokeEvent{ keystroke: Keystroke{ ime_in_progress: true } }, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.len == 1
		value.observe_keystrokes(&KeystrokeEvent{ action: Action{ kind: .foreign, name: 'vim::ExternalAction' } }, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.len == 1
		globals.dot_recording = true
		value.observe_keystrokes(&KeystrokeEvent{ action: Action{ kind: .foreign, name: 'editor::ExternalAction' } }, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.len == 0 && !globals.dot_recording
		assert globals.recorded_actions.len == 1
		cell.values[0].operator_stack = [Operator{ kind: .literal, prefix: OptionalText{ present: true, text: 'u' } }]
		value.observe_keystrokes(&KeystrokeEvent{ keystroke: Keystroke{ key: 'f', control: true, alt: true, platform: true, function: true, shift: true } }, mut globals, &rig.host)!
		assert one(&rig, .handle_literal_keystroke).name == 'f'
		clear_calls(&rig)
		cell.values[0].operator_stack = []Operator{}
		value.handle_editor_event(&EditorEvent{ kind: .input_ignored, text: 'x' }, mut globals, &rig.host)!
		assert rig.state().calls[0].kind == .accept_edit_prediction
		assert rig.state().calls[1].kind == .observe_insertion
		clear_calls(&rig)
		value.handle_editor_event(&EditorEvent{ kind: .pushed_to_nav_history, anchor: anchor(2, 3), is_deactivate: true }, mut globals, &rig.host)!
		assert one(&rig, .set_mark).name == '"'
		clear_calls(&rig)
		value.handle_editor_event(&EditorEvent{ kind: .pushed_to_nav_history, anchor: anchor(2, 3) }, mut globals, &rig.host)!
		assert one(&rig, .set_mark).name == "'"
		value.handle_editor_event(&EditorEvent{ kind: .edited }, mut globals, &rig.host)!
		assert calls(&rig, .push_to_change_list).len == 1
	}
	assert_resources_released()
}

fn test_focus_selection_preservation_relative_lines_and_settings_observer() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{ settings: VimSettings{ toggle_relative_line_numbers: true } }
		defer { globals.drop() }
		mut no_window := register(&rig.editor, false, mut globals, &rig.host)!
		defer { no_window.drop() }
		assert no_window.observers.len == 0
		mut registration := register(&rig.editor, true, mut globals, &rig.host)!
		defer { registration.drop() }
		assert registration.observers.len == 1
		assert rig.state().addon.len == 0
		globals.vim_enabled = true
		registration.observers[0].settings_changed(mut globals, &rig.host)!
		assert rig.state().addon.len == 1
		mut value := rig.state().addon[0].clone()
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		cell.values[0].search.prior_selections = [AnchorRange{ start: anchor(0, 1), end: anchor(0, 2) }]
		unsafe {
			mut state := rig.state()
			state.search_open = true
		}
		set_selections(&rig, [selection(0, 4, 0, 8)])
		value.handle_editor_event(&EditorEvent{ kind: .focused }, mut globals, &rig.host)!
		assert cell.values[0].search.prior_selections.len == 0
		assert cell.values[0].mode == .visual
		assert rig.state().data.selections[0].end.column == 8
		assert globals.focused.len == 1
		cell.values[0].mode = .normal
		set_selections(&rig, [selection(0, 5, 0, 9)])
		clear_calls(&rig)
		cell.values[0].focused(false, mut globals, &rig.host)!
		assert rig.state().data.selections[0].is_empty() && rig.state().data.selections[0].start.column == 5
		assert calls(&rig, .set_relative_lines).len == 0
		globals.settings = VimSettings{}
		clear_calls(&rig)
		registration.observers[0].settings_changed(mut globals, &rig.host)!
		assert one(&rig, .set_relative_lines).optional_flag == none
		globals.helix_enabled = true
		registration.observers[0].settings_changed(mut globals, &rig.host)!
		assert rig.state().addon.len == 1 && rig.state().addon[0].mode() == .helix_normal
		assert rig.state().addon[0].id() != value.id()
		globals.vim_enabled = false
		globals.helix_enabled = false
		registration.observers[0].settings_changed(mut globals, &rig.host)!
		assert rig.state().addon.len == 0
		clear_calls(&rig)
		unsafe {
			mut state := rig.state()
			state.pane_focus = false
		}
		cell.values[0].search.prior_selections = [AnchorRange{}]
		cell.values[0].focused(true, mut globals, &rig.host)!
		assert cell.values[0].search.prior_selections.len == 1
		assert calls(&rig, .search_bar_open).len == 0
	}
	assert_resources_released()
}

fn test_local_selection_transaction_undo_and_error_cleanup() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		defer { globals.drop() }
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		cell.values[0].mode = .insert
		cell.values[0].last_mode = .visual_line
		cell.values[0].transaction_begun(8)
		assert cell.values[0].current_tx == ?u64(8)
		assert cell.values[0].undo_modes[8] == .visual_line
		cell.values[0].local_selections_changed(mut globals, &rig.host)!
		assert cell.values[0].current_anchor != none
		set_selections(&rig, [selection(1, 4, 1, 4)])
		cell.values[0].local_selections_changed(mut globals, &rig.host)!
		assert cell.values[0].current_tx == none
		assert one(&rig, .group_until_transaction).transaction == ?u64(8)
		cell.values[0].mode = .normal
		set_selections(&rig, [selection(1, 4, 1, 8)])
		unsafe {
			mut state := rig.state()
			state.data.leader_id = 20
		}
		cell.values[0].local_selections_changed(mut globals, &rig.host)!
		assert cell.values[0].mode == .normal
		unsafe {
			mut state := rig.state()
			state.data.leader_id = none
		}
		cell.values[0].local_selections_changed(mut globals, &rig.host)!
		assert cell.values[0].mode == .visual
		cell.values[0].transaction_undone(8, mut globals, &rig.host)!
		assert cell.values[0].mode == .normal
		assert rig.state().data.selections[0].start == fixture_point_value(1, 0)
		cell.values[0].mode = .visual
		cell.values[0].undo_modes[9] = .visual_block
		set_selections(&rig, [selection(2, 4, 2, 7), selection(3, 4, 3, 7)])
		cell.values[0].transaction_undone(9, mut globals, &rig.host)!
		assert rig.state().data.selections.len == 1
		assert rig.state().data.selections[0].start == fixture_point_value(2, 4)
		cell.values[0].mode = .normal
		set_selections(&rig, [selection(2, 78, 2, 90)])
		cell.values[0].transaction_undone(10, mut globals, &rig.host)!
		assert rig.state().data.selections[0].start.column == 79
		clear_calls(&rig)
		unsafe {
			mut state := rig.state()
			state.fail = RequestKind.select_display
		}
		cell.values[0].switch_mode(.visual, false, mut globals, &rig.host) or {
			assert err.msg().contains('deliberate')
			assert calls(&rig, .end_selection_change).len == 1
		}
	}
	assert_resources_released()
}

fn test_deferred_workspace_digit_search_and_activation_focus() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		defer { globals.drop() }
		unsafe {
			mut state := rig.state()
			state.data.focused = true
		}
		mut value := activate(&rig.editor, mut globals, &rig.host)!
		defer { value.drop() }
		assert rig.state().deferred.len == 1
		assert rig.state().deferred[0].kind == .focused
		assert !rig.state().deferred[0].preserve
		drain(&rig, mut globals)!
		clear_calls(&rig)
		workspace_action(&rig.workspace, &Action{ kind: .number, number: 7 }, mut globals, &rig.host)!
		assert globals.pre_count == none
		assert rig.state().deferred.len == 1
		drain(&rig, mut globals)!
		assert globals.pre_count == ?u64(7)
		clear_calls(&rig)
		workspace_action(&rig.workspace, &Action{ kind: .search_submit }, mut globals, &rig.host)!
		assert calls(&rig, .search_submit).len == 0
		assert rig.state().deferred.len == 1
		drain(&rig, mut globals)!
		assert calls(&rig, .search_submit).len == 1
		unsafe {
			mut cell := value.owner.get()
			cell.values[0].search.cmd_f_search = true
		}
		clear_calls(&rig)
		workspace_action(&rig.workspace, &Action{ kind: .search_submit }, mut globals, &rig.host)!
		assert calls(&rig, .propagate).len == 1
		assert rig.state().deferred.len == 0
		unsafe {
			mut state := rig.state()
			state.pane_focus = false
		}
		clear_calls(&rig)
		workspace_action(&rig.workspace, &Action{ kind: .search_submit }, mut globals, &rig.host)!
		assert calls(&rig, .propagate).len == 1
		assert calls(&rig, .pane_active_editor).len == 0
	}
	assert_resources_released()
}

fn test_editor_action_payloads_prediction_paste_and_exchange_modes() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		defer { globals.drop() }
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		value.dispatch_action(&Action{ kind: .push_find_forward, before: true, multiline: true }, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.last().before && cell.values[0].operator_stack.last().multiline
		value.dispatch_action(&Action{ kind: .push_object, around: true }, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.last().around
		value.dispatch_action(&Action{ kind: .push_change_surrounds, target: [ObjectTarget{ encoded: 'word' }] }, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.len == 1
		assert cell.values[0].operator_stack[0].object_target[0].encoded == 'word'
		assert !cell.values[0].operator_stack[0].opening
		assert cell.values[0].operator_stack[0].bracket_anchors.len == 0
		value.dispatch_action(&Action{ kind: .push_literal, prefix: 'u' }, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.last().prefix.text == 'u'
		for mode in [Mode.normal, .insert, .replace, .visual, .visual_line, .visual_block,
			.helix_normal, .helix_select] {
			cell.values[0].mode = mode
			cell.values[0].operator_stack = []Operator{}
			clear_calls(&rig)
			value.dispatch_action(&Action{ kind: .paste }, mut globals, &rig.host)!
			assert_paste_result(&rig, &value, mode)
		}
		cell.values[0].mode = .replace
		clear_calls(&rig)
		value.dispatch_action(&Action{ kind: .accept_edit_prediction }, mut globals, &rig.host)!
		assert cell.values[0].mode == .replace
		assert rig.state().calls[0].kind == .accept_edit_prediction
		cell.values[0].mode = .normal
		clear_calls(&rig)
		value.dispatch_action(&Action{ kind: .accept_edit_prediction }, mut globals, &rig.host)!
		assert cell.values[0].mode == .insert
		assert rig.state().calls[0].kind == .accept_edit_prediction
		assert calls(&rig, .begin_selection_change).len == 0
		cell.values[0].mode = .helix_select
		clear_calls(&rig)
		value.dispatch_action(&Action{ kind: .exchange }, mut globals, &rig.host)!
		assert calls(&rig, .exchange_visual).len == 1
		cell.values[0].mode = .normal
		cell.values[0].operator_stack = []Operator{}
		value.dispatch_action(&Action{ kind: .exchange }, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.last().kind == .exchange
	}
	assert_resources_released()
}

fn test_owned_settings_arc_copies_and_request_cleanup_on_unavailable_editor() {
	mut text := shared_text('heap-owned custom digraph'.repeat(3))
	defer { text.drop() }
	{
		content := SettingsContent{
			vim: VimSettingsContent{
				default_mode:                         .normal
				toggle_relative_line_numbers:         false
				use_system_clipboard:                 .always
				use_smartcase_find:                   false
				use_regex_search:                     false
				gdefault:                             false
				custom_digraphs:                      {
					'ab': text.clone()
				}
				highlight_on_yank_duration:           0
				cursor_shape:                         CursorSettingsContent{ normal: .block, replace: .underline, visual: .block, insert: .inherit }
				show_edit_predictions_in_normal_mode: false
			}
		}
		assert text.owner.strong_count() == 2
		settings := from_settings(&content)
		assert text.owner.strong_count() == 3
		assert *settings.custom_digraphs['ab'].text() == *text.text()
		assert text.owner.strong_count() == 3
	}
	assert text.owner.strong_count() == 1
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut closed := released_editor_vim()
		defer { closed.drop() }
		_ = closed.update_editor(Request{ kind: .paste, action: Action{ native: [fixture_handle(8, .command)] } }, &rig.host)!
		assert resource_count(1208) == 1
		mut unavailable := host(handle(NativeResource{ state: 'native adapter boundary'.repeat(2) }))
		defer { unavailable.drop() }
		init(&unavailable) or { assert err.msg().contains('adapter unavailable') }
	}
	assert_resources_released()
}

fn assert_paste_result(rig &Rig, value &SharedVim, mode Mode) {
	if mode == .replace {
		assert calls(rig, .paste_replace).len == 1
		return
	}
	if mode in [.visual, .visual_line, .visual_block] {
		assert value.owner.get().values[0].selected_register == ?rune(`+`)
		assert one(rig, .vim_paste).flag
		return
	}
	assert calls(rig, .paste).len == 1
	if mode == .helix_select {
		assert value.mode() == .helix_normal
	}
}

fn fixture_editor(resource &NativeResource, request &Request) !Reply {
	mut reply := fixture_editor_body(resource, request)!
	if fixture_state(resource).owning_replies {
		reply.handles << fixture_handle(180, .subscription)
	}
	return reply
}

fn fixture_sibling(resource &NativeResource, mut vim Vim, mut globals Globals, request &Request) !Reply {
	mut reply := fixture_sibling_body(resource, mut vim, mut globals, request)!
	if fixture_state(resource).owning_replies {
		reply.handles << fixture_handle(180, .subscription)
	}
	return reply
}

fn test_owned_replies_release_void_editor_sibling_and_scalar_results() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		defer { globals.drop() }
		unsafe {
			mut state := rig.state()
			state.owning_replies = true
			state.search_open = true
		}
		sync_vim_settings_to_editor(&VimEditorSettingsState{}, &rig.editor, &rig.host)!
		assert resource_count(1180) == 9 && resource_count(1380) == 9
		init(&rig.host)!
		register_workspace(&rig.workspace, &rig.host)!
		assert resource_count(1180) == 28 && resource_count(1380) == 28
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		cell.values[0].operator_stack = [Operator{ kind: .literal }]
		mut text := shared_text('u')
		defer { text.drop() }
		cell.values[0].input_ignored(&text, mut globals, &rig.host)!
		value.handle_editor_event(&EditorEvent{ kind: .edited }, mut globals, &rig.host)!
		cell.values[0].search.prior_selections = [AnchorRange{}]
		cell.values[0].focused(true, mut globals, &rig.host)!
		assert cell.values[0].search.prior_selections.len == 0
		cell.values[0].switch_mode(.visual, false, mut globals, &rig.host)!
		workspace_action(&rig.workspace, &Action{ kind: .maximize_pane }, mut globals, &rig.host)!
		unsafe {
			mut state := rig.state()
			state.advance = none
		}
		workspace_action(&rig.workspace, &Action{ kind: .resize_pane_left }, mut globals, &rig.host)!
		value.drop()
		assert resource_count(1180) > 50
		assert resource_count(1180) == resource_count(1380)
	}
	assert_resources_released()
}

fn test_insert_normal_before_operator_count_and_dot_replay() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{ pre_count: 5, forced_motion: true, dot_recording: true }
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		cell.values[0].mode = .insert
		cell.values[0].operator_stack = [Operator{ kind: .delete }]
		action := Action{ kind: .normal_before }
		value.dispatch_action(&action, mut globals, &rig.host)!
		assert cell.values[0].operator_stack.len == 0 && value.mode() == .insert
		assert globals.dot_recording && globals.pre_count == ?u64(5) && globals.forced_motion
		value.dispatch_action(&action, mut globals, &rig.host)!
		assert !globals.dot_recording && globals.pre_count == none && !globals.forced_motion
		assert globals.recorded_count == ?u64(5)
		assert globals.recorded_actions.last().action.kind == .normal_before
		assert one(&rig, .repeat_insert).count == 5
		assert calls(&rig, .create_mark).len == 0 && value.mode() == .insert
		globals.dot_replaying = true
		mut reversed := selection(1, 4, 1, 8)
		reversed.reversed = true
		reversed.goal = SelectionGoal{ kind: .horizontal_position, start: 4 }
		set_selections(&rig, [reversed, selection(2, 0, 2, 0)])
		value.dispatch_action(&action, mut globals, &rig.host)!
		assert value.mode() == .normal
		assert one(&rig, .create_mark).text == '^'
		assert !one(&rig, .dismiss_menus_and_popups).flag
		assert calls(&rig, .repeat_insert).len == 1
		assert rig.state().data.selections == [selection(1, 3, 1, 3), selection(2, 0, 2, 0)]
	}
	assert_resources_released()
}

fn test_insert_temporary_normal_preserves_selection() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		mut cell := unsafe { value.owner.get() }
		cell.values[0].mode = .insert
		set_selections(&rig, [selection(3, 2, 3, 6)])
		value.dispatch_action(&Action{kind: .temporary_normal}, mut globals, &rig.host)!
		assert value.mode() == .normal && cell.values[0].temp_mode
		assert calls(&rig, .select_display).len == 0
		cell.values[0].switch_mode(.normal, false, mut globals, &rig.host)!
		assert value.mode() == .insert && !cell.values[0].temp_mode
	}
	assert_resources_released()
}

fn test_insert_helix_append_restore_only_if_unchanged() {
	for scenario in 0 .. 5 {
		reset()
		check_helix_append(scenario)!
		assert_resources_released()
	}
}

fn check_helix_append(scenario int) ! {
	mut rig := new_rig()
	defer { rig.drop() }
	mut globals := Globals{ helix_enabled: true }
	mut value := new_fixture_vim(&rig, &globals)!
	defer { value.drop() }
	mut cell := unsafe { value.owner.get() }
	cell.values[0].mode = .insert
	cell.values[0].helix_append_state = HelixAppendState{
		selections_before_append: [AnchorRange{anchor(0, 1), anchor(0, 5)}]
		cursors_after_append: [AnchorRange{anchor(0, 5), anchor(0, 5)}]
	}
	set_selections(&rig, [selection(0, 5, 0, 5)])
	if scenario == 1 { cell.values[0].current_tx = u64(7) }
	if scenario == 2 { cell.values[0].current_anchor = anchor_selection(0, 5, 0, 5) }
	if scenario == 3 { set_selections(&rig, [selection(0, 4, 0, 4)]) }
	if scenario == 4 { set_selections(&rig, [selection(0, 5, 0, 5), selection(1, 0, 1, 0)]) }
	value.dispatch_action(&Action{kind: .normal_before}, mut globals, &rig.host)!
	assert value.mode() == .helix_normal && cell.values[0].helix_append_state == none
	assert calls(&rig, .dismiss_menus_and_popups).len == 1
	if scenario == 0 {
		assert rig.state().data.selections == [selection(0, 1, 0, 5)]
	} else {
		assert calls(&rig, .select_anchor_ranges).len == 0
	}
}

fn test_insert_adjacent_characters_use_heads_and_one_edit_batch() {
	reset()
	{
		mut rig := new_rig()
		defer { rig.drop() }
		mut globals := Globals{}
		mut value := new_fixture_vim(&rig, &globals)!
		defer { value.drop() }
		register_insert(&value, &rig.editor, &rig.host)!
		mut state := unsafe { rig.state() }
		assert state.bindings.len == 4
		state.characters = [CharacterInsertion{Point{0, 1}, `λ`}, CharacterInsertion{Point{1, 0}, `\n`},
			CharacterInsertion{Point{2, 1}, `🍐`}, CharacterInsertion{Point{1, 2}, `x`}]
		mut reversed := selection(1, 1, 1, 4)
		reversed.reversed = true
		set_selections(&rig, [selection(0, 0, 0, 0), reversed, selection(2, 0, 2, 0), selection(2, 2, 2, 2)])
		assert state.bindings[2].dispatch(&Action{kind: .insert_from_above}, mut globals, &rig.host)!
		assert state.insertions == [CharacterInsertion{Point{1, 1}, `λ`}, CharacterInsertion{Point{2, 2}, `x`}]
		assert state.bindings[3].dispatch(&Action{kind: .insert_from_below}, mut globals, &rig.host)!
		assert state.insertions == [CharacterInsertion{Point{1, 1}, `🍐`}]
		assert calls(&rig, .insert_characters).len == 2
	}
	assert_resources_released()
}
