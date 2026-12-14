// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

pub enum MouseEventKind {
	down
	move
	up
}

pub enum MouseButton {
	left
	right
	middle
	other
}

pub enum DispatchPhase {
	capture
	bubble
}

pub struct MouseEvent {
pub:
	kind           MouseEventKind
	button         MouseButton
	phase          DispatchPhase
	position       Point
	click_count    int = 1
	shift          bool
	hitbox_hovered bool
}

pub struct Hitbox {
pub:
	id      u64
	bounds  Bounds
	hovered bool
}

pub struct MouseListener implements IClone {
pub:
	frame_id               u64
	id                     u64
	markdown               Markdown
	rendered_text          RenderedText
	hitbox                 Hitbox
	url_click              u64
	url_hover              u64
	source_click           u64
	was_hovering_clickable bool
}

pub struct ActionBinding implements IClone {
pub:
	id       u64
	frame_id u64
	markdown Markdown
	text     RenderedText
	action   string
}

pub struct InputBinding implements IClone {
pub:
	id       u64
	frame_id u64
	focus    u64
	markdown Markdown
	text     RenderedText
}

pub fn (mut e MarkdownElement) paint_mouse_listeners(hitbox Hitbox, text RenderedText, mouse Point, frame_id u64, mut rt MarkdownRuntime) ! {
	if e.markdown_style.prevent_mouse_interaction { return }
	s := rt.state(e.markdown)!
	hit := text.source_index_for_position(mouse)
	clickable := hitbox.hovered && !s.selection.pending && (text.image_link_for_position(mouse, rt) != none || (hit.exact && (text.link_for_source_index(hit.index) != none || text.footnote_ref_for_source_index(hit.index) != none)))
	rt.effects << Effect{
		kind: .set_cursor
		id:   hitbox.id
		text: if clickable {
			'pointing-hand'
		} else {
			'i-beam'
		}
	}
	listener := MouseListener{ frame_id: frame_id, id: rt.allocate_id(), markdown: e.markdown, rendered_text: text, hitbox: hitbox, url_click: e.url_click, url_hover: e.url_hover, source_click: e.source_click, was_hovering_clickable: clickable }
	e.url_click = 0
	e.url_hover = 0
	e.source_click = 0
	e.on_mouse_event(listener, mut rt)
}

pub fn (e &MarkdownElement) on_mouse_event(listener MouseListener, mut rt MarkdownRuntime) {
	// Weak entity identity, unlike the retained actions registered during paint.
	rt.mouse_handlers << listener.clone()
	rt.effects << Effect{ kind: .register_mouse, id: listener.id, markdown: e.markdown }
}

pub fn (mut rt MarkdownRuntime) dispatch_mouse(id u64, event MouseEvent) ! {
	for listener in rt.mouse_handlers {
		if listener.id == id {
			listener.handle(event, mut rt)!
			return
		}
	}
	return error('unknown mouse listener')
}

