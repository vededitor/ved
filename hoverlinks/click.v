// SPDX-License-Identifier: GPL-3.0-or-later
module hoverlinks

fn keep_non_definition_links(links &[]HoverLink, allow_lsp bool) []HoverLink {
	mut retained := []HoverLink{}
	for link in links {
		if link.kind in [.url, .file] || (allow_lsp && link.kind == .lsp_location) {
			retained << link.clone()
		}
	}
	return retained
}

fn exclude_current_targets(links &[]HoverLink, buffer &Entity, anchor Anchor, host &Host) []HoverLink {
	mut retained := []HoverLink{}
	for link in links {
		if link.kind == .text {
			if link.text != none {
				if !exclude_link_to_position(buffer, anchor, link.text, host) { continue }
			}
		} else if link.kind == .file && link.file.resolved_path.kind == .project_path {
			// A file link back to the current buffer is not navigation. Treating it
			// as success would suppress the go-to-definition reference fallback.
			// hover_links.rs adapted L277-L280
			// A file link resolving to the buffer we are already in is not a navigation:
			// opening it returns `Navigated::Yes`, which suppresses the go-to-definition
			// fallback, so the click appears to do nothing. Same rule as
			// `exclude_link_to_position` above, one level coarser — file rather than position.
			// end hover_links.rs adapted
			snapshot := host.buffer_snapshot(buffer)
			if current := snapshot.project_path {
				if current == link.file.resolved_path.project_path { continue }
			}
		}
		retained << link.clone()
	}
	return retained
}

pub fn (mut editor Editor) handle_click_hovered_link(point PointForPosition, modifiers Modifiers, mut executor ForegroundExecutor) {
	kind := if modifiers.shift {
		GotoDefinitionKind.type_definition
	} else {
		GotoDefinitionKind.symbol
	}
	c := editor.host.core.get()
	split := c.api.alt_pressed(c.id, modifiers)
	snapshot := editor.snapshot()
	position := c.api.display_anchor(c.id, &snapshot, point.next_valid)
	origin := c.api.navigation_entry(c.id, &editor.entity, position)
	mut links := []HoverLink{}
	mut refresh := true
	if editor.hovered_link_state.len > 0 {
		cached := editor.hovered_link_state.pop()
		refresh = cached.links.len == 0 || (cached.last_trigger_point.kind == .text
			&& (cached.preferred_kind != kind || cached.task.len > 0))
		links = cached.links
	}
	editor.hide_hovered_link()
	facts := editor.facts()
	if refresh || !facts.lsp_data_enabled {
		links = keep_non_definition_links(&links, facts.lsp_data_enabled)
	}
	if refresh && point.valid {
		c.api.select_begin(c.id, &editor.entity, point.next_valid, false, 1)
	}
	c.api.select_end(c.id, &editor.entity)
	current := editor.snapshot()
	resolved := c.api.resolve_anchor(c.id, &current, position) or { return }
	links = exclude_current_targets(&links, &resolved.buffer, resolved.anchor, &editor.host)
	if refresh && facts.lsp_data_enabled && point.valid {
		if provider := c.api.provider(c.id, &editor.entity) {
			if native := c.api.definitions(c.id, &provider, &resolved.buffer, resolved.anchor, kind) {
				mut workspace := []WeakEntity{}
				if entity := c.api.workspace(c.id, &editor.entity) {
					workspace << entity.downgrade()
				}
				executor.click_tasks << ClickTask{
					editor:    editor.entity.downgrade()
					task:      editor.host.adopt_task(native)
					buffer:    resolved.buffer
					anchor:    resolved.anchor
					position:  position
					workspace: workspace
					kind:      kind
					origin:    origin
					split:     split
					links:     links
				}
				return
			}
		}
	}
	editor.reveal_clicked_links(kind, links, position, origin, split, mut executor)
}

fn (editor &Editor) workspace_matches(expected &[]WeakEntity) bool {
	c := editor.host.core.get()
	if workspace := c.api.workspace(c.id, &editor.entity) {
		return expected.len == 1 && expected[0].id == workspace.id()
	}
	return expected.len == 0
}

fn live_editor_index(editors &[]Editor, weak &WeakEntity) ?int {
	mut target := weak.upgrade() or { return none }
	defer { target.drop() }
	for i in 0 .. editors.len {
		if (*editors)[i].entity_id() == weak.id { return i }
	}
	return none
}

pub fn (mut executor ForegroundExecutor) poll_clicks(mut editors []Editor) {
	mut waiting := []ClickTask{}
	c := executor.host.core.get()
	for executor.click_tasks.len > 0 {
		mut task := executor.click_tasks.pop_left()
		result := c.api.poll_definitions(c.id, task.task.task_id())
		if !result.ready {
			waiting << task
			continue
		}
		task.task.finish()
		index := live_editor_index(&editors, &task.editor) or { continue }
		snapshot := editors[index].snapshot()
		if !editors[index].workspace_matches(&task.workspace) || !c.api.can_resolve(c.id, &snapshot, task.position) {
			continue
		}
		if editors[index].facts().lsp_data_enabled {
			if !result.failed {
				// Rust consumes the returned definitions. Move each location once;
				// an owning foreach binding would insert an extra Arc clone in V.
				owned_definitions := result.links
				mut definitions := owned_definitions
				for definitions.len > 0 {
					link := definitions.pop_left()
					if exclude_link_to_position(&task.buffer, task.anchor, &link, &executor.host) {
						task.links << HoverLink{ kind: .text, text: link }
					}
				}
			}
		} else {
			task.links = keep_non_definition_links(&task.links, false)
		}
		links := task.links
		editors[index].reveal_clicked_links(task.kind, links, task.position, task.origin, task.split, mut executor)
	}
	executor.click_tasks = waiting
}

