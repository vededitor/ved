// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

pub const editor_actions = [Action.edit_binding, .create_binding, .open_create_keybinding_modal,
	.delete_binding, .copy_action, .copy_context, .toggle_conflict_filter, .toggle_no_action_bindings,
	.toggle_keystroke_search, .toggle_exact_keystroke_matching, .show_matching_keybinds, .select_next,
	.select_previous, .select_first, .select_last, .focus_search]

pub fn new_event_channel() KeymapEventChannel { return KeymapEventChannel{} }

pub fn init(mut channel KeymapEventChannel, host &Host) ! {
	channel.installed = true
	registration := Effect{ kind: .register_actions, text: 'OpenKeymap; observe Workspace::ChangeKeybinding', actions: editor_actions.clone() }
	host.apply_effect(&registration)!
	serializable := Effect{ kind: .register_item, text: 'KeymapEditor' }
	host.apply_effect(&serializable)!
}

pub fn trigger_keymap_changed(channel &KeymapEventChannel, host &Host) ! {
	// The global is optional in test applications. Updating it triggers all editor observers.
	if !channel.installed { return }
	changed := Effect{ kind: .global_changed }
	host.apply_effect(&changed)!
}

pub fn open_keymap_editor(mut workspace WorkspaceState, filter ?string, now_ms i64, host &Host) !int {
	mut index := 0
	if workspace.editors.len > 0 {
		index = 0
		active := Effect{ kind: .activate_item, target: workspace.editors[index].identity.id, value: true }
		host.apply_effect(&active)!
	} else {
		editor := new_keymap_editor(downgrade_handle(&workspace.identity), host)!
		added := Effect{ kind: .add_item, target: editor.identity.id, value: true, owners: [clone_handle(&editor.identity)] }
		host.apply_effect(&added)!
		workspace.editors << editor
	}
	workspace.active_index = index
	if query := filter {
		clear_action_query(mut workspace.editors[index])
		workspace.editors[index].action_query = query.clone()
		emit_editor(mut workspace.editors[index], Effect{ kind: .configure_editor, target: workspace.editors[index].filter_input.id, text: query.clone(), detail: 'insert' })
		on_query_changed(mut workspace.editors[index])!
		if !has_binding_for(&workspace.editors[index], &query) {
			open_binding_modal_after_loading(mut workspace.editors[index], now_ms)!
		}
	}
	return index
}

pub fn new_keymap_editor(workspace WeakHandle, host &Host) !KeymapEditor {
	resources := host.editor_resources()!
	registry := host.action_registry()
	mut editor := KeymapEditor{
		identity:        clone_handle(&resources.identity)
		workspace:       workspace
		host:            *host
		names:           new_name_cache(&registry.actions)
		actions:         registry.actions.clone()
		no_action_name:  registry.no_action_name.clone()
		resources:       [clone_handle(&resources.subscription)]
		focus:           clone_handle(&resources.focus)
		filter_input:    clone_handle(&resources.filter)
		keystroke_input: clone_handle(&resources.keystrokes)
		table:           clone_handle(&resources.table)
		widths:          clone_handle(&resources.columns)
	}
	emit_editor(mut editor, Effect{ kind: .configure_editor, target: editor.filter_input.id, text: 'Filter action names…', detail: 'single-line; subscribe BufferEdited' })
	emit_editor(mut editor, Effect{ kind: .configure_editor, target: editor.keystroke_input.id, detail: 'keystroke-input; search=true; subscribe changes' })
	emit_editor(mut editor, Effect{ kind: .configure_editor, target: editor.table.id, detail: 'settings scrollbar' })
	emit_editor(mut editor, Effect{ kind: .configure_editor, target: editor.widths.id, detail: '6 columns; widths=36px,25%,20%,14%,45%,8%; first fixed; remaining resizable' })
	start_editor_request(mut editor, Request{ kind: .setup_temp_directory, target: downgrade_handle(&editor.identity), workspace: clone_weak(&editor.workspace) })!
	on_keymap_changed(mut editor)!
	return editor
}

pub fn editor_focus_handle(editor &KeymapEditor) NativeHandle {
	return if editor.selected_index != none {
		clone_handle(&editor.focus)
	} else {
		clone_handle(&editor.filter_input)
	}
}

fn emit_editor(mut editor KeymapEditor, effect Effect) {
	mut value := effect
	editor.host.apply_effect(&value) or {
		editor.effects << value
		return
	}
	value.dispatched = true
	editor.effects << value
}