pub fn (listener &MouseListener) handle(event MouseEvent, mut rt MarkdownRuntime) ! {
	mut state := rt.state(listener.markdown) or {
		rt.effects << Effect{ kind: .log, text: err.msg() }
		return
	}
	md := listener.markdown
	text := listener.rendered_text.clone()
	hovered := event.hitbox_hovered
	match event.kind {
		.down {
			if event.phase == .capture && event.button == .right && hovered {
				hit := text.source_index_for_position(event.position)
				mut url := ?string(none)
				if hit.exact {
					if link := text.link_for_source_index(hit.index) {
						url = link.destination_url.clone()
					}
				}
				md.capture_for_context_menu(url, text, mut rt)!
				return
			}
			if hovered && event.phase == .bubble && event.button != .right {
				hit := text.source_index_for_position(event.position)
				if hit.exact {
					if footnote := text.footnote_ref_for_source_index(hit.index) {
						state.pressed_footnote_ref = footnote
					} else if link := text.link_for_source_index(hit.index) {
						state.pressed_link = link
					}
				}
				if state.pressed_footnote_ref == none && state.pressed_link == none {
					if listener.source_click != 0 {
						rt.states[md.id] = state.clone()
						result := rt.call(CallbackInvocation{ id: listener.source_click, kind: 'source_click', source_index: hit.index, click_count: event.click_count })!
						state = rt.state(md)!
						if result.blocked {
							state.selection = Selection{}
							state.pressed_link = none
							rt.states[md.id] = state
							rt.effect(.prevent_default, md)
							rt.notify(md)
							return
						}
					}
					mut range := SourceRange{}
					mut mode := SelectMode.character
					mut reversed := false
					if event.click_count == 1 && event.shift {
						tail := state.selection.tail()
						reversed = hit.index < tail
						range = if reversed {
							SourceRange{hit.index, tail}
						} else {
							SourceRange{tail, hit.index}
						}
					} else if event.click_count == 1 {
						range = SourceRange{hit.index, hit.index}
					} else if event.click_count == 2 {
						range = text.surrounding_word_range(hit.index, rt.adapters)!
						mode = .word
					} else if event.click_count == 3 {
						range = text.surrounding_line_range(hit.index)
						mode = .line
					} else {
						range = SourceRange{0, if text.lines.len > 0 {
							text.lines.last().source_end
						} else {
							0
						}}
						mode = .all
					}
					state.selection = Selection{ start: range.start, end: range.end, reversed: reversed, pending: true, mode: mode, original_range: range }
					rt.focused_handle = state.focus_handle
					rt.effects << Effect{ kind: .focus, id: state.focus_handle, markdown: md }
				}
				rt.states[md.id] = state
				rt.effect(.prevent_default, md)
				rt.notify(md)
			} else if !hovered && event.phase == .capture && event.button == .left {
				state.selection = Selection{}
				state.pressed_link = none
				rt.states[md.id] = state
				rt.notify(md)
			}
		}
		.move {
			if event.phase == .capture { return }
			if state.selection.pending {
				hit := text.source_index_for_position(event.position)
				state.selection.set_head(hit.index, text, rt.adapters)!
				state.autoscroll_request = hit.index
				rt.states[md.id] = state
				md.autoscroll_code_block(hit.index, event.position, mut rt)!
				rt.notify(md)
			} else {
				mut index := ?int(none)
				if hovered {
					hit := text.source_index_for_position(event.position)
					if hit.exact { index = hit.index }
				}
				mut url := ?string(none)
				if hovered {
					if image := text.image_link_for_position(event.position, rt) {
						url = image.destination_url.clone()
					}
				}
				if url == none {
					if i := index {
						if link := text.link_for_source_index(i) {
							url = link.destination_url.clone()
						}
					}
				}
				mut clickable := url != none
				if i := index {
					clickable = clickable || text.footnote_ref_for_source_index(i) != none
				}
				if listener.url_hover != 0 {
					rt.call(CallbackInvocation{ id: listener.url_hover, kind: 'url_hover', optional_text: url })!
				}
				if clickable != listener.was_hovering_clickable { rt.notify(md) }
			}
		}
		.up {
			if event.phase == .bubble {
				hit := text.source_index_for_position(event.position)
				mut activated_footnote := false
				if pressed := state.pressed_footnote_ref {
					state.pressed_footnote_ref = none
					if hit.exact {
						if current := text.footnote_ref_for_source_index(hit.index) {
							if current == pressed {
								activated_footnote = true
								if offset := state.parsed_markdown.footnote_definitions[pressed.label] {
									state.autoscroll_request = offset
									rt.notify(md)
								}
							}
						}
					}
				}
				mut opened := ?RenderedLink(none)
				if !activated_footnote {
					if pressed := state.pressed_link {
						state.pressed_link = none
						if hit.exact {
							if current := text.link_for_source_index(hit.index) {
								if current == pressed { opened = pressed.clone() }
							}
						}
					}
				}
				rt.states[md.id] = state
				if link := opened {
					if listener.url_click != 0 {
						rt.call(CallbackInvocation{ id: listener.url_click, kind: 'url_click', text: link.destination_url.clone() })!
					} else {
						rt.effects << Effect{ kind: .open_url, text: link.destination_url.clone() }
					}
				}
			} else if state.selection.pending {
				state.selection.pending = false
				if rt.primary_selection_platform {
					rt.clipboard(text.text_for_range(SourceRange{state.selection.start, state.selection.end}), true)
				}
				rt.states[md.id] = state
				rt.notify(md)
			}
		}
	}
}

