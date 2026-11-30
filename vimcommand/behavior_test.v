// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

struct Event implements IClone {
	kind        NativeKind
	target      u64
	text        string
	detail      string
	paths       []string
	options     []string
	action      Action
	range       AnchorRange
	count       u64
	flag        bool
	second_flag bool
	third_flag  bool
	intent      ?SaveIntent
	terminal    []TerminalSpawn
	bytes       []u8
	lease_ids   []u64
}

struct Fixture {
mut:
	events                []Event
	acquired              [1024]int
	released              [1024]int
	next_id               u64 = 20
	roles                 map[u64]NativeKind
	patterns              map[u64]string
	ready                 bool
	exists                bool
	answer                int
	load_state            PollState = .ready
	load_text             string    = 'loaded'
	factory_state         PollState = .ready
	spawn_state           PollState = .ready
	output_state          PollState = .ready
	output                []u8
	stderr                []u8
	stdin_pending         bool
	key_mode              Mode = .normal
	dispatch_text         []string
	dispatch_edits        []TextEdit
	key_edits             []TextEdit
	key_selections        []Selection
	normal_edits          []TextEdit
	normal_selections     []Selection
	matches               []FuzzyMatch
	directories           []DirectoryEntry
	motion_points         []Point
	invalid_anchor_offset ?int
	map_rows              map[u32]u32
}

__global (
	fixture = Fixture{}
)

fn release_test(id u64) {
	fixture.released[id]++
	assert fixture.released[id] <= fixture.acquired[id], 'double native release ${id}'
}

fn lease_test(id u64) Lease {
	fixture.acquired[id]++
	return new_lease(id, release_test)
}

fn fresh_lease(kind NativeKind) Lease {
	id := fixture.next_id
	fixture.next_id++
	fixture.roles[id] = kind
	return lease_test(id)
}

fn reset_fixture() {
	fixture.events.clear()
	fixture.patterns.clear()
	fixture.roles.clear()
	fixture.dispatch_text.clear()
	fixture.dispatch_edits.clear()
	fixture.key_edits.clear()
	fixture.key_selections.clear()
	fixture.normal_edits.clear()
	fixture.normal_selections.clear()
	fixture.matches.clear()
	fixture.directories.clear()
	fixture.motion_points.clear()
	fixture.map_rows.clear()
	mut acquired := 0
	mut released := 0
	for i in 0 .. 1024 {
		assert fixture.acquired[i] == fixture.released[i], 'native leak before reset ${i}: ${fixture.acquired[i]}/${fixture.released[i]}'
		acquired += fixture.acquired[i]
		released += fixture.released[i]
		fixture.acquired[i] = 0
		fixture.released[i] = 0
	}
	println('native balance: acquired=${acquired}; released=${released}')
	fixture.next_id = 20
	fixture.ready = false
	fixture.exists = false
	fixture.answer = 0
	fixture.load_state = .ready
	fixture.load_text = 'loaded'
	fixture.factory_state = .ready
	fixture.spawn_state = .ready
	fixture.output_state = .ready
	fixture.output.clear()
	fixture.stderr.clear()
	fixture.stdin_pending = false
	fixture.key_mode = .normal
	fixture.invalid_anchor_offset = none
}

fn record_event(mut events []Event, request &NativeRequest) {
	mut ids := []u64{}
	for lease in request.leases { ids << lease.id }
	events << Event{ kind: request.kind, target: request.target, text: request.text.clone(), detail: request.detail.clone(), paths: request.paths.clone(), options: request.options.clone(), action: request.action.clone(), range: request.range, count: request.count, flag: request.flag, second_flag: request.second_flag, third_flag: request.third_flag, intent: request.save_intent, terminal: request.terminal.clone(), bytes: request.bytes.clone(), lease_ids: ids }
}

fn fixture_build(_ u64, name &string) !ActionResult {
	return one_action(external_action(name.clone()))
}

fn fixture_replacement(_ u64, text &string, range CommandRange) !ActionResult {
	if text.starts_with('/') {
		return one_action(node_action(ActionNode{ kind: .replace, text: text.clone(), range: range }))
	}
	return no_action()
}

fn fixture_map(_ u64, row u32) !ActiveRowResult {
	if row in fixture.map_rows { return ActiveRowResult{ found: true, row: fixture.map_rows[row] } }
	return ActiveRowResult{}
}

