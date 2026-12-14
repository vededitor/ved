module vimstate

import sync.arc

struct SqlRecord {
	query    string
	bindings []SqlValue
}

struct Prepared {
	id    u64
	query string
}

struct Fixture {
mut:
	sql_fail_stage      int
	check_load_owner    int = -1
	entities            []arc.Arc[vimstate.Resource]
	clipboard           []ClipboardItem
	primary             []ClipboardItem
	states              []MarksState
	views               []MarksView
	load_jobs           []LoadMarksJob
	database_jobs       []DatabaseJob
	match_jobs          []UpdateMarksJob
	register_modal_jobs []RegisterModalJob
	marks_modal_jobs    []MarksModalJob
	records             []SqlRecord
	prepared            []Prepared
	events              []string
	setting             UseSystemClipboard
	platform            Platform
	file_path           bool = true
	singleton           bool = true
	database_id         ?i64 = i64(42)
	enabled             bool
	active_editor       bool = true
	focused_editor      bool = true
	addon               bool = true
	open_found          bool = true
	worktree_mode       int
	open_calls          int
	next_subscription   u64 = 100
	next_entity         int = 16
	sql_error           bool
	select_bad          bool
	notify_count        int
	dismiss_count       int
	jump_text           string
}

__global (
	fixture       Fixture
	test_released [512]int
	test_created  [512]int
)

fn release_native(id u64) {
	test_released[int(id)]++
	if id == 230 { fixture.match_jobs = []UpdateMarksJob{} }
}

fn unique_resource(id u64) Resource {
	test_created[int(id)]++
	return Resource{ id: id, release: release_native }
}

fn resource(index int) arc.Arc[vimstate.Resource] { return fixture.entities[index].clone() }

fn reset_fixture() {
	fixture.states = []MarksState{}
	fixture.views = []MarksView{}
	fixture.load_jobs = []LoadMarksJob{}
	fixture.database_jobs = []DatabaseJob{}
	fixture.match_jobs = []UpdateMarksJob{}
	fixture.register_modal_jobs = []RegisterModalJob{}
	fixture.marks_modal_jobs = []MarksModalJob{}
	fixture.clipboard = []ClipboardItem{}
	fixture.primary = []ClipboardItem{}
	fixture.records = []SqlRecord{}
	fixture.prepared = []Prepared{}
	fixture.entities = []arc.Arc[vimstate.Resource]{}
	fixture.events = []string{}
	fixture.setting = .never
	fixture.platform = .linux
	fixture.file_path = true
	fixture.singleton = true
	fixture.database_id = i64(42)
	fixture.enabled = false
	fixture.active_editor = true
	fixture.focused_editor = true
	fixture.addon = true
	fixture.open_found = true
	fixture.worktree_mode = 0
	fixture.open_calls = 0
	fixture.next_subscription = 100
	fixture.next_entity = 16
	fixture.sql_error = false
	fixture.sql_fail_stage = 0
	fixture.check_load_owner = -1
	fixture.select_bad = false
	fixture.notify_count = 0
	fixture.dismiss_count = 0
	fixture.jump_text = ''
	test_released = [512]int{}
	test_created = [512]int{}
	for i in 0 .. 32 { fixture.entities << arc.new(unique_resource(u64(i))) }
}

fn mock_lower(c rune) rune {
	if c == `Ä` { return `ä` }
	if c >= `A` && c <= `Z` { return c + 32 }
	return c
}

fn mock_upper(c rune) bool { return c == `Ä` || c >= `A` && c <= `Z` }

fn mock_platform() Platform { return fixture.platform }

fn mock_setting() UseSystemClipboard { return fixture.setting }

fn mock_write_clipboard(item ClipboardItem) { fixture.clipboard = [item] }

fn mock_write_primary(item ClipboardItem) { fixture.primary = [item] }

fn mock_read_clipboard() []ClipboardItem { return fixture.clipboard.clone() }

fn mock_read_primary() []ClipboardItem { return fixture.primary.clone() }

fn mock_clipboard_text(item &ClipboardItem) OptionalText {
	mut result := ''
	mut present := false
	for i in 0 .. item.entries.len {
		if item.entries[i].kind == .string_value {
			result += item.entries[i].text
			present = true
		}
	}
	return OptionalText{ present: present, text: result }
}

fn mock_editor(editor &Resource) EditorSnapshot {
	return EditorSnapshot{ multibuffer: resource(if editor.id == 9 { 7 } else { 6 }), head: Anchor{ token: 102, buffer_id: 4 } }
}

fn mock_multi(buffer &Resource) MultiBufferSnapshot {
	return MultiBufferSnapshot{
		owner:        resource(int(buffer.id))
		entity_id:    buffer.id
		singleton_id: if buffer.id == 6 && fixture.singleton {
			?u64(u64(4))
		} else {
			none
		}
	}
}

fn mock_anchor(_snapshot &Resource, anchor Anchor) ?TextAnchor {
	if anchor.token == 0 { return none }
	return TextAnchor{ token: anchor.token, buffer_id: 4 }
}

fn mock_buffer(_multi &Resource, id u64) []arc.Arc[vimstate.Resource] { return [resource(int(id))] }

fn mock_display_path(_buffer &Resource) OptionalText {
	return if fixture.file_path { some_text('file') } else { OptionalText{} }
}

fn mock_new_marks() arc.Arc[vimstate.Resource] {
	index := fixture.next_entity
	fixture.next_entity++
	return resource(index)
}

fn mock_install_marks(_owner &Resource, state MarksState) { fixture.states << state }

fn mock_workspace(workspace &Resource) WorkspaceSnapshot {
	return WorkspaceSnapshot{
		id:             workspace.id
		database_id:    fixture.database_id
		project:        resource(2)
		active_editor:  if fixture.active_editor {
			[resource(8)]
		} else {
			[]arc.Arc[vimstate.Resource]{}
		}
		focused_editor: if fixture.focused_editor {
			[resource(8)]
		} else {
			[]arc.Arc[vimstate.Resource]{}
		}
		editors:        [resource(8), resource(9)]
	}
}

fn mock_store(_project &Resource) arc.Arc[vimstate.Resource] { return resource(3) }

