// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

fn target_from_binding(existing &ProcessedBinding) BindingTarget {
	args := if existing.action_info.arguments.len > 0 {
		existing.action_info.arguments[0].text.clone()
	} else {
		''
	}
	return BindingTarget{
		context:       if existing.mapped {
			existing.info.context.text.clone()
		} else {
			''
		}
		has_context:   existing.mapped && existing.info.context.local_context
		keystrokes:    keystrokes(existing)
		action_name:   existing.action_info.name.clone()
		arguments:     args
		has_arguments: existing.action_info.arguments.len > 0
	}
}

pub fn mutation_context_from_request(request &Request) !MutationContext {
	if request.owners.len < 2 {
		return error('mutation request requires filesystem and keyboard mapper owners')
	}
	return MutationContext{ filesystem: clone_handle(&request.owners[0]), keyboard_mapper: clone_handle(&request.owners[1]), deprecated_aliases: request.aliases.clone(), platform: request.platform.clone() }
}

pub fn save_keybinding_update(create bool, existing ProcessedBinding, mapping &ActionMapping, arguments ?string, context &MutationContext, host &Host) ! {
	contents := host.load_keymap(&context.filesystem) or { return error('Failed to load keymap file: ' + err.msg()) }
	indent := host.infer_indent(&contents)
	operation := BindingOperation{ kind: if create { .add } else { .replace }, target: target_from_binding(&existing), source: BindingTarget{ context: mapping.context.clone(), has_context: mapping.has_context, keystrokes: mapping.keystrokes.clone(), action_name: existing.action_info.name.clone(), arguments: arguments or { '' }, has_arguments: arguments != none }, target_source: keybind_source(&existing) or { KeybindSource.user } }
	telemetry := host.operation_telemetry(&operation, &context.platform)
	updated := host.update_keymap(&operation, &contents, indent, context) or { return error('Could not save updated keybinding: ' + err.msg()) }
	host.write_keymap(&context.filesystem, &updated) or { return error('Failed to write keymap file: ' + err.msg()) }
	effect := Effect{ kind: .telemetry, text: 'Keybinding Updated', detail: telemetry.new_keybinding + '\n' + telemetry.removed_keybinding + '\n' + telemetry.source }
	host.apply_effect(&effect)!
}

pub fn remove_keybinding(existing ProcessedBinding, context &MutationContext, host &Host) ! {
	if !existing.mapped { return error('Cannot remove a keybinding that does not exist') }
	contents := host.load_keymap(&context.filesystem) or { return error('Failed to load keymap file: ' + err.msg()) }
	indent := host.infer_indent(&contents)
	operation := BindingOperation{ kind: .remove, target: target_from_binding(&existing), target_source: keybind_source(&existing) or { KeybindSource.user } }
	telemetry := host.operation_telemetry(&operation, &context.platform)
	updated := host.update_keymap(&operation, &contents, indent, context) or { return error('Failed to update keybinding: ' + err.msg()) }
	host.write_keymap(&context.filesystem, &updated) or { return error('Failed to write keymap file: ' + err.msg()) }
	effect := Effect{ kind: .telemetry, text: 'Keybinding Removed', detail: telemetry.new_keybinding + '\n' + telemetry.removed_keybinding + '\n' + telemetry.source }
	host.apply_effect(&effect)!
}

pub fn load_json_language(workspace WeakHandle, host &Host) !NativeHandle {
	name := 'JSON'
	grammar := 'tree_sitter_json'
	return host.load_language(&workspace, &name) or {
		effect := Effect{ kind: .log_error, text: 'Failed to load JSON language: ' + err.msg() }
		host.apply_effect(&effect) or {}
		return host.fallback_language(&name, &grammar)
	}
}

pub fn load_keybind_context_language(workspace WeakHandle, host &Host) !NativeHandle {
	name := 'Zed Keybind Context'
	grammar := 'tree_sitter_rust'
	return host.load_language(&workspace, &name) or {
		effect := Effect{ kind: .log_error, text: 'Failed to load Zed Keybind Context language: ' + err.msg() }
		host.apply_effect(&effect) or {}
		return host.fallback_language(&name, &grammar)
	}
}

pub fn create_temp_buffer(temp_dir ?string, file_name string, project WeakHandle, filesystem NativeHandle, host &Host) !TempBuffer {
	mut dirs := []NativeHandle{}
	supplied := temp_dir != none
	mut directory := temp_dir or { '' }
	if !supplied {
		backup := host.create_temp_directory() or { return error('Failed to create backing file: Failed to create temporary directory: ' + err.msg()) }
		directory = backup.path.clone()
		dirs << clone_handle(&backup.owner)
	}
	path := directory.trim_right('/') + '/' + file_name
	host.create_file(&filesystem, &path, true, true) or { return error('Failed to create backing file: Failed to create temporary file: ' + err.msg()) }
	buffer := host.open_buffer(&project, &path) or { return error('Failed to create buffer: ' + err.msg()) }
	return TempBuffer{ buffer: buffer, backup_dirs: dirs, path: path }
}

fn mutation_completion(request &Request, succeeded bool, message string) MutationCompletion {
	return MutationCompletion{ token: request.token, kind: request.kind, target: clone_weak(&request.target), workspace: clone_weak(&request.workspace), succeeded: succeeded, message: message, mapping: request.mapping.clone(), action_name: request.binding.action_info.name.clone(), humanized_name: request.action_query.clone() }
}

pub fn execute_mutation_request(request Request, host &Host) MutationCompletion {
	// The detached future owns filesystem, mapper, aliases and binding. Expiry of the
	// originating UI is deliberately not checked until the separate UI completion.
	if request.kind !in [.save_binding, .remove_binding] {
		return mutation_completion(&request, false, 'request is not a keybinding mutation')
	}
	context := mutation_context_from_request(&request) or { return mutation_completion(&request, false, err.msg()) }
	if request.kind == .remove_binding {
		remove_keybinding(request.binding.clone(), &context, host) or { return mutation_completion(&request, false, err.msg()) }
		return mutation_completion(&request, true, '')
	}
	mut args := ?string(none)
	if request.has_arguments { args = request.arguments.clone() }
	save_keybinding_update(request.create, request.binding.clone(), &request.mapping, args, &context, host) or { return mutation_completion(&request, false, err.msg()) }
	return mutation_completion(&request, true, '')
}
