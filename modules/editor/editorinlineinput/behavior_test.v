module editorinlineinput

import sync.arc
import modules.gpui.gpuistyle

#include "@VMODROOT/modules/editor/editorinlineinput/ownership_checks/fixture.h"
fn C.b3_inline_reset()
fn C.b3_inline_inc(int)
fn C.b3_inline_count(int) int
fn C.b3_inline_new() int
fn C.b3_inline_current() int
fn C.b3_inline_set(int, &char, int)
fn C.b3_inline_get(int) &char
fn C.b3_inline_length(int) int
fn C.b3_inline_set_mode(int)
fn C.b3_inline_get_mode() int
fn C.b3_inline_focus(int)
fn C.b3_inline_is_focused(int) int

fn released(id u64) { C.b3_inline_inc(int(id)) }
fn fixture_host() Host {
	return Host{resource: handle(500, released), new_single_line: new_input, set_placeholder: placeholder,
		set_text: set_text, select_all: select_all, text: input_text, subscribe: subscribe,
		insert_block: insert_block, focus_input: focus_input, input_is_focused: is_focused,
		focus_parent: focus_parent, remove_block: remove_block, replace_block: replace_block,
		resize_block: resize_block, snapshot: snapshot, emit_focused_in: emit_focused}
}
fn new_input(_ &Resource) arc.Arc[Resource] { return handle(u64(C.b3_inline_new()), released) }
fn placeholder(_ &Resource, _ u64, text &string) { assert *text == 'prompt'; C.b3_inline_inc(2) }
fn set_text(_ &Resource, id u64, text string) { unsafe { C.b3_inline_set(int(id), text.str, text.len) }; C.b3_inline_inc(3) }
fn select_all(_ &Resource, _ u64) { C.b3_inline_inc(4) }
fn input_text(_ &Resource, id u64) string { return unsafe { tos(&u8(C.b3_inline_get(int(id))), C.b3_inline_length(int(id))) }.clone() }
fn subscribe(_ &Resource, id u64, handler InputEventHandler) Resource { drop_owned(handler); C.b3_inline_inc(5); return Resource{id: 200 + id, release: released} }
fn insert_block(_ &Resource, editor_id u64, position Anchor, block RenderBlock, height u32, scroll Autoscroll) []u64 {
	assert editor_id == 10 && position.id == 1 && height == 1 && scroll.kind == .fit
	assert block.capture.get().inputs[0].get().id == u64(C.b3_inline_current())
	C.b3_inline_inc(6)
	if C.b3_inline_get_mode() == 1 { return []u64{} }
	return [u64(40)]
}
fn focus_input(_ &Resource, id u64) { C.b3_inline_focus(int(id)); C.b3_inline_inc(7) }
fn is_focused(_ &Resource, id u64) bool { return C.b3_inline_is_focused(int(id)) != 0 }
fn focus_parent(_ &Resource, id u64) { assert id == 10; C.b3_inline_focus(0); C.b3_inline_inc(8) }
fn remove_block(_ &Resource, editor_id u64, id u64, scroll Autoscroll) { assert editor_id == 10 && id == 40 && scroll.kind == .fit && scroll.anchor == none; C.b3_inline_inc(9) }
fn replace_block(_ &Resource, editor_id u64, id u64, _ RenderBlock) { assert editor_id == 10 && id == 40; C.b3_inline_inc(10) }
fn resize_block(_ &Resource, _ u64, _ u64, height u32, scroll ?Autoscroll) { C.b3_inline_inc(11); C.b3_inline_inc(1200 + int(height)); if scroll != none { C.b3_inline_inc(12) } }
fn snapshot(_ &Resource, _ u64) Snapshot { C.b3_inline_inc(13); return Snapshot{rows: {u64(1): u32(0), u64(2): u32(2)}, max_row: 2, anchors_before_row: {u32(1): Anchor{3}}} }
fn emit_focused(_ &Resource, id u64) { assert id == 10; C.b3_inline_inc(14) }
fn callback(id u64) Callback { return Callback{resource: handle(id, released), call: invoke_callback} }
fn invoke_callback(resource &Resource, mut editor Editor, _ string, host &Host) TaskSlot {
	C.b3_inline_inc(20)
	if resource.id in [702, 802] { return TaskSlot{} }
	if resource.id in [703, 803] { mut states := editor.take_inline_input(host); states.clear() }
	if resource.id == 704 {
		prompt := 'prompt'
		editor.show_inline_input(&prompt, Anchor{1}, []Language{}, []string{}, callback(702), callback(802), host)
	}
	return TaskSlot{tasks: [Resource{id: if resource.id < 800 { u64(1001) } else { u64(1002) }, release: released}]}
}
fn show(mut editor Editor, host &Host, history []string, confirm u64, change u64) {
	prompt := 'prompt'
	editor.show_inline_input(&prompt, Anchor{1}, []Language{}, history, callback(confirm), callback(change), host)
}
fn emit_current_event(mut editor Editor, input_id u64, event EditorEvent, host &Host) {
	handler := editor.states[0].handler.clone()
	handler.dispatch(mut editor, input_id, event, host)
}
fn alive(weak &arc.Weak[Resource]) bool { value := weak.upgrade() or { return false }; drop_owned(value); return true }