fn mock_subscription() Resource {
	id := fixture.next_subscription
	fixture.next_subscription++
	return unique_resource(id)
}

fn mock_subscribe_store(_store &Resource, state arc.Weak[vimstate.Resource]) Resource {
	drop_owned(state)
	return mock_subscription()
}

fn mock_schedule_load(job LoadMarksJob) { fixture.load_jobs << job }

fn mock_workspace_id(_owner &Resource, host &Host) ?i64 {
	return fixture.states[0].workspace_id(host)
}

fn mock_apply_loaded(_owner &Resource, loaded LoadedMarks, host &Host) {
	fixture.states[0].loaded(loaded, host)
}

fn mock_db() VimDb { return VimDb{ connection: resource(10) } }

fn mock_worktrees(_project &Resource) []WorktreeSnapshot {
	if fixture.worktree_mode == 1 {
		return [WorktreeSnapshot{ id: 1, abs_path: path_owner('/root') },
			WorktreeSnapshot{ id: 2, abs_path: path_owner('/root') }]
	}
	if fixture.worktree_mode == 2 {
		return [
			WorktreeSnapshot{ id: 1, abs_path: path_owner('/root'), style: .windows },
			WorktreeSnapshot{ id: 2, abs_path: path_owner('/root') },
		]
	}
	return [WorktreeSnapshot{ id: 1, abs_path: path_owner('/root') }]
}

fn mock_strip(path &PathValue, root &PathValue) OptionalText {
	prefix := root.raw + '/'
	if path.raw.starts_with(prefix) { return some_text(path.raw[prefix.len..].clone()) }
	return OptionalText{}
}

fn mock_relative(path &string, style PathStyle) !arc.Arc[vimstate.PathValue] {
	if style == .windows { return error('invalid relative path') }
	return path_owner(path.clone())
}

fn mock_open(_project &Resource, _path &ProjectPath) []arc.Arc[vimstate.Resource] {
	fixture.open_calls++
	if fixture.open_found { return [resource(4)] }
	return []arc.Arc[vimstate.Resource]{}
}

fn mock_project_path(_buffer &Resource) []ProjectPath {
	if !fixture.file_path { return []ProjectPath{} }
	return [ProjectPath{ worktree_id: 1, path: path_owner('file') }]
}

fn mock_absolute(_project &Resource, path &ProjectPath) []arc.Arc[vimstate.PathValue] {
	return [path_owner('/root/' + path.path.get().raw)]
}

fn mock_id(value &Resource) u64 { return value.id }

fn mock_clip(_buffer &Resource, point Point, bias Bias) Point {
	assert bias == .left
	return Point{
		row:    if point.row > 9 { 9 } else { point.row }
		column: if point.column > 5 {
			5
		} else {
			point.column
		}
	}
}

fn mock_before(buffer &Resource, point Point) TextAnchor {
	return TextAnchor{ buffer_id: buffer.id, token: u64(point.row) * 100 + point.column }
}

fn mock_summaries(_buffer &Resource, anchors &[]TextAnchor) []Point {
	mut points := []Point{}
	for anchor in anchors {
		points << Point{ row: u32(anchor.token / 100), column: u32(anchor.token % 100) }
	}
	return points
}

fn mock_raw(anchor Anchor) ?TextAnchor {
	if anchor.token == 0 { return none }
	return TextAnchor{ token: anchor.token, buffer_id: anchor.buffer_id }
}

fn mock_singleton(buffer &Resource) []arc.Arc[vimstate.Resource] {
	if buffer.id == 6 && fixture.singleton { return [resource(4)] }
	return []arc.Arc[vimstate.Resource]{}
}

fn mock_subscribe(_buffer &Resource, state arc.Weak[vimstate.Resource], _kind WatchKind) Resource {
	drop_owned(state)
	return mock_subscription()
}

fn mock_excerpt(_snapshot &Resource, anchor TextAnchor) ?Anchor {
	if anchor.token == 0 { return none }
	return Anchor{ token: anchor.token, buffer_id: anchor.buffer_id }
}

fn mock_schedule_db(job DatabaseJob) { fixture.database_jobs << job }

fn mock_log(message &string) { fixture.events << message.clone() }

fn mock_observer(kind ObserveKind) { fixture.events << kind.str() }

fn mock_bindings(enabled bool) { fixture.events << 'keys:${enabled}' }

fn mock_namespace(enabled bool) { fixture.events << 'namespace:${enabled}' }

fn mock_interceptor(enabled bool) { fixture.events << 'interceptor:${enabled}' }

fn mock_enabled() bool { return fixture.enabled }

fn mock_multi_workspaces() []MultiWorkspaceSnapshot {
	return [MultiWorkspaceSnapshot{ workspaces: [resource(1)] }]
}

fn mock_release_observer(_workspace &Resource, id u64) { fixture.events << 'watch-release:${id}' }

fn mock_register_modal(_workspace &Resource, kind ModalKind) { fixture.events << 'modal:${kind}' }

fn mock_toggle_registers(_workspace &Resource, job RegisterModalJob, _window &Window) {
	fixture.register_modal_jobs << job
}

fn mock_toggle_marks(_workspace &Resource, job MarksModalJob, _window &Window) {
	fixture.marks_modal_jobs << job
}

fn mock_notify() { fixture.notify_count++ }

fn mock_theme() Theme {
	return Theme{ font: FontSpec{ family: 'Fixture Mono', features: ['liga'], fallbacks: ['Symbols'], weight: 500, style: 'italic' }, font_size: 14, line_height: 1.5 }
}

fn mock_invisible(c rune) bool { return c < rune(0x20) || c == rune(0x200b) }

fn mock_replacement(c rune) OptionalText {
	if c == 1 { return some_text('^A') }
	return OptionalText{}
}

fn mock_style(id u32) []HighlightStyle {
	if id == 1 { return [HighlightStyle{ color: .text_accent, native: [resource(14)] }] }
	return []HighlightStyle{}
}

fn mock_schedule_matches(job UpdateMarksJob) Resource {
	fixture.match_jobs << job
	return unique_resource(230)
}