fn notify_editor(mut editor KeymapEditor) {
	emit_editor(mut editor, Effect{ kind: .notify, target: editor.identity.id })
}

fn start_editor_request(mut editor KeymapEditor, request Request) !u64 {
	editor.next_token++
	mut value := request
	value.token = editor.next_token
	value.leases << editor.host.start_request(&value)!
	editor.requests << value
	return editor.next_token
}

fn take_editor_request(mut editor KeymapEditor, token u64, kind RequestKind) RequestSelection {
	for i in 0 .. editor.requests.len {
		if editor.requests[i].token == token && editor.requests[i].kind == kind {
			value := editor.requests[i].clone()
			editor.requests.delete(i)
			return RequestSelection{ values: [value] }
		}
	}
	return RequestSelection{}
}

pub fn pending_requests(editor &KeymapEditor) RequestBatch {
	return RequestBatch{ values: editor.requests.clone() }
}

pub fn take_effects(mut editor KeymapEditor) EffectBatch {
	result := editor.effects.clone()
	editor.effects.clear()
	return EffectBatch{ values: result }
}

pub fn complete_temp_directory(mut editor KeymapEditor, token u64, backing BackingResources) bool {
	taken := take_editor_request(mut editor, token, .setup_temp_directory)
	if taken.values.len == 0 || !weak_alive(&taken.values[0].target) { return false }
	editor.temp_dirs = [clone_handle(&backing.directory)]
	editor.temp_worktrees = [clone_handle(&backing.worktree)]
	editor.temp_path = backing.path.clone()
	return true
}

pub fn fail_editor_request(mut editor KeymapEditor, token u64, message string) bool {
	for i in 0 .. editor.requests.len {
		if editor.requests[i].token == token {
			editor.requests.delete(i)
			emit_editor(mut editor, Effect{ kind: .log_error, text: message })
			return true
		}
	}
	return false
}

pub fn current_action_query(editor &KeymapEditor) string { return editor.action_query.clone() }

pub fn current_keystroke_query(editor &KeymapEditor) []Keystroke {
	return if editor.search_mode.keystroke { editor.keystroke_query.clone() } else { []Keystroke{} }
}

pub fn clear_action_query(mut editor KeymapEditor) {
	editor.action_query = ''
	emit_editor(mut editor, Effect{ kind: .clear_input, target: editor.filter_input.id })
}

pub fn filter_buffer_edited(mut editor KeymapEditor, query string) ! {
	editor.action_query = query
	on_query_changed(mut editor)!
}

pub fn keystroke_input_changed(mut editor KeymapEditor, keys []Keystroke) ! {
	editor.keystroke_query = keys
	if editor.search_mode.keystroke { on_query_changed(mut editor)! }
}

pub fn on_query_changed(mut editor KeymapEditor) ! {
	// Replacing the owned task cancels the previous one-second telemetry debounce.
	for i := editor.requests.len - 1; i >= 0; i-- {
		if editor.requests[i].kind == .telemetry_timer { editor.requests.delete(i) }
	}
	action := current_action_query(&editor)
	keys := current_keystroke_query(&editor)
	start_editor_request(mut editor, Request{ kind: .telemetry_timer, detached: false, target: downgrade_handle(&editor.identity), workspace: clone_weak(&editor.workspace), delay_ms: 1000, action_query: action.clone(), keystroke_query: keys.clone(), exact: exact_match(editor.search_mode) })!
	update_matches(mut editor, action, keys, false, true)!
}

pub fn complete_search_telemetry(mut editor KeymapEditor, token u64) bool {
	taken := take_editor_request(mut editor, token, .telemetry_timer)
	if taken.values.len == 0 { return false }
	request := &taken.values[0]
	emit_editor(mut editor, Effect{ kind: .telemetry, text: 'Keystroke Search Completed', detail: request.action_query + '\n' + editor.host.keystroke_text(&request.keystroke_query), value: request.exact })
	return true
}

pub fn update_matches(mut editor KeymapEditor, action_query string, keys []Keystroke, restore bool, scroll bool) !u64 {
	normalized := editor.host.normalize_query(&action_query)
	return start_editor_request(mut editor, Request{ kind: .fuzzy_match, target: downgrade_handle(&editor.identity), workspace: clone_weak(&editor.workspace), action_query: normalized, keystroke_query: keys, candidates: editor.candidates.clone(), restore_selection: restore, scroll_after: scroll })
}