fn test_preview_lines_truncation_and_saturating_viewport_limit() {
	mut lines := []string{}
	for index in 1 .. 13 { lines << 'line${index}' }
	preview := InlineInputPreview{text: lines.clone().join('\n')}
	shown := preview.display_text(8)
	assert shown.height_in_lines == 9 && shown.text == lines[..8].join('\n') + '\n… +4 more lines'
	singular := preview.display_text(11)
	assert singular.text.ends_with('… +1 more line') && singular.height_in_lines == 12
	full := preview.display_text(12); assert full.text == preview.text && full.height_in_lines == 12
	empty := InlineInputPreview{}; assert empty.display_text(8).height_in_lines == 1
	crlf := InlineInputPreview{text: 'a\r\nb\r\n'.clone()}
	truncated := crlf.display_text(1); assert truncated.text == 'a\n… +1 more line'
	cr := InlineInputPreview{text: 'a\r'.clone()}; assert cr.display_text(1).text == 'a\r'
	mut editor := Editor{}
	assert editor.inline_input_preview_max_lines() == 8
	editor.visible_line_count = 39.9; assert editor.inline_input_preview_max_lines() == 19
	editor.visible_line_count = -5; assert editor.inline_input_preview_max_lines() == 8
}

fn test_show_take_focus_and_resources_outlive_the_editor() {
	C.b3_inline_reset()
	host := fixture_host(); mut editor := Editor{id: 10}
	show(mut editor, &host, ['newest'.clone()], 701, 801)
	assert C.b3_inline_count(3) == 1 && C.b3_inline_count(4) == 1 && C.b3_inline_count(7) == 1
	assert editor.states[0].history_ix or { panic('history') } == 0
	view := editor.pending_inline_input() or { panic('view') }
	weak := view.editor.downgrade()
	mut states := editor.take_inline_input(&host)
	assert editor.pending_inline_input() == none && C.b3_inline_count(8) == 1 && C.b3_inline_count(9) == 1
	assert alive(&weak) && states.len == 1
	states.clear(); assert alive(&weak)
	drop_owned(view); assert !alive(&weak)
	assert C.b3_inline_count(101) == 1 && C.b3_inline_count(301) == 1
	assert C.b3_inline_count(701) == 1 && C.b3_inline_count(801) == 1
}

fn test_failed_insert_releases_input_subscription_callbacks_without_focus() {
	C.b3_inline_reset(); C.b3_inline_set_mode(1)
	host := fixture_host(); mut editor := Editor{id: 10}
	show(mut editor, &host, []string{}, 701, 801)
	assert editor.pending_inline_input() == none && C.b3_inline_count(7) == 0
	assert C.b3_inline_count(101) == 1 && C.b3_inline_count(301) == 1
	assert C.b3_inline_count(701) == 1 && C.b3_inline_count(801) == 1
}

fn test_confirm_none_retains_task_some_replaces_and_take_transfers() {
	C.b3_inline_reset()
	host := fixture_host(); mut editor := Editor{id: 10}
	show(mut editor, &host, []string{}, 701, 801)
	editor.confirm_inline_input(&host)
	assert editor.states[0].confirm_tasks.len == 1 && C.b3_inline_count(1001) == 0
	editor.confirm_inline_input(&host)
	assert C.b3_inline_count(1001) == 1
	editor.states[0].on_confirm = callback(702)
	editor.confirm_inline_input(&host)
	assert editor.states[0].confirm_tasks.len == 1 && C.b3_inline_count(1001) == 1
	mut states := editor.take_inline_input(&host)
	mut state := states.pop()
	mut task := state.take_confirm_task()
	assert state.take_confirm_task().tasks.len == 0 && task.tasks.len == 1
	drop_owned(state); assert C.b3_inline_count(1001) == 1
	task.tasks.clear(); assert C.b3_inline_count(1001) == 2
}

