// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import modules.editor.editorelement

pub fn (editor &Editor) focus_handle_value() u64 { return editor.focus_handle }

fn element_color(color Color) editorelement.Color {
	return editorelement.Color{ h: color.h, s: color.s, l: color.l, a: color.a }
}

pub fn editor_element(editor_id u64, style &EditorStyle) editorelement.EditorElement {
	return editorelement.EditorElement.new(editor_id, editorelement.EditorStyle{
		background:      element_color(style.background)
		scrollbar_width: style.scrollbar_width
		text:            editorelement.EditorTextStyle{ font_id: style.text.font_id, font_family: style.text.font_family.clone(), font_features: style.text.font_features.clone(), font_size: style.text.font_size, line_height: style.text.line_height, font_weight: style.text.font_weight, italic: style.text.italic, color: element_color(style.text.color) }
	})
}

pub fn (editor &Editor) render(cx &EditorContext) editorelement.EditorElement {
	style := editor.create_style(cx)
	return editor_element(editor.id, &style)
}

pub type ErasedEditorCallback = fn (string, mut EditorWindow, mut EditorContext)

fn empty_erased_callback(kind string, mut window EditorWindow, mut cx EditorContext) {
	_ = kind
	_ = window
	_ = cx
}

pub struct ErasedSubscription implements IClone {
pub mut:
	id        u64
	editor_id u64
	active    bool                 = true
	callback  ErasedEditorCallback = empty_erased_callback
}

fn lookup_editor(cx &EditorContext, id u64) ?&Editor {
	if editor := cx.editors[id] { return editor }
	return none
}

pub fn erased_editor_factory(mut window EditorWindow, mut cx EditorContext) StateErasedEditorHandle {
	mut editor := Editor.single_line(mut window, mut cx)
	id := editor.id
	cx.editors[id] = &editor
	return StateErasedEditorHandle{ editor_id: id }
}

pub fn (handle StateErasedEditorHandle) text(cx &EditorContext) string {
	editor := lookup_editor(cx, handle.editor_id) or { return '' }
	return editor.text()
}

pub fn (handle StateErasedEditorHandle) set_text(text string, mut window EditorWindow, mut cx EditorContext) {
	mut editor := lookup_editor(cx, handle.editor_id) or { return }
	editor.set_text(text.clone(), mut window, mut cx)
}

pub fn (handle StateErasedEditorHandle) clear(mut window EditorWindow, mut cx EditorContext) {
	mut editor := lookup_editor(cx, handle.editor_id) or { return }
	editor.clear(mut window, mut cx)
}

pub fn (handle StateErasedEditorHandle) set_placeholder_text(text string, mut window EditorWindow, mut cx EditorContext) {
	mut editor := lookup_editor(cx, handle.editor_id) or { return }
	editor.set_placeholder_text(text.clone(), mut window, mut cx)
}

pub fn (handle StateErasedEditorHandle) set_multiline(max_lines ?int, mut window EditorWindow, mut cx EditorContext) {
	_ = window
	mut editor := lookup_editor(cx, handle.editor_id) or { return }
	if max := max_lines {
		editor.set_mode(EditorMode{ kind: .auto_height, min_lines: 1, max_lines: max })
		editor.display.soft_wrap = SoftWrap{ kind: .editor_width }
		cx.request(EditorRequest{
			editor_id: editor.id
			kind:      'set_soft_wrap_mode'
			payload:   {
				'mode': 'editor_width'
			}
		})
	} else {
		editor.set_mode(EditorMode{ kind: .single_line })
	}
	cx.notify(editor.id)
}

pub fn (handle StateErasedEditorHandle) focus_handle(cx &EditorContext) ?u64 {
	editor := lookup_editor(cx, handle.editor_id) or { return none }
	return editor.focus_handle
}

pub fn (handle StateErasedEditorHandle) render(window &EditorWindow, cx &EditorContext) editorelement.EditorElement {
	style := EditorStyle{
		background:   cx.theme.colors['ghost_element_background']
		local_player: if cx.theme.players.len > 0 { cx.theme.players[0] } else { PlayerColor{} }
		syntax:       cx.theme.syntax.clone()
		text:         TextStyle{ font_family: cx.settings.ui_font_family.clone(), font_features: cx.settings.ui_font_features.clone(), font_size: window.rem_size * 0.875, font_weight: cx.settings.ui_font_weight, italic: false, line_height: window.rem_size * 0.875 * 1.2, color: cx.theme.colors['text'] }
	}
	return editor_element(handle.editor_id, &style)
}

pub fn (handle StateErasedEditorHandle) as_any() u64 { return handle.editor_id }

pub fn (handle StateErasedEditorHandle) move_selection_to_end(mut window EditorWindow, mut cx EditorContext) {
	_ = window
	mut editor := lookup_editor(cx, handle.editor_id) or { return }
	anchor := editor.buffer.anchor_before(editor.buffer.text.len)
	editor.selections = [Selection{ id: cx.allocate_id(), start: anchor, end: anchor }]
	editor.scroll.request = Autoscroll{ kind: 'next' }
	cx.emit(EditorEvent{ editor_id: editor.id, kind: 'selections_changed', local: true })
	cx.notify(editor.id)
}