fn partial_sequence_matches(query &[]Keystroke, keys &[]Keystroke) bool {
	if query.len > keys.len { return false }
	for offset in 0 .. keys.len {
		mut cursor := 0
		for i in offset .. keys.len {
			if cursor == query.len { break }
			q := query[cursor].clone()
			k := keys[i].clone()
			if keystroke_matches_partially(&q, &k) { cursor++ }
		}
		if cursor == query.len { return true }
	}
	return false
}

pub fn complete_matches(mut editor KeymapEditor, token u64, results MatchBatch) bool {
	taken := take_editor_request(mut editor, token, .fuzzy_match)
	if taken.values.len == 0 || !weak_alive(&taken.values[0].target) { return false }
	request := &taken.values[0]
	mut accepted := []StringMatch{}
	for item in results.values {
		if item.candidate_id < 0 || item.candidate_id >= editor.keybindings.len { continue }
		binding := &editor.keybindings[item.candidate_id]
		if !allows(editor.source_filters, keybind_source(binding)) { continue }
		if editor.filter_state == .conflicts && !has_user_conflict(&editor.conflicts, item.candidate_id) {
			continue
		}
		if editor.search_mode.keystroke {
			if !binding.mapped { continue }
			keys := &binding.info.binding.keystrokes
			if editor.search_mode.exact {
				if !keystrokes_match_exactly(&request.keystroke_query, keys) { continue }
			} else if !partial_sequence_matches(&request.keystroke_query, keys) {
				continue
			}
		}
		if !editor.show_no_action_bindings && is_no_action(binding) { continue }
		accepted << item.clone()
	}
	if request.action_query.len == 0 {
		// The comparator borrows editor state without an escaping callback capture.
		for i in 1 .. accepted.len {
			mut j := i
			for j > 0 && binding_cmp(&editor.keybindings[accepted[j].candidate_id], &editor.keybindings[accepted[j - 1].candidate_id]) < 0 {
				a := accepted[j].clone()
				b := accepted[j - 1].clone()
				accepted[j] = b
				accepted[j - 1] = a
				j--
			}
		}
	}
	editor.selected_index = none
	editor.matches = accepted
	notify_editor(mut editor)
	if request.restore_selection { restore_previous_edit(mut editor) }
	if request.scroll_after { scroll_to_item(mut editor, 0, .top) }
	return true
}

pub fn execute_match_request(mut editor KeymapEditor, token u64) !bool {
	for request in editor.requests {
		if request.token == token && request.kind == .fuzzy_match {
			result := editor.host.fuzzy_match(&request.candidates, &request.action_query)!
			return complete_matches(mut editor, token, MatchBatch{ values: result })
		}
	}
	return false
}

pub fn on_keymap_changed(mut editor KeymapEditor) !u64 {
	return start_editor_request(mut editor, Request{ kind: .load_catalog, target: downgrade_handle(&editor.identity), workspace: clone_weak(&editor.workspace) })
}

pub fn complete_catalog(mut editor KeymapEditor, token u64, catalog Catalog) !bool {
	taken := take_editor_request(mut editor, token, .load_catalog)
	if taken.values.len == 0 || !weak_alive(&taken.values[0].target) { return false }
	processed := process_bindings(&catalog, &editor.names, &editor.host)!
	editor.keybindings = processed.bindings.clone()
	editor.candidates = processed.candidates.clone()
	editor.actions_with_schemas = processed.schemas.clone()
	editor.actions = catalog.actions.clone()
	editor.no_action_name = catalog.no_action_name.clone()
	editor.conflicts = new_conflict_state(&editor.keybindings, &editor.host)
	editor.matches.clear()
	for i, candidate in editor.candidates {
		editor.matches << StringMatch{ candidate_id: i, text: candidate.text.clone() }
	}
	update_matches(mut editor, current_action_query(&editor), current_keystroke_query(&editor), true, false)!
	return true
}

fn restore_previous_edit(mut editor KeymapEditor) {
	if editor.previous_edits.len == 0 { return }
	previous := editor.previous_edits[0].clone()
	editor.previous_edits.clear()
	if previous.kind == .scroll {
		set_scroll_offset(mut editor, previous.fallback)
		return
	}
	for index, item in editor.matches {
		binding := &editor.keybindings[item.candidate_id]
		if binding.mapped && information_mapping(&binding.info) == previous.mapping && binding.action_info.name == previous.action_name {
			select_index(mut editor, index, .top)
			notify_editor(mut editor)
			return
		}
	}
	set_scroll_offset(mut editor, previous.fallback)
	notify_editor(mut editor)
}