fn test_confirm_callback_can_clear_or_replace_pending_state() {
	C.b3_inline_reset()
	host := fixture_host(); mut editor := Editor{id: 10}
	show(mut editor, &host, []string{}, 703, 801)
	editor.confirm_inline_input(&host)
	assert editor.states.len == 0 && C.b3_inline_count(1001) == 1 && C.b3_inline_count(703) == 1
	show(mut editor, &host, []string{}, 704, 801)
	editor.confirm_inline_input(&host)
	assert editor.states.len == 1 && editor.states[0].editor.get().id == 103
	assert editor.states[0].confirm_tasks.len == 1 && C.b3_inline_count(704) == 1
}

fn test_buffer_edits_history_selection_preview_cancellation_and_events() {
	C.b3_inline_reset()
	host := fixture_host(); mut editor := Editor{id: 10}
	show(mut editor, &host, ['newest'.clone()], 701, 801)
	emit_current_event(mut editor, 101, .focused, &host); emit_current_event(mut editor, 101, .other, &host)
	assert C.b3_inline_count(14) == 1 && C.b3_inline_count(20) == 0
	emit_current_event(mut editor, 101, .buffer_edited, &host)
	assert editor.states[0].history_ix != none && editor.states[0].preview_tasks.len == 1
	set_text(host.resource.get(), 101, 'changed'.clone())
	editor.states[0].handler.on_change = callback(802)
	emit_current_event(mut editor, 101, .buffer_edited, &host)
	assert editor.states[0].history_ix == none && editor.states[0].preview_tasks.len == 0
	assert C.b3_inline_count(1002) == 1
	editor.states[0].handler.on_change = callback(803)
	emit_current_event(mut editor, 101, .buffer_edited, &host)
	assert editor.states.len == 0 && C.b3_inline_count(1002) == 2 && C.b3_inline_count(803) == 1
}

fn test_history_cycles_restore_draft_and_boundaries_do_not_edit() {
	C.b3_inline_reset()
	host := fixture_host(); mut editor := Editor{id: 10}
	assert !editor.cycle_inline_input_history(.older, &host)
	show(mut editor, &host, ['newest'.clone(), 'older'.clone()], 701, 802)
	assert editor.cycle_inline_input_history(.older, &host)
	assert input_text(host.resource.get(), 101) == 'older'
	before := C.b3_inline_count(3)
	assert editor.cycle_inline_input_history(.older, &host) && C.b3_inline_count(3) == before
	assert editor.cycle_inline_input_history(.newer, &host)
	assert input_text(host.resource.get(), 101) == 'newest'
	assert editor.cycle_inline_input_history(.newer, &host)
	assert input_text(host.resource.get(), 101) == ''
	set_text(host.resource.get(), 101, 'draft'.clone())
	assert editor.cycle_inline_input_history(.older, &host)
	assert editor.states[0].draft == 'draft'
	assert editor.cycle_inline_input_history(.newer, &host)
	assert input_text(host.resource.get(), 101) == 'draft' && editor.states[0].draft == ''
	count := C.b3_inline_count(3)
	assert editor.cycle_inline_input_history(.newer, &host) && C.b3_inline_count(3) == count
	show(mut editor, &host, []string{}, 701, 802)
	count_after := C.b3_inline_count(3)
	assert editor.cycle_inline_input_history(.older, &host) && C.b3_inline_count(3) == count_after
}