fn host_test() Host {
	return Host{ owners: [lease_test(1)], context_id: 1, request: fixture_request, poll: fixture_poll, resolver: Resolver{ context_id: 1, build: fixture_build, replacement: fixture_replacement } }
}

fn vim_test(text string) Vim {
	return Vim{ host: host_test(), entity: [lease_test(2)], workspace: [lease_test(4)], project: [lease_test(5)], worktree: [lease_test(6)], project_directory: ['/root'], editor: Editor{ text: text, entity: [lease_test(3)], file_path: 'file.rs', file_present: true, local_path: 'dir/file.rs', selections: [Selection{}], active_row_mapping: fixture_map } }
}

fn context_test() CompletionContext {
	workspace := lease_test(4)
	return CompletionContext{ host: host_test(), workspace: [downgrade_lease(&workspace)], registry: generate_commands(), home: '/home/user' }
}

fn request_job(kind NativeKind) NativeReply {
	return NativeReply{ state: .pending, leases: [fresh_lease(kind)] }
}

fn fixture_request(_ u64, request NativeRequest) !NativeReply {
	record_event(mut fixture.events, &request)
	match request.kind {
		.relative_path {
			return NativeReply{ accepted: !request.text.starts_with('/') && !request.text.starts_with('C:'), text: request.text.clone(), debug_text: '"' + request.text + '"' }
		}
		.entry_exists { return NativeReply{ accepted: fixture.exists } }
		.prompt, .load_file, .send_keystrokes, .exec_in_shell, .process_output, .list_directory,
		.fuzzy_matches, .spawn_terminal {
			return request_job(request.kind)
		}
		.task_control { return NativeReply{ leases: [fresh_lease(.task_control)] } }
		.spawn_process {
			if fixture.spawn_state != .ready {
				return NativeReply{ state: fixture.spawn_state, text: 'spawn failed' }
			}
			if request.options.len == 3 && request.options[2] == 'piped' {
				return NativeReply{ leases: [fresh_lease(.spawn_process), fresh_lease(.pipe_stdin)] }
			}
			return NativeReply{ leases: [fresh_lease(.spawn_process)] }
		}
		.write_stdin {
			if fixture.stdin_pending { return request_job(.write_stdin) }
			return NativeReply{}
		}
		.flush_stdin { return NativeReply{} }
		.parse_keystroke {
			return NativeReply{ accepted: request.text != '\x00', text: request.text.clone() }
		}
		.dispatch {
			if request.action.nodes.len > 0 && request.action.nodes[0].name == 'vim::NormalBefore' {
				return NativeReply{ edits: fixture.normal_edits.clone(), selections: fixture.normal_selections.clone(), has_selections: fixture.normal_selections.len > 0 }
			}
			return NativeReply{ editor_text: fixture.dispatch_text.clone(), edits: fixture.dispatch_edits.clone() }
		}
		.regex_compile {
			if request.text == 'invalid[' { return NativeReply{ text: 'invalid regex' } }
			lease := fresh_lease(.regex_compile)
			fixture.patterns[lease.id] = request.text.clone()
			return NativeReply{ accepted: true, leases: [lease] }
		}
		.regex_match { return NativeReply{ accepted: fixture_regex_match(&request) } }
		.show_search { return NativeReply{ accepted: true } }
		.resolve_anchor {
			if offset := fixture.invalid_anchor_offset {
				if request.range.start.offset == offset { return NativeReply{} }
			}
			return NativeReply{ accepted: true }
		}
		.motion_range, .object_range { return NativeReply{ points: fixture.motion_points.clone() } }
		else { return NativeReply{ accepted: true } }
	}
}

fn fixture_poll(_ u64, id u64) !NativeReply {
	if !fixture.ready { return NativeReply{ state: .pending } }
	kind := fixture.roles[id]
	return match kind {
		.prompt { NativeReply{ number: fixture.answer } }
		.load_file { NativeReply{ state: fixture.load_state, text: fixture.load_text.clone() } }
		.send_keystrokes {
			NativeReply{ mode: fixture.key_mode, edits: fixture.key_edits.clone(), selections: fixture.key_selections.clone(), has_selections: fixture.key_selections.len > 0 }
		}
		.exec_in_shell {
			if fixture.factory_state == .ready {
				NativeReply{ leases: [fresh_lease(.exec_in_shell)] }
			} else {
				NativeReply{ state: fixture.factory_state, text: 'factory failed' }
			}
		}
		.process_output {
			NativeReply{ state: fixture.output_state, bytes: fixture.output.clone(), stderr: fixture.stderr.clone(), text: 'output failed' }
		}
		.list_directory { NativeReply{ directories: fixture.directories.clone() } }
		.fuzzy_matches { NativeReply{ matches: fixture.matches.clone() } }
		.spawn_terminal { NativeReply{ accepted: true, number: 0 } }
		else { NativeReply{} }
	}
}