pub fn get_conflict(editor &KeymapEditor, row int) ?ConflictOrigin {
	if row < 0 || row >= editor.matches.len { return none }
	return conflict_for_idx(&editor.conflicts, editor.matches[row].candidate_id)
}

pub fn key_context() []string { return ['KeymapEditor', 'menu'] }

pub fn scroll_to_item(mut editor KeymapEditor, index int, strategy ScrollStrategy) {
	emit_editor(mut editor, Effect{ kind: .scroll, target: editor.table.id, index: int_min(int_max(index, 0), int_max(editor.matches.len - 1, 0)), strategy: strategy })
}

fn set_scroll_offset(mut editor KeymapEditor, point Point) {
	editor.scroll_offset = point
	emit_editor(mut editor, Effect{ kind: .set_scroll_offset, target: editor.table.id, point: point })
}

pub fn focus_search(mut editor KeymapEditor, already_focused bool) {
	emit_editor(mut editor, Effect{ kind: if already_focused { .select_all } else { .focus }, target: editor.filter_input.id })
	editor.selected_index = none
}

pub fn selected_keybind_index(editor &KeymapEditor) ?int {
	i := editor.selected_index or { return none }
	if i < 0 || i >= editor.matches.len { return none }
	return editor.matches[i].candidate_id
}

pub fn selected_keybind_and_index(editor &KeymapEditor) BindingSelection {
	i := selected_keybind_index(editor) or { return BindingSelection{} }
	if i >= editor.keybindings.len { return BindingSelection{} }
	return BindingSelection{ present: true, index: i, value: editor.keybindings[i].clone() }
}

pub fn selected_binding(editor &KeymapEditor) BindingSelection {
	return selected_keybind_and_index(editor)
}

pub fn select_index(mut editor KeymapEditor, index int, scroll ?ScrollStrategy) {
	if (editor.selected_index or { -1 }) == index { return }
	editor.selected_index = index
	if strategy := scroll { scroll_to_item(mut editor, index, strategy) }
	emit_editor(mut editor, Effect{ kind: .focus, target: editor.focus.id })
	notify_editor(mut editor)
}

pub fn select_next(mut editor KeymapEditor) {
	editor.show_hover_menus = false
	if i := editor.selected_index {
		if i + 1 >= editor.matches.len {
			select_last(mut editor)
		} else {
			select_index(mut editor, i + 1, .center)
		}
	} else {
		select_first(mut editor)
	}
}

pub fn select_previous(mut editor KeymapEditor) {
	editor.show_hover_menus = false
	if i := editor.selected_index {
		if i == 0 { return }
		if i - 1 >= editor.matches.len {
			select_last(mut editor)
		} else {
			select_index(mut editor, i - 1, .center)
		}
	} else {
		select_last(mut editor)
	}
}

pub fn select_first(mut editor KeymapEditor) {
	editor.show_hover_menus = false
	if editor.matches.len > 0 { select_index(mut editor, 0, .center) }
}

pub fn select_last(mut editor KeymapEditor) {
	editor.show_hover_menus = false
	if editor.matches.len > 0 { select_index(mut editor, editor.matches.len - 1, .center) }
}

pub fn open_binding_modal_after_loading(mut editor KeymapEditor, now_ms i64) ! {
	editor.observers << Observer{ started_ms: now_ms, lease: editor.host.allocate(.subscription)! }
}

pub fn observe_editor_updated(mut editor KeymapEditor, now_ms i64) bool {
	mut create := false
	for i := editor.observers.len - 1; i >= 0; i-- {
		if (now_ms - editor.observers[i].started_ms) / 1000 > 10 {
			editor.observers.delete(i)
			continue
		}
		if editor.matches.len > 0 {
			editor.selected_index = 0
			editor.observers.delete(i)
			create = true
		}
	}
	if create {
		emit_editor(mut editor, Effect{ kind: .dispatch_action, actions: [Action.create_binding] })
	}
	return create
}

pub fn has_binding_for(editor &KeymapEditor, name &string) bool {
	for binding in editor.keybindings {
		if binding.mapped && binding.action_info.name == *name { return true }
	}
	return false
}