fn test_preview_replaces_always_and_scrolls_only_when_height_changes() {
	C.b3_inline_reset()
	host := fixture_host(); mut editor := Editor{id: 10}
	show(mut editor, &host, []string{}, 701, 802)
	editor.set_inline_input_preview([InlineInputPreview{text: 'one\ntwo'.clone()}], &host)
	assert editor.states[0].block_height == 3 && C.b3_inline_count(12) == 1
	editor.set_inline_input_preview([InlineInputPreview{kind: .error, text: 'bad\nerror'.clone()}], &host)
	assert editor.states[0].preview[0].is_error() && C.b3_inline_count(12) == 1 && C.b3_inline_count(10) == 2
	editor.set_inline_input_preview([]InlineInputPreview{}, &host)
	assert editor.states[0].block_height == 1 && C.b3_inline_count(12) == 2
	view := snapshot(host.resource.get(), 10)
	assert reveal_block_below(Anchor{2}, &view).kind == .center
	assert reveal_block_below(Anchor{1}, &view).anchor or { panic('anchor') } == Anchor{3}
}

fn highlight(_ &Resource, text &string, range ByteRange) []HighlightRun {
	assert range.start == 0 && range.end == text.len
	C.b3_inline_inc(15)
	return [HighlightRun{range: ByteRange{end: 1}, highlight_id: 1}, HighlightRun{range: ByteRange{start: 1, end: 2}, highlight_id: 2}]
}
fn test_preview_highlights_render_style_and_retained_closure_lifetimes() {
	C.b3_inline_reset()
	languages := [Language{resource: handle(601, released), highlight: highlight}]
	preview := InlineInputPreview{text: 'abc'.clone()}
	rendered := new_rendered_preview(&preview, &languages, 8)
	error_preview := InlineInputPreview{kind: .error, text: 'bad'.clone()}
	_ = new_rendered_preview(&error_preview, &languages, 8)
	assert C.b3_inline_count(15) == 1 && rendered.highlights.len == 2
	input := handle(150, released); weak := input.downgrade()
	block := render_inline_input_block(input, [rendered])
	context := BlockContext{anchor_x: 42, elevated_surface_background: gpuistyle.Hsla{h: 0.1}, transparent: gpuistyle.Hsla{},
		error_color: gpuistyle.Hsla{h: 0.2}, muted_color: gpuistyle.Hsla{h: 0.3},
		editor_style: EditorStyle{local_player: PlayerColor{cursor: gpuistyle.Hsla{h: 0.4}, background: gpuistyle.Hsla{h: 0.5}, selection: gpuistyle.Hsla{h: 0.6}}, syntax: handle(611, released), status: handle(612, released), scrollbar_width: 5,
			text: gpuistyle.TextStyle{font_family: gpuistyle.shared_string('mono'.clone()), font_weight: 650, line_clamp: 3,
				font_features: [gpuistyle.FontFeature{tag: 'liga'.clone(), value: 0}]}},
		theme_syntax: {u32(1): gpuistyle.HighlightStyle{font_weight: 700}}}
	output := block.render(&context)
	assert output.vertical && output.full_width && output.block_mouse_except_scroll && output.padding_left == 42
	assert output.editor_style.local_player.cursor.h == 0.4 && output.editor_style.local_player.background.h == 0.5 && output.editor_style.local_player.selection.h == 0.6 && output.editor_style.syntax.get().id == 611
	assert output.editor_style.status.get().id == 612 && output.editor_style.scrollbar_width == 5
	assert output.editor_style.text.font_weight == 650 && output.editor_style.text.line_clamp or { panic('clamp') } == 3
	assert output.preview[0].text == 'abc' && output.preview[0].style.color.h == 0.3
	assert output.preview[0].style.font_features.len == 1 && output.preview[0].highlights.len == 1
	drop_owned(block); assert alive(&weak)
	drop_owned(output); assert !alive(&weak) && C.b3_inline_count(150) == 1
}

fn test_old_retained_subscription_invokes_its_own_callback_on_replacement_state() {
	C.b3_inline_reset()
	host := fixture_host(); mut editor := Editor{id: 10}
	show(mut editor, &host, ['old'.clone()], 701, 801)
	old := editor.take_inline_input(&host)
	show(mut editor, &host, ['new'.clone()], 702, 802)
	assert editor.states[0].editor.get().id == 102
	old[0].handler.dispatch(mut editor, 101, .buffer_edited, &host)
	assert editor.states[0].history_ix == none
	assert editor.states[0].preview_tasks.len == 1
	assert editor.states[0].preview_tasks[0].id == 1002
	assert C.b3_inline_count(801) == 0
	drop_owned(old)
	assert C.b3_inline_count(801) == 1 && C.b3_inline_count(301) == 1
}
