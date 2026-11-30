// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module keymapeditor

__global fx_next = u64(100)
__global fx_acquired = 0
__global fx_released = 0
__global fx_active = map[u64]NativeKind{}
__global fx_events = []string{}
__global fx_release_order = []NativeKind{}
__global fx_fail = ''
__global fx_saved_item = u64(0)
__global fx_saved_workspace = u64(0)
__global fx_context_configured = u64(0)

fn fx_release(kind NativeKind, id u64) {
	assert id in fx_active
	fx_released++
	fx_active.delete(id)
	fx_release_order << kind
}

fn fx_handle(kind NativeKind) NativeHandle {
	fx_next++
	fx_acquired++
	fx_active[fx_next] = kind
	return new_native_handle(fx_next, kind, fx_release)
}

fn fx_allocate(kind NativeKind) !NativeHandle { return fx_handle(kind) }

fn fx_effect(effect &Effect) ! {
	fx_events << 'effect:' + effect.text
	if effect.kind == .configure_editor && effect.detail.starts_with('full;') {
		assert effect.owners.len == 2
		assert effect.owners[0].kind == .buffer
		assert effect.owners[1].id in fx_active
	}
	if effect.kind == .configure_context_input && effect.detail == 'set singleton buffer language and context completion provider' {
		assert effect.owners.len == 2
		assert effect.target == effect.owners[0].id
		assert effect.target in fx_active
		assert effect.owners[1].kind == .language
		assert effect.context_completions == ['A', 'B', 'C', 'Editor', 'kind']
		fx_context_configured = effect.target
	}
	if fx_fail == 'effect' { return error('effect failed') }
}

fn fx_start(request &Request) !NativeHandle {
	assert weak_alive(&request.target)
	fx_events << 'request:' + request.kind.str()
	return fx_handle(.task)
}

fn fx_resources() !NativeResources {
	return NativeResources{ identity: fx_handle(.editor), focus: fx_handle(.focus), filter: fx_handle(.filter_input), keystrokes: fx_handle(.keystroke_input), table: fx_handle(.table), columns: fx_handle(.columns), subscription: fx_handle(.subscription) }
}

fn fx_modal_resources(selector bool) !ModalResources {
	return ModalResources{
		identity:   fx_handle(.editor)
		keystrokes: fx_handle(.keystroke_input)
		context:    fx_handle(.context_input)
		actions:    if selector {
			[fx_handle(.action_input)]
		} else {
			[]NativeHandle{}
		}
		filesystem: fx_handle(.filesystem)
	}
}

fn fx_argument_resources() !ArgumentResources {
	return ArgumentResources{ identity: fx_handle(.arguments_input), editor: fx_handle(.editor), focus: fx_handle(.focus) }
}

fn fx_mutation(_ &WeakHandle) !MutationContext {
	return MutationContext{
		filesystem:         fx_handle(.filesystem)
		keyboard_mapper:    fx_handle(.keyboard_mapper)
		platform:           'linux'
		deprecated_aliases: {
			'old::Action': 'a::Action'
		}
	}
}

fn fx_project(workspace &WeakHandle) !WeakHandle { return clone_weak(workspace) }

fn fx_normalize(text &string) string { return text.trim_space().to_lower() }

fn fx_humanize(text &string) string { return text.replace('::', ' ') }

fn fx_keytext(keys &[]Keystroke) string {
	mut values := []string{}
	for key in keys { values << key.key.clone() }
	return values.join(' ')
}

fn fx_fuzzy(candidates &[]StringCandidate, query &string) ![]StringMatch {
	mut result := []StringMatch{}
	for c in candidates {
		if c.text.to_lower().contains(*query) {
			result << StringMatch{ candidate_id: c.id, text: c.text.clone() }
		}
	}
	return result
}

fn fx_predicate(text &string) !Predicate {
	if *text == 'bad' { return error('bad context') }
	if *text == 'A && B' {
		return Predicate{
			nodes: [PredicateNode{ kind: .identifier, name: 'A' },
				PredicateNode{ kind: .identifier, name: 'B' },
				PredicateNode{ kind: .conjunction, left: 0, right: 1 }]
			root:  2
		}
	}
	if *text == 'B && A' {
		return Predicate{
			nodes: [PredicateNode{ kind: .identifier, name: 'B' },
				PredicateNode{ kind: .identifier, name: 'A' },
				PredicateNode{ kind: .conjunction, left: 0, right: 1 }]
			root:  2
		}
	}
	if *text == 'kind == Editor' {
		return Predicate{ nodes: [PredicateNode{ kind: .equal, name: 'kind', other: 'Editor' }] }
	}
	return Predicate{ nodes: [PredicateNode{ kind: .identifier, name: text.clone() }] }
}

fn fx_superset(a &Predicate, b &Predicate) bool { return normalized_ctx_eq(a, b) }

fn fx_json(text &string) ! { if *text == 'bad-json' { return error('unexpected token') } }