pub fn toggle_conflict_filter(mut editor KeymapEditor) ! {
	set_filter_state(mut editor, filter_state_invert(editor.filter_state))!
}

pub fn toggle_no_action_bindings(mut editor KeymapEditor) ! {
	editor.show_no_action_bindings = !editor.show_no_action_bindings
	on_query_changed(mut editor)!
}

pub fn toggle_user_bindings_filter(mut editor KeymapEditor) ! {
	editor.source_filters.user = !editor.source_filters.user
	on_query_changed(mut editor)!
}

pub fn toggle_zed_defaults_filter(mut editor KeymapEditor) ! {
	editor.source_filters.zed_defaults = !editor.source_filters.zed_defaults
	on_query_changed(mut editor)!
}

pub fn toggle_vim_defaults_filter(mut editor KeymapEditor) ! {
	editor.source_filters.vim_defaults = !editor.source_filters.vim_defaults
	on_query_changed(mut editor)!
}

pub fn set_filter_state(mut editor KeymapEditor, state FilterState) ! {
	if editor.filter_state != state {
		editor.filter_state = state
		on_query_changed(mut editor)!
	}
}

pub fn toggle_keystroke_search(mut editor KeymapEditor) ! {
	editor.search_mode = search_mode_invert(editor.search_mode)
	on_query_changed(mut editor)!
	if editor.search_mode.keystroke {
		emit_editor(mut editor, Effect{ kind: .start_recording, target: editor.keystroke_input.id })
		return
	}
	emit_editor(mut editor, Effect{ kind: .stop_recording, target: editor.keystroke_input.id })
	editor.keystroke_query.clear()
	emit_editor(mut editor, Effect{ kind: .clear_keystrokes, target: editor.keystroke_input.id })
	emit_editor(mut editor, Effect{ kind: .focus, target: editor.filter_input.id })
}

pub fn toggle_exact_keystroke_matching(mut editor KeymapEditor) ! {
	if !editor.search_mode.keystroke { return }
	editor.search_mode = SearchMode{ keystroke: true, exact: !editor.search_mode.exact }
	on_query_changed(mut editor)!
}

pub fn show_matching_keystrokes(mut editor KeymapEditor) ! {
	selected := selected_binding(&editor)
	if !selected.present { return }
	editor.filter_state = .all
	editor.search_mode = SearchMode{ keystroke: true, exact: true }
	editor.keystroke_query = keystrokes(&selected.value)
	emit_editor(mut editor, Effect{ kind: .set_keystrokes, target: editor.keystroke_input.id, keystrokes: editor.keystroke_query.clone() })
	on_query_changed(mut editor)!
}

pub fn copy_context_to_clipboard(mut editor KeymapEditor) {
	selected := selected_binding(&editor)
	if !selected.present || !selected.value.mapped || !selected.value.info.context.local_context {
		return
	}
	text := selected.value.info.context.text.clone()
	emit_editor(mut editor, Effect{ kind: .telemetry, text: 'Keybinding Context Copied', detail: text.clone() })
	emit_editor(mut editor, Effect{ kind: .clipboard, text: text })
}

pub fn copy_action_to_clipboard(mut editor KeymapEditor) {
	selected := selected_binding(&editor)
	if !selected.present { return }
	text := selected.value.action_info.name.clone()
	emit_editor(mut editor, Effect{ kind: .telemetry, text: 'Keybinding Action Copied', detail: text.clone() })
	emit_editor(mut editor, Effect{ kind: .clipboard, text: text })
}

pub fn delete_binding(mut editor KeymapEditor) !bool {
	selected := selected_binding(&editor)
	if !selected.present || is_unbound_by_unbind(&selected.value) { return false }
	if !weak_alive(&editor.workspace) { return false }
	context := editor.host.mutation_context(&editor.workspace)!
	editor.previous_edits = [PreviousEdit{ kind: .scroll, fallback: editor.scroll_offset }]
	start_editor_request(mut editor, Request{
		kind:      .remove_binding
		target:    downgrade_handle(&editor.identity)
		workspace: clone_weak(&editor.workspace)
		binding:   selected.value.clone()
		owners:    [
			clone_handle(&context.filesystem),
			clone_handle(&context.keyboard_mapper),
		]
		aliases:   context.deprecated_aliases.clone()
		platform:  context.platform.clone()
	})!
	return true
}

