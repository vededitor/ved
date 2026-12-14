// vtest vflags: -ownership -gc none
module reploutputs

import modules.terminal.repltable
import sync.arc

const table_json = '{"schema":{"fields":[{"name":"id","type":"integer"}]},"data":[{"id":42}]}'

struct TestHost {
mut:
	next                   u64
	texts                  map[u64]string
	settings_value         Settings = Settings{ inline_output: true, inline_output_max_length: 8, max_columns: 80 }
	notifications          int
	terminal_notifications int
	finished_empty         int
	small                  []string
	replies                []InputReplyEvent
	clipboard              []ClipboardItem
	created                []string
	titles                 []string
	added                  int
	masked                 bool
	editor_value           string
}

fn (mut h TestHost) make(text &string) arc.Arc[NativeEntity] {
	h.next++
	h.texts[h.next] = text.clone()
	return entity(h.next, no_release)
}

fn (mut h TestHost) new_terminal(s &string) arc.Arc[NativeEntity] { return h.make(s) }

fn (mut h TestHost) append_terminal(id u64, s &string) {
	old := h.texts[id]
	h.texts[id] = old + *s
}

fn (mut h TestHost) full_text(id u64) string { return h.texts[id].clone() }

fn (mut h TestHost) new_markdown(s &string) arc.Arc[NativeEntity] {
	h.created << 'markdown'
	return h.make(s)
}

fn (mut h TestHost) new_image(s &string) !arc.Arc[NativeEntity] {
	if *s == 'bad' { return error('decode') }
	return h.make(s)
}

fn (mut h TestHost) new_json(s &string) !arc.Arc[NativeEntity] {
	if *s == 'bad' { return error('parse') }
	return h.make(s)
}

fn (mut _ TestHost) table_text_width(text &string) f32 { return f32(text.runes().len * 8) }

fn (mut h TestHost) new_table(view repltable.TableView) arc.Arc[NativeEntity] {
	text := view.clipboard_content() or { panic('missing table clipboard') }
	return h.make(&text)
}

fn (mut h TestHost) html_to_markdown(s &string) !string {
	if *s == 'bad' { return error('parse') }
	return 'converted'
}

fn (mut h TestHost) clipboard_content(id u64) ?ClipboardItem {
	return ClipboardItem{ text: h.texts[id].clone() }
}

fn (mut h TestHost) has_clipboard_content(_ u64) bool { return true }

fn (mut h TestHost) has_buffer_content(_ u64) bool { return true }

fn (mut h TestHost) buffer_content(id u64) ?arc.Arc[NativeEntity] {
	value := h.texts[id].clone()
	return h.make(&value)
}

fn (mut h TestHost) write_to_clipboard(item ClipboardItem) { h.clipboard << item }

fn (mut h TestHost) new_local_buffer(s string, plain bool, read_only bool) arc.Arc[NativeEntity] {
	assert plain && read_only
	h.created << 'buffer'
	return h.make(&s)
}

fn (mut h TestHost) new_multibuffer(buffer arc.Arc[NativeEntity]) arc.Arc[NativeEntity] {
	h.created << 'multibuffer'
	return buffer
}

fn (mut h TestHost) set_multibuffer_title(_ u64, title &string) { h.titles << title.clone() }

fn (mut h TestHost) new_editor(buffer arc.Arc[NativeEntity]) arc.Arc[NativeEntity] {
	h.created << 'editor'
	return buffer
}

fn (mut h TestHost) add_item_to_active_pane(_ u64, _ arc.Arc[NativeEntity], focus bool) {
	assert focus
	h.added++
}

fn (mut h TestHost) new_single_line_editor(placeholder &string, masked bool) arc.Arc[NativeEntity] {
	assert *placeholder == 'Type here and press Enter'
	h.masked = masked
	s := ''
	return h.make(&s)
}

fn (mut h TestHost) editor_text(_ u64) string { return h.editor_value.clone() }

fn (mut h TestHost) render_error(_ &string, _ &string, id u64) ?arc.Arc[NativeEntity] {
	return entity(id, no_release)
}

fn (mut h TestHost) emit_input_reply(event InputReplyEvent) { h.replies << event }

fn (mut h TestHost) emit_finished_empty() { h.finished_empty++ }

fn (mut h TestHost) emit_finished_small(s string) { h.small << s }

fn (mut h TestHost) notify() { h.notifications++ }

fn (mut h TestHost) notify_terminal(_ u64) { h.terminal_notifications++ }

fn (mut h TestHost) settings() Settings { return h.settings_value }

fn (mut h TestHost) max_width_for_columns(c int) ?f32 { return f32(c * 8) }

fn (mut h TestHost) line_height() f32 { return 18 }