pub fn (e &MarkdownElement) autoscroll(text RenderedText, mut rt MarkdownRuntime) !bool {
	mut s := rt.state(e.markdown)!
	index := s.autoscroll_request or { return false }
	if e.markdown.has_pending_render(rt) { return false }
	s.autoscroll_request = none
	rt.states[e.markdown.id] = s
	location := text.position_for_source_index(index) or { return false }
	position := location.position
	height := location.line_height
	if e.autoscroll_behavior.controlled {
		handle := e.autoscroll_behavior.scroll_handle
		mut scroll := rt.scroll_state(handle) or { return error('controlled scroll handle unavailable') }
		top := scroll.bounds.origin.y + height * 3
		bottom := scroll.bounds.bottom() - height * 3
		old := scroll.offset
		y := if position.y < top {
			old.y + top - position.y
		} else if position.y + height > bottom {
			old.y + bottom - position.y - height
		} else {
			old.y
		}
		scroll.offset = Point{old.x, clampf(y, -scroll.max_offset.y, 0)}
		rt.scrolls[handle] = scroll
	} else {
		width := rt.adapters.em_width(e.markdown_style.base_text_style.clone(), rt.theme.rem_size)!
		rt.effects << Effect{ kind: .request_autoscroll, bounds: Bounds{ origin: Point{position.x - 3 * width, position.y - 3 * height}, size: Size{6 * width, 6 * height} } }
	}
	return true
}

pub fn (mut e MarkdownElement) prepaint(bounds Bounds, mask Bounds, hovered bool, mut frame RenderedMarkdown, mut rt MarkdownRuntime) !Hitbox {
	focus := e.markdown.focus_handle(rt)!
	rt.effects << Effect{ kind: .set_focus_handle, id: focus }
	rt.effects << Effect{ kind: .set_view_id, id: e.markdown.id }
	mut layouts := []NativeTextLayout{}
	for line in frame.text.lines { layouts << line.layout.clone() }
	// Native prepaint completes synchronously, including focus/view setup and hitbox
	// insertion, before source-local clipping and autoscroll read the resulting geometry.
	result := rt.adapters.prepaint(PrepaintRequest{ layout_id: frame.layout_id, frame_id: frame.frame_id, bounds: bounds, content_mask: mask, focus_handle: focus, view_id: e.markdown.id, hovered: hovered, lines: layouts })!
	if result.lines.len != frame.text.lines.len {
		return error('native prepaint returned an incorrect line count')
	}
	rt.effects << Effect{ kind: .insert_hitbox, id: result.hitbox.id, bounds: result.hitbox.bounds }
	rt.effects << Effect{ kind: .native_prepaint, id: frame.layout_id }
	for i, line in result.lines {
		if line.layout.text != frame.text.lines[i].layout.text {
			return error('native prepaint changed line text')
		}
		frame.text.lines[i].layout = line.layout.clone()
		if !frame.text.lines[i].invisible_anchor {
			RenderedLineElement{ line_index: i }.prepaint(line.bounds, line.content_mask, mut frame.text, mut rt)!
		}
	}
	for id, image_bounds in result.image_bounds { rt.set_image_bounds(id, image_bounds) }
	e.autoscroll(frame.text, mut rt)!
	return result.hitbox
}

pub fn (mut e MarkdownElement) paint(mut frame RenderedMarkdown, hitbox Hitbox, mouse Point, mut rt MarkdownRuntime) ! {
	rt.effects << Effect{ kind: .set_key_context, text: 'Markdown' }
	focus := e.markdown.focus_handle(rt)!
	input := if rt.focused_handle == ?u64(focus) {
		?u64(focus)
	} else if f := e.input_focus {
		if rt.focused_handle == ?u64(f) { ?u64(f) } else { ?u64(none) }
	} else {
		?u64(none)
	}
	if handle := input {
		retained := rt.retain(e.markdown)!
		frame.retained_actions << retained
		id := rt.allocate_id()
		rt.input_bindings << InputBinding{ id: id, frame_id: frame.frame_id, focus: handle, markdown: retained, text: frame.text.clone() }
		rt.effects << Effect{ kind: .handle_input, id: id, markdown: retained }
	}
	for action in ['Copy', 'CopyAsMarkdown'] {
		retained := rt.retain(e.markdown)!
		frame.retained_actions << retained
		id := rt.allocate_id()
		rt.action_bindings << ActionBinding{ id: id, frame_id: frame.frame_id, markdown: retained, text: frame.text.clone(), action: action.clone() }
		rt.effects << Effect{ kind: .register_action, id: id, text: action }
	}
	e.paint_mouse_listeners(hitbox, frame.text.clone(), mouse, frame.frame_id, mut rt)!
	rt.effects << Effect{ kind: .native_paint, id: frame.layout_id }
	for i in 0 .. frame.text.lines.len {
		if !frame.text.lines[i].invisible_anchor {
			RenderedLineElement{ line_index: i }.paint(frame.text, mut rt)!
		}
	}
}

