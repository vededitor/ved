// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

pub struct SaveOutcome implements Owned {
pub:
	started      bool
	token        u64
	input_errors []InputError
}

pub fn warning(content string) InputError {
	return InputError{ severity: .warning, content: content }
}

pub fn input_error(content string) InputError {
	return InputError{ severity: .error, content: content }
}

pub fn open_edit_keybinding_modal(mut editor KeymapEditor, create bool) !ModalSelection {
	editor.show_hover_menus = false
	selected := selected_keybind_and_index(&editor)
	if !selected.present || (!create && is_unbound_by_unbind(&selected.value)) {
		return ModalSelection{}
	}
	if !weak_alive(&editor.workspace) { return ModalSelection{} }
	binding := &selected.value
	emit_editor(mut editor, Effect{
		kind:   .telemetry
		text:   'Edit Keybinding Modal Opened'
		detail: binding.action_info.name + '\n' + if binding.mapped {
			binding.info.keystroke_text + '\n' + source_name(binding.info.source) + '\n' + if binding.info.context.local_context {
				binding.info.context.text
			} else {
				'global'
			}
		} else {
			''
		}
	})
	modal := new_modal(create, binding.clone(), selected.index, &editor)!
	emit_editor(mut editor, Effect{ kind: .focus, target: modal_focus_id(&modal), owners: [clone_handle(&modal.identity)], detail: 'workspace toggle modal' })
	return ModalSelection{ values: [modal] }
}

pub fn edit_binding(mut editor KeymapEditor) !ModalSelection {
	return open_edit_keybinding_modal(mut editor, false)
}

pub fn create_binding(mut editor KeymapEditor) !ModalSelection {
	return open_edit_keybinding_modal(mut editor, true)
}

pub fn open_create_keybinding_modal(mut editor KeymapEditor) !ModalSelection {
	if !weak_alive(&editor.workspace) { return ModalSelection{} }
	action := new_action_information(&editor.no_action_name, []SyntaxHighlightedText{}, &editor.actions, &editor.names)
	modal := new_modal(true, ProcessedBinding{ action_info: action }, editor.keybindings.len, &editor)!
	emit_editor(mut editor, Effect{ kind: .focus, target: modal_focus_id(&modal), owners: [clone_handle(&modal.identity)], detail: 'workspace toggle modal' })
	return ModalSelection{ values: [modal] }
}

pub fn new_modal(create bool, editing ProcessedBinding, index int, parent &KeymapEditor) !Modal {
	selector := create && editing.action_info.name == parent.no_action_name
	resources := parent.host.modal_resources(selector)!
	mut modal := Modal{
		identity:        clone_handle(&resources.identity)
		parent:          clone_handle(&parent.identity)
		workspace:       clone_weak(&parent.workspace)
		filesystem:      clone_handle(&resources.filesystem)
		host:            parent.host
		creating:        create
		editing:         editing.clone()
		editing_index:   index
		keystroke_input: clone_handle(&resources.keystrokes)
		context_input:   clone_handle(&resources.context)
		action_inputs:   if selector {
			resources.actions.clone()
		} else {
			[]NativeHandle{}
		}
		keystrokes:      keystrokes(&editing)
		context_query:   if editing.mapped && editing.info.context.local_context {
			editing.info.context.text.clone()
		} else {
			''
		}
	}
	modal.backing_owners << parent.temp_worktrees.clone()
	modal.backing_owners << parent.temp_dirs.clone()
	if selector {
		registry := parent.host.action_registry()
		for action in registry.actions { modal.action_names[action.name] = action.name.clone() }
	}
	if editing.action_info.has_schema {
		mut initial_args := ?string(none)
		if editing.action_info.arguments.len > 0 {
			initial_args = editing.action_info.arguments[0].text.clone()
		}
		mut directory := ?string(none)
		if parent.temp_path.len > 0 { directory = parent.temp_path.clone() }
		modal.arguments_inputs << new_arguments_editor(editing.action_info.name.clone(), initial_args, directory, clone_weak(&parent.workspace), &parent.host)!
	}
	rebuild_focus_state(mut modal)
	emit_modal(mut modal, Effect{ kind: .configure_context_input, target: modal.context_input.id, text: modal.context_query.clone(), detail: 'Keybinding Context; label=Edit Context; label-size=default' })
	if selector && modal.action_inputs.len > 0 {
		emit_modal(mut modal, Effect{ kind: .configure_editor, target: modal.action_inputs[0].id, detail: 'Type an action name; label=Action; action completion provider; canonical action names with humanized labels' })
	}
	start_modal_request(mut modal, Request{ kind: .context_language, target: downgrade_handle(&modal.identity), workspace: clone_weak(&modal.workspace), owners: [clone_handle(&modal.context_input)] })!
	return modal
}

