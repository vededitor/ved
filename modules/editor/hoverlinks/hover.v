// SPDX-License-Identifier: GPL-3.0-or-later
module hoverlinks

pub fn (mut editor Editor) update_hovered_link(point PointForPosition, hint_glyph ?DisplayPoint, mouse_position ?MousePoint, snapshot &Snapshot, modifiers Modifiers) {
	c := editor.host.core.get()
	hover_modifier := c.api.cmd_or_ctrl(c.id, modifiers)
	facts := editor.facts()
	if !hover_modifier || facts.pending_selection || !facts.cursor_visible {
		editor.hide_hovered_link()
		return
	}
	if point.valid && hint_glyph == none {
		anchor := c.api.display_anchor(c.id, snapshot, point.next_valid)
		show_link_definition(modifiers.shift, mut editor, TriggerPoint{ kind: .text, text: anchor }, snapshot)
	} else {
		c.api.update_inlay(c.id, &editor.entity, snapshot, hint_glyph, mouse_position, hover_modifier, modifiers.shift)
	}
}

pub fn (mut editor Editor) hide_hovered_link() {
	// Dropping the unique pending continuation cancels its outstanding task.
	editor.hovered_link_state.clear()
	c := editor.host.core.get()
	c.api.clear_highlights(c.id, &editor.entity)
}

fn triggers_equal(a &TriggerPoint, b &TriggerPoint) bool {
	if a.kind != b.kind { return false }
	if a.kind == .text { return a.text == b.text }
	return a.inlay == b.inlay && a.location.uri == b.location.uri
		&& a.location.start == b.location.start && a.location.end == b.location.end && a.server_id == b.server_id
}

pub fn show_link_definition(shift_held bool, mut editor Editor, trigger_point TriggerPoint, snapshot &Snapshot) {
	kind := if trigger_point.kind == .text && !shift_held {
		GotoDefinitionKind.symbol
	} else {
		GotoDefinitionKind.type_definition
	}
	cached := editor.hovered_link_state.len != 0
	mut state := if cached {
		editor.hovered_link_state.pop()
	} else {
		HoveredLinkState{ last_trigger_point: trigger_point.clone(), preferred_kind: kind }
	}
	if editor.facts().pending_rename { return }
	c := editor.host.core.get()
	anchor := c.api.snapshot_bias(c.id, snapshot, trigger_point.anchor(), .left)
	resolved := c.api.resolve_anchor(c.id, snapshot, anchor) or { return }
	same_kind := state.preferred_kind == kind || (state.links.len > 0 && state.links[0].kind in [
		.url,
		.lsp_location,
	])
	if same_kind {
		mut hit := cached && triggers_equal(&state.last_trigger_point, &trigger_point)
		if range := state.symbol_range {
			hit = hit || range.point_within_range(&trigger_point, snapshot, &editor.host)
		}
		if hit {
			editor.hovered_link_state << state
			return
		}
	} else {
		editor.hide_hovered_link()
	}
	mut project := []Entity{}
	mut provider := []Entity{}
	if entity := c.api.project(c.id, &editor.entity) { project << entity }
	if entity := c.api.provider(c.id, &editor.entity) { provider << entity }
	// Remember the requested point before starting work. Repeated mouse moves
	// are deduplicated even when the server supplies no originSelectionRange.
	// hover_links.rs adapted L541-L543
	// Record the requested position so a mouse move on the same point short-circuits
	// instead of re-querying, even when the server returns no `originSelectionRange`
	// (which would otherwise leave `symbol_range` empty).
	// end hover_links.rs adapted
	state.last_trigger_point = trigger_point.clone()
	state.task.clear()
	state.task << HoverTask{
		trigger:        trigger_point
		preferred_kind: kind
		buffer:         resolved.buffer
		anchor:         resolved.anchor
		project:        project
		provider:       provider
	}
	editor.hovered_link_state << state
}

fn (mut task HoverTask) start_definitions(host &Host) {
	task.stage = .definitions
	if task.provider.len == 0 {
		task.stage = .complete
		return
	}
	c := host.core.get()
	if native := c.api.definitions(c.id, &task.provider[0], &task.buffer, task.anchor, task.preferred_kind) {
		task.native << host.adopt_task(native)
	} else {
		task.stage = .complete
	}
}