fn event_count(kind NativeKind) int {
	mut n := 0
	for event in fixture.events { if event.kind == kind { n++ } }
	return n
}

fn last_event(kind NativeKind) Event {
	for i := fixture.events.len - 1; i >= 0; i-- {
		if fixture.events[i].kind == kind { return fixture.events[i].clone() }
	}
	panic('missing ${kind}')
}

fn parse_test(query string) Action {
	registry := generate_commands()
	resolver := Resolver{ build: fixture_build, replacement: fixture_replacement }
	ranged := parse_range(&query)
	for command in registry.values {
		result := parse_command(&command, &ranged.query, ranged.range, &resolver) or { panic(err) }
		if result.values.len > 0 { return result.values[0].clone() }
	}
	panic('cannot parse ${query}')
}

fn test_range_parser_saturation_unicode_and_consumed_invalid_quote() {
	reset_fixture()
	cases := ['+4294967295', '-4294967295', '+2147483648', '-2147483648', '+2147483647+1',
		'-2147483648-1']
	expected := [i32(-1), 1, -2147483648, 2147483647, 2147483647, 2147483646]
	for i, text in cases {
		parsed := parse_range(&text)
		r := parsed.range or { panic('range') }
		assert r.start.offset == expected[i]
	}
	huge := '999999999999999999999999x'
	parsed := parse_range(&huge)
	assert (parsed.range or { panic('range') }).start.row == u32(0xffffffff)
	assert parsed.query == 'x'
	marked := "'猫+2delete"
	mark := parse_range(&marked)
	assert (mark.range or { panic('mark') }).start.name == `猫`
	assert mark.query == 'delete'
	bad := "'"
	invalid := parse_range(&bad)
	assert invalid.range == none
	assert invalid.query == ''
	semi := ';4write'
	semi_range := parse_range(&semi)
	assert (semi_range.range or { panic('range') }).start.kind == .current_line
}

fn test_range_resolution_optional_nonlinear_mapping_marks_and_order() {
	reset_fixture()
	mut vim := vim_test('a\nb\nc\nd\ne\nf')
	vim.editor.active_buffer = true
	fixture.map_rows[1] = u32(4)
	assert position_buffer_row(Position{ kind: .line, row: 2, offset: -1 }, &vim.editor) or { panic(err) } == 3
	assert position_buffer_row(Position{ kind: .line, row: 3 }, &vim.editor) or { panic(err) } == 2
	vim.editor.marks['a'] = Mark{ local: true, anchors: [anchor_at(&vim.editor, Point{ row: 3 }, .right)] }
	assert position_buffer_row(Position{ kind: .mark, name: `a`, offset: -1 }, &vim.editor) or { panic(err) } == 2
	range := CommandRange{ start: Position{ kind: .last_line }, end: Position{ kind: .line, row: 1 } }
	assert command_buffer_range(range, &vim.editor) or { panic(err) } == RowRange{ start: 0, end: 5 }
	if _ := position_buffer_row(Position{ kind: .mark, name: `z` }, &vim.editor) {
		assert false
	}
	vim.editor.marks['e'] = Mark{ local: true }
	if _ := position_buffer_row(Position{ kind: .mark, name: `e` }, &vim.editor) {
		assert false
	}
}

fn test_options_aliases_literal_spaces_and_duplicate_suggestions() {
	reset_fixture()
	empty := ''
	all := option_possibilities(&empty)
	assert all.len == 16
	for text in ['nu', 'nonu', 'rnu', 'nornu', 'ic', 'noic', 'gd', 'nogd'] {
		assert option_from(&text) != none
	}
	invalid := 'wrap  nu'
	assert option_possible_commands(&invalid).items.len == 0
	query := 'nu no'
	items := option_possible_commands(&query)
	assert items.items.len == 8
	assert items.items[0].text == ':set number nowrap'
}

