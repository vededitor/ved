// SPDX-License-Identifier: GPL-3.0-or-later
module inlayhints

pub fn (command &HoveredInlayHintCommand) contains_glyph(snapshot &Snapshot, glyph ?DisplayPoint, host &Host) bool {
	_ := host.resolve_anchor(snapshot, command.highlight.inlay_position) or { return false }
	point := glyph or { return false }
	item := host.glyph(snapshot, point) or { return false }
	return item.hint.id == command.highlight.inlay && item.offset >= command.highlight.range.start && item.offset < command.highlight.range.end
}

// Return an owned immutable snapshot. The current compiler does not enforce
// the lifetime of an optional reference forwarded out of an array field.
// Scoped reads still borrow e; callers may retain the independent result.
pub fn (e &Editor) hovered_inlay_hint_command() ?HoveredInlayHintCommand {
	if !e.has_cache || e.cache.hovered_command.len == 0 { return none }
	return e.cache.hovered_command[0].clone()
}

pub fn (e &Editor) activate_hovered_inlay_hint_command(snapshot &Snapshot, down ?DisplayPoint, up ?DisplayPoint) bool {
	state := e.hovered_inlay_hint_command() or { return false }
	if !state.contains_glyph(snapshot, down, &e.host) || !state.contains_glyph(snapshot, up, &e.host) {
		return false
	}
	s := e.host.snapshot(e.id)
	_ := s.buffer(state.buffer_id) or { return false }
	if !s.project_present { return false }
	c := e.host.core.get()
	action := state.action.clone()
	c.api.apply_code_action(c.id, state.buffer_id, &action, true)
	return true
}

struct HoverCapture {
	hint_id   u64
	buffer_id u64
	glyph     ?DisplayPoint
	mouse     ?MousePoint
	scroll_x  f64
	scroll_y  f64
}

fn (mut e Editor) clear_hover(mouse ?MousePoint) {
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	c.api.hide_hovered_link(c.id, e.id)
	c.api.hover_none(c.id, e.id, mouse)
	if e.has_cache { e.cache.hovered_command.clear() }
}

pub fn (mut e Editor) update_inlay_link_and_hover_points(snapshot &Snapshot, glyph ?DisplayPoint, mouse ?MousePoint, secondary bool, shift bool) {
	e.hover_work.clear()
	e.hover_tasks.clear()
	mut host := e.host.clone()
	defer { host.drop() }
	point := glyph or {
		e.clear_hover(mouse)
		return
	}
	item := host.glyph(snapshot, point) or {
		e.clear_hover(mouse)
		return
	}
	current := host.snapshot(e.id)
	if !current.lsp_data_enabled || !current.project_present || item.hint.position.buffer_id == 0 {
		e.clear_hover(mouse)
		return
	}
	buffer := item.hint.position.buffer_id
	reply := host.resolve(buffer, item.hint.id) or {
		e.clear_hover(mouse)
		return
	}
	capture := HoverCapture{ hint_id: item.hint.id, buffer_id: buffer, glyph: glyph, mouse: mouse, scroll_x: snapshot.scroll_x, scroll_y: snapshot.scroll_y }
	if reply.resolving {
		e.clear_hover(mouse)
		e.hover_work << HoverWork{ hint_id: capture.hint_id, buffer_id: buffer, glyph: glyph, mouse: mouse, scroll_x: snapshot.scroll_x, scroll_y: snapshot.scroll_y, resolve: task_lease(&host, reply.task) }
	} else if hint := reply.hint {
		e.update_hover(capture, hint.clone(), secondary, shift)
	}
}

