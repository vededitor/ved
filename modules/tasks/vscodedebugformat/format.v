// Zed crates/task/src/vscode_debug_format.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1182.
module vscodedebugformat

import modules.tasks.taskcore
import json2
import log

// TODO support preLaunchTask linkage with other tasks.
pub struct VsCodeDebugTaskDefinition {
pub:
	task_type string
	name string
	port ?u16
	other_attributes json2.Any
}
pub struct VsCodeDebugTaskFile {
pub:
	version ?string
	configurations []VsCodeDebugTaskDefinition
}
pub struct TcpArgumentsTemplate { pub: port ?u16; host ?string; timeout ?u64 }
pub struct DebugScenario {
pub:
	label string
	adapter string
	tcp_connection ?TcpArgumentsTemplate
	config json2.Any
}
pub struct DebugTaskFile { pub: templates []DebugScenario }

// Serde flatten is represented by an owned JSON object after removing the
// known fields; decoding and replacing never retain a borrow of the input.
pub fn decode(input &string) !VsCodeDebugTaskFile {
	root := json2.decode[map[string]json2.Any](input.clone())!
	configs := root['configurations'] or { return error('missing configurations') }
	if configs !is []json2.Any { return error('configurations must be an array') }
	mut definitions := []VsCodeDebugTaskDefinition{}
	for raw in configs {
		if raw !is map[string]json2.Any { return error('configuration must be an object') }
		mut attrs := raw.as_map()
		kind := attrs['type'] or { return error('missing type') }
		name := attrs['name'] or { return error('missing name') }
		if kind !is string || name !is string { return error('invalid name or type') }
		mut port := ?u16(none)
		if value := attrs['port'] {
			if value !is json2.Null { port = json2.decode[u16](json2.encode(value))! }
		}
		attrs.delete('type')
		attrs.delete('name')
		attrs.delete('port')
		definitions << VsCodeDebugTaskDefinition{task_type: kind.clone(), name: name.clone(), port: port, other_attributes: json2.Any(attrs)}
	}
	mut version := ?string(none)
	if value := root['version'] {
		if value is string { version = value.clone() }
		else if value !is json2.Null { return error('invalid version') }
	}
	return VsCodeDebugTaskFile{version: version, configurations: definitions}
}
pub fn (definition VsCodeDebugTaskDefinition) try_to_zed(replacer &taskcore.EnvVariableReplacer) !DebugScenario {
	label := replacer.replace(&definition.name)
	mut config := replacer.replace_value(definition.other_attributes)
	adapter := task_type_to_adapter_name(&definition.task_type)
	mut port := definition.port
	if config is map[string]json2.Any && adapter == 'JavaScript' {
		mut attributes := config.as_map()
		attributes['type'] = json2.Any(definition.task_type.clone())
		if p := port { attributes['port'] = json2.Any(int(p)); port = none }
		config = json2.Any(attributes)
	}
	return DebugScenario{
		label: label
		adapter: adapter
		tcp_connection: if p := port { ?TcpArgumentsTemplate(TcpArgumentsTemplate{port: p}) } else { none }
		config: config
	}
}
pub fn try_from(file VsCodeDebugTaskFile) !DebugTaskFile {
	replacer := taskcore.new_replacer({
		'workspaceFolder': 'ZED_WORKTREE_ROOT'
		'relativeFile': 'ZED_RELATIVE_FILE'
		'file': 'ZED_FILE'
	}).with_commands({'pickMyProcess': 'ZED_PICK_PROCESS_ID'})
	mut templates := []DebugScenario{}
	for i in 0 .. file.configurations.len {
		definition := file.configurations[i]
		scenario := definition.try_to_zed(&replacer) or { log.error(err.msg()); continue }
		templates << scenario
	}
	return DebugTaskFile{templates: templates}
}
pub fn task_type_to_adapter_name(task_type &string) string {
	return match *task_type {
		'pwa-node', 'node', 'node-terminal', 'chrome', 'pwa-chrome', 'edge', 'pwa-edge', 'msedge', 'pwa-msedge' { 'JavaScript' }
		'go' { 'Delve' }
		'php' { 'Xdebug' }
		'cppdbg', 'lldb' { 'CodeLLDB' }
		'debugpy' { 'Debugpy' }
		'rdbg' { 'rdbg' }
		else { task_type.clone() }
	}
}