fn mock_read_matches(_state &Resource, input &MarksReadInput, host &Host) []MarksMatch {
	return fixture.states[0].collect_matches(input, host)
}

fn mock_apply_matches(_picker &Resource, update MarksMatchesUpdate, host &Host) {
	update.apply(mut fixture.views[0].delegate, host)
}

fn mock_point(_snapshot &Resource, anchor Anchor) Point {
	return Point{ row: u32(anchor.token / 100), column: u32(anchor.token % 100) }
}

fn mock_text_point(_buffer &Resource, anchor TextAnchor) Point {
	return Point{ row: u32(anchor.token / 100), column: u32(anchor.token % 100) }
}

fn mock_chunks(_buffer &Resource, request LineRequest) []Chunk {
	assert request.tree_sitter && request.diagnostics
	return [Chunk{ text: 'let ', highlight_id: u32(1) }, Chunk{ text: 'value' },
		Chunk{ text: ';', highlight_id: u32(99) }]
}

fn mock_title(_buffer &Resource) string { return 'Other buffer' }

fn mock_addon(_editor &Resource) []arc.Arc[vimstate.Resource] {
	if fixture.addon { return [resource(13)] }
	return []arc.Arc[vimstate.Resource]{}
}

fn mock_focused(_workspace &Resource, _window &Window) []arc.Arc[vimstate.Resource] {
	if fixture.focused_editor { return [resource(8)] }
	return []arc.Arc[vimstate.Resource]{}
}

fn mock_jump(_vim &Resource, text arc.Arc[vimstate.SharedText], line bool, change bool, _window &Window) {
	assert !line && !change
	fixture.jump_text = text.get().value.clone()
	drop_owned(text)
}

fn mock_dismiss() { fixture.dismiss_count++ }

fn mock_path_lossy(path &PathValue) string { return path.raw.clone() }

fn mock_domain(domain DatabaseDomain) {
	assert domain.name == 'VimDb'
	assert domain.dependencies == ['WorkspaceDb']
	assert domain.migrations.len == 2
	drop_owned(domain)
}

fn mock_sql_write(_connection &Resource) !Resource {
	if fixture.sql_fail_stage == 1 { return error('write lease failed') }
	return unique_resource(240)
}

fn mock_prepare(_connection &Resource, query &string) !Resource {
	if fixture.sql_fail_stage == 2 { return error('prepare failed') }
	id := u64(250 + fixture.prepared.len)
	fixture.prepared << Prepared{ id: id, query: query.clone() }
	return unique_resource(id)
}

fn mock_execute(query &Resource, bindings &[]SqlValue) ! {
	if fixture.sql_error || fixture.sql_fail_stage == 3 { return error('sqlite write failed') }
	mut statement := ''
	for i in 0 .. fixture.prepared.len {
		if fixture.prepared[i].id == query.id {
			statement = fixture.prepared[i].query.clone()
			break
		}
	}
	fixture.records << SqlRecord{ query: statement, bindings: bindings.clone() }
}

fn mock_select_marks(_connection &Resource, query &string, id i64) ![]SqlMarkRow {
	if fixture.check_load_owner >= 0 {
		assert fixture.entities[fixture.check_load_owner].strong_count() == 1
	}
	assert *query == get_marks_sql
	assert id == 42
	if fixture.select_bad {
		return [
			SqlMarkRow{ path: path_owner('/root/file'), name: 'bad', value: 'bad' },
			SqlMarkRow{ path: path_owner('/root/file'), name: 'A', value: '[[1,2],[9,8]]' },
		]
	}
	return [SqlMarkRow{ path: path_owner('/root/file'), name: 'A', value: '[[1,2],[9,8]]' }]
}

fn mock_select_paths(_connection &Resource, query &string, id i64) ![]NamePath {
	assert *query == get_global_paths_sql
	assert id == 42
	return [NamePath{ name: 'A', path: path_owner('/root/file') }]
}

fn mock_encode(pairs &[]PointPair) !string {
	mut values := []string{}
	for pair in pairs { values << '[${pair.row},${pair.column}]' }
	return '[' + values.join(',') + ']'
}

fn mock_decode(text &string) ![]PointPair {
	if *text == 'bad' { return error('invalid point JSON') }
	return [PointPair{ row: 1, column: 2 }, PointPair{ row: 9, column: 8 }]
}

fn mock_action_clone(_action &Resource) Resource { return unique_resource(300) }

fn action_box() ActionBox {
	return ActionBox{ resource: unique_resource(300), clone_native: mock_action_clone }
}

fn host_mock() Host {
	return Host{
		lowercase_first:           mock_lower
		is_uppercase:              mock_upper
		platform:                  mock_platform
		clipboard_setting:         mock_setting
		write_clipboard:           mock_write_clipboard
		write_primary:             mock_write_primary
		read_clipboard:            mock_read_clipboard
		read_primary:              mock_read_primary
		clipboard_text:            mock_clipboard_text
		editor_snapshot:           mock_editor
		multibuffer_snapshot:      mock_multi
		anchor_to_buffer_anchor:   mock_anchor
		multibuffer_buffer:        mock_buffer
		buffer_file_path_display:  mock_display_path
		new_marks_entity:          mock_new_marks
		install_marks_state:       mock_install_marks
		workspace_snapshot:        mock_workspace
		project_buffer_store:      mock_store
		subscribe_buffer_store:    mock_subscribe_store
		schedule_load:             mock_schedule_load
		marks_workspace_id:        mock_workspace_id
		apply_loaded:              mock_apply_loaded
		global_db:                 mock_db
		project_worktrees:         mock_worktrees
		strip_prefix:              mock_strip
		relative_path:             mock_relative
		open_buffer:               mock_open
		buffer_project_path:       mock_project_path
		absolute_path:             mock_absolute
		buffer_id:                 mock_id
		clip_point:                mock_clip
		anchor_before:             mock_before
		summaries_for_anchors:     mock_summaries
		raw_text_anchor:           mock_raw
		multibuffer_singleton:     mock_singleton
		entity_id:                 mock_id
		subscribe_buffer:          mock_subscribe
		anchor_in_excerpt:         mock_excerpt
		schedule_database:         mock_schedule_db
		log_error:                 mock_log
		log_debug:                 mock_log
		install_observer:          mock_observer
		set_vim_keybindings:       mock_bindings
		show_namespace:            mock_namespace
		set_command_interceptor:   mock_interceptor
		vim_enabled:               mock_enabled
		multi_workspaces:          mock_multi_workspaces
		observe_workspace_release: mock_release_observer
		register_modal_action:     mock_register_modal
		toggle_registers:          mock_toggle_registers
		toggle_marks:              mock_toggle_marks
		notify:                    mock_notify
		theme:                     mock_theme
		is_invisible:              mock_invisible
		replacement:               mock_replacement
		syntax_style:              mock_style
		schedule_matches:          mock_schedule_matches
		read_marks_matches:        mock_read_matches
		apply_marks_matches:       mock_apply_matches
		anchor_to_point:           mock_point
		text_anchor_to_point:      mock_text_point
		multibuffer_line_chunks:   mock_chunks
		buffer_line_chunks:        mock_chunks
		multibuffer_title:         mock_title
		vim_addon:                 mock_addon
		focused_editor:            mock_focused
		vim_jump:                  mock_jump
		emit_dismiss:              mock_dismiss
		path_lossy:                mock_path_lossy
		register_database:         mock_domain
		sql_write:                 mock_sql_write
		sql_prepare:               mock_prepare
		sql_execute:               mock_execute
		sql_select_marks:          mock_select_marks
		sql_select_paths:          mock_select_paths
		encode_pairs:              mock_encode
		decode_pairs:              mock_decode
	}
}