fn (mut e Editor) update_hover(capture HoverCapture, cached InlayHint, secondary bool, shift bool) {
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	s := host.snapshot(e.id)
	if s.scroll_x != capture.scroll_x || s.scroll_y != capture.scroll_y || !s.lsp_data_enabled || !e.has_cache || capture.hint_id !in e.cache.added_hints {
		return
	}
	point := capture.glyph or { return }
	hovered := host.glyph(&s, point) or { return }
	if hovered.hint.id != capture.hint_id { return }
	mut definition_updated := false
	mut command_updated := false
	mut has_hover_task := false
	mut previous := ?InlayHighlight(none)
	if e.cache.hovered_command.len > 0 { previous = e.cache.hovered_command[0].highlight }
	text := cached.text()
	left := if cached.padding_left && !text.starts_with(' ') { u64(1) } else { u64(0) }
	right := if cached.padding_right && !text.ends_with(' ') { u64(1) } else { u64(0) }
	if !cached.has_label_parts {
		if tooltip := cached.tooltip {
			payload := HoverPayload{ tooltip: tooltip.clone(), highlight: InlayHighlight{ inlay: hovered.hint.id, inlay_position: hovered.hint.position, range: OffsetRange{ start: left, end: u64(hovered.hint.text.len) - right } } }
			if task := c.api.hover_inlay(c.id, e.id, &payload) {
				e.hover_tasks << task_lease(&host, task)
				has_hover_task = true
			}
		}
	} else if hovered.offset >= left {
		offset := hovered.offset - left
		mut start := u64(0)
		for part in cached.label_parts {
			end := start + u64(part.value.len)
			if offset >= start && offset < end {
				highlight := InlayHighlight{ inlay: hovered.hint.id, inlay_position: hovered.hint.position, range: OffsetRange{ start: left + start, end: left + end } }
				if command := part.command {
					if e.has_cache {
						command_updated = true
						e.cache.hovered_command.clear()
						e.cache.hovered_command << HoveredInlayHintCommand{ highlight: highlight, buffer_id: capture.buffer_id, action: CodeAction{ server_id: command.server_id, range: AnchorRange{ start: cached.position, end: cached.position }, command: command.command.clone() } }
					}
				}
				if tooltip := part.tooltip {
					payload := HoverPayload{ tooltip: tooltip.clone(), highlight: highlight }
					if task := c.api.hover_inlay(c.id, e.id, &payload) {
						e.hover_tasks << task_lease(&host, task)
						has_hover_task = true
					}
				}
				if location := part.location {
					if secondary && !s.pending_nonempty_selection {
						definition_updated = true
						c.api.show_link_definition(c.id, e.id, shift, &highlight, &location, &s)
					}
				}
				break
			}
			start = end
		}
	}
	if !definition_updated { c.api.hide_hovered_link(c.id, e.id) }
	if !has_hover_task { c.api.hover_none(c.id, e.id, capture.mouse) }
	if !command_updated && e.has_cache { e.cache.hovered_command.clear() }
	mut current := ?InlayHighlight(none)
	if e.has_cache && e.cache.hovered_command.len > 0 {
		current = e.cache.hovered_command[0].highlight
	}
	if current != previous { c.api.notify(c.id, e.id) }
}

fn (mut e Editor) poll_hover() {
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	if e.hover_work.len > 0 {
		answer := c.api.poll_resolve(c.id, e.hover_work[0].resolve.native.id)
		if answer.ready {
			mut work := e.hover_work.pop()
			work.resolve.complete = true
			work.resolve.drop()
			if hint := answer.hint {
				modifiers := c.api.window_modifiers(c.id, e.id)
				e.update_hover(HoverCapture{ hint_id: work.hint_id, buffer_id: work.buffer_id, glyph: work.glyph, mouse: work.mouse, scroll_x: work.scroll_x, scroll_y: work.scroll_y }, hint.clone(), modifiers.secondary, modifiers.shift)
			}
		}
	}
	mut pending := []TaskLease{}
	for e.hover_tasks.len > 0 {
		mut task := e.hover_tasks.pop_left()
		if c.api.task_ready(c.id, task.native.id) {
			task.complete = true
			task.drop()
		} else {
			pending << task
		}
	}
	e.hover_tasks = pending
}