fn test_command_registry_queries_arguments_ranges_and_bangs() {
	reset_fixture()
	registry := generate_commands()
	assert registry.values.len == 79
	for q in ['w', 'wr', 'wri', 'writ', 'write'] {
		parsed := parse_test(q)
		assert action_kind(&parsed) == .save
	}
	write := parse_test('w!  file.txt  ')
	assert write.nodes[0].text == 'file.txt'
	assert (write.nodes[0].save_intent or { panic('intent') }) == .overwrite
	normal := parse_test('norm Afoo  ')
	assert normal.nodes[0].text == 'Afoo  '
	count := parse_test('3cn')
	assert action_kind(&count) == .with_count
	assert count.nodes[0].count == 3
	sort := parse_test('sort i')
	assert action_kind(&sort) == .with_range
	assert sort.nodes[1].name == 'editor::SortLinesCaseInsensitive'
	assert (sort.nodes[0].range or { panic('range') }) == buffer_range_all()
	for query in ['wrote', 'writefoo', 'w\tfile'] {
		assert get_parsed_query(&registry.values[0], &query).values.len == 0
	}
	forced := 'w!!file'
	forced_result := get_parsed_query(&registry.values[0], &forced)
	assert forced_result.values[0].args == '!file'
}

fn test_positions_are_utf8_byte_offsets() {
	reset_fixture()
	text := ':é猫foo'
	query := '猫fo'
	assert generate_positions(&text, &query) == [3, 6, 7]
	partial := '猫z'
	assert generate_positions(&text, &partial) == [3]
}

fn test_interception_special_precedence_and_matching_parse() {
	reset_fixture()
	context := context_test()
	for input in [':12', ':::?needle', ':%s/a/b/', ':!echo', 'g/foo/delete'] {
		task := command_interceptor(&input, &context) or { panic(err) }
		assert task.phase == .ready
		assert task.result.items.len == 1
		assert !task.result.exclusive
	}
	query := 'g!#a\\(b\\)\\#c(d)#norm A'
	parsed := parse_matching_lines(&query, none)
	assert parsed.values.len == 1
	assert parsed.values[0].search == 'a(b)#c\\(d\\)'
	assert parsed.values[0].invert
	assert parsed.values[0].remaining == 'norm A'
	for invalid in ['g"x"d', 'g|x|d', 'g猫x猫d'] {
		assert parse_matching_lines(&invalid, none).values.len == 0
	}
	input := 'se nu '
	task := command_interceptor(&input, &context) or { panic(err) }
	assert task.result.items.len == 16
}

fn test_completion_pending_fuzzy_positions_and_context_lifetime() {
	reset_fixture()
	mut task := completion_dropping_context()
	assert event_count(.list_directory) == 1
	assert last_event(.list_directory).text == '/root/src'
	assert fixture.released[1] == 0
	assert fixture.released[4] == 1
	assert !(poll_interceptor(mut task) or { panic(err) })
	fixture.directories = [DirectoryEntry{ path: 'file.rs' },
		DirectoryEntry{ path: 'folder', is_dir: true }]
	fixture.matches = [FuzzyMatch{ text: 'src/file.rs', positions: [4, 5] }]
	fixture.ready = true
	assert !(poll_interceptor(mut task) or { panic(err) })
	assert last_event(.fuzzy_matches).count == 100
	assert poll_interceptor(mut task) or { panic(err) }
	assert task.result.exclusive
	assert task.result.items.len == 2
	assert task.result.items[1].text == ':write src/file.rs'
	assert task.result.items[1].action.nodes[0].text == 'src/file.rs'
	assert task.result.items[1].positions[task.result.items[1].positions.len - 2..] == [
		11,
		12,
	]
}

fn test_options_and_marks_apply_atomically_on_validation_failure() {
	reset_fixture()
	mut vim := vim_test('a')
	mut runtime := Runtime{}
	options := node_action(ActionNode{
		kind:    .set_options
		options: [
			VimOption{ kind: .ignore_case },
			VimOption{ kind: .gdefault, enabled: true },
			VimOption{ kind: .relative_number, enabled: true },
		]
	})
	dispatch_action(&options, mut vim, mut runtime) or { panic(err) }
	assert vim.case_sensitive
	assert vim.gdefault
	assert vim.editor.relative_line_numbers or { false }
	valid := 'a-c B 0-2'
	marks := parse_delete_marks(&valid) or { panic(err) }
	for c in 'abcB012'.runes() {
		assert marks.contains(c.str())
	}
	invalid := 'a-Z'
	vim.editor.marks['a'] = Mark{ local: true }
	bad := node_action(ActionNode{ kind: .delete_marks, text: invalid })
	dispatch_action(&bad, mut vim, mut runtime) or { panic(err) }
	assert 'a' in vim.editor.marks
	assert event_count(.delete_mark) == 0
	assert event_count(.prompt) == 1
}

