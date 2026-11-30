// SPDX-License-Identifier: GPL-3.0-or-later
module hoverpopover

// The source task's suspension points are explicit owned continuations. A
// replacement drops timer/request leases, and tokens reject stale callbacks.
pub fn show_hover(mut editor Editor, anchor Anchor, ignore_timeout bool) ?u64 {
	editor.hover_state.hint_hover_task.clear()
	if editor.pending_rename { return none }
	snapshot := editor.snapshot.clone()
	if !valid_anchor(&snapshot, anchor) || editor.provider.len == 0 { return none }
	target := editor.host.acquire_target(&snapshot, anchor) or {
		editor.errors << err.msg()
		return none
	}
	editor.hover_state.hiding_delay_task.clear()
	editor.hover_state.closest_mouse_distance = none
	if !ignore_timeout {
		if same_info_hover(mut editor, &snapshot, anchor) || same_diagnostic_hover(&editor, anchor) || editor.hover_state.diagnostic_popover.len > 0 {
			// Hover from the same location is already visible.
			return none
		}
		hide_hover(mut editor)
	}
	mut debugger_project := []WeakHandle{}
	for i in 0 .. editor.project.len { debugger_project << downgrade_handle(&editor.project[i]) }
	token := next_token(mut editor)
	query := SemanticQuery{ token: token, anchor: target.position, source_anchor: anchor, editor: downgrade_handle(&editor.owner), provider: clone_handle(&editor.provider[0]), target: target, project: debugger_project }
	mut pending := PendingHover{ token: token, query: query, snapshot: snapshot, anchor: anchor, ignore_timeout: ignore_timeout, delay: editor.settings.hover_popover_delay, all_diagnostics_active: editor.all_diagnostics_active, active_group: editor.active_diagnostic_group_id, language_registry: clone_handles(&editor.language_registry) }
	// Start halfway through the delay, leaving the LSP the second half to work.
	if ignore_timeout {
		if !start_hover_requests(mut editor, mut pending) { return none }
	} else {
		request := TimerRequest{ token: token, kind: .hover_start, delay_ms: pending.delay - pending.delay / 2, editor_id: editor.owner.id }
		timer := editor.host.schedule(&request) or {
			editor.errors << err.msg()
			return none
		}
		pending.timers << timer
	}
	progress_hover(mut editor, pending)
	return token
}

fn start_hover_requests(mut editor Editor, mut pending PendingHover) bool {
	mut requests := editor.host.semantics(&pending.query) or {
		editor.errors << err.msg()
		return false
	}
	pending.started = true
	pending.hovers_completed = requests.hover.len == 0
	pending.debugger_completed = requests.debugger.len == 0
	pending.hover_request = []NativeHandle{cap: requests.hover.len}
	for requests.hover.len > 0 { pending.hover_request << requests.hover.pop() }
	pending.debugger_request = []NativeHandle{cap: requests.debugger.len}
	for requests.debugger.len > 0 { pending.debugger_request << requests.debugger.pop() }
	pending.timers.clear()
	if pending.ignore_timeout {
		pending.display_ready = true
	} else {
		request := TimerRequest{ token: pending.token, kind: .hover_display, delay_ms: pending.delay / 2, editor_id: editor.owner.id }
		timer := editor.host.schedule(&request) or {
			editor.errors << err.msg()
			return false
		}
		pending.timers << timer
	}
	return true
}

fn current_task(editor &Editor, token u64) bool {
	return editor.hover_state.info_task.len == 1 && editor.hover_state.info_task[0].token == token && weak_alive(&editor.hover_state.info_task[0].query.editor)
}

pub fn hover_timer_elapsed(mut editor Editor, token u64, kind TimerKind) bool {
	if !current_task(&editor, token) { return false }
	mut pending := editor.hover_state.info_task.pop()
	if kind == .hover_start && !pending.started {
		if !start_hover_requests(mut editor, mut pending) { return true }
	} else if kind == .hover_display && pending.started && !pending.display_ready {
		pending.timers.clear()
		pending.display_ready = true
	} else {
		editor.hover_state.info_task << pending
		return false
	}
	progress_hover(mut editor, pending)
	return true
}