fn modal_focus_id(modal &Modal) u64 {
	return if modal.action_inputs.len > 0 {
		modal.action_inputs[0].id
	} else {
		modal.keystroke_input.id
	}
}

pub fn modal_focus_handle(modal &Modal) NativeHandle {
	return if modal.action_inputs.len > 0 {
		clone_handle(&modal.action_inputs[0])
	} else {
		clone_handle(&modal.keystroke_input)
	}
}

fn emit_modal(mut modal Modal, effect Effect) {
	mut value := effect
	modal.host.apply_effect(&value) or {
		modal.effects << value
		return
	}
	value.dispatched = true
	modal.effects << value
}

fn notify_modal(mut modal Modal) {
	emit_modal(mut modal, Effect{ kind: .notify, target: modal.identity.id })
}

fn start_modal_request(mut modal Modal, request Request) !u64 {
	modal.next_token++
	mut value := request
	value.token = modal.next_token
	value.leases << modal.host.start_request(&value)!
	modal.requests << value
	return modal.next_token
}

fn take_modal_request(mut modal Modal, token u64, kind RequestKind) RequestSelection {
	for i in 0 .. modal.requests.len {
		if modal.requests[i].token == token && modal.requests[i].kind == kind {
			value := modal.requests[i].clone()
			modal.requests.delete(i)
			return RequestSelection{ values: [value] }
		}
	}
	return RequestSelection{}
}

pub fn modal_pending_requests(modal &Modal) RequestBatch {
	return RequestBatch{ values: modal.requests.clone() }
}

pub fn modal_take_effects(mut modal Modal) EffectBatch {
	values := modal.effects.clone()
	modal.effects.clear()
	return EffectBatch{ values: values }
}

pub fn complete_context_language(mut modal Modal, token u64, language NativeHandle, contexts []string) bool {
	taken := take_modal_request(mut modal, token, .context_language)
	if taken.values.len == 0 || !weak_alive(&taken.values[0].target) { return false }
	modal.languages = [clone_handle(&language)]
	modal.contexts = contexts
	return true
}

pub fn execute_context_request(request Request, host &Host) !ContextLanguageCompletion {
	if request.kind != .context_language || request.owners.len != 1 {
		return error('context request requires its retained native editor')
	}
	// The source future owns the input's editor entity. Modal expiry must not
	// prevent installing its language and completion provider.
	contexts := collect_contexts_from_assets(host)!
	language := load_keybind_context_language(clone_weak(&request.workspace), host)!
	configure := Effect{
		kind:                .configure_context_input
		target:              request.owners[0].id
		detail:              'set singleton buffer language and context completion provider'
		context_completions: contexts.clone()
		owners:              [clone_handle(&request.owners[0]), clone_handle(&language)]
	}
	host.apply_effect(&configure)!
	return ContextLanguageCompletion{
		token:    request.token
		target:   clone_weak(&request.target)
		language: language
		contexts: contexts
	}
}

pub fn complete_context_request(mut modal Modal, completion ContextLanguageCompletion) bool {
	if completion.target.id != modal.identity.id || !weak_alive(&completion.target) { return false }
	return complete_context_language(mut modal, completion.token,
		clone_handle(&completion.language), completion.contexts.clone())
}

pub fn execute_context_language(mut modal Modal, token u64) !bool {
	for request in modal.requests {
		if request.kind == .context_language && request.token == token {
			completion := execute_context_request(request.clone(), &modal.host)!
			return complete_context_request(mut modal, completion)
		}
	}
	return false
}