pub fn (mut editor Editor) open_definition_locations(action &OpenDefinitionLocations, mut executor ForegroundExecutor) {
	data := action.data.get()
	c := editor.host.core.get()
	if data.editor.id != editor.entity.id() {
		c.api.propagate(c.id, &editor.entity)
		return
	}
	// A weak target does not resurrect an editor after its last owner is gone.
	mut target_editor := data.editor.upgrade() or { return }
	defer { target_editor.drop() }
	if !editor.facts().lsp_data_enabled { return }
	snapshot := editor.snapshot()
	if !c.api.can_resolve(c.id, &snapshot, data.position) { return }
	mut links := []HoverLink{}
	// The action retains its locations, so borrow each one and make exactly
	// the explicit shared-owner clone requested by Rust's iter().cloned().
	for i in 0 .. data.locations.len {
		target := &data.locations[i]
		links << HoverLink{ kind: .text, text: LocationLink{ target: target.clone() } }
	}
	mut origin := ?NavigationEntry(none)
	if entry := data.origin { origin = entry.clone() }
	editor.open_clicked_links(data.kind, links, origin, false, mut executor)
}

pub fn (mut editor Editor) reveal_clicked_links(kind GotoDefinitionKind, links []HoverLink, position Anchor, origin ?NavigationEntry, split bool, mut executor ForegroundExecutor) {
	facts := editor.facts()
	c := editor.host.core.get()
	mut all_text := true
	for i in 0 .. links.len {
		if links[i].kind != .text {
			all_text = false
			break
		}
	}
	mut has_workspace := false
	if _ := c.api.workspace(c.id, &editor.entity) { has_workspace = true }
	if !split && facts.lsp_data_enabled && has_workspace && facts.results_in_picker && all_text {
		mut locations := []Location{}
		for i in 0 .. links.len {
			link := &links[i]
			if link.text != none { locations << link.text.target.clone() }
		}
		// Transfer target ownership to the picker and release the source links,
		// including origin locations, before scheduling the deferred action.
		mut consumed_links := links
		consumed_links.clear()
		action := new_definition_action(DefinitionLocations{
			editor:    editor.entity.downgrade()
			position:  position
			kind:      kind
			locations: locations
			origin:    origin
		})
		focus := c.api.focus_handle(c.id, &editor.entity)
		executor.deferred_actions << DeferredAction{ action: action, focus: focus }
	} else {
		editor.open_clicked_links(kind, links, origin, split, mut executor)
	}
}

// Run on the native window's deferred-action turn. Retaining the Arc action
// preserves PartialEq pointer identity through dispatch and fallback handling.
pub fn (mut executor ForegroundExecutor) dispatch_deferred_actions(mut editors []Editor) {
	c := executor.host.core.get()
	for executor.deferred_actions.len > 0 {
		work := executor.deferred_actions.pop_left()
		if c.api.action_available(c.id, &work.focus, &work.action) {
			c.api.dispatch_action(c.id, &work.focus, work.action)
		} else {
			index := live_editor_index(&editors, &work.action.data.get().editor) or { continue }
			editors[index].open_definition_locations(&work.action, mut executor)
		}
	}
}

pub fn (mut editor Editor) open_clicked_links(kind GotoDefinitionKind, links []HoverLink, origin ?NavigationEntry, split bool, mut executor ForegroundExecutor) {
	c := editor.host.core.get()
	native := c.api.navigate(c.id, &editor.entity, kind, links, origin, split)
	executor.navigation_tasks << NavigationTask{ editor: editor.entity.downgrade(), task: editor.host.adopt_task(native) }
}

pub fn (mut executor ForegroundExecutor) poll_navigation(editors &[]Editor) {
	mut waiting := []NavigationTask{}
	c := executor.host.core.get()
	for executor.navigation_tasks.len > 0 {
		mut work := executor.navigation_tasks.pop_left()
		result := c.api.poll_navigation(c.id, work.task.task_id())
		if !result.ready {
			waiting << work
			continue
		}
		work.task.finish()
		if result.navigated && !result.failed { continue }
		index := live_editor_index(editors, &work.editor) or { continue }
		(*editors)[index].dispatch_reference_fallback()
	}
	executor.navigation_tasks = waiting
}

pub fn (mut executor ForegroundExecutor) poll_tasks(mut editors []Editor) {
	for mut editor in editors { editor.poll_hover() }
	executor.poll_clicks(mut editors)
	executor.dispatch_deferred_actions(mut editors)
	executor.poll_navigation(&editors)
}

pub fn (executor &ForegroundExecutor) pending_count() int {
	return executor.click_tasks.len + executor.navigation_tasks.len + executor.deferred_actions.len
}

fn (editor &Editor) dispatch_reference_fallback() {
	facts := editor.facts()
	if facts.lsp_data_enabled && facts.fallback_find_all_references {
		c := editor.host.core.get()
		c.api.find_references(c.id, &editor.entity)
	}
}