pub fn detach_editor_mutations(mut editor KeymapEditor) RequestBatch {
	mut requests := []Request{}
	for i := editor.requests.len - 1; i >= 0; i-- {
		if editor.requests[i].kind == .remove_binding {
			requests << editor.requests[i].clone()
			editor.requests.delete(i)
		}
	}
	requests.reverse_in_place()
	return RequestBatch{ values: requests }
}

pub fn complete_remove_binding(completion MutationCompletion, host &Host) !bool {
	if completion.kind != .remove_binding { return false }
	if !completion.succeeded && weak_alive(&completion.workspace) {
		effect := Effect{ kind: .status_toast, text: completion.message.clone(), detail: 'error notification', weak_owners: [clone_weak(&completion.workspace)] }
		host.apply_effect(&effect)!
	}
	return completion.succeeded
}

pub fn tab_content_text() string { return 'Keymap Editor' }

pub fn dispatch_action(mut editor KeymapEditor, action Action, filter_focused bool) !ModalSelection {
	match action {
		.edit_binding { return edit_binding(mut editor) }
		.create_binding { return create_binding(mut editor) }
		.open_create_keybinding_modal { return open_create_keybinding_modal(mut editor) }
		.delete_binding { delete_binding(mut editor)! }
		.copy_action { copy_action_to_clipboard(mut editor) }
		.copy_context { copy_context_to_clipboard(mut editor) }
		.toggle_conflict_filter { toggle_conflict_filter(mut editor)! }
		.toggle_no_action_bindings { toggle_no_action_bindings(mut editor)! }
		.toggle_keystroke_search { toggle_keystroke_search(mut editor)! }
		.toggle_exact_keystroke_matching { toggle_exact_keystroke_matching(mut editor)! }
		.show_matching_keybinds { show_matching_keystrokes(mut editor)! }
		.toggle_user { toggle_user_bindings_filter(mut editor)! }
		.toggle_defaults { toggle_zed_defaults_filter(mut editor)! }
		.toggle_vim { toggle_vim_defaults_filter(mut editor)! }
		.select_next { select_next(mut editor) }
		.select_previous { select_previous(mut editor) }
		.select_first { select_first(mut editor) }
		.select_last { select_last(mut editor) }
		.focus_search { focus_search(mut editor, filter_focused) }
		.open_keymap_file {
			emit_editor(mut editor, Effect{ kind: .dispatch_action, actions: [Action.open_keymap_file] })
		}
		else {}
	}
	return ModalSelection{}
}

pub fn execute_catalog_request(request Request, host &Host) !CatalogCompletion {
	if request.kind != .load_catalog { return error('request is not a keymap catalog load') }
	// The source future loads both languages, in this order, before reading bindings.
	json_language := load_json_language(clone_weak(&request.workspace), host)!
	context_language := load_keybind_context_language(clone_weak(&request.workspace), host)!
	metadata := host.load_catalog(&request.workspace)!
	catalog := Catalog{
		bindings:       metadata.bindings.clone()
		actions:        metadata.actions.clone()
		no_action_name: metadata.no_action_name.clone()
		languages:      [
			json_language,
			context_language,
		]
	}
	return CatalogCompletion{ token: request.token, target: clone_weak(&request.target), catalog: catalog }
}

pub fn complete_catalog_request(mut editor KeymapEditor, completion CatalogCompletion) !bool {
	if completion.target.id != editor.identity.id || !weak_alive(&completion.target) {
		return false
	}
	return complete_catalog(mut editor, completion.token, completion.catalog.clone())
}

pub fn execute_setup_request(request Request, host &Host) !BackingCompletion {
	if request.kind != .setup_temp_directory {
		return error('request is not temporary-directory setup')
	}
	directory := host.create_temp_directory()!
	worktree := host.create_worktree(&request.workspace, &directory.path, false)!
	return BackingCompletion{ token: request.token, target: clone_weak(&request.target), backing: BackingResources{ worktree: worktree, directory: clone_handle(&directory.owner), path: directory.path.clone() } }
}

pub fn complete_setup_request(mut editor KeymapEditor, completion BackingCompletion) bool {
	if completion.target.id != editor.identity.id || !weak_alive(&completion.target) {
		return false
	}
	return complete_temp_directory(mut editor, completion.token, BackingResources{ worktree: clone_handle(&completion.backing.worktree), directory: clone_handle(&completion.backing.directory), path: completion.backing.path.clone() })
}