fn marks_state() MarksState {
	owner := resource(11)
	workspace := resource(1)
	state := MarksState{ owner: owner.downgrade(), workspace: workspace.downgrade(), subscription: unique_resource(110) }
	drop_owned(owner)
	drop_owned(workspace)
	return state
}

fn read_text(globals &VimGlobals, name rune, host &Host) string {
	editors := []arc.Arc[vimstate.Resource]{}
	values := globals.read_register(name, &editors, host)
	defer { drop_owned(values) }
	if values.len == 0 { return '<none>' }
	return values[0].text.get().value.clone()
}

fn test_modes_operator_status_and_recording_policy() {
	for mode in [Mode.normal, .insert, .replace, .visual, .visual_line, .visual_block, .helix_normal,
		.helix_select] {
		name := mode.serialized_name()
		parsed := mode_from_serialized(&name) or { panic(err) }
		assert parsed == mode
	}
	assert Mode.normal.display() == 'NORMAL'
	assert Mode.helix_normal.display() == 'NORMAL'
	assert Mode.helix_select.display() == 'SELECT'
	assert Mode.visual_line.display() == 'VISUAL LINE'
	assert Mode.visual_block.display() == 'VISUAL BLOCK'
	assert Mode.insert.display() == 'INSERT' && Mode.replace.display() == 'REPLACE'
	assert Mode.visual.display() == 'VISUAL'
	assert Mode.helix_normal.has_selection() && !Mode.helix_normal.is_visual()
	assert Mode.helix_select.is_visual() && Mode.helix_select.is_helix()
	assert Mode.normal.is_normal() && !Mode.insert.has_selection()
	assert Operator{ kind: .object }.id() == 'i'
	assert Operator{ kind: .object, around: true }.id() == 'a'
	assert Operator{ kind: .find_forward, before: true }.id() == 't'
	assert Operator{ kind: .find_backward, after: true }.id() == 'T'
	assert Operator{ kind: .jump, line: true }.id() == "'"
	assert Operator{ kind: .digraph, first_char: `\n` }.status() == '^Kenter'
	assert Operator{ kind: .literal, prefix: some_text('\t') }.status() == '^Vtab'
	assert Operator{ kind: .literal, prefix: some_text(' ') }.status() == '^Vspace'
	assert Operator{ kind: .helix_surround_replace, replaced_char: `(` }.status() == 'mr('
	assert Operator{ kind: .auto_indent }.id() == 'eq' && Operator{ kind: .auto_indent }.status() == '='
	assert Operator{ kind: .shell_command }.id() == 'sh' && Operator{ kind: .shell_command }.status() == '='
	assert Operator{ kind: .helix_next }.status() == ']' && Operator{ kind: .helix_previous }.status() == '['
	assert Operator{ kind: .rot13 }.id() == Operator{ kind: .rot47 }.id()
	assert !Operator{ kind: .add_surrounds }.is_waiting(.normal)
	assert Operator{ kind: .add_surrounds }.is_waiting(.visual)
	assert Operator{ kind: .add_surrounds, surround_target: [SurroundTarget{ encoded: 'word' }] }.is_waiting(.normal)
	assert !Operator{ kind: .change_surrounds }.is_waiting(.visual)
	assert Operator{ kind: .change_surrounds, object_target: [ObjectTarget{ encoded: 'word' }] }.is_waiting(.normal)
	assert Operator{ kind: .helix_jump }.is_waiting(.normal)
	assert !Operator{ kind: .helix_jump }.starts_dot_recording()
	assert Operator{ kind: .helix_next }.starts_dot_recording()
	assert Operator{ kind: .add_surrounds }.starts_dot_recording()
	assert !Operator{ kind: .add_surrounds, surround_target: [SurroundTarget{}] }.starts_dot_recording()
	assert !Operator{ kind: .yank }.starts_dot_recording()
}

fn test_clipboard_roundtrip_first_string_and_metadata() {
	reset_fixture()
	content := Register{ text: text_owner('hello'), clipboard_selections: ClipboardMetadata{ present: true, selections: [ClipboardSelection{ encoded_json: '{"len":5}' }] } }
	clipboard := register_to_clipboard(content)
	assert clipboard.entries[0].metadata.present
	roundtrip := register_from_clipboard(clipboard)
	assert roundtrip.text.get().value == 'hello'
	assert roundtrip.clipboard_selections.selections[0].encoded_json == '{"len":5}'
	drop_owned(roundtrip)
	empty_metadata := register_to_clipboard(Register{ text: text_owner('empty'), clipboard_selections: ClipboardMetadata{ present: true } })
	assert empty_metadata.entries[0].metadata.present && empty_metadata.entries[0].metadata.selections.len == 0
	drop_owned(empty_metadata)
	first := register_from_clipboard(ClipboardItem{
		entries: [
			ClipboardEntry{ kind: .other, native: [resource(14)] },
			ClipboardEntry{ kind: .string_value, text: 'first' },
			ClipboardEntry{ kind: .string_value, text: 'second' },
		]
	})
	assert first.text.get().value == 'first'
	assert fixture.entities[14].strong_count() == 1
	drop_owned(first)
	missing := register_from_clipboard(ClipboardItem{ entries: [ClipboardEntry{ kind: .other }] })
	assert missing.text.get().value == '' && !missing.clipboard_selections.present
	drop_owned(missing)
}