pub fn (mut rt MarkdownRuntime) dispatch_action(id u64, phase DispatchPhase) ! {
	if phase != .bubble { return }
	for binding in rt.action_bindings {
		if binding.id == id {
			if binding.action == 'Copy' {
				binding.markdown.copy(binding.text, mut rt)!
			} else {
				binding.markdown.copy_as_markdown(mut rt)!
			}
			return
		}
	}
	return error('action binding has expired')
}

pub fn (mut rt MarkdownRuntime) invoke_element_action(action ElementAction) ! {
	match action.kind {
		.none {}
		.open_url {
			if action.callback != 0 {
				rt.call(CallbackInvocation{ id: action.callback, kind: 'url_click', text: action.text.clone() })!
			} else {
				rt.effects << Effect{ kind: .open_url, text: action.text.clone() }
			}
		}
		.capture_context { action.markdown.capture_for_context_menu(action.text, none, mut rt)! }
		.checkbox_toggle {
			rt.call(CallbackInvocation{ id: action.callback, kind: 'checkbox_toggle', source_range: action.source_range, checked: action.checked })!
		}
		.wrap_code {
			action.markdown.toggle_code_block_wrap(action.id, mut rt)!
			rt.notify(action.markdown)
		}
		.copy_code {
			mut s := rt.state(action.markdown)!
			id := 'copy-markdown-code-${action.markdown.id}-${action.id}'
			s.copied_code_blocks[id] = true
			rt.states[action.markdown.id] = s
			rt.clipboard(action.text.clone(), false)
			timer := rt.allocate_id()
			rt.timers << TimerRecord{ id: timer, markdown: action.markdown, due_ms: rt.now_ms + 2000, kind: .clear_copied, copied_id: id }
		}
		.mermaid_zoom { rt.call(CallbackInvocation{ id: action.callback, kind: 'mermaid_zoom' })! }
		.custom {
			rt.call(CallbackInvocation{ id: action.callback, kind: 'custom', text: action.text.clone(), source_range: action.source_range })!
		}
	}
}

pub struct UTF16Selection {
pub:
	range    SourceRange
	reversed bool
}

pub struct MarkdownInputHandler implements Owned {
pub:
	markdown      Markdown
	rendered_text RenderedText
pub mut:
	released bool
}

pub fn markdown_input_handler_new(md Markdown, text RenderedText, mut rt MarkdownRuntime) !MarkdownInputHandler {
	return MarkdownInputHandler{ markdown: rt.retain(md)!, rendered_text: text }
}

pub fn (mut h MarkdownInputHandler) release(mut rt MarkdownRuntime) {
	if !h.released {
		h.released = true
		rt.release(h.markdown)
	}
}

pub fn (h &MarkdownInputHandler) selected_text_range(rt &MarkdownRuntime) ?UTF16Selection {
	s := rt.state(h.markdown) or { return none }
	return UTF16Selection{ range: h.rendered_text.utf16_range_for_source_range(SourceRange{s.selection.start, s.selection.end}), reversed: s.selection.reversed }
}

pub fn (h &MarkdownInputHandler) marked_text_range() ?SourceRange { return none }

pub fn (h &MarkdownInputHandler) text_for_range(range SourceRange) ?TextRangeResult {
	if range.start > range.end { return none }
	return h.rendered_text.text_for_utf16_range(range)
}

pub fn (h &MarkdownInputHandler) replace_text_in_range(_ ?SourceRange, _ string) {}

pub fn (h &MarkdownInputHandler) replace_and_mark_text_in_range(_ ?SourceRange, _ string, _ ?SourceRange) {}

pub fn (h &MarkdownInputHandler) unmark_text() {}

pub fn (h &MarkdownInputHandler) bounds_for_range(range SourceRange) ?Bounds {
	source_range := h.rendered_text.source_range_for_utf16_range(range)
	bounds := h.rendered_text.bounds_for_source_range(source_range)
	if bounds.len > 0 { return bounds[0] }
	if p := h.rendered_text.position_for_source_index(source_range.start) {
		return Bounds{ origin: p.position, size: Size{0, p.line_height} }
	}
	return none
}

pub fn (h &MarkdownInputHandler) character_index_for_point(point Point, rt &MarkdownRuntime) ?int {
	index := h.rendered_text.source_index_for_visible_position(point, rt) or { return none }
	return h.rendered_text.utf16_index_for_source_index(index)
}

pub fn (h &MarkdownInputHandler) accepts_text_input() bool { return false }
