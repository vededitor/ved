// SPDX-License-Identifier: GPL-3.0-or-later
module dapadapterregistry

import sync.arc
import json2
import modules.tasks.taskdebugformat

pub struct DebugAdapterName implements Owned, IClone, Drop {
mut:
	text arc.Arc[string] @[required]
}

pub fn name_from_string(text string) DebugAdapterName {
	return DebugAdapterName{ text: arc.new(text) }
}

pub fn name_from_borrowed(text &string) DebugAdapterName { return name_from_string(text.clone()) }

pub fn name_from_shared(text arc.Arc[string]) DebugAdapterName {
	return DebugAdapterName{ text: text }
}

pub fn into_shared(name DebugAdapterName) arc.Arc[string] { return name.text.clone() }

pub fn (name &DebugAdapterName) clone() DebugAdapterName {
	return DebugAdapterName{ text: name.text.clone() }
}

pub fn (mut name DebugAdapterName) drop() { name.text.drop() }

pub fn (name &'a DebugAdapterName) deref['a]() &'a string { return name.text.get() }

pub fn (name &'a DebugAdapterName) as_ref['a]() &'a string { return name.text.get() }

pub fn (name &'a DebugAdapterName) borrow['a]() &'a string { return name.text.get() }

pub fn (name &'a DebugAdapterName) borrow_shared['a]() &'a arc.Arc[string] { return &name.text }

pub fn (name &DebugAdapterName) str() string { return name.text.get().clone() }

pub fn (name &DebugAdapterName) to_json() string { return json2.encode(*name.text.get()) }

pub struct StdioProxy implements Owned, IClone {
pub:
	command   string
	arguments []string
}

pub struct TcpArguments implements Owned, IClone {
pub:
	host        taskdebugformat.IpAddress
	port        u16
	timeout     ?u64 @[json_null]
	stdio_proxy ?StdioProxy
}

pub fn tcp_from_proto(proto taskdebugformat.ProtoTcpHost) !TcpArguments {
	template := taskdebugformat.tcp_from_proto(proto)!
	host := template.host_address or { return error('missing host') }
	port := template.port or { return error('missing port') }
	return TcpArguments{ host: host, port: port, timeout: template.timeout }
}

pub fn (tcp &TcpArguments) to_proto() taskdebugformat.ProtoTcpHost {
	template := taskdebugformat.TcpArgumentsTemplate{ host_address: tcp.host, port: tcp.port, timeout: tcp.timeout }
	return template.to_proto()
}

pub enum RequestKind {
	launch
	attach
}

pub struct StartDebuggingRequestArgumentsRequest implements Copy {
pub:
	kind RequestKind
}

pub struct StartDebuggingRequestArguments implements Owned, IClone {
pub:
	configuration_json string = '{}'
	request            StartDebuggingRequestArgumentsRequest
}

pub struct DebugTaskDefinition implements Owned, IClone, Drop {
pub:
	label          arc.Arc[string]  @[required]
	adapter        DebugAdapterName @[required]
	config_json    string = '{}'
	tcp_connection ?taskdebugformat.TcpArgumentsTemplate
}

pub struct ProtoDebugTaskDefinition implements Owned {
pub:
	label          string
	adapter        string
	config         string
	tcp_connection ?taskdebugformat.ProtoTcpHost
}

pub fn (task &DebugTaskDefinition) to_scenario() taskdebugformat.DebugScenario {
	return taskdebugformat.DebugScenario{
		label:          task.label.get().clone()
		adapter:        task.adapter.str()
		config_json:    task.config_json.clone()
		tcp_connection: if tcp := task.tcp_connection {
			tcp.clone()
		} else {
			none
		}
	}
}

pub fn (task &DebugTaskDefinition) to_proto() ProtoDebugTaskDefinition {
	return ProtoDebugTaskDefinition{
		label:          task.label.get().clone()
		adapter:        task.adapter.str()
		config:         task.config_json.clone()
		tcp_connection: if tcp := task.tcp_connection {
			tcp.to_proto()
		} else {
			none
		}
	}
}

struct TemplateOption {
	value ?taskdebugformat.TcpArgumentsTemplate
}