fn test_register_selection_rotation_append_and_clipboard_stamp() {
	reset_fixture()
	host := host_mock()
	mut globals := VimGlobals{}
	retained := text_owner('retained')
	globals.write_registers(Register{ text: retained.clone() }, `x`, false, MotionKind{}, &host)
	assert retained.strong_count() == 3
	globals.write_registers(register_from_string('replacement'), `x`, false, MotionKind{}, &host)
	assert retained.strong_count() == 1
	drop_owned(retained)
	globals.write_registers(Register{ text: text_owner('one'), clipboard_selections: ClipboardMetadata{ present: true } }, `ä`, false, MotionKind{}, &host)
	globals.write_registers(register_from_string('two'), `Ä`, false, MotionKind{}, &host)
	assert read_text(&globals, `ä`, &host) == 'onetwo' && read_text(&globals, `"`, &host) == 'onetwo'
	appended := globals.stored_register(`ä`)
	assert !appended[0].clipboard_selections.present
	drop_owned(appended)
	globals.write_registers(register_from_string('ignored'), `/`, true, MotionKind{}, &host)
	assert read_text(&globals, `"`, &host) == 'onetwo'
	globals.write_registers(register_from_string('primary'), `*`, false, MotionKind{}, &host)
	assert fixture.primary[0].entries[0].text == 'primary' && fixture.clipboard.len == 0
	fixture.platform = .other
	globals.write_registers(register_from_string('fallback'), `*`, false, MotionKind{}, &host)
	assert fixture.clipboard[0].entries[0].text == 'fallback'
	globals.write_registers(register_from_string('explicit'), `"`, false, MotionKind{}, &host)
	assert read_text(&globals, `0`, &host) == 'explicit'
	for i in 1 .. 12 {
		globals.write_registers(register_from_string('line${i}\n'), none, false, MotionKind{}, &host)
	}
	assert read_text(&globals, `1`, &host) == 'line11\n'
	assert read_text(&globals, `9`, &host) == 'line3\n'
	globals.write_registers(register_from_string('small'), none, false, MotionKind{}, &host)
	assert read_text(&globals, `-`, &host) == 'small' && read_text(&globals, `1`, &host) == 'line11\n'
	globals.write_registers(register_from_string('linewise'), none, false, MotionKind{ linewise: true }, &host)
	assert read_text(&globals, `-`, &host) == 'linewise' && read_text(&globals, `1`, &host) == 'linewise'
	fixture.setting = .on_yank
	globals.write_registers(register_from_string('yanked'), none, true, MotionKind{}, &host)
	assert !globals.system_clipboard_is_newer(&host)
	fixture.clipboard = [ClipboardItem{
		entries: [
			ClipboardEntry{ kind: .string_value, text: 'outside' },
			ClipboardEntry{ kind: .string_value, text: ' joined' },
		]
	}]
	assert globals.system_clipboard_is_newer(&host)
	assert read_text(&globals, `"`, &host) == 'outside'
	fixture.setting = .never
	assert read_text(&globals, `"`, &host) == 'yanked'
	assert read_text(&globals, `_`, &host) == '<none>'
	drop_owned(globals)
}

fn test_recording_clones_actions_and_moves_dot_state_once() {
	reset_fixture()
	mut globals := VimGlobals{ dot_recording: true, stop_recording_after_next_action: true, recording_count: uint(6), recording_register_for_dot: `a`, recording_register: `q` }
	globals.observe_action(action_box())
	assert !globals.dot_recording && !globals.stop_recording_after_next_action
	assert globals.recorded_count == ?uint(uint(6)) && globals.recording_count == none
	assert globals.recorded_register_for_dot == ?rune(`a`) && globals.recording_register_for_dot == none
	assert globals.recording_actions.len == 0 && globals.recorded_actions.len == 1
	assert globals.recordings.len == 1, 'recording count ${globals.recordings.len}'
	assert globals.recordings[0].actions.len == 1, 'actions ${globals.recordings[0].actions.len}'
	assert test_created[300] == 2, 'created ${test_created[300]}, released ${test_released[300]}'
	clone := globals.recorded_actions[0].clone()
	assert test_created[300] == 3
	drop_owned(clone)
	assert test_released[300] == 1
	text := text_owner('inserted')
	globals.ignore_current_insertion = true
	globals.observe_insertion(&text, SignedRange{ start: -2, end: 3 })
	assert globals.recordings[0].actions.len == 1 && !globals.ignore_current_insertion
	globals.replayer = [unique_resource(301)]
	globals.observe_action(action_box())
	assert globals.recordings[0].actions.len == 1
	globals.observe_insertion(&text, SignedRange{ start: -2, end: 3 })
	assert globals.recordings[0].actions.len == 2
	assert text.strong_count() == 2
	insertion := globals.recordings[0].actions[1].clone()
	assert text.strong_count() == 3 && insertion.utf16_range_to_replace == ?SignedRange(SignedRange{ start: -2, end: 3 })
	drop_owned(insertion)
	focus := resource(13)
	globals.focused = [focus.downgrade()]
	upgraded := globals.focused_vim()
	assert upgraded.len == 1 && focus.strong_count() == 3
	drop_owned(upgraded)
	drop_owned(globals)
	assert text.strong_count() == 1 && test_created[300] == test_released[300] && test_released[301] == 1
	drop_owned(text)
	drop_owned(focus)
	mut registration := Registration{}
	mut app := AppState{}
	actions := [action_box()]
	before := test_created[300]
	registration.on_keystroke(mut app, &actions)
	assert test_created[300] == before + 2 && test_released[300] == test_created[300] - 1
	drop_owned(actions)
	assert test_released[300] == test_created[300]
}