fn fx_build_action(name &string, text &string, has_args bool) ! {
	if *name == 'missing' { return error('unknown action') }
	if has_args && *text == 'wrong-type' { return error('expected object') }
}

fn fx_language(_ &WeakHandle, name &string) !NativeHandle {
	if fx_fail == 'language' { return error('language unavailable') }
	fx_events << 'language:' + *name
	return fx_handle(.language)
}

fn fx_fallback(name &string, grammar &string) !NativeHandle {
	fx_events << 'fallback:' + *name + ':' + *grammar
	return fx_handle(.language)
}

fn fx_highlights(_ &NativeHandle, _ &string) []HighlightSpan {
	return [HighlightSpan{ start: 1, end: 3, style: 7 }]
}

fn fx_asset_paths() AssetPaths {
	return AssetPaths{ defaults: 'default', vim: 'vim', bases: ['base', 'invalid'] }
}

fn fx_asset(path &string) !string { return path.clone() }

fn fx_asset_parse(contents &string) ![]string {
	return match *contents {
		'default' { ['A && B', 'kind == Editor'] }
		'vim' { ['B && A', 'bad'] }
		'base' { ['C'] }
		else { return error('bad keymap') }
	}
}

fn fx_load_keymap(_ &NativeHandle) !string {
	fx_events << 'load'
	if fx_fail == 'load' { return error('load failed') }
	return '{}'
}

fn fx_indent(_ &string) int {
	fx_events << 'indent'
	return 4
}

fn fx_operation_telemetry(operation &BindingOperation, platform &string) Telemetry {
	assert *platform == 'linux'
	fx_events << 'telemetry-data:' + operation.kind.str()
	return Telemetry{ new_keybinding: 'new', removed_keybinding: 'old', source: source_name(operation.target_source) }
}

fn fx_update_keymap(operation &BindingOperation, _ &string, indent int, context &MutationContext) !string {
	assert indent == 4
	assert context.platform == 'linux'
	assert context.deprecated_aliases['old::Action'] == 'a::Action'
	assert context.keyboard_mapper.kind == .keyboard_mapper
	fx_events << 'update:' + operation.kind.str()
	if fx_fail == 'update' { return error('update failed') }
	return '{"updated":true}'
}

fn fx_write(_ &NativeHandle, contents &string) ! {
	assert *contents == '{"updated":true}'
	fx_events << 'write'
	if fx_fail == 'write' { return error('write failed') }
}

fn fx_temp_directory() !TemporaryDirectory {
	fx_events << 'directory'
	if fx_fail == 'directory' { return error('directory unavailable') }
	return TemporaryDirectory{ owner: fx_handle(.temp_directory), path: '/temporary' }
}

fn fx_create_file(filesystem &NativeHandle, path &string, ignore bool, overwrite bool) ! {
	assert filesystem.kind == .filesystem
	assert ignore && overwrite
	assert path.ends_with('.json')
	fx_events << 'file:' + *path
	if fx_fail == 'file' { return error('file unavailable') }
}

fn fx_open_buffer(_ &WeakHandle, path &string) !NativeHandle {
	assert path.starts_with('/')
	fx_events << 'buffer'
	if fx_fail == 'buffer' { return error('buffer unavailable') }
	return fx_handle(.buffer)
}

fn fx_file_name(name &string) string { return name.replace('::', '_') + '.json' }

fn fx_sql_execute(request &SqlRequest) ! {
	assert request.sql == save_keybinding_editor_sql
	fx_saved_item = request.item_id
	fx_saved_workspace = request.workspace_id
}

fn fx_sql_lookup(request &SqlRequest) ![]u64 {
	assert request.sql == get_keybinding_editor_sql
	return if request.item_id == fx_saved_item && request.workspace_id == fx_saved_workspace {
		[request.item_id]
	} else {
		[]u64{}
	}
}

fn fx_cleanup(request &SqlRequest, table &string) ! {
	assert *table == 'keybinding_editors'
	if request.workspace_id == fx_saved_workspace && fx_saved_item !in request.alive_items {
		fx_saved_item = 0
		fx_saved_workspace = 0
	}
}

fn fx_host() Host {
	return Host{ action_registry: fx_action_registry, allocate: fx_allocate, editor_resources: fx_resources, modal_resources: fx_modal_resources, arguments_resources: fx_argument_resources, apply_effect: fx_effect, start_request: fx_start, mutation_context: fx_mutation, project_for_workspace: fx_project, workspace_filesystem: fx_filesystem, create_worktree: fx_worktree, load_catalog: fx_metadata, parse_predicate: fx_predicate, predicate_superset: fx_superset, normalize_query: fx_normalize, humanize_action: fx_humanize, keystroke_text: fx_keytext, fuzzy_match: fx_fuzzy, validate_json: fx_json, build_action: fx_build_action, load_language: fx_language, fallback_language: fx_fallback, highlight_text: fx_highlights, keymap_asset_paths: fx_asset_paths, load_asset: fx_asset, parse_keymap_contexts: fx_asset_parse, load_keymap: fx_load_keymap, infer_indent: fx_indent, update_keymap: fx_update_keymap, operation_telemetry: fx_operation_telemetry, write_keymap: fx_write, create_temp_directory: fx_temp_directory, create_file: fx_create_file, open_buffer: fx_open_buffer, normalized_action_file_name: fx_file_name, sql_execute: fx_sql_execute, sql_lookup: fx_sql_lookup, cleanup_items: fx_cleanup }
}