pub fn add_action_arguments_input(mut modal Modal, parent &KeymapEditor) ! {
	if modal.action_inputs.len == 0 { return }
	current := modal.action_names[modal.action_query] or { '' }
	present := modal.action_query in modal.action_names
	if present == modal.has_selected_action && current == modal.selected_action_name { return }
	modal.has_selected_action = present
	modal.selected_action_name = current.clone()
	if !present {
		if modal.arguments_inputs.len > 0 {
			modal.arguments_inputs.clear()
			rebuild_focus_state(mut modal)
			notify_modal(mut modal)
		}
		return
	}
	schema := current in parent.actions_with_schemas
	if schema && modal.arguments_inputs.len == 0 {
		mut directory := ?string(none)
		if parent.temp_path.len > 0 { directory = parent.temp_path.clone() }
		modal.arguments_inputs << new_arguments_editor(current.clone(), none, directory, clone_weak(&modal.workspace), &modal.host)!
		rebuild_focus_state(mut modal)
		notify_modal(mut modal)
	} else if !schema && modal.arguments_inputs.len > 0 {
		modal.arguments_inputs.clear()
		rebuild_focus_state(mut modal)
		notify_modal(mut modal)
	}
}

pub fn rebuild_focus_state(mut modal Modal) {
	modal.focus = new_focus_state(&modal.action_inputs, &modal.keystroke_input, &modal.arguments_inputs, &modal.context_input)
}

pub fn set_error(mut modal Modal, value InputError) bool {
	if modal.errors.len > 0 && modal.errors[0].severity == .warning && modal.errors[0] == value {
		return false
	}
	modal.errors = [value]
	notify_modal(mut modal)
	return true
}

pub fn get_selected_action_name(modal &Modal) !string {
	if modal.action_inputs.len == 0 { return modal.editing.action_info.name.clone() }
	if modal.action_query.len == 0 { return error('Action name is required') }
	value := modal.action_names[modal.action_query] or { return error("Action '${modal.action_query}' not found") }
	return value.clone()
}

pub fn validate_action_arguments(modal &Modal) ![]string {
	name := get_selected_action_name(modal)!
	mut args := ''
	if modal.arguments_inputs.len > 0 { args = modal.arguments_inputs[0].text.clone() }
	if args.len > 0 {
		modal.host.validate_json(&args) or { return error('Failed to parse action arguments as JSON: ' + err.msg()) }
	}
	modal.host.build_action(&name, &args, args.len > 0) or { return error('Failed to validate action arguments: ' + err.msg()) }
	return if args.len > 0 { [args] } else { []string{} }
}

pub fn validate_keystrokes(modal &Modal) ![]Keystroke {
	if modal.keystrokes.len == 0 { return error('Keystrokes cannot be empty') }
	return modal.keystrokes.clone()
}

pub fn validate_context(modal &Modal) ![]string {
	if modal.context_query.len == 0 { return []string{} }
	modal.host.parse_predicate(&modal.context_query) or { return error('Failed to parse key context: ' + err.msg()) }
	return [modal.context_query.clone()]
}

pub fn save(mut modal Modal, parent &KeymapEditor) !SaveOutcome {
	mut keys := validate_keystrokes(&modal)!
	for mut key in keys {
		key.has_key_char = false
		key.key_char = ''
	}
	context := validate_context(&modal)!
	args := validate_action_arguments(&modal)!
	mapping := ActionMapping{
		keystrokes:  keys
		context:     if context.len > 0 {
			context[0].clone()
		} else {
			''
		}
		has_context: context.len > 0
	}
	mut excluded := ?int(none)
	if !modal.creating { excluded = modal.editing_index }
	if conflict := conflicting_indices_for_mapping(&parent.conflicts, &mapping, excluded, &modal.host) {
		mut message := 'Your keybind would conflict with other actions'
		if conflict.first_conflict_index >= 0 && conflict.first_conflict_index < parent.keybindings.len {
			name := parent.keybindings[conflict.first_conflict_index].action_info.name.clone()
			message = 'Your keybind would conflict with the "${name}" action'
			if conflict.remaining_conflict_amount > 0 {
				message += ' and ${conflict.remaining_conflict_amount} other bindings'
			}
		} else {
			emit_modal(mut modal, Effect{ kind: .log_error, text: 'Could not find action in keybindings with index ${conflict.first_conflict_index}' })
		}
		value := warning(message)
		if modal.errors.len == 0 || modal.errors[0] != value {
			return SaveOutcome{ input_errors: [value] }
		}
	}
	action := get_selected_action_name(&modal)!
	info := new_action_information(&action, []SyntaxHighlightedText{}, &parent.actions, &parent.names)
	binding := if modal.creating {
		ProcessedBinding{ action_info: info }
	} else {
		modal.editing.clone()
	}
	mutation := modal.host.mutation_context(&modal.workspace)!
	token := start_modal_request(mut modal, Request{
		kind:          .save_binding
		target:        downgrade_handle(&modal.identity)
		workspace:     clone_weak(&modal.workspace)
		owners:        [
			clone_handle(&modal.filesystem),
			clone_handle(&mutation.keyboard_mapper),
		]
		binding:       binding
		mapping:       mapping
		arguments:     if args.len > 0 {
			args[0].clone()
		} else {
			''
		}
		has_arguments: args.len > 0
		create:        modal.creating
		aliases:       mutation.deprecated_aliases.clone()
		platform:      mutation.platform.clone()
		action_query:  modal.host.humanize_action(&action)
	})!
	return SaveOutcome{ started: true, token: token }
}