struct CallbackContext {
mut:
	calls int
}

fn update_callback(mut globals VimGlobals, mut context CallbackContext) int {
	globals.pre_count = uint(3)
	context.calls++
	return context.calls
}

fn test_global_registration_settings_and_workspace_release() {
	reset_fixture()
	host := host_mock()
	mut app := AppState{}
	mut registration := register(mut app, &host)
	assert fixture.events == ['keystrokes', 'new_registers_workspace', 'new_marks_workspace', 'settings',
		'new_workspace']
	registration.on_settings(mut app, &host)
	assert fixture.events[5..] == ['keys:false', 'interceptor:false', 'namespace:false']
	fixture.enabled = true
	registration.on_settings(mut app, &host)
	assert app.globals.marks.len == 1 && fixture.states.len == 1 && fixture.load_jobs.len == 1
	assert fixture.entities[16].strong_count() == 2
	count := fixture.events.len
	registration.on_settings(mut app, &host)
	assert fixture.events.len == count
	workspace := resource(1)
	registration.on_new_workspace(.new_registers_workspace, mut app, &workspace, &host)
	registration.on_new_workspace(.new_marks_workspace, mut app, &workspace, &host)
	assert fixture.events[fixture.events.len - 2..] == ['modal:registers', 'modal:marks']
	app.globals.on_workspace_release(1)
	assert app.globals.marks.len == 0 && fixture.entities[16].strong_count() == 1
	mut context := CallbackContext{}
	assert update_globals[CallbackContext, int](mut app, mut context, update_callback) == 1
	view := app.globals_view()
	assert view.pre_count == ?uint(uint(3))
	drop_owned(view)
	fixture.enabled = false
	registration.on_settings(mut app, &host)
	assert app.globals.pre_count == none
	fixture.load_jobs = []LoadMarksJob{}
	fixture.states = []MarksState{}
	assert test_released[100] == 1
	drop_owned(workspace)
	drop_owned(app)
}

fn test_marks_memory_file_rename_delete_and_subscription_release() {
	reset_fixture()
	host := host_mock()
	mut state := marks_state()
	multi := resource(6)
	other := resource(7)
	buffer := resource(4)
	fixture.file_path = false
	state.set_mark('A', &multi, [Anchor{ token: 102, buffer_id: 4 }, Anchor{ token: 0 },
		Anchor{ token: 203, buffer_id: 4 }], &host)
	name_a := 'A'
	local := state.get_mark(&name_a, &multi, &host)
	assert local.len == 1 && local[0].kind == .local && local[0].anchors.len == 3
	drop_owned(local)
	foreign := state.get_mark(&name_a, &other, &host)
	assert foreign[0].kind == .buffer && foreign[0].entity_id == 6
	drop_owned(foreign)
	state.delete_mark('A', &multi, &host)
	assert location_index(&state.global_marks, &name_a) >= 0
	assert anchors_index(&state.multibuffer_marks[0].entries, &name_a) < 0
	assert fixture.database_jobs.len == 1 && fixture.database_jobs[0].kind == .delete_global_path
	state.set_mark('b', &multi, [Anchor{ token: 102, buffer_id: 4 }, Anchor{ token: 0 }], &host)
	fixture.file_path = true
	state.on_buffer_event(&buffer, .file_handle_changed, &host)
	assert state.multibuffer_marks.len == 0 && state.buffer_marks[0].entries[0].anchors.len == 1
	assert state.buffer_marks[0].entries[0].anchors[0].token == 102
	assert state.watched_buffers[0].location.kind == .path
	assert test_released[100] == 1 && test_released[101] == 1
	state.set_mark('C', &multi, [Anchor{ token: 905, buffer_id: 4 }], &host)
	name_c := 'C'
	remote := state.get_mark(&name_c, &other, &host)
	assert remote[0].kind == .path && remote[0].points == [Point{ row: 9, column: 5 }]
	drop_owned(remote)
	state.delete_mark('C', &multi, &host)
	assert location_index(&state.global_marks, &name_c) < 0
	state.on_buffer_release(4)
	assert state.watched_buffers.len == 0 && state.buffer_marks.len == 0
	assert test_released[102] == 1 && test_released[103] == 1
	drop_owned(state)
	assert test_released[110] == 1
	drop_owned(buffer)
	drop_owned(multi)
	drop_owned(other)
}

fn test_serialized_mark_delta_jobs_and_exact_path_ownership() {
	reset_fixture()
	host := host_mock()
	mut state := marks_state()
	buffer := resource(4)
	path := path_owner('/root/file')
	state.buffer_marks = [TextAnchorGroup{ buffer_id: 4, entries: [NamedTextAnchors{ name: 'A', anchors: [TextAnchor{ token: 102, buffer_id: 4 }] }] }]
	state.serialize_buffer_marks(path.clone(), &buffer, &host)
	assert fixture.database_jobs.len == 2
	assert fixture.database_jobs[0].kind == .set_global_path && fixture.database_jobs[1].kind == .set_marks
	assert path.strong_count() == 5
	state.serialize_buffer_marks(path.clone(), &buffer, &host)
	assert fixture.database_jobs.len == 2 && path.strong_count() == 5
	state.buffer_marks[0].entries = [NamedTextAnchors{ name: 'A', anchors: [TextAnchor{ token: 203, buffer_id: 4 }] }]
	state.serialize_buffer_marks(path.clone(), &buffer, &host)
	assert fixture.database_jobs.len == 3 && fixture.database_jobs[2].marks.entries[0].points == [Point{ row: 2, column: 3 }]
	fixture.database_jobs = []DatabaseJob{}
	assert path.strong_count() == 3
	drop_owned(state)
	assert path.strong_count() == 1
	drop_owned(path)
	drop_owned(buffer)
}