fn fx_keys(key string) []Keystroke { return [Keystroke{ key: key }] }

fn fx_catalog_data() CatalogMetadata {
	return CatalogMetadata{
		no_action_name: 'NoAction'
		actions:        [
			ActionSpec{ name: 'a::Action', humanized_name: 'A Action', has_schema: true, documentation: 'Action docs', has_documentation: true },
			ActionSpec{ name: 'b::Action', humanized_name: 'B Action' },
			ActionSpec{ name: 'unmapped', humanized_name: 'Unmapped' },
			ActionSpec{ name: 'NoAction', humanized_name: 'No Action' },
		]
		bindings:       [
			NativeBinding{ keystrokes: fx_keys('a'), source: .user, context: 'A && B', has_context: true, action_name: 'a::Action', arguments: '{}', has_arguments: true },
			NativeBinding{ keystrokes: fx_keys('a'), source: .user, context: 'B && A', has_context: true, action_name: 'b::Action' },
			NativeBinding{ keystrokes: fx_keys('a'), source: .defaults, context: 'A && B', has_context: true, action_name: 'a::Action' },
			NativeBinding{ keystrokes: fx_keys('b'), source: .vim, action_name: 'b::Action' },
			NativeBinding{ keystrokes: fx_keys('x'), source: .user, action_name: 'NoAction', no_action: true },
			NativeBinding{ keystrokes: fx_keys('b'), source: .user, unbind: true, unbind_action: 'b::Action' },
		]
	}
}

fn fx_editor(workspace &NativeHandle) KeymapEditor {
	host := fx_host()
	mut editor := new_keymap_editor(downgrade_handle(workspace), &host) or { panic(err) }
	token := fx_token(&editor, .load_catalog)
	assert complete_catalog(mut editor, token, fx_catalog()) or { panic(err) }
	fuzzy := fx_token(&editor, .fuzzy_match)
	assert execute_match_request(mut editor, fuzzy) or { panic(err) }
	return editor
}

fn fx_token(editor &KeymapEditor, kind RequestKind) u64 {
	for request in editor.requests { if request.kind == kind { return request.token } }
	panic('request missing ' + kind.str())
}

fn fx_last_token(editor &KeymapEditor, kind RequestKind) u64 {
	mut token := u64(0)
	for request in editor.requests { if request.kind == kind { token = request.token } }
	return token
}

fn fx_select_binding(mut editor KeymapEditor, binding_index int) {
	for row, item in editor.matches {
		if item.candidate_id == binding_index {
			select_index(mut editor, row, none)
			return
		}
	}
	panic('match missing')
}

fn fx_expired() WeakHandle {
	owner := fx_handle(.editor)
	other := clone_handle(&owner)
	assert strong_count(&owner) == 2
	assert other.id == owner.id
	return downgrade_handle(&owner)
}

fn scenario_arc_and_weak() {
	before := fx_released
	weak := fx_expired()
	assert fx_released == before + 1
	assert !weak_alive(&weak)
}

fn scenario_predicates_and_completions() {
	host := fx_host()
	a := 'A && B'
	b := 'B && A'
	pa := fx_predicate(&a) or { panic(err) }
	pb := fx_predicate(&b) or { panic(err) }
	assert normalized_ctx_eq(&pa, &pb)
	eq1 := Predicate{ nodes: [PredicateNode{ kind: .equal, name: 'A', other: 'B' }] }
	eq2 := Predicate{ nodes: [PredicateNode{ kind: .equal, name: 'B', other: 'A' }] }
	assert normalized_ctx_eq(&eq1, &eq2)
	repeated := Predicate{
		nodes: [PredicateNode{ kind: .identifier, name: 'A' },
			PredicateNode{ kind: .conjunction, left: 0, right: 0 }]
		root:  1
	}
	assert !normalized_ctx_eq(&pa, &repeated)
	negated := Predicate{
		nodes: [PredicateNode{ kind: .identifier, name: 'A' }, PredicateNode{ kind: .negate, left: 0 },
			PredicateNode{ kind: .negate, left: 1 }]
		root:  2
	}
	ident := Predicate{ nodes: [PredicateNode{ kind: .identifier, name: 'A' }] }
	assert normalized_ctx_eq(&negated, &ident)
	contexts := collect_contexts_from_assets(&host) or { panic(err) }
	assert contexts == ['A', 'B', 'C', 'Editor', 'kind']
	text := 'é A_word'
	response := completions(&contexts, &text, text.len)
	assert response.completions.len == 5
	assert response.completions[0].start == 3
	assert !response.incomplete
	trigger := 'é'
	assert !is_completion_trigger(&trigger)
	underscore := '_'
	assert is_completion_trigger(&underscore)
}

