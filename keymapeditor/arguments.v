// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

pub fn arguments_focus_handle(editor &ArgumentsEditor) NativeHandle {
	return clone_handle(&editor.focus)
}

pub fn new_arguments_editor(name string, arguments ?string, temp_dir ?string, workspace WeakHandle, host &Host) !ArgumentsEditor {
	resources := host.arguments_resources()!
	had_arguments := arguments != none
	text := arguments or { '' }
	placeholder := if had_arguments { '' } else { 'Action Arguments' }
	configure := Effect{ kind: .configure_editor, target: resources.editor.id, text: text.clone(), detail: 'auto-height unbounded; minimum 1 line; read only; placeholder=' + placeholder }
	host.apply_effect(&configure)!
	request_path := temp_dir or { '' }
	mut request := Request{ kind: .create_arguments_buffer, target: downgrade_handle(&resources.identity), workspace: clone_weak(&workspace), action_query: name.clone(), path: request_path, arguments: text.clone(), has_arguments: had_arguments, token: 1 }
	request.leases << host.start_request(&request)!
	return ArgumentsEditor{ identity: clone_handle(&resources.identity), focus: clone_handle(&resources.focus), workspace: workspace, editor: clone_handle(&resources.editor), text: text, placeholder: placeholder, requests: [request], effects: [configure] }
}

pub fn set_editor_text(mut editor ArgumentsEditor, arguments ?string) {
	if value := arguments {
		editor.text = value.clone()
		editor.placeholder = ''
		return
	}
	// A schema-derived default is still an upstream TODO.
	editor.text = ''
	editor.placeholder = 'Action Arguments'
}

pub fn arguments_focus_in(mut editor ArgumentsEditor, host &Host) ! {
	effect := Effect{ kind: .focus, target: editor.editor.id }
	host.apply_effect(&effect)!
	editor.effects << effect
}

fn failed_arguments_completion(request &Request, message string, host &Host) !ArgumentsCompletion {
	language := load_json_language(clone_weak(&request.workspace), host)!
	log := Effect{ kind: .log_error, text: message.clone() }
	host.apply_effect(&log)!
	return ArgumentsCompletion{ token: request.token, target: clone_weak(&request.target), message: message, languages: [language] }
}

fn arguments_completion_from_buffer(request &Request, buffer TempBuffer, project &WeakHandle, host &Host) !ArgumentsCompletion {
	native_editor := host.allocate(.editor)!
	mut projects := []NativeHandle{}
	if upgraded := upgrade_handle(project) { projects << upgraded }
	mut captures := [clone_handle(&buffer.buffer)]
	captures << projects.clone()
	configure := Effect{
		kind:   .configure_editor
		target: native_editor.id
		text:   request.arguments.clone()
		detail: 'full; scale UI=true; active line background=false; size by content; wheel zoom=false; searchable=false; scrollbars=false; minimap=false; predictions=false; gutter=false; placeholder=' + if request.has_arguments {
			''
		} else {
			'Action Arguments'
		}
		owners: captures
	}
	host.apply_effect(&configure)!
	return ArgumentsCompletion{ token: request.token, target: clone_weak(&request.target), succeeded: true, editors: [native_editor], buffers: [buffer], projects: projects }
}

pub fn execute_arguments_buffer_request(request Request, host &Host) !ArgumentsCompletion {
	if request.kind != .create_arguments_buffer {
		return error('request is not an action arguments load')
	}
	// Project and filesystem acquisition belongs to the detached future. Failures
	// leave the initial read-only editor present and install a fallback language.
	project := host.project_for_workspace(&request.workspace) or { return failed_arguments_completion(&request, err.msg(), host) }
	filesystem := host.workspace_filesystem(&request.workspace) or { return failed_arguments_completion(&request, err.msg(), host) }
	file_name := host.normalized_action_file_name(&request.action_query)
	mut directory := ?string(none)
	if request.path.len > 0 { directory = request.path.clone() }
	buffer := create_temp_buffer(directory, file_name, clone_weak(&project), filesystem, host) or { return failed_arguments_completion(&request, 'Failed to create temporary buffer for action arguments. Auto-complete will not work: ' + err.msg(), host) }
	return arguments_completion_from_buffer(&request, buffer, &project, host) or { return failed_arguments_completion(&request, err.msg(), host) }
}