fn test_with_range_deferred_restore_and_count_dispatch() {
	reset_fixture()
	mut vim := vim_test('a\nb\nc')
	mut runtime := Runtime{}
	vim.editor.selections = [Selection{ start: Point{ row: 2, column: 1 }, end: Point{ row: 2, column: 1 }, id: 7 }]
	range := CommandRange{ start: Position{ kind: .line, row: 1 }, end: Position{ kind: .line, row: 2 } }
	wrapped := act_on_range(external_action('editor::Fold'), range)
	dispatch_action(&wrapped, mut vim, mut runtime) or { panic(err) }
	assert vim.editor.selections[0].reversed
	assert vim.editor.selections[0].start.row == 0
	assert runtime.tasks.len == 1
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.selections[0].start.row == 2
	counted := prepend_action(ActionNode{ kind: .with_count, count: 3 }, external_action('editor::Hover'))
	dispatch_action(&counted, mut vim, mut runtime) or { panic(err) }
	assert event_count(.dispatch) == 4
}

fn test_save_partial_guards_and_deferred_worktree_write() {
	reset_fixture()
	mut runtime := Runtime{}
	partial_write_workflow(mut runtime)
	assert fixture.released[1] == 1
}

fn test_save_prompt_cancellation_and_editor_lifetime() {
	reset_fixture()
	mut vim := vim_test('a')
	mut runtime := Runtime{}
	fixture.exists = true
	save := node_action(ActionNode{ kind: .save, text: 'other.rs' })
	dispatch_action(&save, mut vim, mut runtime) or { panic(err) }
	assert runtime.tasks.len == 1
	assert event_count(.save_as) == 0
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert runtime.tasks.len == 1
	fixture.ready = true
	fixture.answer = 1
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert event_count(.save_as) == 0
	dispatch_action(&save, mut vim, mut runtime) or { panic(err) }
	fixture.answer = 0
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert event_count(.save_as) == 1
}

fn test_read_above_first_eof_and_load_error_edit_flow() {
	reset_fixture()
	mut vim := vim_test('one\ntwo')
	mut runtime := Runtime{}
	read := node_action(ActionNode{ kind: .read, text: 'other.rs', range: CommandRange{ start: Position{ kind: .line, row: 0 } } })
	dispatch_action(&read, mut vim, mut runtime) or { panic(err) }
	assert vim.editor.text == 'one\ntwo'
	fixture.ready = true
	fixture.load_text = '1\n2'
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.text == '1\n2\none\ntwo'
	assert vim.editor.selections[0].start == Point{}
	vim.editor.selections = [Selection{ start: max_point(&vim.editor), end: max_point(&vim.editor) }]
	eof := node_action(ActionNode{ kind: .read, text: 'missing.rs' })
	fixture.load_state = .failed
	dispatch_action(&eof, mut vim, mut runtime) or { panic(err) }
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.text == '1\n2\none\ntwo\n'
	assert vim.editor.selections[0].start.row == 4
}

fn test_normal_override_priority_and_deferred_mode_cleanup() {
	reset_fixture()
	mut vim := vim_test('a\nb\nc')
	mut runtime := Runtime{}
	vim.editor.undo_selections = [Selection{}, Selection{ id: 1 }]
	vim.editor.last_transaction_id = 1
	value := node_action(ActionNode{
		kind:          .normal
		text:          'A '
		has_override:  true
		override_rows: [
			u32(0),
			2,
		]
		range:         CommandRange{ start: Position{ kind: .mark, name: `z` } }
	})
	dispatch_action(&value, mut vim, mut runtime) or { panic(err) }
	assert vim.editor.selections.len == 2
	assert event_count(.send_keystrokes) == 1
	fixture.ready = true
	fixture.key_mode = .insert
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.mode == .normal
	assert vim.editor.selections.len == 1
	assert vim.editor.selections[0].start.row == 2
	assert vim.editor.undo_selections.len == 1
	assert vim.editor.redo_selections.len == 1
	assert last_event(.dispatch).action.nodes[0].name == 'vim::NormalBefore'
}