pub fn (handle StateErasedEditorHandle) select_all(mut window EditorWindow, mut cx EditorContext) {
	_ = window
	mut editor := lookup_editor(cx, handle.editor_id) or { return }
	editor.selections = [Selection{ id: cx.allocate_id(), start: editor.buffer.anchor_before(0), end: editor.buffer.anchor_after(editor.buffer.text.len) }]
	editor.scroll.request = Autoscroll{}
	cx.emit(EditorEvent{ editor_id: editor.id, kind: 'selections_changed', local: true })
	cx.notify(editor.id)
}

pub fn (handle StateErasedEditorHandle) subscribe(callback ErasedEditorCallback, mut cx EditorContext) u64 {
	id := cx.allocate_id()
	cx.foundation_host.erased_subscriptions << ErasedSubscription{ id: id, editor_id: handle.editor_id, callback: callback }
	return id
}

pub fn unsubscribe_erased_editor(subscription_id u64, mut cx EditorContext) {
	for i, subscription in cx.foundation_host.erased_subscriptions {
		if subscription.id == subscription_id {
			cx.foundation_host.erased_subscriptions[i].active = false
			return
		}
	}
}

pub fn dispatch_erased_event(event EditorEvent, mut window EditorWindow, mut cx EditorContext) {
	if event.kind != 'buffer_edited' && event.kind != 'blurred' { return }
	subscriptions := cx.foundation_host.erased_subscriptions.clone()
	for subscription in subscriptions {
		if subscription.active && subscription.editor_id == event.editor_id {
			subscription.callback(event.kind.clone(), mut window, mut cx)
		}
	}
}

pub fn (handle StateErasedEditorHandle) set_masked(masked bool, mut window EditorWindow, mut cx EditorContext) {
	_ = window
	mut editor := lookup_editor(cx, handle.editor_id) or { return }
	editor.set_masked(masked, mut cx)
}

pub fn (handle StateErasedEditorHandle) set_read_only(read_only bool, mut cx EditorContext) {
	mut editor := lookup_editor(cx, handle.editor_id) or { return }
	editor.set_read_only(read_only)
	cx.notify(editor.id)
}

pub type PromptEditorCallback = fn (string, mut Editor, mut EditorContext)

pub struct EditorMargins {
pub mut:
	gutter GutterDimensions
	right  f32
}

pub struct PromptEditor implements IClone {
pub mut:
	prompt_id        u64
	editor_id        u64
	confirm_callback ?PromptEditorCallback
	cancel_callback  ?PromptEditorCallback
	block_ids        []u64
	editor_margins   EditorMargins
	subscriptions    []u64
}

pub const prompt_editor_max_lines = 4

pub fn PromptEditor.new_prompt(editor_id u64, placeholder_text string, base_text string, mut window EditorWindow, mut cx EditorContext) PromptEditor {
	buffer := BufferSnapshot{ id: cx.allocate_id(), text: base_text.clone(), singleton: true }
	mut prompt := Editor.new_editor(EditorMode{ kind: .auto_height, min_lines: 1, max_lines: prompt_editor_max_lines }, buffer, none, mut window, mut cx)
	prompt.display.soft_wrap = SoftWrap{ kind: .editor_width }
	cx.request(EditorRequest{
		editor_id: prompt.id
		kind:      'set_soft_wrap_mode'
		payload:   {
			'mode': 'editor_width'
		}
	})
	prompt.set_show_cursor_when_unfocused(false, mut cx)
	prompt.set_placeholder_text(placeholder_text.clone(), mut window, mut cx)
	id := prompt.id
	cx.editors[id] = &prompt
	return PromptEditor{ prompt_id: id, editor_id: editor_id }
}

pub fn (mut prompt PromptEditor) on_confirm(callback PromptEditorCallback) {
	prompt.confirm_callback = callback
}

pub fn (mut prompt PromptEditor) on_cancel(callback PromptEditorCallback) {
	prompt.cancel_callback = callback
}

pub fn (mut prompt PromptEditor) add_block_ids(ids []u64) {
	for id in ids { if id !in prompt.block_ids { prompt.block_ids << id } }
}

pub fn (mut prompt PromptEditor) confirm(mut window EditorWindow, mut cx EditorContext) {
	mut editor := lookup_editor(cx, prompt.editor_id) or { return }
	input := lookup_editor(cx, prompt.prompt_id) or { return }
	assert input.buffer.singleton, 'A multi buffer in prompt is not possible'
	message := input.text()
	if callback := prompt.confirm_callback {
		prompt.confirm_callback = none
		callback(message.clone(), mut editor, mut cx)
	}
	editor.remove_blocks(prompt.block_ids.clone(), none, mut cx)
	window.focused_handle = editor.focus_handle
}

