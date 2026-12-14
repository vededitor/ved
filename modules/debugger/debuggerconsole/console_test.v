module debuggerconsole

import sync.arc

struct TextHighlight {
	key   int
	range AnchorRange
	color u32
}

struct BackgroundHighlight {
	key   int
	range AnchorRange
	color BackgroundColor
}

struct Evaluation {
	expression string
	frame      ?i64
}

struct TestHost {
mut:
	configs         []EditorConfig
	markers         []arc.Weak[Identity]
	started         bool = true
	frame           ?i64
	text            string
	query           string = 'expression'
	readonly        bool   = true
	calls           []string
	foreground      []TextHighlight
	background      []BackgroundHighlight
	deferred        []arc.Arc[Identity]
	history         []string
	resets          int
	previous        ?string
	next            ?string
	evaluations     []Evaluation
	watchers        []Evaluation
	requests        []OutputRequest
	output_events   []OutputEvent
	output_token    u64
	fail_output     bool
	fail_update     bool
	notifications   int
	errors          []string
	caps            Capabilities
	variables       []Variable
	fuzzy_results   []string
	candidate_names []string
	fuzzy_query     string
	client_items    []DapCompletion
	client_started  bool
	fail_client     bool
	confirms        int
}

fn (h &TestHost) session_started(_ u64) bool { return h.started }

fn (h &TestHost) session_has_new_output(_ u64, token u64) bool { return h.output_token > token }

fn (h &TestHost) opened_stack_frame(_ u64) ?i64 { return h.frame }

fn (h &TestHost) editor_read_only(editor u64) bool { return editor == 1 && h.readonly }

fn (h &TestHost) editor_text(_ u64) string { return h.query.clone() }

fn (h &TestHost) editor_focus(editor u64) arc.Arc[Identity] {
	return arc.new(Identity{ id: editor + 100 })
}

fn (h &TestHost) theme() Theme {
	return Theme{ text: 1, text_muted: 2, editor_background: 3, terminal_background: 4, local_player: 5, font_family: 'Mono', font_features: ['liga'], font_size: 14, font_weight: 400, line_height: 1.5 }
}

fn (h &TestHost) parse_ansi_text(text &string) AnsiOutput {
	return AnsiOutput{ text: text.clone(), foreground: [
		ColorSpan{ range: ByteRange{ start: 0, end: text.len - 1 }, color: TerminalColor{ kind: 'indexed', code: 1 } },
		ColorSpan{ range: ByteRange{ start: 0, end: 0 } },
	], background: [ColorSpan{ range: ByteRange{ start: 0, end: text.len }, color: TerminalColor{ kind: 'default-background' } }] }
}

fn (h &TestHost) convert_color(color TerminalColor, _ &Theme) u32 { return color.code + 100 }

fn (h &TestHost) is_default_background_color(color TerminalColor) bool {
	return color.kind == 'default-background'
}

fn (h &TestHost) snapshot(buffer u64) Snapshot {
	return Snapshot{ text: if buffer == 1 { h.text.clone() } else { h.query.clone() }, buffer_id: buffer, version: 6 }
}

fn (h &TestHost) capabilities(_ u64) Capabilities {
	return Capabilities{ supports_completions: h.caps.supports_completions, triggers: clone_triggers(&h.caps) }
}

fn clone_triggers(caps &Capabilities) ?[]string {
	if values := caps.triggers { return values.clone() }
	return none
}

fn (h &TestHost) completion_classifier_is_word(_ u64, _ Anchor, character rune) bool {
	return character == `x` || character == `é`
}

fn (mut h TestHost) create_editor(config EditorConfig) arc.Arc[Identity] {
	h.configs << config
	return arc.new(Identity{ id: u64(h.configs.len) })
}

fn (mut h TestHost) create_focus() arc.Arc[Identity] { return arc.new(Identity{ id: 40 }) }

fn (mut h TestHost) create_history(replace bool) arc.Arc[Identity] {
	assert replace
	return arc.new(Identity{ id: 41 })
}

fn (mut h TestHost) subscribe_stack_frame(_ arc.Arc[Identity], _ arc.Weak[Identity]) Lease {
	marker := arc.new(Identity{ id: 42 })
	h.markers << marker.downgrade()
	return Lease{ id: 42, marker: marker }
}

fn (mut h TestHost) subscribe_focus(_ arc.Arc[Identity], _ arc.Weak[Identity]) Lease {
	marker := arc.new(Identity{ id: 43 })
	h.markers << marker.downgrade()
	return Lease{ id: 43, marker: marker }
}

fn (mut h TestHost) focus(handle arc.Arc[Identity]) { h.calls << 'focus:${handle.get().id}' }