fn scenario_matching_catalog_and_getters() {
	host := fx_host()
	catalog := fx_catalog()
	names := new_name_cache(&catalog.actions)
	processed := process_bindings(&catalog, &names, &host) or { panic(err) }
	assert processed.bindings.len == 6
	assert processed.candidates.len == 6
	assert processed.schemas == ['a::Action']
	assert processed.bindings[3].info.is_unbound_by_unbind
	state := new_conflict_state(&processed.bindings, &host)
	assert state.has_user_conflicts
	assert has_user_conflict(&state, 0)
	assert has_user_conflict(&state, 1)
	assert !has_user_conflict(&state, 2)
	override := conflict_for_idx(&state, 2) or { panic('override missing') }
	assert override.override_source == .user
	info := keybind_information(&processed.bindings[0])
	ctx := binding_context(&processed.bindings[0])
	act := binding_action(&processed.bindings[0])
	assert info.values[0].context.languages.len == 1
	assert ctx.values[0].text == 'A && B'
	assert act.arguments[0].text == '{}'
	styled := render_context(ctx.values[0].clone(), &host)
	assert styled.runs.len == 3
	assert styled.runs[0].length == 1
	assert styled.runs[1].style == 7
	exact1 := [Keystroke{ key: 'a', key_char: 'A', has_key_char: true }]
	exact2 := fx_keys('a')
	assert keystrokes_match_exactly(&exact1, &exact2)
	query := Keystroke{ key: 'control' }
	candidate := Keystroke{ key: 'x', modifiers: Modifiers{ control: true } }
	assert keystroke_matches_partially(&query, &candidate)
	invalid := Keystroke{ key: 'x', modifiers: Modifiers{ alt: true } }
	assert !keystroke_matches_partially(&invalid, &candidate)
}

fn scenario_queries_and_selection() {
	workspace := fx_handle(.workspace)
	mut editor := fx_editor(&workspace)
	assert editor.matches.len == 6
	select_next(mut editor)
	assert editor.selected_index == ?int(0)
	select_last(mut editor)
	assert editor.selected_index == ?int(5)
	select_next(mut editor)
	assert editor.selected_index == ?int(5)
	select_first(mut editor)
	select_previous(mut editor)
	assert editor.selected_index == ?int(0)
	on_query_changed(mut editor) or { panic(err) }
	old_timer := fx_token(&editor, .telemetry_timer)
	old_match := fx_token(&editor, .fuzzy_match)
	filter_buffer_edited(mut editor, 'B') or { panic(err) }
	assert !complete_search_telemetry(mut editor, old_timer)
	assert execute_match_request(mut editor, old_match) or { panic(err) }
	assert editor.matches.len == 6
	newest := fx_last_token(&editor, .fuzzy_match)
	assert execute_match_request(mut editor, newest) or { panic(err) }
	assert editor.matches.len == 2
	clear_action_query(mut editor)
	toggle_keystroke_search(mut editor) or { panic(err) }
	keystroke_input_changed(mut editor, fx_keys('a')) or { panic(err) }
	assert execute_match_request(mut editor, fx_last_token(&editor, .fuzzy_match)) or { panic(err) }
	assert editor.matches.len == 3
	toggle_conflict_filter(mut editor) or { panic(err) }
	assert execute_match_request(mut editor, fx_last_token(&editor, .fuzzy_match)) or { panic(err) }
	assert editor.matches.len == 2
	toggle_user_bindings_filter(mut editor) or { panic(err) }
	assert execute_match_request(mut editor, fx_last_token(&editor, .fuzzy_match)) or { panic(err) }
	assert editor.matches.len == 0
	assert render_no_matches_hint(&editor) == 'No conflicting keybinds found that match the provided query'
}