fn test_global_matching_chunk_join_synthetic_newline_and_invalid_anchors() {
	reset_fixture()
	mut vim := vim_test('foo\nbar\nfoo')
	mut runtime := Runtime{}
	regex := vim.host.request(1, NativeRequest{ kind: .regex_compile, text: 'foo' }) or { panic(err) }
	chunks := ['fo', 'o\nba', 'r\nfo', 'o', '\n']
	expectations := [true]
	rows := matching_line_offsets(&chunks, 0, &vim.host, &regex.leases, &expectations) or { panic(err) }
	assert rows.values == [u32(0), 2]
	global := prepend_action(ActionNode{ kind: .matching_lines, text: 'foo', range: buffer_range_all() }, external_action('vim::VisualDeleteLine'))
	fixture.invalid_anchor_offset = 8
	dispatch_action(&global, mut vim, mut runtime) or { panic(err) }
	assert event_count(.dispatch) == 0
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.selections.len == 1
	assert vim.editor.selections[0].start.row == 0
	assert vim.editor.transaction_open
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert !vim.editor.transaction_open
}

fn test_shell_preparation_escaping_and_previous_command() {
	reset_fixture()
	mut vim := vim_test('x')
	vim.editor.active_buffer = true
	first := 'echo %'
	assert prepare_shell_command(mut vim, &first) == 'echo dir/file.rs'
	escaped := 'echo \\% \\\\% !'
	assert prepare_shell_command(mut vim, &escaped) == 'echo % \\% echo dir/file.rs'
	missing := vim_test('x')
	assert missing.last_command.len == 0
}

fn test_shell_filter_output_order_newline_and_exact_resources() {
	reset_fixture()
	mut vim := vim_test('one\ntwo')
	mut runtime := Runtime{}
	shell := node_action(ActionNode{ kind: .shell_exec, text: 'filter', range: CommandRange{ start: Position{ kind: .line, row: 1 } } })
	dispatch_action(&shell, mut vim, mut runtime) or { panic(err) }
	assert vim.editor.highlighted.len == 1
	fixture.ready = true
	fixture.output = 'OUT'.bytes()
	fixture.stderr = 'ERR'.bytes()
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert event_count(.write_stdin) == 1
	assert last_event(.write_stdin).bytes == 'one\n'.bytes()
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.text == 'OUTERR\ntwo'
	assert vim.running_command.len == 0
	assert vim.editor.highlighted.len == 0
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert runtime.tasks.len == 0
	assert event_count(.flush_stdin) == 1
}

fn test_shell_cancel_keeps_detached_stdin_and_prevents_stale_edit() {
	reset_fixture()
	mut vim := vim_test('one\ntwo')
	mut runtime := Runtime{}
	fixture.stdin_pending = true
	shell := node_action(ActionNode{ kind: .shell_exec, text: 'filter', range: CommandRange{ start: Position{ kind: .line, row: 1 } } })
	dispatch_action(&shell, mut vim, mut runtime) or { panic(err) }
	fixture.ready = true
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert runtime.tasks.len == 2
	cancel_running_command(mut vim)
	assert vim.editor.highlighted.len == 0
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.text == 'one\ntwo'
	assert event_count(.flush_stdin) == 1
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert runtime.tasks.len == 0
}

fn test_shell_factory_and_spawn_failure_highlight_difference() {
	reset_fixture()
	mut vim := vim_test('one')
	mut runtime := Runtime{}
	fixture.factory_state = .failed
	shell := node_action(ActionNode{ kind: .shell_exec, text: 'x', flag: true })
	dispatch_action(&shell, mut vim, mut runtime) or { panic(err) }
	fixture.ready = true
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.running_command.len == 1
	assert vim.editor.highlighted.len == 1
	cancel_running_command(mut vim)
	fixture.factory_state = .ready
	fixture.spawn_state = .failed
	dispatch_action(&shell, mut vim, mut runtime) or { panic(err) }
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.running_command.len == 0
	assert vim.editor.highlighted.len == 0
}

fn test_terminal_payload_and_detached_host_lifetime() {
	reset_fixture()
	mut runtime := Runtime{}
	terminal_workflow(mut runtime)
	assert fixture.released[1] == 0
	assert fixture.released[2] == 1
	fixture.ready = true
	poll_detached(mut runtime) or { panic(err) }
	assert runtime.tasks.len == 0
	assert fixture.released[1] == 1
	assert event_count(.log) == 1
}