fn (mut h TestHost) move_to_end(editor u64) { h.calls << 'end:${editor}' }

fn (mut h TestHost) editor_buffer_length(_ u64) !int { return h.text.len }

fn (mut h TestHost) prepare_editor_update(_ u64) ! {
	if h.fail_update { return error('editor gone') }
}

fn (mut h TestHost) set_read_only(_ u64, value bool) {
	h.readonly = value
	h.calls << 'readonly:${value}'
}

fn (mut h TestHost) insert(_ u64, text string) {
	h.text += text
	h.calls << 'insert'
}

fn (mut h TestHost) highlight_text(_ u64, key int, range AnchorRange, color u32, autoscroll bool) {
	assert !autoscroll
	h.foreground << TextHighlight{ key: key, range: range, color: color }
}

fn (mut h TestHost) highlight_background(_ u64, key int, range AnchorRange, color BackgroundColor) {
	h.background << BackgroundHighlight{ key: key, range: range, color: color }
}

fn (mut h TestHost) notify() { h.notifications++ }

fn (mut h TestHost) defer_clear_editor(editor arc.Arc[Identity]) { h.deferred << editor }

fn (mut h TestHost) history_add(_ u64, expression string) { h.history << expression }

fn (mut h TestHost) history_reset(_ u64) { h.resets++ }

fn (mut h TestHost) history_previous(_ u64, query &string) ?string {
	assert *query == h.query
	return previous_snapshot(&h)
}

fn previous_snapshot(h &TestHost) ?string {
	if value := h.previous { return value.clone() }
	return none
}

fn (mut h TestHost) history_next(_ u64) ?string { return next_snapshot(&h) }

fn next_snapshot(h &TestHost) ?string {
	if value := h.next { return value.clone() }
	return none
}

fn (mut h TestHost) set_editor_text(_ u64, text string) { h.query = text }

fn (mut h TestHost) evaluate_repl_detached(_ u64, expression string, frame ?i64) {
	h.evaluations << Evaluation{ expression: expression, frame: frame }
}

fn (mut h TestHost) add_watcher_detached(_ u64, expression string, frame i64) {
	h.watchers << Evaluation{ expression: expression, frame: frame }
}

fn (mut h TestHost) schedule_output(request OutputRequest) Lease {
	h.requests << request
	return lease(44)
}

fn (mut h TestHost) session_output(_ u64, _ u64) !OutputBatch {
	if h.fail_output { return error('session gone') }
	mut events := []OutputEvent{}
	for value in h.output_events { events << OutputEvent{ output: value.output.clone() } }
	return OutputBatch{ events: events, token: h.output_token }
}

fn (mut h TestHost) log_error(message string) { h.errors << message }

fn (mut h TestHost) completion_variables(_ u64) []Variable { return h.variables.clone() }

fn (mut h TestHost) fuzzy_match(candidates &[]Candidate, query &string, case_sensitive bool, smart_case bool, limit int) []string {
	assert case_sensitive && smart_case && limit == 10
	h.fuzzy_query = query.clone()
	for candidate in candidates {
		assert candidate.id == 0 && candidate.char_bag == candidate.text.runes()
		h.candidate_names << candidate.text.clone()
	}
	return h.fuzzy_results.clone()
}

fn (mut h TestHost) start_client_completions(query ClientQuery) Lease {
	assert query.session == 10
	h.client_started = true
	return lease(45)
}

fn (mut h TestHost) await_client_completions(_ Lease) ![]DapCompletion {
	if h.fail_client { return error('DAP failed') }
	mut out := []DapCompletion{}
	for value in h.client_items { out << clone_dap(&value) }
	return out
}

fn clone_dap(value &DapCompletion) DapCompletion {
	return DapCompletion{ label: value.label.clone(), text: value.text, sort_text: value.sort_text, kind: value.kind, detail: value.detail }
}

fn (mut h TestHost) dispatch_confirm() { h.confirms++ }

fn make_console(mut host TestHost) Console {
	return new_console(arc.new(Identity{ id: 9 }), arc.new(Identity{ id: 10 }), arc.new(Identity{ id: 11 }), arc.new(Identity{ id: 12 }), mut host)
}