fn test_loading_marks_clips_points_and_uses_first_matching_worktree() {
	reset_fixture()
	host := host_mock()
	workspace := resource(1)
	owner := new_marks_state(&workspace, &host)
	assert fixture.load_jobs.len == 1
	job := fixture.load_jobs.pop()
	drop_owned(owner)
	fixture.check_load_owner = 16
	job.run(&host)
	assert fixture.states[0].serialized_marks[0].marks.entries[0].points[1] == Point{ row: 9, column: 8 }
	assert fixture.states[0].buffer_marks[0].entries[0].anchors[1].token == 905
	assert fixture.states[0].watched_buffers.len == 1 && fixture.open_calls == 1
	fixture.worktree_mode = 1
	fixture.open_found = false
	fixture.open_calls = 0
	fixture.states[0].loaded(LoadedMarks{ global_paths: [NamePath{ name: 'B', path: path_owner('/root/file') }] }, &host)
	assert fixture.open_calls == 1
	fixture.worktree_mode = 2
	fixture.open_found = true
	fixture.open_calls = 0
	fixture.states[0].loaded(LoadedMarks{ global_paths: [NamePath{ name: 'C', path: path_owner('/root/file') }] }, &host)
	assert fixture.open_calls == 1
	assert 'invalid relative path' in fixture.events
	assert fixture.entities[16].strong_count() == 1
	drop_owned(workspace)
}

fn test_database_sql_json_filtering_and_error_unwind() {
	reset_fixture()
	host := host_mock()
	register_database(&host)
	db := mock_db()
	path := path_owner('/root/file')
	db.set_marks(42, path.clone(), PointTable{
		entries: [
			NamedPoints{ name: 'a', points: [Point{ row: 1, column: 2 }, Point{ row: 9, column: 8 }] },
			NamedPoints{ name: 'Z', points: []Point{} },
		]
	}, &host) or { panic(err) }
	assert fixture.records.len == 2 && fixture.records[0].query == set_marks_sql
	assert fixture.records[0].bindings[0].integer == 42 && fixture.records[0].bindings[1].text == 'a'
	assert fixture.records[0].bindings[3].text == '[[1,2],[9,8]]'
	assert fixture.records[1].bindings[3].text == '[]'
	assert test_released[240] == 1 && test_released[250] == 1
	assert path.strong_count() == 3
	fixture.records = []SqlRecord{}
	assert path.strong_count() == 1
	fixture.select_bad = true
	marks := db.get_marks(42, &host) or { panic(err) }
	assert marks.len == 1 && marks[0].name == 'A' && marks[0].points.len == 2
	assert 'invalid point JSON' in fixture.events
	drop_owned(marks)
	paths := db.get_global_marks_paths(42, &host) or { panic(err) }
	assert paths.len == 1 && paths[0].name == 'A'
	drop_owned(paths)
	db.delete_mark(42, path.clone(), 'a', &host) or { panic(err) }
	db.set_global_mark_path(42, 'Z', path.clone(), &host) or { panic(err) }
	db.delete_global_marks_path(42, 'Z', &host) or { panic(err) }
	assert fixture.records[0].query == delete_mark_sql && fixture.records[0].bindings[2].paths[0].get().raw == '/root/file'
	assert fixture.records[1].query == set_global_path_sql && fixture.records[2].query == delete_global_path_sql
	fixture.records = []SqlRecord{}
	fixture.sql_error = true
	mut failed := false
	db.set_marks(42, path.clone(), PointTable{ entries: [NamedPoints{ name: 'a', points: [Point{}] }] }, &host) or { failed = true }
	assert failed && path.strong_count() == 1
	assert test_created[240] == test_released[240]
	for i in 250 .. 250 + fixture.prepared.len {
		assert test_created[i] == test_released[i]
	}
	drop_owned(path)
	drop_owned(db)
	assert fixture.entities[10].strong_count() == 1
}

fn test_register_modal_rendering_escape_ranges_and_utf8_cutoff() {
	reset_fixture()
	host := host_mock()
	delegate := RegistersViewDelegate{
		matches: [
			RegisterMatch{ name: `q`, contents: text_owner('a\t\n\r' + rune(1).str() + rune(0x200b).str() + 'z') },
			RegisterMatch{ name: `r`, contents: text_owner('a'.repeat(100) + 'éx') },
		]
	}
	rows := delegate.render_match(0, true, &host)
	assert rows[0].segments[0].text == '"q  a\\t\\n\\r^A\\u200Bz'
	assert rows[0].segments[0].highlights.len == 6
	assert rows[0].segments[0].highlights[1].range == ByteRange{ start: 5, end: 7 }
	assert rows[0].height == 21 && rows[0].gap == 1 && rows[0].px == 2
	assert rows[0].segments[0].style.font.features == ['liga'] && rows[0].segments[0].style.font.fallbacks == ['Symbols']
	drop_owned(rows)
	cutoff := delegate.render_match(1, false, &host)
	assert cutoff[0].segments[0].text.len == 106 && cutoff[0].segments[0].text.ends_with('é')
	drop_owned(cutoff)
	drop_owned(delegate)
	mut globals := VimGlobals{}
	globals.store_register(`z`, register_from_string('last'))
	globals.store_register(`b`, register_from_string('second'))
	globals.store_register(`"`, register_from_string('unnamed'))
	globals.store_register(`%`, register_from_string('stale'))
	fixture.clipboard = [register_to_clipboard(register_from_string('clipboard'))]
	fixture.primary = [register_to_clipboard(register_from_string('primary'))]
	editors := [resource(8)]
	view := new_registers_view(&globals, &editors, &host)
	assert view.delegate.matches.len == 6
	expected := [`"`, `%`, `*`, `+`, `b`, `z`]
	for i in 0 .. expected.len {
		assert view.delegate.matches[i].name == expected[i]
	}
	assert view.delegate.matches[1].contents.get().value == 'file'
	assert view.initial_width_rem == 36 && view.nonsearchable && view.uniform
	drop_owned(view)
	drop_owned(editors)
	drop_owned(globals)
	assert fixture.entities[4].strong_count() == 1 && fixture.entities[6].strong_count() == 1
}