pub fn complete_semantic_hover(mut editor Editor, token u64, hovers []HoverResult) bool {
	if !current_task(&editor, token) || editor.hover_state.info_task[0].hovers_completed {
		return false
	}
	mut pending := editor.hover_state.info_task.pop()
	pending.hover_request.clear()
	pending.hovers_completed = true
	pending.hovers = hovers
	progress_hover(mut editor, pending)
	return true
}

pub fn complete_debugger_hover(mut editor Editor, token u64, response []DebuggerResponse) bool {
	if !current_task(&editor, token) || editor.hover_state.info_task[0].debugger_completed {
		return false
	}
	mut pending := editor.hover_state.info_task.pop()
	pending.debugger_request.clear()
	pending.debugger_completed = true
	pending.debugger_response = response
	progress_hover(mut editor, pending)
	return true
}

pub fn complete_document_links(mut editor Editor, token u64, links []DocumentLink) bool {
	if !current_task(&editor, token) || !editor.hover_state.info_task[0].links_started || editor.hover_state.info_task[0].links_completed {
		return false
	}
	mut pending := editor.hover_state.info_task.pop()
	pending.link_request.clear()
	pending.links_completed = true
	pending.links = links
	progress_hover(mut editor, pending)
	return true
}

fn apply_local_diagnostic(mut editor Editor, pending &PendingHover) bool {
	mut best := -1
	if !pending.all_diagnostics_active {
		for i in 0 .. pending.snapshot.diagnostics.len {
			diagnostic := &pending.snapshot.diagnostics[i]
			if active := pending.active_group {
				if diagnostic.group_id == active { continue }
			}
			if diagnostic.range.start.offset <= pending.anchor.offset && pending.anchor.offset <= diagnostic.range.end.offset {
				if best < 0 || diagnostic.range.end.offset - diagnostic.range.start.offset < pending.snapshot.diagnostics[best].range.end.offset - pending.snapshot.diagnostics[best].range.start.offset {
					best = i
				}
			}
		}
	}
	if best < 0 {
		editor.hover_state.diagnostic_popover.clear()
		return true
	}
	local := pending.snapshot.diagnostics[best].clone()
	mut group := []Diagnostic{}
	for i in 0 .. pending.snapshot.diagnostics.len {
		if pending.snapshot.diagnostics[i].buffer_id == local.buffer_id && pending.snapshot.diagnostics[i].group_id == local.group_id {
			group << pending.snapshot.diagnostics[i].clone()
		}
	}
	request := DiagnosticRequest{ group: group, range: local.range, buffer_id: local.buffer_id, language_registry: clone_handles(&pending.language_registry) }
	markdown := editor.host.diagnostic(&request) or {
		editor.errors << err.msg()
		return false
	}
	subscription := editor.host.observe(&markdown) or {
		editor.errors << err.msg()
		return false
	}
	background, border := diagnostic_colors(&editor.theme, local.severity)
	editor.hover_state.diagnostic_popover = [DiagnosticPopover{ local_diagnostic: local, markdown: markdown, border_color: border, background_color: background, cells: new_popover_cells(pending.ignore_timeout), anchor: pending.anchor, subscription: [subscription] }]
	return true
}