pub fn save_or_display_error(mut modal Modal, parent &KeymapEditor) bool {
	outcome := save(mut modal, parent) or {
		set_error(mut modal, input_error(err.msg()))
		return false
	}
	if outcome.input_errors.len > 0 {
		set_error(mut modal, outcome.input_errors[0].clone())
		return false
	}
	return outcome.started
}

pub fn detach_modal_mutations(mut modal Modal) RequestBatch {
	mut requests := []Request{}
	for i := modal.requests.len - 1; i >= 0; i-- {
		if modal.requests[i].kind == .save_binding {
			requests << modal.requests[i].clone()
			modal.requests.delete(i)
		}
	}
	requests.reverse_in_place()
	return RequestBatch{ values: requests }
}

pub fn complete_save(mut modal Modal, completion MutationCompletion, mut parent KeymapEditor) !bool {
	// Detached I/O has already completed. Weak lifetime gates only the UI continuation.
	if completion.kind != .save_binding || completion.target.id != modal.identity.id || !weak_alive(&completion.target) {
		return false
	}
	if parent.identity.id != modal.parent.id {
		return error('save completion received another keymap editor')
	}
	for i := modal.requests.len - 1; i >= 0; i-- {
		if modal.requests[i].token == completion.token && modal.requests[i].kind == .save_binding {
			modal.requests.delete(i)
		}
	}
	if !completion.succeeded {
		set_error(mut modal, input_error(completion.message.clone()))
		return false
	}
	parent.previous_edits = [PreviousEdit{ kind: .binding, mapping: completion.mapping.clone(), action_name: completion.action_name.clone(), fallback: parent.scroll_offset }]
	emit_modal(mut modal, Effect{ kind: .status_toast, text: 'Saved edits to the ${completion.humanized_name} action.', detail: 'check icon; small; success; dismiss button', weak_owners: [clone_weak(&modal.workspace)] })
	cancel(mut modal)
	return true
}

pub fn is_any_editor_showing_completions(modal &Modal) bool {
	if modal.focused_id !in modal.completions_ids { return false }
	if modal.focused_id == modal.context_input.id { return true }
	for value in modal.action_inputs { if value.id == modal.focused_id { return true } }
	for value in modal.arguments_inputs {
		if value.focus.id == modal.focused_id || value.editor.id == modal.focused_id { return true }
	}
	return false
}

pub fn modal_key_context() []string { return ['KeybindEditorModal'] }

pub fn key_context_internal(modal &Modal) []string {
	mut result := modal_key_context()
	if is_any_editor_showing_completions(modal) { result << 'showing_completions' }
	return result
}

pub fn modal_focus_next(mut modal Modal) {
	if is_any_editor_showing_completions(&modal) { return }
	modal.focused_id = focus_next(&modal.focus, modal.focused_id)
	emit_modal(mut modal, Effect{ kind: .focus, target: modal.focused_id })
}

pub fn modal_focus_prev(mut modal Modal) {
	if is_any_editor_showing_completions(&modal) { return }
	modal.focused_id = focus_previous(&modal.focus, modal.focused_id)
	emit_modal(mut modal, Effect{ kind: .focus, target: modal.focused_id })
}