fn scenario_workspace_observer_and_render() {
	host := fx_host()
	mut channel := new_event_channel()
	trigger_keymap_changed(&channel, &host) or { panic(err) }
	init(mut channel, &host) or { panic(err) }
	mut workspace := WorkspaceState{ identity: fx_handle(.workspace) }
	assert open_keymap_editor(mut workspace, none, 0, &host) or { panic(err) } == 0
	assert open_keymap_editor(mut workspace, 'unmapped', 0, &host) or { panic(err) } == 0
	assert workspace.editors.len == 1
	assert workspace.editors[0].observers.len == 1
	assert !observe_editor_updated(mut workspace.editors[0], 10999)
	assert workspace.editors[0].observers.len == 1
	assert !observe_editor_updated(mut workspace.editors[0], 11000)
	assert workspace.editors[0].observers.len == 0
	owner := fx_handle(.workspace)
	mut editor := fx_editor(&owner)
	open_binding_modal_after_loading(mut editor, 0) or { panic(err) }
	assert observe_editor_updated(mut editor, 1)
	fx_select_binding(mut editor, 0)
	create_context_menu(mut editor, Point{ x: 2, y: 3 }) or { panic(err) }
	render := render_editor(mut editor, 0, editor.matches.len, 'Alt')
	assert render.headers.len == 6
	assert render.rows.len == 6
	assert render.menus.len == 1
	assert render.filter.owners.len == 2
	editor_scrolled(mut editor, 0)
	assert context_menu_deployed(&editor)
	editor_scrolled(mut editor, 1)
	assert !context_menu_deployed(&editor)
	menu := refresh_filter_dropdown(&render.filter, &editor) or { panic(err) }
	activate_filter_entry(&menu, 1, mut editor) or { panic(err) }
	assert editor.filter_state == .conflicts
	effects := take_effects(mut editor)
	requests := pending_requests(&editor)
	assert effects.values.len > 0
	assert requests.values.len > 0
}

fn scenario_modal_validation_save_and_focus() {
	workspace := fx_handle(.workspace)
	mut editor := fx_editor(&workspace)
	fx_select_binding(mut editor, 0)
	mut selection := edit_binding(mut editor) or { panic(err) }
	assert selection.values.len == 1
	mut modal := selection.values.pop()
	assert modal.arguments_inputs.len == 1
	modal.keystrokes.clear()
	assert !save_or_display_error(mut modal, &editor)
	assert modal.errors[0].severity == .error
	modal.keystrokes = fx_keys('a')
	assert !save_or_display_error(mut modal, &editor)
	assert modal.errors[0].severity == .warning
	assert !set_error(mut modal, modal.errors[0].clone())
	assert save_or_display_error(mut modal, &editor)
	mut token := u64(0)
	for request in modal.requests { if request.kind == .save_binding { token = request.token } }
	assert token > 0
	mut pending := detach_modal_mutations(mut modal)
	completion := execute_mutation_request(pending.values.pop(), &modal.host)
	assert complete_save(mut modal, completion, mut editor) or { panic(err) }
	assert modal.dismissed
	assert editor.previous_edits.len == 1
	assert editor.previous_edits[0].mapping.keystrokes[0].has_key_char == false
	modal.focused_id = modal.context_input.id
	modal.completions_ids = [modal.context_input.id]
	before := modal.focused_id
	modal_focus_next(mut modal)
	assert modal.focused_id == before
	assert is_any_editor_showing_completions(&modal)
	assert key_context_internal(&modal) == ['KeybindEditorModal', 'showing_completions']
	modal.completions_ids.clear()
	modal_focus_next(mut modal)
	assert modal.focused_id == modal.keystroke_input.id
	assert get_matching_bindings_count(&modal, &editor) == 2
	render := render_modal(mut modal, &editor) or { panic(err) }
	assert render.matching_label == 'There are 2 bindings with the same keystrokes.'
	assert render.errors.len == 1
	requests := modal_pending_requests(&modal)
	effects := modal_take_effects(mut modal)
	assert requests.values.len > 0
	assert effects.values.len > 0
	show_matching_bindings(mut modal, mut editor) or { panic(err) }
	assert editor.action_query == ''
	assert exact_match(editor.search_mode)
}

fn scenario_dynamic_arguments_and_context_provider() {
	workspace := fx_handle(.workspace)
	mut editor := fx_editor(&workspace)
	mut selection := open_create_keybinding_modal(mut editor) or { panic(err) }
	mut modal := selection.values.pop()
	assert modal.action_inputs.len == 1
	get_selected_action_name(&modal) or { assert err.msg().contains('required') }
	modal.action_query = 'not registered'
	get_selected_action_name(&modal) or { assert err.msg().contains('not found') }
	modal.action_query = 'a::Action'
	add_action_arguments_input(mut modal, &editor) or { panic(err) }
	assert modal.arguments_inputs.len == 1
	assert modal.focus.handles.len == 4
	args_id := modal.arguments_inputs[0].identity.id
	add_action_arguments_input(mut modal, &editor) or { panic(err) }
	assert modal.arguments_inputs[0].identity.id == args_id
	modal.arguments_inputs[0].text = 'bad-json'
	validate_action_arguments(&modal) or { assert err.msg().contains('JSON') }
	modal.arguments_inputs[0].text = 'wrong-type'
	validate_action_arguments(&modal) or { assert err.msg().contains('validate') }
	modal.action_query = 'b::Action'
	add_action_arguments_input(mut modal, &editor) or { panic(err) }
	assert modal.arguments_inputs.len == 0
	assert modal.focus.handles.len == 3
	modal.context_query = 'bad'
	validate_context(&modal) or { assert err.msg().contains('key context') }
	modal.context_query = ''
	assert (validate_context(&modal) or { panic(err) }).len == 0
	context_token := modal.requests[0].token
	assert execute_context_language(mut modal, context_token) or { panic(err) }
	assert modal.contexts.len == 5
	assert modal.languages.len == 1
	render := render_modal(mut modal, &editor) or { panic(err) }
	assert render.show_action
	assert render.title == 'Create Keybinding'
}