fn test_marks_collection_deduplicates_sorts_and_releases_syntax_styles() {
	reset_fixture()
	host := host_mock()
	mut state := marks_state()
	state.multibuffer_marks = [
		AnchorGroup{
			entity_id: 6
			entries:   [
				NamedAnchors{ name: 'a', anchors: [Anchor{ token: 102 }] },
				NamedAnchors{ name: 'A', anchors: []Anchor{} },
			]
		},
		AnchorGroup{ entity_id: 7, entries: [NamedAnchors{ name: 'Z', anchors: [Anchor{ token: 1203 }] }] },
	]
	state.buffer_marks = [TextAnchorGroup{
		buffer_id: 4
		entries:   [
			NamedTextAnchors{ name: 'a', anchors: [TextAnchor{ token: 999 }] },
			NamedTextAnchors{ name: 'b', anchors: [TextAnchor{ token: 203 }] },
		]
	}]
	state.serialized_marks = [SerializedPath{
		path:  path_owner('/other')
		marks: PointTable{
			entries: [
				NamedPoints{ name: 'A', points: [Point{ row: 5, column: 6 }] },
				NamedPoints{ name: 'B', points: [Point{ row: 99, column: 999 }] },
				NamedPoints{ name: 'ä', points: [Point{}] },
				NamedPoints{ name: '', points: [Point{}] },
			]
		}
	}]
	for name in ['A', 'B', 'ä', ''] {
		state.set_location(name.clone(), path_location(path_owner('/other')))
	}
	state.set_location('Z', buffer_location(7))
	input := MarksReadInput{ workspace: resource(1), editor: resource(8) }
	matches := state.collect_matches(&input, &host)
	assert matches.len == 6
	assert fixture.entities[14].strong_count() == 3
	update := prepare_marks_matches(matches)
	assert update.point_column_width == 9
	expected := ['', 'a', 'b', 'ä', 'B', 'Z']
	for i in 0 .. expected.len {
		assert update.matches[i].name == expected[i]
	}
	assert update.matches[1].info.line == 'let value;' && update.matches[1].info.highlights[0].range == ByteRange{ start: 0, end: 4 }
	assert update.matches[5].info.kind == .title && update.matches[5].info.title == 'Other buffer'
	workspace := resource(1)
	mut view := new_marks_view(workspace.downgrade())
	update.apply(mut view.delegate, &host)
	row := view.delegate.render_match(4, true, &host)
	assert row[0].segments[0].text == '`B  100,1000 '
	assert row[0].segments[1].text == '/other' && row[0].gap == 0 && row[0].height == 21
	drop_owned(row)
	drop_owned(view)
	assert fixture.entities[14].strong_count() == 1
	drop_owned(workspace)
	drop_owned(input)
	drop_owned(state)
}

fn test_marks_tasks_capture_release_cancellation_and_confirmation() {
	reset_fixture()
	host := host_mock()
	mut state := marks_state()
	state.multibuffer_marks = [AnchorGroup{ entity_id: 6, entries: [NamedAnchors{ name: 'a', anchors: [Anchor{ token: 102 }] }] }]
	fixture.states << state
	workspace := resource(1)
	picker := resource(12)
	fixture.views << new_marks_view(workspace.downgrade())
	app := AppState{ globals: VimGlobals{ marks: [MarksOwner{ workspace_id: 1, owner: resource(11) }] } }
	before := workspace.strong_count()
	handles := fixture.views[0].delegate.update_matches('ignored', &picker, &host)
	assert handles.len == 1 && fixture.match_jobs.len == 1 && workspace.strong_count() == before + 1
	job := fixture.match_jobs.pop()
	job.run(&app, &host)
	assert workspace.strong_count() == before && fixture.views[0].delegate.matches.len == 1 && fixture.notify_count == 1
	drop_owned(handles)
	window := Window{}
	fixture.addon = false
	fixture.views[0].delegate.confirm(false, &window, &host)
	assert fixture.dismiss_count == 0
	fixture.addon = true
	fixture.views[0].delegate.confirm(true, &window, &host)
	assert fixture.dismiss_count == 1 && fixture.jump_text == 'a'
	handles2 := fixture.views[0].delegate.update_matches('', &picker, &host)
	assert workspace.strong_count() == before + 1
	drop_owned(handles2)
	assert fixture.match_jobs.len == 0 && workspace.strong_count() == before
	fixture.views = []MarksView{}
	assert fixture.entities[14].strong_count() == 1
	isolated := arc.new(unique_resource(31))
	mut expired := new_marks_view(isolated.downgrade())
	drop_owned(isolated)
	no_task := expired.delegate.update_matches('', &picker, &host)
	assert no_task.len == 0 && test_released[31] == 1
	drop_owned(no_task)
	drop_owned(expired)
	drop_owned(app)
	drop_owned(picker)
	drop_owned(workspace)
}

fn test_expired_load_job_and_failed_database_job_release_captures() {
	reset_fixture()
	host := host_mock()
	owner := arc.new(unique_resource(31))
	job := LoadMarksJob{ state: owner.downgrade() }
	drop_owned(owner)
	job.run(&host)
	assert test_released[31] == 1
	path := path_owner('/root/file')
	fixture.sql_error = true
	database_job := DatabaseJob{ kind: .set_global_path, connection: resource(10), workspace_id: 42, path: [path.clone()], name: 'A' }
	assert fixture.entities[10].strong_count() == 2 && path.strong_count() == 2
	mut failed := false
	database_job.run(&host) or { failed = true }
	assert failed
	assert fixture.entities[10].strong_count() == 1 && path.strong_count() == 1
	assert test_created[240] == test_released[240] && test_created[250] == test_released[250]
	fixture.sql_error = false
	for stage in 1 .. 4 {
		fixture.sql_fail_stage = stage
		next := DatabaseJob{ kind: .set_global_path, connection: resource(10), workspace_id: 42, path: [path.clone()], name: 'A' }
		mut stage_failed := false
		next.run(&host) or { stage_failed = true }
		assert stage_failed
		assert path.strong_count() == 1, 'stage ${stage}, path owners ${path.strong_count()}'
		assert fixture.entities[10].strong_count() == 1, 'stage ${stage}, db owners ${fixture.entities[10].strong_count()}'
	}
	drop_owned(path)
}