fn progress_hover(mut editor Editor, task PendingHover) {
	mut pending := task
	if !weak_alive(&pending.query.editor) { return }
	if !pending.started || !pending.display_ready {
		editor.hover_state.info_task = [pending]
		return
	}
	if !pending.diagnostic_applied {
		if !apply_local_diagnostic(mut editor, &pending) { return }
		pending.diagnostic_applied = true
	}
	if !pending.debugger_completed {
		editor.hover_state.info_task = [pending]
		return
	}
	debugger_only := pending.debugger_response.len > 0
	if pending.published {
		if pending.hovers_completed {
			append_debugger_documentation(mut editor, &pending)
			return
		}
		editor.hover_state.info_task = [pending]
		return
	}
	if !debugger_only {
		if !pending.hovers_completed {
			editor.hover_state.info_task = [pending]
			return
		}
		if !pending.links_started {
			pending.links_started = true
			requests := editor.host.document_links(&pending.query) or {
				editor.errors << err.msg()
				[]NativeHandle{}
			}
			pending.links_completed = requests.len == 0
			pending.link_request = requests
		}
		if !pending.links_completed {
			editor.hover_state.info_task = [pending]
			return
		}
	}
	if !publish_hover(mut editor, mut pending, debugger_only) { return }
	if !debugger_only || pending.debugger_view_id == none { return }
	pending.published = true
	if pending.hovers_completed {
		append_debugger_documentation(mut editor, &pending)
		return
	}
	editor.hover_state.info_task = [pending]
}

struct Invisible {
	character rune
	range     AnchorRange
}

fn invisible_at(mut editor Editor, pending &PendingHover) ?Invisible {
	if character := character_at(&pending.snapshot.text, pending.anchor.offset) {
		invisible := editor.host.is_invisible(character) or {
			editor.errors << err.msg()
			false
		}
		if invisible {
			return Invisible{ character: character, range: AnchorRange{ start: pending.anchor, end: Anchor{ ...pending.anchor, offset: pending.anchor.offset + character.str().len } } }
		}
	}
	if character := character_before(&pending.snapshot.text, pending.anchor.offset) {
		invisible := editor.host.is_invisible(character) or {
			editor.errors << err.msg()
			false
		}
		if invisible {
			return Invisible{ character: character, range: AnchorRange{ start: Anchor{ ...pending.anchor, offset: pending.anchor.offset - character.str().len }, end: pending.anchor } }
		}
	}
	return none
}