pub fn complete_arguments_load(mut editor ArgumentsEditor, completion ArgumentsCompletion, was_focused bool, host &Host) !bool {
	if editor.requests.len == 0 || editor.requests[0].token != completion.token || completion.target.id != editor.identity.id || !weak_alive(&completion.target) {
		return false
	}
	if completion.succeeded {
		if completion.editors.len != 1 || completion.buffers.len != 1 {
			return error('incomplete arguments editor result')
		}
		if was_focused {
			effect := Effect{ kind: .focus, target: completion.editors[0].id }
			host.apply_effect(&effect)!
			editor.effects << effect
		}
		editor.editor = clone_handle(&completion.editors[0])
		editor.buffers = [clone_handle(&completion.buffers[0].buffer)]
		editor.projects = completion.projects.clone()
		editor.backup_temp_dirs = completion.buffers[0].backup_dirs.clone()
		editor.read_only = false
	} else {
		if completion.languages.len != 1 {
			return error('arguments fallback requires JSON language')
		}
		editor.languages = completion.languages.clone()
		effect := Effect{ kind: .configure_editor, target: editor.editor.id, detail: 'set singleton buffer language; JSON fallback', owners: completion.languages.clone() }
		host.apply_effect(&effect)!
		editor.effects << effect
	}
	editor.is_loading = false
	editor.requests.clear()
	return true
}

pub fn complete_arguments_buffer(mut editor ArgumentsEditor, token u64, buffer TempBuffer, was_focused bool, host &Host) !bool {
	if editor.requests.len == 0 || editor.requests[0].token != token { return false }
	project := host.project_for_workspace(&editor.workspace)!
	completion := arguments_completion_from_buffer(&editor.requests[0], buffer, &project, host)!
	return complete_arguments_load(mut editor, completion, was_focused, host)
}

pub fn fail_arguments_buffer(mut editor ArgumentsEditor, token u64, message string, host &Host) !bool {
	if editor.requests.len == 0 || editor.requests[0].token != token { return false }
	completion := failed_arguments_completion(&editor.requests[0], message, host)!
	return complete_arguments_load(mut editor, completion, false, host)
}

pub fn execute_arguments_request(mut editor ArgumentsEditor, token u64, was_focused bool, host &Host) !bool {
	if editor.requests.len == 0 || editor.requests[0].token != token { return false }
	completion := execute_arguments_buffer_request(editor.requests[0].clone(), host)!
	return complete_arguments_load(mut editor, completion, was_focused, host)
}

pub fn render_arguments(mut editor ArgumentsEditor, focused bool, font_weight string, host &Host) !ArgumentsRender {
	border := if editor.is_loading {
		'border_disabled'
	} else if focused {
		'border_focused'
	} else {
		'border_variant'
	}
	style := Effect{
		kind:   .configure_editor
		target: editor.editor.id
		detail: 'font-size=.875rem; line-height=1.2; font-weight=' + font_weight + '; text=' + if editor.is_loading {
			'text_disabled'
		} else {
			'default'
		}
	}
	host.apply_effect(&style)!
	editor.effects << style
	mut owners := [clone_handle(&editor.editor), clone_handle(&editor.focus)]
	owners << editor.buffers.clone()
	owners << editor.projects.clone()
	owners << editor.languages.clone()
	owners << editor.backup_temp_dirs.clone()
	return ArgumentsRender{
		owners:     owners
		border:     border
		loading:    editor.is_loading
		text_style: {
			'font_size':   '.875rem'
			'font_weight': font_weight
			'line_height': '1.2'
			'color':       if editor.is_loading { 'text_disabled' } else { 'default' }
		}
		styles:     {
			'min_height': '8'
			'min_width':  '48'
			'padding_x':  '2'
			'grow':       '1'
			'rounded':    'md'
			'background': 'editor_background'
			'border':     '1'
		}
	}
}