pub fn confirm(mut modal Modal, parent &KeymapEditor) bool {
	return save_or_display_error(mut modal, parent)
}

pub fn cancel(mut modal Modal) {
	modal.dismissed = true
	emit_modal(mut modal, Effect{ kind: .dismiss_modal, target: modal.identity.id })
}

pub fn get_matching_bindings_count(modal &Modal, parent &KeymapEditor) int {
	if modal.keystrokes.len == 0 { return 0 }
	mut count := 0
	for i, binding in parent.keybindings {
		if !modal.creating && i == modal.editing_index { continue }
		if binding.mapped && keystrokes_match_exactly(&binding.info.binding.keystrokes, &modal.keystrokes) {
			count++
		}
	}
	return count
}

pub fn show_matching_bindings(mut modal Modal, mut parent KeymapEditor) ! {
	clear_action_query(mut parent)
	cancel(mut modal)
	parent.filter_state = .all
	parent.search_mode = SearchMode{ keystroke: true, exact: true }
	parent.keystroke_query = modal.keystrokes.clone()
	emit_editor(mut parent, Effect{ kind: .set_keystrokes, target: parent.keystroke_input.id, keystrokes: modal.keystrokes.clone() })
	on_query_changed(mut parent)!
}

pub fn render_modal(mut modal Modal, parent &KeymapEditor) !ModalRender {
	add_action_arguments_input(mut modal, parent)!
	count := get_matching_bindings_count(&modal, parent)
	mut actions := [Action.confirm, .cancel, .show_matching_bindings]
	if !is_any_editor_showing_completions(&modal) {
		actions << [Action.focus_next, .focus_previous]
	}
	mut owners := [clone_handle(&modal.keystroke_input), clone_handle(&modal.context_input)]
	owners << modal.action_inputs.clone()
	for args in modal.arguments_inputs { owners << clone_handle(&args.identity) }
	return ModalRender{
		owner:          downgrade_handle(&modal.identity)
		owners:         owners
		title:          if modal.creating {
			'Create Keybinding'
		} else {
			modal.editing.action_info.humanized_name.clone()
		}
		documentation:  if modal.creating {
			''
		} else {
			modal.editing.action_info.documentation.clone()
		}
		context:        key_context_internal(&modal)
		matching_label: if count == 0 {
			''
		} else {
			'There ' + if count == 1 { 'is 1 binding' } else { 'are ${count} bindings' } + ' with the same keystrokes.'
		}
		matching_count: count
		show_action:    modal.creating && modal.action_inputs.len > 0
		show_arguments: modal.arguments_inputs.len > 0
		errors:         modal.errors.clone()
		actions:        actions
		styles:         {
			'width':            '34rem'
			'elevation':        '3'
			'header':           'pb1.5; mb1; gap.5; border bottom variant'
			'section':          'vertical; gap2.5'
			'keystrokes_label': 'Edit Keystroke'
			'arguments_label':  'Edit Arguments'
			'matching_link':    'View; ArrowUpRight; small muted'
			'footer':           'Cancel; Save; horizontal gap1'
			'error':            'severity banner'
		}
	}
}

pub fn new_focus_state(actions &[]NativeHandle, keys &NativeHandle, args &[]ArgumentsEditor, context &NativeHandle) FocusState {
	mut handles := actions.clone()
	handles << clone_handle(keys)
	for arg in args { handles << clone_handle(&arg.focus) }
	handles << clone_handle(context)
	return FocusState{ handles: handles }
}

pub fn focused_index(state &FocusState, focused u64) ?int {
	for i, handle in state.handles { if handle.id == focused { return i } }
	return none
}

pub fn focus_index(state &FocusState, index int) u64 {
	if state.handles.len == 0 { return 0 }
	i := if index < 0 {
		state.handles.len - 1
	} else if index >= state.handles.len {
		0
	} else {
		index
	}
	return state.handles[i].id
}

pub fn focus_next(state &FocusState, focused u64) u64 {
	index := focused_index(state, focused) or { -1 }
	return focus_index(state, index + 1)
}

pub fn focus_previous(state &FocusState, focused u64) u64 {
	index := focused_index(state, focused) or { state.handles.len }
	return focus_index(state, index - 1)
}