fn test_motion_and_object_prompt_end_row_difference() {
	reset_fixture()
	mut vim := vim_test('a\nb\nc')
	fixture.motion_points = [Point{}, Point{ row: 2, column: 1 }]
	shell_command_motion(mut vim, lease_test(10), none, false) or { panic(err) }
	assert last_event(.palette).text == '.,.+1!'
	shell_command_object(mut vim, lease_test(11), true) or { panic(err) }
	assert last_event(.palette).text == '.,.+2!'
}

fn test_utf8_lossy_matches_invalid_prefix_groups() {
	reset_fixture()
	bytes := [u8(0xf0), 0x9f, 0x92]
	assert utf8_lossy(&bytes) == '�'
	bytes2 := [u8(0xe1), 0x80, 0x41, 0xff]
	assert utf8_lossy(&bytes2) == '�A�'
	bytes3 := [u8(0xed), 0xa0, 0x80]
	assert utf8_lossy(&bytes3) == '���'
}

fn test_missing_dependencies_report_explicit_errors() {
	reset_fixture()
	host := Host{}
	if _ := host.request(0, NativeRequest{ kind: .save_as }) {
		assert false
	}
	name := 'external::Action'
	if _ := host.resolver.build(0, &name) {
		assert false
	}
}

fn completion_dropping_context() InterceptTask {
	workspace := lease_test(4)
	context := CompletionContext{ host: host_test(), workspace: [downgrade_lease(&workspace)], worktree_roots: ['/root'], registry: generate_commands() }
	query := ':w src/fi'
	return command_interceptor(&query, &context) or { panic(err) }
}

fn partial_write_workflow(mut runtime Runtime) {
	mut vim := vim_test('a\nb\nc')
	range := CommandRange{ start: Position{ kind: .line, row: 1 } }
	partial := node_action(ActionNode{ kind: .save, range: range })
	dispatch_action(&partial, mut vim, mut runtime) or { panic(err) }
	assert event_count(.prompt) == 1
	assert runtime.tasks.len == 0
	overwrite := node_action(ActionNode{ kind: .save, range: range, save_intent: .overwrite })
	dispatch_action(&overwrite, mut vim, mut runtime) or { panic(err) }
	assert vim.editor.conflict
	assert runtime.tasks.len == 1
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert last_event(.write_file).detail == 'a\n'
}

fn terminal_workflow(mut runtime Runtime) {
	mut vim := vim_test('one')
	shell := node_action(ActionNode{ kind: .shell_exec, text: 'echo hi' })
	dispatch_action(&shell, mut vim, mut runtime) or { panic(err) }
	event := last_event(.spawn_terminal)
	assert event.terminal.len == 1
	t := &event.terminal[0]
	assert t.id == 'vim'
	assert t.command == 'echo hi'
	assert t.use_new_terminal && t.allow_concurrent_runs
	assert t.reveal == 'no_focus'
	assert t.reveal_target == 'dock'
	assert !t.show_summary && !t.show_command && !t.show_rerun
}

fn fixture_regex_match(request &NativeRequest) bool {
	pattern := fixture.patterns[request.target].clone()
	return if pattern == '^$' {
		request.text.len == 0
	} else if pattern.starts_with('^') {
		request.text.starts_with(pattern[1..])
	} else {
		request.text.contains(pattern)
	}
}

fn test_normal_native_edits_and_normal_before_cursor_are_applied_before_history() {
	reset_fixture()
	mut vim := vim_test('a\nb')
	mut runtime := Runtime{}
	at := anchor_at(&vim.editor, Point{ row: 1, column: 1 }, .right)
	fixture.key_edits = [TextEdit{ range: AnchorRange{ start: at, end: at }, text: 'xy' }]
	fixture.key_selections = [Selection{ start: Point{ row: 1, column: 3 }, end: Point{ row: 1, column: 3 }, id: 2 }]
	fixture.normal_selections = [Selection{ start: Point{ row: 1, column: 2 }, end: Point{ row: 1, column: 2 }, id: 2 }]
	fixture.key_mode = .insert
	fixture.ready = true
	normal := node_action(ActionNode{ kind: .normal, text: 'Axy', range: buffer_range_all() })
	dispatch_action(&normal, mut vim, mut runtime) or { panic(err) }
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.text == 'a\nbxy'
	assert vim.editor.selections[0].start == Point{ row: 1, column: 2 }
	assert vim.editor.redo_selections[0].start == Point{ row: 1, column: 2 }
}