fn (mut task HoverTask) after_document_links(editor &Editor) {
	if task.trigger.kind == .inlay_hint {
		task.symbol_range = RangeInEditor{ kind: .inlay, inlay: task.trigger.inlay }
		task.links << HoverLink{ kind: .lsp_location, lsp: task.trigger.location.clone(), server_id: task.trigger.server_id }
		task.has_result = true
		task.stage = .complete
		return
	}
	// The server's exact document-link range/target wins over URL and filename
	// heuristics. An unresolved document-link range is retained for caching.
	// hover_links.rs adapted L581-L584
	// LSP-provided document link wins over heuristic URL/file
	// detection at the same position: the server tells us the
	// exact range and target, while `find_url`/`find_file` are
	// best-effort text matches.
	// end hover_links.rs adapted
	if target := task.detected_target {
		if range := task.detected_range {
			task.symbol_range = RangeInEditor{ kind: .text, text: range }
		}
		task.links << document_link_target_to_hover_link(&target, task.detected_server_id, &editor.host)
		task.start_definitions(&editor.host)
		return
	}
	if url := find_url(&task.buffer, task.anchor, &editor.host) {
		snapshot := editor.snapshot()
		if range := editor.host.map_range(&snapshot, url.range) {
			task.symbol_range = RangeInEditor{ kind: .text, text: range }
		}
		task.links << HoverLink{ kind: .url, url: url.text }
		task.start_definitions(&editor.host)
		return
	}
	if task.project.len > 0 {
		if search := find_file(&task.buffer, task.project[0].clone(), task.anchor, &editor.host) {
			task.file_work << search
			task.stage = .file
			return
		}
	}
	task.start_definitions(&editor.host)
}

fn (mut task HoverTask) poll(editor &Editor) bool {
	c := editor.host.core.get()
	// hover_links.rs adapted L548-L554
	// LSP document links take priority: the server explicitly
	// declares which ranges are clickable, so they are more
	// accurate than the heuristic-based URL/file detection.
	//
	// Resolution is deduplicated by `LspStore`; awaiting here only
	// blocks until either the cached resolved entry is returned or
	// the in-flight `Shared` task completes.
	// end hover_links.rs adapted
	if task.stage == .document_links {
		// LspStore deduplicates document-link resolution; this continuation waits
		// for the cached or shared native task before starting either heuristic.
		if task.native.len == 0 {
			if native := c.api.document_links(c.id, &editor.entity, &task.buffer, task.anchor) {
				task.native << editor.host.adopt_task(native)
			}
		}
		mut links := []DocumentLink{}
		if task.native.len > 0 {
			result := c.api.poll_document_links(c.id, task.native[0].task_id())
			if !result.ready { return false }
			task.native[0].finish()
			task.native.clear()
			links = result.links
		}
		snapshot := editor.snapshot()
		document_links := links
		for i in 0 .. document_links.len {
			link := &document_links[i]
			if range := editor.host.map_range(&snapshot, link.range) {
				task.detected_range = range
				if link.target != none { task.detected_target = link.target.clone() }
				task.detected_server_id = link.server_id
				break
			}
		}
		task.after_document_links(editor)
	}
	if task.stage == .file {
		result := task.file_work[0].poll(&editor.host)
		if !result.ready { return false }
		task.file_work.clear()
		if found := result.found {
			snapshot := editor.snapshot()
			if range := editor.host.map_range(&snapshot, found.range) {
				task.symbol_range = RangeInEditor{ kind: .text, text: range }
			}
			task.links << HoverLink{ kind: .file, file: found.target }
		}
		task.start_definitions(&editor.host)
	}
	if task.stage == .definitions {
		result := c.api.poll_definitions(c.id, task.native[0].task_id())
		if !result.ready { return false }
		task.native[0].finish()
		task.native.clear()
		if !result.failed {
			snapshots := if task.symbol_range == none { [editor.snapshot()] } else { []Snapshot{} }
			// hover_links.rs adapted L611-L613
			// Always also collect LSP definitions so that cmd-click
			// reveals every applicable target (e.g. a position that
			// carries both a document link and a definition).
			// end hover_links.rs adapted
			// Definitions are also collected when a document/URL/file link won.
			// Cmd-click must reveal every applicable target at the same position.
			// Consume the source vector in order instead of creating temporary
			// foreach owners for its Arc-bearing location records.
			owned_definitions := result.links
			mut definitions := owned_definitions
			for definitions.len > 0 {
				link := definitions.pop_left()
				if task.symbol_range == none && snapshots.len > 0 && link.origin != none {
					if range := editor.host.map_range(&snapshots[0], link.origin.range) {
						task.symbol_range = RangeInEditor{ kind: .text, text: range }
					}
				}
				task.links << HoverLink{ kind: .text, text: link }
			}
		}
		task.stage = .complete
	}
	if task.stage == .complete {
		task.has_result = task.links.len > 0
		return true
	}
	return false
}

