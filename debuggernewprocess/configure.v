module debuggernewprocess

import sync.arc

pub fn suggested_label(request &DebugRequest, debugger &string, windows bool) string {
	if request.kind == .attach {
		return 'pid: ${request.process_id or { u32(4294967295) }} (${*debugger})'
	}
	mut path := request.program.clone()
	if windows { path = path.replace('\\', '/') }
	parts := path.split('/').filter(it.len > 0 && it != '.')
	label := if parts.len > 0 && parts.last() != '..' {
		parts.last().clone()
	} else {
		request.program.clone()
	}
	return '${label} (${*debugger})'
}

pub fn new_configure_mode(mut host Host) !ConfigureMode {
	program := allocate(Request{ call: .new_entity, kind: .input, text: 'ENV=Zed ~/bin/program --option', other: 'Program', flag: true, tab_index: 1 }, mut host)!
	cwd := allocate(Request{ call: .new_entity, kind: .input, text: 'Ex: $ZED_WORKTREE_ROOT', other: 'Working Directory', flag: true, tab_index: 2 }, mut host)!
	identity := allocate(Request{ call: .new_entity, kind: .modal }, mut host)!
	return ConfigureMode{ identity: identity, program: program, cwd: cwd }
}

pub fn (mode &ConfigureMode) clone() ConfigureMode {
	return ConfigureMode{ identity: mode.identity.clone(), program: mode.program.clone(), cwd: mode.cwd.clone(), stop_on_entry: mode.stop_on_entry, save_to_debug_json: mode.save_to_debug_json }
}

fn input_text(input &arc.Arc[Native], mut host Host) !string {
	response := host.invoke(Request{ call: .input_text, entity: input.get().id })!
	return response.text.clone()
}

fn input_empty(input &arc.Arc[Native], mut host Host) !bool {
	return host.invoke(Request{ call: .input_empty, entity: input.get().id })!.flag
}

pub fn (mut mode ConfigureMode) load(cwd string, mut host Host) ! {
	if input_empty(&mode.cwd, mut host)! {
		host.invoke(Request{ call: .set_input_text, entity: mode.cwd.get().id, text: cwd })!
	}
}

fn split_command(command &string, mut host Host) TaskTemplate {
	parts := host.split_posix(command) or { []string{} }
	mut index := 0
	mut environment := map[string]string{}
	for index < parts.len && parts[index].contains('=') {
		part := &parts[index]
		equal := part.index('=') or { 0 }
		environment[(*part)[..equal]] = (*part)[equal + 1..]
		index++
	}
	if index == parts.len { return TaskTemplate{ command: command.clone() } }
	program := parts[index].clone()
	return TaskTemplate{ command: program, env: environment, args: parts[index + 1..].clone() }
}

pub fn (mode &ConfigureMode) debug_request(windows bool, mut host Host) !DebugRequest {
	cwd_text := input_text(&mode.cwd, mut host)!
	cwd := if cwd_text.len == 0 { []string{} } else { [cwd_text.clone()] }
	command := input_text(&mode.program, mut host)!
	if windows { return DebugRequest{ kind: .launch, program: command, cwd: cwd } }
	parsed := split_command(&command, mut host)
	return DebugRequest{ kind: .launch, program: parsed.command.clone(), cwd: cwd, args: parsed.args.clone(), env: parsed.env.clone() }
}

pub fn (mut mode ConfigureMode) on_tab(mut host Host) ! {
	host.invoke(Request{ call: .focus_next })!
}

pub fn (mut mode ConfigureMode) on_tab_prev(mut host Host) ! {
	host.invoke(Request{ call: .focus_previous })!
}

pub fn new_attach_mode(debugger []string, workspace arc.Weak[Native], project arc.Arc[Native], mut host Host) !AttachMode {
	definition := ZedDebugConfig{ adapter: if debugger.len > 0 { debugger[0].clone() } else { '' }, label: 'Attach New Session Setup', request: DebugRequest{ kind: .attach }, stop_on_entry: false }
	picker := allocate(Request{ call: .new_entity, kind: .attach_picker, config: [definition.clone()], retained: [project], weak: [workspace], flag: false }, mut host)!
	host.invoke(Request{ call: .focus, entity: picker.get().id })!
	return AttachMode{ definition: definition, attach_picker: picker }
}

pub fn (mode &AttachMode) clone() AttachMode {
	return AttachMode{ definition: mode.definition.clone(), attach_picker: mode.attach_picker.clone() }
}

pub fn (mode &AttachMode) debug_request() DebugRequest { return DebugRequest{ kind: .attach } }

pub fn update_attach_picker(mut attach AttachMode, adapter &string, mut host Host, mut cx UiContext) ! {
	if *adapter != attach.definition.adapter {
		attach.definition = ZedDebugConfig{ adapter: adapter.clone(), label: attach.definition.label.clone(), request: attach.definition.request.clone(), stop_on_entry: attach.definition.stop_on_entry }
		response := host.invoke(Request{ call: .attach_update, entity: attach.attach_picker.get().id, text: adapter.clone() })!
		if !response.flag {
			cx.logs << 'Attach picker attempted to update config when in resolve Process ID mode'
		} else {
			host.invoke(Request{ call: .focus, entity: attach.attach_picker.get().id })!
		}
	}
	cx.notifications++
}

pub fn resolve_path(mut path TextBuffer, separator string, mut host Host) {
	if path.text.starts_with('~') {
		home_directory := host.home_dir()
		trimmed_path := unicode_trim(&path.text)
		path.text = home_directory + trimmed_path[1..]
	} else if path.text.starts_with('.' + separator) {
		path.text = '$ZED_WORKTREE_ROOT' + separator + path.text[1 + separator.len..]
	}
}

pub fn (mode NewProcessMode) focus_handle(mut host Host) !arc.Arc[Native] {
	return allocate(Request{ call: .new_focus }, mut host)
}