fn make_media(kind MediaKind, text string) Media {
	return Media{ items: [MediaItem{ kind: kind, value: text }] }
}

fn workspace() arc.Arc[NativeEntity] { return entity(500, no_release) }

fn test_media_selection_fallbacks_and_display_id() {
	mut h := TestHost{}
	data := Media{
		items: [MediaItem{ kind: .plain, value: 'plain' },
			MediaItem{ kind: .data_table, value: table_json }]
	}
	out := new_output(&data, 'display', mut h)
	assert out.kind == .table
	assert out.display_id() or { '' } == 'display'
	bad_json := make_media(.json, 'bad')
	json_out := new_output(&bad_json, none, mut h)
	assert json_out.message == 'Failed to parse JSON'
	bad_image := make_media(.png, 'bad')
	image_out := new_output(&bad_image, none, mut h)
	assert image_out.message == 'Failed to load image: decode'
	html := make_media(.html, 'bad')
	fallback := new_output(&html, none, mut h)
	assert fallback.kind == .plain
	good_html := make_media(.html, '<b>x</b>')
	markdown := new_output(&good_html, none, mut h)
	assert markdown.kind == .markdown
	empty := Media{}
	unsupported := new_output(&empty, none, mut h)
	assert unsupported.message == 'Unsupported media type'
}

fn test_stream_coalescing_and_delayed_clear() {
	mut h := TestHost{}
	w := workspace()
	mut view := new_execution(ExecutionStatus{}, w.downgrade())
	one := MessageContent{ kind: .stream_content, text: 'first' }
	two := MessageContent{ kind: .stream_content, text: 'second' }
	view.push_message(&one, mut h)
	view.push_message(&two, mut h)
	assert view.outputs.len == 1
	assert output_owner_count(&view.outputs[0]) == 1
	notebook := view.outputs[0].to_nbformat(mut h) or { panic('notebook') }
	assert notebook.name == 'stdout' && notebook.text == 'firstsecond'
	assert h.terminal_notifications == 1 && h.notifications == 1
	clear := MessageContent{ kind: .clear_output, wait: true }
	view.push_message(&clear, mut h)
	assert view.outputs.len == 2
	view.push_message(&one, mut h)
	assert view.outputs.len == 1
	notebook2 := view.outputs[0].to_nbformat(mut h) or { panic('notebook') }
	assert notebook2.text == 'first'
	now := MessageContent{ kind: .clear_output }
	view.push_message(&now, mut h)
	assert view.outputs.len == 0
}

fn test_status_inline_output_and_input_lifecycle() {
	mut h := TestHost{}
	w := workspace()
	mut view := new_execution(ExecutionStatus{}, w.downgrade())
	idle := MessageContent{ kind: .status, state: .idle }
	view.push_message(&idle, mut h)
	assert h.finished_empty == 1
	result := MessageContent{ kind: .execute_result, data: make_media(.plain, '  abc  ') }
	view.push_message(&result, mut h)
	view.push_message(&idle, mut h)
	assert h.small == ['abc']
	request := JupyterMessage{ envelope: 'complete-envelope', content: MessageContent{ kind: .input_request, prompt: 'Password: ', password: true } }
	h.editor_value = 'é'.to_owned()
	view.handle_input_request(&request, mut h)
	assert h.masked
	view.submit_input(mut h)
	assert view.pending_input == none && view.outputs[1].message == 'Password: **'
	assert h.replies.len == 1 && h.replies[0].value == 'é' && h.replies[0].parent_message.envelope == 'complete-envelope'
	view.handle_input_request(&request, mut h)
	view.push_message(&idle, mut h)
	assert view.pending_input == none
}

fn test_inline_eligibility_and_update_all_matching_displays() {
	mut h := TestHost{}
	w := workspace()
	mut view := new_execution(ExecutionStatus{}, w.downgrade())
	result := MessageContent{ kind: .display_data, display_id: 'same', data: make_media(.plain, '123456789') }
	view.push_message(&result, mut h)
	assert view.get_small_inline_output(mut h) == none
	view.push_message(&result, mut h)
	assert view.get_small_inline_output(mut h) == none
	updated := make_media(.plain, 'x')
	id := 'same'
	before := h.notifications
	view.update_display_data(&updated, &id, mut h)
	assert h.notifications == before + 1
	for index in 0 .. 2 {
		n := view.outputs[index].to_nbformat(mut h) or { panic('missing') }
		assert n.data.items[0].value == 'x'
	}
	absent := 'absent'
	view.update_display_data(&updated, &absent, mut h)
	assert h.notifications == before + 1
}