fn scenario_file_mutation_order_and_failures() {
	host := fx_host()
	owner := fx_handle(.workspace)
	weak := downgrade_handle(&owner)
	context := fx_mutation(&weak) or { panic(err) }
	catalog := fx_catalog()
	names := new_name_cache(&catalog.actions)
	processed := process_bindings(&catalog, &names, &host) or { panic(err) }
	binding := &processed.bindings[0]
	mapping := ActionMapping{ keystrokes: fx_keys('c') }
	fx_events.clear()
	save_keybinding_update(false, binding.clone(), &mapping, none, &context, &host) or { panic(err) }
	assert fx_events == ['load', 'indent', 'telemetry-data:replace', 'update:replace', 'write',
		'effect:Keybinding Updated']
	fx_events.clear()
	save_keybinding_update(true, binding.clone(), &mapping, '{}', &context, &host) or { panic(err) }
	assert fx_events[2] == 'telemetry-data:add'
	fx_events.clear()
	remove_keybinding(binding.clone(), &context, &host) or { panic(err) }
	assert fx_events[3] == 'update:remove'
	assert fx_events.last() == 'effect:Keybinding Removed'
	fx_fail = 'write'
	fx_events.clear()
	save_keybinding_update(false, binding.clone(), &mapping, none, &context, &host) or { assert err.msg().contains('Failed to write') }
	assert fx_events.last() == 'write'
	fx_fail = ''
	fx_fail = 'update'
	fx_events.clear()
	remove_keybinding(binding.clone(), &context, &host) or { assert err.msg().contains('Failed to update') }
	assert fx_events.last() == 'update:remove'
	fx_fail = ''
	remove_keybinding(processed.bindings[5].clone(), &context, &host) or { assert err.msg().contains('does not exist') }
}

fn scenario_arguments_buffer_and_fallback() {
	host := fx_host()
	workspace := fx_handle(.workspace)
	mut input := new_arguments_editor('a::Action', '{}', none, downgrade_handle(&workspace), &host) or { panic(err) }
	assert input.is_loading && input.read_only
	assert input.text == '{}'
	assert execute_arguments_request(mut input, 1, true, &host) or { panic(err) }
	assert !input.is_loading && !input.read_only
	assert input.buffers.len == 1
	assert input.backup_temp_dirs.len == 1
	assert input.projects.len == 1 && input.projects[0].id == workspace.id
	render := render_arguments(mut input, true, '400', &host) or { panic(err) }
	assert render.border == 'border_focused'
	assert render.owners.len == 5
	mut fallback := new_arguments_editor('a::Action', none, none, downgrade_handle(&workspace), &host) or { panic(err) }
	fx_fail = 'buffer'
	assert execute_arguments_request(mut fallback, 1, false, &host) or { panic(err) }
	fx_fail = ''
	assert !fallback.is_loading
	assert fallback.read_only
	assert fallback.languages.len == 1
	mut supplied := new_arguments_editor('a::Action', none, '/existing', downgrade_handle(&workspace), &host) or { panic(err) }
	assert execute_arguments_request(mut supplied, 1, false, &host) or { panic(err) }
	assert supplied.backup_temp_dirs.len == 0
	fx_fail = 'language'
	weak := downgrade_handle(&workspace)
	json := load_json_language(clone_weak(&weak), &host) or { panic(err) }
	context := load_keybind_context_language(clone_weak(&weak), &host) or { panic(err) }
	fx_fail = ''
	assert json.kind == .language
	assert context.kind == .language
}

fn scenario_restore_and_delete() {
	workspace := fx_handle(.workspace)
	mut editor := fx_editor(&workspace)
	fx_select_binding(mut editor, 0)
	editor.scroll_offset = Point{ x: 1, y: 99 }
	assert delete_binding(mut editor) or { panic(err) }
	assert editor.previous_edits[0].kind == .scroll
	mut pending := detach_editor_mutations(mut editor)
	completion := execute_mutation_request(pending.values.pop(), &editor.host)
	assert complete_remove_binding(completion, &editor.host) or { panic(err) }
	token := on_keymap_changed(mut editor) or { panic(err) }
	assert complete_catalog(mut editor, token, fx_catalog()) or { panic(err) }
	assert execute_match_request(mut editor, fx_token(&editor, .fuzzy_match)) or { panic(err) }
	assert editor.scroll_offset.y == 99
	editor.previous_edits = [PreviousEdit{ kind: .binding, mapping: ActionMapping{ keystrokes: fx_keys('a'), context: 'A && B', has_context: true }, action_name: 'a::Action', fallback: Point{ y: 40 } }]
	next := on_keymap_changed(mut editor) or { panic(err) }
	assert complete_catalog(mut editor, next, fx_catalog()) or { panic(err) }
	assert execute_match_request(mut editor, fx_token(&editor, .fuzzy_match)) or { panic(err) }
	assert editor.selected_index != none
	fx_select_binding(mut editor, 3)
	assert !(delete_binding(mut editor) or { panic(err) })
	copy_action_to_clipboard(mut editor)
	copy_context_to_clipboard(mut editor)
}