fn test_constructor_editor_configuration_and_focus() {
	mut host := TestHost{}
	console := make_console(mut host)
	{
		config := &host.configs[0]
		assert config.multiline && config.scale_ui && config.active_line_background && config.sizing == 'ExcludeOverscrollMargin'
		assert config.read_only && !config.input_enabled && !config.scrollbars && !config.minimap && !config.gutter && !config.runnables && !config.bookmarks && !config.breakpoints && !config.code_actions && !config.line_numbers && !config.git_gutter
		assert !config.autoindent && !config.autoclose && !config.wrap_guides && !config.indent_guides && !config.modal_editing && !config.mouse_wheel_zoom && config.soft_wrap == 'EditorWidth'
		assert (config.edit_predictions or { true }) == false
		assert host.configs[1].placeholder == 'Evaluate an expression' && host.configs[1].completion_provider.len == 1
	}
	on_focus(&console, mut host)
	assert host.calls.last() == 'focus:102'
	host.started = false
	count := host.calls.len
	on_focus(&console, mut host)
	assert host.calls.len == count
	handle_stack_frame_list_events(.built_entries, mut host)
	handle_stack_frame_list_events(.selected_changed, mut host)
	assert host.notifications == 1
}

fn test_messages_unicode_trimming_and_byte_offset_highlights() {
	mut host := TestHost{ text: 'old'.clone() }
	console := make_console(mut host)
	add_messages(&console, [OutputEvent{ output: 'é \u2003\n\n' }, OutputEvent{ output: 'next\t' }], mut host) or { panic(err) }
	assert host.text == 'oldé\nnext\n' && host.readonly
	assert host.foreground.len == 2 && host.background.len == 2
	assert host.foreground[0].key == 3 && host.foreground[0].range.end.offset == 5
	assert host.foreground[1].key == 6 && host.foreground[1].range.end.offset == 10
	assert host.foreground[0].range.start.bias == .after && host.foreground[0].range.end.bias == .before
	assert host.foreground[0].color == 101 && host.notifications == 1
	theme := host.theme()
	assert resolve_background(host.background[0].color, &theme, &host) == 4
	assert resolve_background(background_color_fetcher(TerminalColor{ kind: 'indexed', code: 8 }), &theme, &host) == 108
}

fn test_submit_deferred_clear_history_evaluation_and_watcher() {
	mut host := TestHost{}
	console := make_console(mut host)
	watch_expression(&console, mut host)
	assert host.query == 'expression' && host.deferred.len == 1 && host.history == ['expression'] && host.resets == 1
	assert host.evaluations.len == 1 && host.watchers.len == 0
	host.frame = i64(5)
	watch_expression(&console, mut host)
	evaluate(&console, mut host)
	assert host.evaluations.len == 3 && host.watchers.len == 1 && (host.watchers[0].frame or { -1 }) == 5
	host.previous = 'old'
	previous_query(&console, mut host)
	assert host.query == 'old'
	host.next = 'new'
	next_query(&console, mut host)
	assert host.query == 'new'
	host.next = none
	next_query(&console, mut host)
	assert host.query == '' && host.resets == 4
}

fn test_output_task_dedup_token_advancement_and_error_cleanup() {
	mut host := TestHost{ output_token: 1, output_events: [OutputEvent{ output: 'one' }] }
	mut console := make_console(mut host)
	assert show_indicator(&console, &host)
	update_output(mut console, mut host)
	update_output(mut console, mut host)
	assert host.requests.len == 1
	request := host.requests[0].clone()
	process_output(mut console, &request, mut host)
	assert console.last_token == 1 && console.update_output_task.len == 0 && host.text == 'one\n'
	host.output_token = 2
	host.fail_update = true
	update_output(mut console, mut host)
	failed := host.requests[1].clone()
	process_output(mut console, &failed, mut host)
	assert console.last_token == 2 && host.errors == ['editor gone'] && console.update_output_task.len == 0
	host.fail_output = true
	update_output(mut console, mut host)
	gone := host.requests[2].clone()
	process_output(mut console, &gone, mut host)
	assert console.last_token == 2 && host.errors.len == 1 && console.update_output_task.len == 0
}

fn test_replacement_ranges_original_examples_and_full_prefix_exclusion() {
	for text, expected in {
		'res':             0
		'print(res':       6
		'$author->n':      0
		'$author->books[': 0
	} {
		replacement := if text.starts_with('$author->books') {
			'$author->books[0]'
		} else if text.starts_with('$author') {
			'$author->name'
		} else {
			'result'
		}
		snapshot := Snapshot{ text: text.clone(), buffer_id: 2, version: 9 }
		range := replace_range_for_completion(&text, Anchor{ offset: text.len, buffer_id: 2, version: 9 }, replacement.bytes(), &snapshot)
		assert range.start.offset == expected && range.end.offset == text.len && range.start.bias == .before
	}
	text := 'aaa'
	range := replace_range_for_completion(&text, Anchor{ offset: 3 }, 'aaa'.bytes(), &Snapshot{ text: text })
	assert range.start.offset == 1
	unicode := 'é'
	clipped := replace_range_for_completion(&unicode, Anchor{ offset: 1 }, []u8{}, &Snapshot{ text: unicode })
	assert clipped.start.offset == 0
}