fn (mut editor Editor) complete_hover(mut state HoveredLinkState, task HoverTask) {
	c := editor.host.core.get()
	// hover_links.rs adapted L651-L651
	// Clear any existing highlights
	// end hover_links.rs adapted
	// Replace existing highlights before publishing the new hover result.
	c.api.clear_highlights(c.id, &editor.entity)
	state.preferred_kind = task.preferred_kind
	state.symbol_range = task.symbol_range
	if state.symbol_range == none {
		// hover_links.rs adapted L662-L665
		// Even if we have no click target yet (e.g. an
		// unresolved document link), record the link's range
		// so subsequent mouse moves on the same link
		// short-circuit in `show_link_definition`.
		// end hover_links.rs adapted
		// Keep even an unresolved document-link range so movement inside it
		// reuses the same request instead of repeatedly resolving the target.
		if range := task.detected_range {
			state.symbol_range = RangeInEditor{ kind: .text, text: range }
		}
	}
	if task.has_result {
		state.links = task.links
		if state.links.len > 0 || state.symbol_range != none {
			mut highlight := RangeInEditor{}
			if range := task.symbol_range {
				highlight = range
			} else if task.trigger.kind == .text {
				snapshot := editor.snapshot()
				// hover_links.rs adapted L692-L692
				// If no symbol range returned from language server, use the surrounding word.
				// end hover_links.rs adapted
				// Use the surrounding word when an LSP origin range is absent.
				highlight = RangeInEditor{ kind: .text, text: c.api.surrounding_word(c.id, &snapshot, task.trigger.text) }
			} else {
				highlight = RangeInEditor{ kind: .inlay, inlay: task.trigger.inlay }
			}
			// hover_links.rs adapted L705-L708
			// When the server reports no `originSelectionRange`, fall back
			// to the highlighted word as the symbol range so that hovering
			// elsewhere within the same symbol reuses this result instead
			// of issuing another request.
			// end hover_links.rs adapted
			// Cache the highlighted word too, allowing another point in the same
			// symbol to reuse a result without originSelectionRange.
			if state.symbol_range == none {
				state.symbol_range = RangeInEditor{ kind: highlight.kind, text: highlight.text, inlay: highlight.inlay }
			}
			c.api.highlight(c.id, &editor.entity, highlight, 1.0)
		}
	} else if range := task.detected_range {
		c.api.highlight(c.id, &editor.entity, RangeInEditor{ kind: .text, text: range }, 1.0)
	} else {
		// hover_links.rs adapted L747-L750
		// When no links are found, we don't want to completely
		// throw away the `HoveredLinkState`, we'll want to at least
		// keep the `trigger_point` around in order to avoid sending
		// multiple requests for the same point.
		// end hover_links.rs adapted
		// Keep the last trigger point after a miss, but clear stale targets.
		state.links.clear()
	}
}

pub fn (mut editor Editor) poll_hover() {
	if editor.hovered_link_state.len == 0 { return }
	mut state := editor.hovered_link_state.pop()
	if state.task.len == 0 {
		editor.hovered_link_state << state
		return
	}
	mut task := state.task.pop()
	if task.poll(&editor) {
		editor.complete_hover(mut state, task)
	} else {
		state.task << task
	}
	editor.hovered_link_state << state
}

pub fn (mut editor Editor) scroll_hover(amount ScrollAmount) bool {
	facts := editor.facts()
	snapshot := editor.snapshot()
	trigger := TriggerPoint{ kind: .text, text: facts.selection_head }
	c := editor.host.core.get()
	popovers := c.api.popovers(c.id, &editor.entity)
	for popover in popovers {
		if popover.range.point_within_range(&trigger, &snapshot, &editor.host) {
			c.api.scroll_popover(c.id, &editor.entity, popover.id, amount)
			return true
		}
	}
	if facts.has_context_menu {
		c.api.scroll_context_menu(c.id, &editor.entity, amount)
		return true
	}
	return false
}