fn scenario_persistence_and_missing_adapters() {
	host := fx_host()
	assert !should_serialize()
	assert serialized_item_kind() == 'KeymapEditor'
	assert !(serialize(none, 9, &host) or { panic(err) })
	assert serialize(u64(2), 9, &host) or { panic(err) }
	assert get_keybinding_editor(9, 2, &host) or { panic(err) } == [u64(9)]
	workspace := fx_handle(.workspace)
	restored := deserialize(downgrade_handle(&workspace), 2, 9, &host) or { panic(err) }
	assert restored.requests.len == 2
	cleanup(2, []u64{}, &host) or { panic(err) }
	assert (get_keybinding_editor(9, 2, &host) or { panic(err) }).len == 0
	missing := Host{}
	save_keybinding_editor(1, 1, &missing) or { assert err.msg().contains('missing') }
}

fn detached_save_capture() RequestBatch {
	workspace := fx_handle(.workspace)
	mut editor := fx_editor(&workspace)
	fx_select_binding(mut editor, 0)
	mut selection := edit_binding(mut editor) or { panic(err) }
	mut modal := selection.values.pop()
	modal.keystrokes = fx_keys('unique')
	assert save_or_display_error(mut modal, &editor)
	return detach_modal_mutations(mut modal)
}

fn detached_remove_capture() RequestBatch {
	workspace := fx_handle(.workspace)
	mut editor := fx_editor(&workspace)
	fx_select_binding(mut editor, 0)
	assert delete_binding(mut editor) or { panic(err) }
	return detach_editor_mutations(mut editor)
}

fn scenario_detached_mutations_outlive_ui() {
	host := fx_host()
	mut pending := detached_save_capture()
	assert pending.values.len == 1
	assert !weak_alive(&pending.values[0].target)
	assert pending.values[0].owners.len == 2
	assert pending.values[0].owners[0].id in fx_active
	assert pending.values[0].owners[1].id in fx_active
	fx_events.clear()
	completion := execute_mutation_request(pending.values.pop(), &host)
	assert completion.succeeded
	assert !weak_alive(&completion.target)
	assert 'write' in fx_events
	assert fx_events.last() == 'effect:Keybinding Updated'
	mut removals := detached_remove_capture()
	assert !weak_alive(&removals.values[0].target)
	fx_events.clear()
	removed := execute_mutation_request(removals.values.pop(), &host)
	assert removed.succeeded
	assert fx_events.last() == 'effect:Keybinding Removed'
}

fn backing_order_scope() {
	workspace := fx_handle(.workspace)
	mut editor := fx_editor(&workspace)
	backing := BackingResources{ directory: fx_handle(.temp_directory), worktree: fx_handle(.worktree), path: '/shared' }
	assert complete_temp_directory(mut editor, fx_token(&editor, .setup_temp_directory), backing)
}

fn argument_order_scope() {
	host := fx_host()
	workspace := fx_handle(.workspace)
	mut input := new_arguments_editor('a::Action', none, none, downgrade_handle(&workspace), &host) or { panic(err) }
	assert execute_arguments_request(mut input, 1, false, &host) or { panic(err) }
}

fn scenario_backing_resource_drop_order() {
	fx_release_order.clear()
	backing_order_scope()
	assert fx_release_order.index(.worktree) < fx_release_order.index(.temp_directory), 'worktree must release before its directory: ${fx_release_order}'
	fx_release_order.clear()
	argument_order_scope()
	assert fx_release_order.index(.buffer) < fx_release_order.index(.temp_directory), 'buffer must release before its backup directory: ${fx_release_order}'
}

fn scenario_catalog_and_setup_executors() {
	host := fx_host()
	workspace := fx_handle(.workspace)
	mut editor := new_keymap_editor(downgrade_handle(&workspace), &host) or { panic(err) }
	requests := pending_requests(&editor)
	fx_events.clear()
	loaded := execute_catalog_request(requests.values[1].clone(), &host) or { panic(err) }
	assert fx_events == ['language:JSON', 'language:Zed Keybind Context', 'catalog']
	assert complete_catalog_request(mut editor, loaded) or { panic(err) }
	fx_events.clear()
	setup := execute_setup_request(requests.values[0].clone(), &host) or { panic(err) }
	assert fx_events == ['directory', 'worktree:/temporary']
	assert complete_setup_request(mut editor, setup)
	assert editor.temp_dirs.len == 1 && editor.temp_worktrees.len == 1
	before := fx_released
	fx_fail = 'worktree'
	execute_setup_request(requests.values[0].clone(), &host) or { assert err.msg().contains('worktree') }
	fx_fail = ''
	assert fx_released == before + 1
	before_languages := fx_released
	fx_fail = 'catalog'
	execute_catalog_request(requests.values[1].clone(), &host) or { assert err.msg().contains('catalog') }
	fx_fail = ''
	assert fx_released == before_languages + 2
}