fn publish_hover(mut editor Editor, mut pending PendingHover, debugger_only bool) bool {
	// The request used the old snapshot, but received anchor ranges are mapped
	// through the current snapshot, just as the source rereads EditorSnapshot.
	snapshot := editor.snapshot.clone()
	mut popovers := []InfoPopover{}
	mut highlights := []AnchorRange{}
	if !debugger_only {
		if invisible := invisible_at(mut editor, &pending) {
			blocks := [HoverBlock{ text: 'Unicode character U+${u32(invisible.character):02X}', kind: .plain_text }]
			parsed := parse_blocks(&editor.host, &blocks, &pending.language_registry, []string{})
			subscriptions := observe_content(mut editor, &parsed)
			popovers << InfoPopover{ symbol_range: SymbolRange{ text: invisible.range }, parsed_content: parsed, cells: new_popover_cells(pending.ignore_timeout), anchor: pending.anchor, subscriptions: subscriptions }
		}
	}
	if debugger_only {
		response := &pending.debugger_response[0]
		mut range := AnchorRange{ start: pending.anchor, end: pending.anchor }
		if original := response.range {
			if mapped := mapped_range(&editor.host, &snapshot, original) { range = mapped }
		}
		mut project := []WeakHandle{}
		for i in 0 .. pending.query.project.len {
			project << clone_weak(&pending.query.project[i])
		}
		request := DebuggerBuild{ response: response.clone(), project: project }
		views := editor.host.build_debugger(&request) or {
			editor.errors << err.msg()
			[]NativeHandle{}
		}
		if views.len > 0 {
			pending.debugger_view_id = views[0].id
			highlights << range
			subscription := editor.host.observe(&views[0]) or {
				editor.errors << err.msg()
				return false
			}
			popovers << InfoPopover{ symbol_range: SymbolRange{ text: range }, debugger_hover: views, cells: new_popover_cells(pending.ignore_timeout), anchor: pending.anchor, subscriptions: [subscription] }
		}
	} else {
		for i in 0 .. pending.hovers.len {
			hover_result := &pending.hovers[i]
			mut range := ?AnchorRange(none)
			if original := hover_result.range {
				if mapped := mapped_range(&editor.host, &snapshot, original) {
					if mapped.start.offset != mapped.end.offset { range = mapped }
				}
			}
			mut fallback := ?FallbackHoverState(none)
			actual_range := range or {
				fallback_range := fallback_hover_range(&snapshot, pending.anchor)
				fallback = new_fallback_hover_state(&snapshot, fallback_range)
				fallback_range
			}
			parsed := parse_blocks(&editor.host, &hover_result.contents, &pending.language_registry, hover_result.language.clone())
			if parsed.len == 0 { continue }
			highlights << actual_range
			subscriptions := observe_content(mut editor, &parsed)
			popovers << InfoPopover{ symbol_range: SymbolRange{ text: actual_range }, parsed_content: parsed, fallback_state: fallback, cells: new_popover_cells(pending.ignore_timeout), anchor: pending.anchor, subscriptions: subscriptions }
		}
		for i in 0 .. pending.links.len {
			link := &pending.links[i]
			original := link.range or { continue }
			range := mapped_range(&editor.host, &snapshot, original) or { continue }
			if link.tooltip.len == 0 { continue }
			blocks := [HoverBlock{ text: link.tooltip[0].clone(), kind: .markdown }]
			parsed := parse_blocks(&editor.host, &blocks, &pending.language_registry, []string{})
			subscriptions := observe_content(mut editor, &parsed)
			popovers << InfoPopover{ symbol_range: SymbolRange{ text: range }, parsed_content: parsed, cells: new_popover_cells(pending.ignore_timeout), anchor: pending.anchor, subscriptions: subscriptions }
		}
	}
	editor.highlights = highlights
	if editor.highlights.len == 0 {
		emit(mut editor, Effect{ kind: .clear_highlights })
	} else {
		emit(mut editor, Effect{ kind: .highlight, ranges: editor.highlights.clone() })
	}
	if debugger_only { editor.hover_state.diagnostic_popover.clear() }
	editor.hover_state.stable_origin = none
	editor.hover_state.info_popovers = popovers
	notify_editor(mut editor)
	refresh_editor(mut editor)
	return true
}

fn append_debugger_documentation(mut editor Editor, pending &PendingHover) {
	view_id := pending.debugger_view_id or { return }
	mut language := []string{}
	mut blocks := []HoverBlock{}
	for i in 0 .. pending.hovers.len {
		if language.len == 0 && pending.hovers[i].language.len > 0 {
			language = pending.hovers[i].language.clone()
		}
		for j in 0 .. pending.hovers[i].contents.len {
			blocks << pending.hovers[i].contents[j].clone()
		}
	}
	parsed := parse_blocks(&editor.host, &blocks, &pending.language_registry, language)
	if parsed.len == 0 { return }
	for i in 0 .. editor.hover_state.info_popovers.len {
		if editor.hover_state.info_popovers[i].debugger_hover.len == 0 || editor.hover_state.info_popovers[i].debugger_hover[0].id != view_id {
			continue
		}
		// The debugger may have disappeared while LSP documentation was pending.
		// Only the still-matching view receives the extra Markdown popover.
		range := editor.hover_state.info_popovers[i].symbol_range
		anchor := editor.hover_state.info_popovers[i].anchor
		cells := documentation_cells(&editor.hover_state.info_popovers[i].cells)
		subscription := editor.host.observe(&parsed[0]) or {
			editor.errors << err.msg()
			return
		}
		editor.hover_state.info_popovers << InfoPopover{ symbol_range: range, parsed_content: parsed, cells: cells, anchor: anchor, subscriptions: [subscription] }
		notify_editor(mut editor)
		refresh_editor(mut editor)
		return
	}
}