fn test_variable_completion_alias_dedup_latest_values_and_limit() {
	mut host := TestHost{ query: 'res'.clone(), variables: [
		Variable{ name: 'result', value: 'old', evaluate_name: 'self.result' },
		Variable{ name: 'result', value: 'new', evaluate_name: 'self.result' },
		Variable{ name: 'other', value: 'x' },
	], fuzzy_results: ['result', 'missing', 'self.result'] }
	console := make_console(mut host)
	response := variable_list_completions(&console, 2, Anchor{ offset: 3 }, mut host)
	assert host.candidate_names == ['self.result', 'result', 'other'] && host.fuzzy_query == 'res'
	assert response[0].completions.len == 2 && !response[0].is_incomplete
	assert (response[0].completions[0].documentation or { '' }) == 'new'
	assert response[0].completions[0].replace_range.start.offset == 0
	assert response[0].completions[0].source == .custom && response[0].completions[0].icon_path == none
	host.fuzzy_results = []string{len: 10, init: 'result'}
	more := variable_list_completions(&console, 2, Anchor{ offset: 3 }, mut host)
	assert more[0].is_incomplete
}

fn test_dap_completion_sorting_text_override_and_errors() {
	mut host := TestHost{ query: 'res'.clone(), caps: Capabilities{ supports_completions: true }, client_items: [
		DapCompletion{ label: 'RESULT', text: 'result', kind: .field, detail: 'documentation' },
		DapCompletion{ label: 'ÄBC', sort_text: '', text: '' },
	] }
	console := make_console(mut host)
	provider := CompletionProvider{ console: console.identity.downgrade() }
	response := completions(&provider, &console, 2, Anchor{ offset: 3 }, mut host) or { panic(err) }
	assert host.client_started && response[0].completions[0].sort_text == '000_result'
	assert response[0].completions[0].label == 'RESULT' && response[0].completions[0].new_text == 'result'
	assert response[0].completions[1].sort_text == '' && response[0].completions[1].new_text == ''
	assert completion_item_sort_text(&DapCompletion{ label: 'ÄBC' }) == '004_Äbc'
	for kind, score in {
		CompletionType.field: 0
		.variable:            1
		.constructor:         2
		.module_:             3
		.text:                4
	} {
		assert completion_type_score(kind) == score
	}
	host.fail_client = true
	completions(&provider, &console, 2, Anchor{ offset: 3 }, mut host) or {
		assert err.msg() == 'DAP failed'
		return
	}
	assert false
}

fn test_trigger_characters_defaults_and_word_classifier() {
	mut host := TestHost{ caps: Capabilities{ triggers: ['.', '->'] } }
	console := make_console(mut host)
	provider := CompletionProvider{ console: console.identity.downgrade() }
	empty := ''
	word := 'é'
	arrow := '->'
	other := ':'
	assert !is_completion_trigger(&provider, &console, 2, Anchor{}, &empty, true, &host)
	assert is_completion_trigger(&provider, &console, 2, Anchor{}, &word, true, &host)
	assert is_completion_trigger(&provider, &console, 2, Anchor{}, &arrow, false, &host)
	assert !is_completion_trigger(&provider, &console, 2, Anchor{}, &other, false, &host)
	assert is_completion_trigger(&provider, none, 2, Anchor{}, &other, false, &host)
	assert (completions(&provider, none, 2, Anchor{}, mut host) or { panic(err) }).len == 0
}

fn test_render_running_state_styles_and_actions() {
	mut host := TestHost{ frame: i64(5) }
	mut console := make_console(mut host)
	tree := render(mut console, mut host)
	assert tree.key_context == 'DebugConsole' && tree.children.len == 3
	assert tree.children[0].editor_style[0].text_color == 2
	assert tree.children[2].children[0].editor_style[0].text_color == 1
	assert tree.children[2].children[1].children[1].menu_enabled
	activate(tree.children[2].children[1].children[0].command, &console, mut host)
	assert host.confirms == 1
	host.started = false
	stopped := render(mut console, mut host)
	assert stopped.children.len == 1 && host.requests.len == 1
}

fn weak_console(mut host TestHost) arc.Weak[Identity] {
	console := make_console(mut host)
	return console.identity.downgrade()
}

fn test_weak_provider_and_owned_subscriptions_release() {
	mut host := TestHost{}
	weak := weak_console(mut host)
	assert weak.upgrade() == none
	assert host.markers[0].upgrade() == none && host.markers[1].upgrade() == none
}