fn test_execute_reply_marker_and_error_notebook() {
	mut h := TestHost{}
	w := workspace()
	mut view := new_execution(ExecutionStatus{}, w.downgrade())
	clear := MessageContent{ kind: .clear_output, wait: true }
	view.push_message(&clear, mut h)
	reply := MessageContent{ kind: .execute_reply, pages: [make_media(.plain, 'page')] }
	view.push_message(&reply, mut h)
	// ExecuteReply appends directly: it deliberately does not process the marker.
	assert view.outputs.len == 2 && view.outputs[0].kind == .clear_wait
	error_message := MessageContent{
		kind:      .error_output
		ename:     'TypeError'
		evalue:    'oops'
		traceback: [
			'one',
			'two',
		]
	}
	view.push_message(&error_message, mut h)
	n := view.outputs[2].to_nbformat(mut h) or { panic('error') }
	assert n.kind == .error_output && n.traceback == ['one', 'two']
}

fn test_controls_retain_entities_and_weak_workspaces() {
	mut h := TestHost{}
	w := workspace()
	data := make_media(.plain, 'copy me')
	out := new_output(&data, none, mut h)
	rendered := out.render(w.downgrade(), mut h)
	assert rendered.controls.len == 2 && rendered.content_flex_one && !rendered.horizontal_scroll
	rendered.controls[0].activate(mut h)
	assert h.clipboard[0].text == 'copy me'
	rendered.controls[1].activate(mut h)
	assert h.added == 1 && h.titles == ['REPL Output']
	assert w.strong_count() == 1
	table_data := make_media(.data_table, table_json)
	table := new_output(&table_data, none, mut h)
	visual := table.render(w.downgrade(), mut h)
	assert visual.horizontal_scroll && !visual.content_overflow_hidden
	visual.controls[0].activate(mut h)
	assert h.clipboard.last().text == '| id |\n|---|\n| 42 |\n'
	bad_table := make_media(.data_table, '{}')
	assert new_output(&bad_table, none, mut h).message == 'Failed to parse table'
}

fn expired_workspace() arc.Weak[NativeEntity] {
	w := workspace()
	return w.downgrade()
}

fn test_full_error_controls_and_expired_workspace() {
	mut h := TestHost{}
	w := workspace()
	mut view := new_execution(ExecutionStatus{}, w.downgrade())
	msg := MessageContent{ kind: .error_output, ename: 'E', evalue: 'v', traceback: ['trace'] }
	view.push_message(&msg, mut h)
	visual := view.outputs[0].render(w.downgrade(), mut h)
	visual.controls[0].activate(mut h)
	assert h.clipboard[0].text == 'E: v\ntrace'
	visual.controls[1].activate(mut h)
	assert h.titles == ['Full Error'] && h.added == 1
	assert w.strong_count() == 1
	expired := view.outputs[0].render(expired_workspace(), mut h)
	expired.controls[1].activate(mut h)
	assert h.added == 1
}

fn test_render_status_and_pending_input() {
	mut h := TestHost{}
	w := workspace()
	mut view := new_execution(ExecutionStatus{ kind: .executing }, w.downgrade())
	empty := view.render(mut h)
	assert empty.empty_vertical_layout
	status := empty.status or { panic('status') }
	assert status.rotation_seconds == 3
	request := JupyterMessage{ content: MessageContent{ kind: .input_request } }
	view.handle_input_request(&request, mut h)
	pending := view.render(mut h)
	assert pending.status != none
	if p := pending.pending {
		assert p.prompt == 'Input:' && p.confirm_submits_input
	} else {
		panic('pending')
	}
	view.status = ExecutionStatus{ kind: .finished }
	finished := view.render(mut h)
	assert finished.status == none
}

fn test_rust_lines_and_unicode_whitespace() {
	first := 'a\r\r\n'
	second := 'a\r'
	third := 'a\r\nb\n'
	empty := ''
	newline := '\n'
	assert rust_lines(&first) == ['a\r']
	assert rust_lines(&second) == ['a\r']
	assert rust_lines(&third) == ['a', 'b']
	assert rust_lines(&empty).len == 0
	assert rust_lines(&newline) == ['']
	unicode := '\u00a0\u0085\u1680\u2002ok\u202f\u205f\u3000'
	assert rust_trim(&unicode) == 'ok'
	preserved := '\u200bok\u200b'
	assert rust_trim(&preserved) == preserved
	mut h := TestHost{}
	w := workspace()
	mut view := new_execution(ExecutionStatus{}, w.downgrade())
	result := MessageContent{ kind: .execute_result, data: make_media(.plain, unicode.clone()) }
	view.push_message(&result, mut h)
	assert view.get_small_inline_output(mut h) or { panic('Unicode trim') } == 'ok'
}

fn output_owner_count(output &Output) u64 {
	mut handle := output.clone_handle() or { return 0 }
	defer { handle.drop() }
	return handle.strong_count() - 1
}
