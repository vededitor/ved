// SPDX-License-Identifier: GPL-3.0-or-later
module editorinlineinput

pub fn (mut state InlineInputState) take_confirm_task() TaskSlot {
	if state.confirm_tasks.len == 0 { return TaskSlot{} }
	return TaskSlot{tasks: [state.confirm_tasks.pop()]}
}

// An independently owned immutable projection avoids the current compiler's
// unchecked optional-reference escape while retaining the input entity.
pub fn (editor &Editor) pending_inline_input() ?InlineInputView {
	if editor.states.len == 0 { return none }
	state := &editor.states[0]
	return InlineInputView{editor: state.editor.clone(), block_id: state.block_id, position: state.position,
		preview: state.preview.clone(), block_height: state.block_height, history_ix: state.history_ix, draft: state.draft.clone()}
}

pub fn (mut editor Editor) confirm_inline_input(host &Host) { confirm_input(mut editor, host) }
fn confirm_input(mut editor Editor, host &Host) {
	if editor.states.len == 0 { return }
	text := host.text(host.resource.get(), editor.states[0].editor.get().id)
	callback := editor.states[0].on_confirm.clone()
	defer { drop_owned(callback) }
	mut result := callback.call(callback.resource.get(), mut editor, text, host)
	assert result.tasks.len <= 1
	if result.tasks.len > 0 && editor.states.len > 0 { editor.states[0].confirm_tasks = [result.tasks.pop()] }
}

pub fn (mut editor Editor) show_inline_input(placeholder &string, position Anchor,
	preview_language []Language, history []string, on_confirm Callback, on_change Callback, host &Host) {
	show_input(mut editor, placeholder, position, preview_language, history, on_confirm, on_change, host)
}
fn show_input(mut editor Editor, placeholder &string, position Anchor,
	preview_language []Language, history []string, on_confirm Callback, on_change Callback, host &Host) {
	assert preview_language.len <= 1
	mut previous := editor.take_inline_input(host)
	previous.clear()
	input := host.new_single_line(host.resource.get())
	host.set_placeholder(host.resource.get(), input.get().id, placeholder)
	if history.len > 0 {
		host.set_text(host.resource.get(), input.get().id, history[0].clone())
		host.select_all(host.resource.get(), input.get().id)
	}
	handler := InputEventHandler{on_change: on_change}
	subscription := host.subscribe(host.resource.get(), input.get().id, handler.clone())
	snapshot := host.snapshot(host.resource.get(), editor.id)
	block := render_inline_input_block(input.clone(), []RenderedPreview{})
	ids := host.insert_block(host.resource.get(), editor.id, position, block, 1, reveal_block_below(position, &snapshot))
	if ids.len == 0 { return }
	host.focus_input(host.resource.get(), input.get().id)
	editor.states = [InlineInputState{editor: input, block_id: ids[0], position: position,
		preview_language: preview_language, block_height: 1, history_ix: if history.len > 0 { ?int(0) } else { none },
		history: history, subscription: subscription, on_confirm: on_confirm, handler: handler}]
}

pub enum EditorEvent { focused buffer_edited other }
pub fn (handler &InputEventHandler) dispatch(mut editor Editor, input_id u64, event EditorEvent, host &Host) { input_event_impl(handler, mut editor, input_id, event, host) }
fn input_event_impl(handler &InputEventHandler, mut editor Editor, input_id u64, event EditorEvent, host &Host) {
	match event {
		.focused { host.emit_focused_in(host.resource.get(), editor.id) }
		.buffer_edited {
			if editor.states.len == 0 { return }
			text := host.text(host.resource.get(), input_id)
			if index := editor.states[0].history_ix {
				if index < 0 || index >= editor.states[0].history.len || editor.states[0].history[index] != text {
					editor.states[0].history_ix = none
				}
			}
			callback := handler.on_change.clone()
			defer { drop_owned(callback) }
			mut result := callback.call(callback.resource.get(), mut editor, text, host)
			assert result.tasks.len <= 1
			if editor.states.len > 0 {
				editor.states[0].preview_tasks.clear()
				if result.tasks.len > 0 { editor.states[0].preview_tasks << result.tasks.pop() }
			}
		}
		.other {}
	}
}

pub fn (mut editor Editor) set_inline_input_preview(previews []InlineInputPreview, host &Host) { set_preview(mut editor, previews, host) }
fn set_preview(mut editor Editor, previews []InlineInputPreview, host &Host) {
	assert previews.len <= 1
	max_lines := editor.inline_input_preview_max_lines()
	if editor.states.len == 0 { return }
	block_id := editor.states[0].block_id
	position := editor.states[0].position
	input := editor.states[0].editor.clone()
	mut rendered := []RenderedPreview{}
	if previews.len > 0 { rendered << new_rendered_preview(&previews[0], &editor.states[0].preview_language, max_lines) }
	height := u32(1) + if rendered.len == 0 { u32(0) } else { rendered[0].height_in_lines }
	editor.states[0].preview = previews
	resized := height != editor.states[0].block_height
	editor.states[0].block_height = height
	mut autoscroll := ?Autoscroll(none)
	if resized {
		snapshot := host.snapshot(host.resource.get(), editor.id)
		autoscroll = reveal_block_below(position, &snapshot)
	}
	block := render_inline_input_block(input, rendered)
	host.replace_block(host.resource.get(), editor.id, block_id, block)
	host.resize_block(host.resource.get(), editor.id, block_id, height, autoscroll)
}

pub fn (mut editor Editor) cycle_inline_input_history(direction InlineInputHistoryDirection, host &Host) bool {
	return cycle_history(mut editor, direction, host)
}
fn cycle_history(mut editor Editor, direction InlineInputHistoryDirection, host &Host) bool {
	if editor.states.len == 0 { return false }
	mut next := ?int(none)
	if index := editor.states[0].history_ix {
		if direction == .older {
			if index + 1 >= editor.states[0].history.len { return true }
			next = index + 1
		} else if index > 0 { next = index - 1 }
	} else {
		if direction == .newer || editor.states[0].history.len == 0 { return true }
		editor.states[0].draft = host.text(host.resource.get(), editor.states[0].editor.get().id)
		next = 0
	}
	editor.states[0].history_ix = next
	mut text := ''
	if index := next {
		if index >= 0 && index < editor.states[0].history.len { text = editor.states[0].history[index].clone() }
	} else {
		text = editor.states[0].draft.clone()
		editor.states[0].draft = ''
	}
	input := editor.states[0].editor.clone()
	host.set_text(host.resource.get(), input.get().id, text)
	host.select_all(host.resource.get(), input.get().id)
	return true
}

pub fn (mut editor Editor) take_inline_input(host &Host) []InlineInputState {
	return take_input(mut editor, host)
}
fn take_input(mut editor Editor, host &Host) []InlineInputState {
	if editor.states.len == 0 { return []InlineInputState{} }
	state := editor.states.pop()
	if host.input_is_focused(host.resource.get(), state.editor.get().id) { host.focus_parent(host.resource.get(), editor.id) }
	host.remove_block(host.resource.get(), editor.id, state.block_id, Autoscroll{kind: .fit})
	return [state]
}