pub fn (mut prompt PromptEditor) cancel(mut window EditorWindow, mut cx EditorContext) {
	mut editor := lookup_editor(cx, prompt.editor_id) or {
		cx.errors << 'Prompt editor target has been released'
		return
	}
	input := lookup_editor(cx, prompt.prompt_id) or {
		cx.errors << 'Prompt input has been released'
		return
	}
	assert input.buffer.singleton, 'A multi buffer in prompt is not possible'
	message := input.text()
	if callback := prompt.cancel_callback {
		prompt.cancel_callback = none
		callback(message.clone(), mut editor, mut cx)
	}
	editor.remove_blocks(prompt.block_ids.clone(), none, mut cx)
	window.focused_handle = editor.focus_handle
}

pub fn (prompt &PromptEditor) render_prompt_editor(cx &EditorContext) editorelement.EditorElement {
	input := lookup_editor(cx, prompt.prompt_id) or { return editor_element(prompt.prompt_id, &EditorStyle{}) }
	style := EditorStyle{
		background:   cx.theme.colors['editor_background']
		local_player: if cx.theme.players.len > 0 {
			cx.theme.players[0]
		} else {
			PlayerColor{}
		}
		text:         TextStyle{
			color:          cx.theme.colors[if input.is_read_only() {
				'text_disabled'
			} else {
				'text'
			}]
			font_family:    cx.settings.buffer_font_family.clone()
			font_fallbacks: cx.settings.buffer_font_fallbacks.clone()
			font_size:      cx.settings.buffer_font_size
			line_height:    cx.settings.buffer_font_size * cx.settings.buffer_line_height
		}
	}
	return editor_element(prompt.prompt_id, &style)
}

pub fn (prompt &PromptEditor) render_close_button(cx &EditorContext) UiElement {
	return UiElement{
		kind:    'icon_button'
		id:      'cancel'
		icon:    'Close'
		color:   'muted'
		styles:  {
			'shape': 'square'
		}
		action:  'prompt.cancel'
		payload: {
			'tooltip':      'Cancel'
			'focus_handle': prompt.focus_handle(cx).str()
		}
	}
}

pub fn (prompt &PromptEditor) render_confirm_button(cx &EditorContext) UiElement {
	return UiElement{
		kind:    'icon_button'
		id:      'confirm'
		icon:    'Return'
		color:   'muted'
		styles:  {
			'shape': 'square'
		}
		action:  'prompt.confirm'
		payload: {
			'tooltip':      'Confirm'
			'focus_handle': prompt.focus_handle(cx).str()
		}
	}
}

pub struct PromptRenderResult {
pub mut:
	tree           UiElement
	editor_element editorelement.EditorElement
}

pub fn (prompt &PromptEditor) render(window &EditorWindow, cx &EditorContext) PromptRenderResult {
	gutter := prompt.editor_margins.gutter
	left := gutter.full_width() + gutter.margin / 2
	right := prompt.editor_margins.right + 9
	tree := UiElement{
		kind:     'h_flex'
		styles:   {
			'key_context':   'Editor'
			'background':    'editor_background'
			'border_y':      '1'
			'border_color':  'info_border'
			'size':          'full'
			'padding_y':     (window.text_style.line_height / 2.5).str()
			'padding_right': right.str()
		}
		payload:  {
			'confirm': 'prompt.confirm'
			'cancel':  'prompt.cancel'
		}
		children: [
			UiElement{
				kind:     'with_rem_size'
				styles:   {
					'rem_size':  cx.settings.ui_font_size.str()
					'height':    'full'
					'width':     left.str()
					'display':   'flex'
					'direction': 'row'
					'shrink':    '0'
					'align':     'center'
					'justify':   'center'
					'gap':       '1'
				}
				children: [prompt.render_close_button(cx)]
			},
			UiElement{
				kind:     'h_flex'
				styles:   {
					'width':   'full'
					'justify': 'between'
				}
				children: [UiElement{
					kind:     'div'
					styles:   {
						'flex': '1'
					}
					children: [UiElement{
						kind:    'editor_element'
						payload: {
							'editor_id': prompt.prompt_id.str()
						}
					}]
				}, UiElement{
					kind:     'with_rem_size'
					styles:   {
						'rem_size':  cx.settings.ui_font_size.str()
						'display':   'flex'
						'direction': 'row'
						'align':     'center'
					}
					children: [prompt.render_confirm_button(cx)]
				}]
			},
		]
	}
	return PromptRenderResult{ tree: tree, editor_element: prompt.render_prompt_editor(cx) }
}

pub fn (prompt &PromptEditor) focus_handle(cx &EditorContext) u64 {
	input := lookup_editor(cx, prompt.prompt_id) or { return 0 }
	return input.focus_handle
}

pub fn (mut prompt PromptEditor) dispatch(action string, mut window EditorWindow, mut cx EditorContext) {
	if action == 'prompt.confirm' || action == 'Confirm' {
		prompt.confirm(mut window, mut cx)
	} else if action == 'prompt.cancel' || action == 'Cancel' {
		prompt.cancel(mut window, mut cx)
	}
}
