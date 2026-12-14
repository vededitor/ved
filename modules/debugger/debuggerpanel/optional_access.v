// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerpanel

// Borrowed accessors immediately clone owned optional payloads. Avoid using
// direct option projections for scalar reads: current V may drop that storage.
pub fn (value &Command) target_clone() ?Handle {
	if payload := value.target { return payload.clone() }
	return none
}

pub fn (value &Command) task_clone() ?Handle {
	if payload := value.task { return payload.clone() }
	return none
}

pub fn (value &Command) scenario_clone() ?Scenario {
	if payload := value.scenario { return payload.clone() }
	return none
}

pub fn (value &Command) context_clone() ?ScenarioContext {
	if payload := value.context { return payload.clone() }
	return none
}

pub fn (value &Command) provider_clone() ?DebuggerProvider {
	if payload := value.provider { return payload.clone() }
	return none
}

pub fn (value &CreateSession) parent_clone() ?Handle {
	if payload := value.parent { return payload.clone() }
	return none
}

pub fn (value &CreateDebugSession) parent_terminal_clone() ?Handle {
	if payload := value.parent_terminal { return payload.clone() }
	return none
}

pub fn (value &CreateDebugSession) serialized_layout_clone() ?string {
	if payload := value.serialized_layout { return payload.clone() }
	return none
}

pub fn (value &ResolveScenario) active_buffer_clone() ?Handle {
	if payload := value.active_buffer { return payload.clone() }
	return none
}

pub fn (value &BootSession) definition_clone() ?Definition {
	if payload := value.definition { return payload.clone() }
	return none
}

pub fn (value &BootSession) binary_clone() ?Binary {
	if payload := value.binary { return payload.clone() }
	return none
}

pub fn (value &PersistRequest) project_clone() ?Handle {
	if payload := value.project { return payload.clone() }
	return none
}

pub fn (value &PersistRequest) target_clone() ?Handle {
	if payload := value.target { return payload.clone() }
	return none
}

pub fn (value &PersistRequest) project_path_clone() ?ProjectPath {
	if payload := value.project_path { return payload.clone() }
	return none
}

pub fn (value &PersistRequest) scenario_clone() ?Scenario {
	if payload := value.scenario { return payload.clone() }
	return none
}

pub fn (value &PersistRequest) binary_clone() ?Binary {
	if payload := value.binary { return payload.clone() }
	return none
}

pub fn (value &PersistReply) handle_clone() ?Handle {
	if payload := value.handle { return payload.clone() }
	return none
}

pub fn (value &PersistReply) project_path_clone() ?ProjectPath {
	if payload := value.project_path { return payload.clone() }
	return none
}

pub fn persist_reply(handle ?Handle, path ?ProjectPath, metadata PersistReply) PersistReply {
	result := PersistReply{ handle: handle, project_path: path, found: metadata.found, flag: metadata.flag, text: metadata.text.clone() }
	drop_owned(metadata)
	return result
}

pub fn (value &Binding) running_clone() ?Handle {
	if payload := value.running { return payload.clone() }
	return none
}

pub fn (value &Binding) weak_running_clone() ?WeakHandle {
	if payload := value.weak_running { return payload.clone() }
	return none
}

pub fn (value &Node) focus_clone() ?Handle {
	if payload := value.focus { return payload.clone() }
	return none
}

pub fn (value &Node) entity_clone() ?Handle {
	if payload := value.entity { return payload.clone() }
	return none
}

pub fn entity_node(entity Handle) Node { return Node{ kind: .entity, entity: entity } }

pub fn (value &WidgetRequest) active_session_clone() ?DebugSession {
	if payload := value.active_session { return payload.clone() }
	return none
}

pub fn (value &WidgetRequest) running_clone() ?Handle {
	if payload := value.running { return payload.clone() }
	return none
}

pub fn (value &WidgetRequest) breakpoint_list_clone() ?Handle {
	if payload := value.breakpoint_list { return payload.clone() }
	return none
}