fn scenario_argument_lookup_failure_is_async() {
	host := fx_host()
	workspace := fx_handle(.workspace)
	fx_fail = 'filesystem'
	mut input := new_arguments_editor('a::Action', none, none, downgrade_handle(&workspace), &host) or { panic('construction must not look up the workspace: ' + err.msg()) }
	assert input.is_loading
	assert execute_arguments_request(mut input, 1, false, &host) or { panic(err) }
	assert !input.is_loading && input.read_only && input.languages.len == 1
	fx_fail = ''
}

fn detached_context_capture() RequestBatch {
	workspace := fx_handle(.workspace)
	mut editor := fx_editor(&workspace)
	mut selection := open_create_keybinding_modal(mut editor) or { panic(err) }
	modal := selection.values.pop()
	return modal_pending_requests(&modal)
}

fn fx_context_asset(path &string) !string {
	fx_events << 'asset:' + *path
	return path.clone()
}

fn scenario_detached_context_outlives_modal() {
	mut pending := detached_context_capture()
	assert pending.values.len == 1
	assert !weak_alive(&pending.values[0].target)
	assert !weak_alive(&pending.values[0].workspace)
	context_id := pending.values[0].owners[0].id
	assert context_id in fx_active
	host := Host{ ...fx_host(), load_asset: fx_context_asset }
	fx_context_configured = 0
	fx_events.clear()
	fx_fail = 'language'
	completion := execute_context_request(pending.values.pop(), &host) or { panic(err) }
	fx_fail = ''
	assert !weak_alive(&completion.target)
	assert completion.contexts == ['A', 'B', 'C', 'Editor', 'kind']
	assert fx_context_configured == context_id
	assert context_id !in fx_active
	assert fx_events == ['asset:default', 'asset:vim', 'asset:base', 'asset:invalid',
		'effect:Failed to load Zed Keybind Context language: language unavailable',
		'fallback:Zed Keybind Context:tree_sitter_rust', 'effect:']
}

fn test_behavior_and_native_ownership() {
	scenarios := [scenario_arc_and_weak, scenario_predicates_and_completions,
		scenario_matching_catalog_and_getters, scenario_queries_and_selection,
		scenario_workspace_observer_and_render, scenario_modal_validation_save_and_focus,
		scenario_dynamic_arguments_and_context_provider, scenario_file_mutation_order_and_failures,
		scenario_arguments_buffer_and_fallback, scenario_restore_and_delete,
		scenario_persistence_and_missing_adapters, scenario_detached_mutations_outlive_ui,
		scenario_backing_resource_drop_order, scenario_catalog_and_setup_executors,
		scenario_argument_lookup_failure_is_async, scenario_detached_context_outlives_modal]
	for i, scenario in scenarios {
		before_acquired := fx_acquired
		before_released := fx_released
		scenario()
		assert fx_acquired - before_acquired == fx_released - before_released, 'scenario ${i}: acquired=${fx_acquired - before_acquired}, released=${fx_released - before_released}, live=${fx_active}'
		assert fx_active.len == 0, 'scenario ${i}: retained native allocations ${fx_active}'
	}
	assert fx_acquired == fx_released
	println('keymapeditor: 16 behavior/ownership scenarios; ${fx_acquired} native acquisitions and ${fx_released} final releases')
}

fn fx_metadata(_ &WeakHandle) !CatalogMetadata {
	fx_events << 'catalog'
	if fx_fail == 'catalog' { return error('catalog unavailable') }
	return fx_catalog_data()
}

fn fx_catalog() Catalog {
	data := fx_catalog_data()
	return Catalog{
		bindings:       data.bindings.clone()
		actions:        data.actions.clone()
		no_action_name: data.no_action_name.clone()
		languages:      [
			fx_handle(.language),
			fx_handle(.language),
		]
	}
}

fn fx_filesystem(workspace &WeakHandle) !NativeHandle {
	if fx_fail == 'filesystem' || !weak_alive(workspace) {
		return error('filesystem lookup failed')
	}
	return fx_handle(.filesystem)
}

fn fx_worktree(workspace &WeakHandle, path &string, visible bool) !NativeHandle {
	fx_events << 'worktree:' + *path
	assert !visible
	if fx_fail == 'worktree' || !weak_alive(workspace) { return error('worktree failed') }
	return fx_handle(.worktree)
}

fn fx_action_registry() ActionRegistryMetadata {
	data := fx_catalog_data()
	return ActionRegistryMetadata{ actions: data.actions.clone(), no_action_name: data.no_action_name.clone() }
}