fn task_tcp(proto &ProtoDebugTaskDefinition) !TemplateOption {
	if tcp := proto.tcp_connection {
		return TemplateOption{ value: taskdebugformat.tcp_from_proto(tcp.clone())! }
	}
	return TemplateOption{}
}

fn canonical_json(text &string) !string { return json2.encode(json2.decode[json2.Any](*text)!) }

pub fn task_from_proto(proto ProtoDebugTaskDefinition) !DebugTaskDefinition {
	config := canonical_json(&proto.config)!
	tcp := task_tcp(&proto)!
	return DebugTaskDefinition{ label: arc.new(proto.label.clone()), adapter: name_from_string(proto.adapter.clone()), config_json: config, tcp_connection: tcp.value }
}

pub struct DebugAdapterBinary implements Owned, IClone {
pub:
	command      ?string @[json_null]
	arguments    []string
	envs         map[string]string
	cwd          ?string       @[json_null]
	connection   ?TcpArguments @[json_null]
	request_args StartDebuggingRequestArguments
}

pub struct EnvEntry implements Owned, IClone {
pub:
	key   string
	value string
}

pub struct ProtoDebugAdapterBinary implements Owned {
pub:
	command       ?string
	arguments     []string
	envs          []EnvEntry
	cwd           ?string
	connection    ?taskdebugformat.ProtoTcpHost
	launch_type   int
	configuration string
}

struct TcpOption {
	value ?TcpArguments
}

fn binary_tcp(binary &ProtoDebugAdapterBinary) !TcpOption {
	if tcp := binary.connection { return TcpOption{ value: tcp_from_proto(tcp.clone())! } }
	return TcpOption{}
}

pub fn binary_from_proto(binary ProtoDebugAdapterBinary) !DebugAdapterBinary {
	configuration := canonical_json(&binary.configuration)!
	connection := binary_tcp(&binary)!
	mut envs := map[string]string{}
	for entry in binary.envs { envs[entry.key.clone()] = entry.value.clone() }
	return DebugAdapterBinary{
		command:      if command := binary.command {
			command.clone()
		} else {
			none
		}
		arguments:    binary.arguments.clone()
		envs:         envs
		cwd:          if cwd := binary.cwd {
			cwd.clone()
		} else {
			none
		}
		connection:   connection.value
		request_args: StartDebuggingRequestArguments{
			configuration_json: configuration
			request:            StartDebuggingRequestArgumentsRequest{
				kind: if binary.launch_type == 1 {
					.launch
				} else {
					.attach
				}
			}
		}
	}
}

pub fn (binary &DebugAdapterBinary) to_proto() ProtoDebugAdapterBinary {
	mut envs := []EnvEntry{}
	for key, value in binary.envs { envs << EnvEntry{ key: key.clone(), value: value.clone() } }
	return ProtoDebugAdapterBinary{
		command:       if command := binary.command {
			command.clone()
		} else {
			none
		}
		arguments:     binary.arguments.clone()
		envs:          envs
		cwd:           if cwd := binary.cwd {
			cwd.clone()
		} else {
			none
		}
		connection:    if tcp := binary.connection { tcp.to_proto() } else { none }
		launch_type:   if binary.request_args.request.kind == .attach {
			0
		} else {
			1
		}
		configuration: binary.request_args.configuration_json.clone()
	}
}

pub struct AdapterVersion implements Owned, IClone {
pub:
	tag_name string
	url      string
}

pub enum DownloadedFileKind {
	vsix
	gzip_tar
	zip
}

pub struct DownloadedFileType implements Owned {
pub:
	kind DownloadedFileKind
}

pub fn (task &DebugTaskDefinition) clone() DebugTaskDefinition {
	return DebugTaskDefinition{ label: task.label.clone(), adapter: task.adapter.clone(), config_json: task.config_json.clone(), tcp_connection: if tcp := task.tcp_connection {
		tcp.clone()
	} else {
		none
	} }
}

pub fn (mut task DebugTaskDefinition) drop() {
	task.label.drop()
	task.adapter.drop()
	unsafe { task.config_json.free() }
}