fn test_with_range_restores_saved_anchor_after_prefix_edit() {
	reset_fixture()
	mut vim := vim_test('a\nb\nc')
	mut runtime := Runtime{}
	vim.editor.selections = [Selection{ start: Point{ row: 2, column: 1 }, end: Point{ row: 2, column: 1 }, id: 2 }]
	at := anchor_at(&vim.editor, Point{}, .left)
	fixture.dispatch_edits = [TextEdit{ range: AnchorRange{ start: at, end: at }, text: 'prefix\n' }]
	wrapped := act_on_range(external_action('editor::Change'), CommandRange{ start: Position{ kind: .line, row: 1 } })
	dispatch_action(&wrapped, mut vim, mut runtime) or { panic(err) }
	assert vim.editor.text == 'prefix\na\nb\nc'
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.selections[0].start == Point{ row: 3, column: 1 }
}

fn test_detached_partial_write_keeps_host_and_weak_worktree_semantics() {
	reset_fixture()
	mut runtime := Runtime{}
	survivor := schedule_write_then_drop_vim(mut runtime)
	assert fixture.released[2] == 1 && fixture.released[3] == 1
	assert fixture.released[1] == 0 && fixture.released[6] == 0
	poll_detached(mut runtime) or { panic(err) }
	assert event_count(.write_file) == 1
	assert fixture.released[1] == 1
	assert survivor.values[0].id == 6
}

fn schedule_write_then_drop_vim(mut runtime Runtime) Leases {
	mut vim := vim_test('a\nb')
	value := node_action(ActionNode{ kind: .save, text: 'new.rs', range: CommandRange{ start: Position{ kind: .line, row: 1 } }, save_intent: .overwrite })
	dispatch_action(&value, mut vim, mut runtime) or { panic(err) }
	return Leases{ values: [vim.worktree[0].clone()] }
}

fn test_read_continuation_does_not_keep_editor_alive() {
	reset_fixture()
	mut runtime := Runtime{}
	schedule_read_then_drop_vim(mut runtime)
	assert fixture.released[3] == 1 && fixture.released[1] == 0
	fixture.ready = true
	poll_detached(mut runtime) or { panic(err) }
	assert runtime.tasks.len == 0 && fixture.released[1] == 1
}

fn schedule_read_then_drop_vim(mut runtime Runtime) {
	mut vim := vim_test('a')
	value := node_action(ActionNode{ kind: .read, text: 'other.rs' })
	dispatch_action(&value, mut vim, mut runtime) or { panic(err) }
}

fn test_global_empty_synthetic_line_and_all_invalid_matches() {
	reset_fixture()
	mut vim := vim_test('a\n')
	mut runtime := Runtime{}
	pattern := '^$'
	compiled := compile_regex(&vim.host, &pattern) or { panic(err) }
	chunks := ['a\n', '\n']
	expect := [true]
	result := matching_line_offsets(&chunks, 0, &vim.host, &compiled.leases, &expect) or { panic(err) }
	assert result.values == [u32(1)]
	fixture.invalid_anchor_offset = 0
	value := prepend_action(ActionNode{ kind: .matching_lines, text: 'a', range: buffer_range_all() }, external_action('vim::VisualDeleteLine'))
	dispatch_action(&value, mut vim, mut runtime) or { panic(err) }
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert event_count(.dispatch) == 0 && !vim.editor.transaction_open
}

fn test_shell_read_eof_and_output_failure_cancel() {
	reset_fixture()
	mut vim := vim_test('one')
	mut runtime := Runtime{}
	fixture.ready = true
	read := node_action(ActionNode{ kind: .shell_exec, text: 'echo', flag: true })
	dispatch_action(&read, mut vim, mut runtime) or { panic(err) }
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert last_event(.spawn_process).options == ['piped', 'piped', 'null']
	fixture.output = 'read'.bytes()
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.text == 'one\nread\n'
	assert vim.editor.selections[0].start.row == 1
	fixture.output_state = .failed
	dispatch_action(&read, mut vim, mut runtime) or { panic(err) }
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	poll_runtime(mut runtime, mut vim) or { panic(err) }
	assert vim.editor.highlighted.len == 0 && vim.running_command.len == 0
}

fn test_final_native_release_balance() { reset_fixture() }
