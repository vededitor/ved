// SPDX-License-Identifier: GPL-3.0-or-later
module taskdebugformat

import json2
import net

pub struct TcpArgumentsTemplate implements Owned, IClone {
pub:
	port ?u16 @[json_null]
	host_address ?IpAddress @[json: 'host'; json_null]
	timeout ?u64 @[json_null]
}

pub struct ProtoTcpHost implements IClone {
pub:
	port ?u32
	host ?string
	timeout ?u64
}

pub fn (tcp &TcpArgumentsTemplate) host() string {
	return if host := tcp.host_address { host.str() } else { '127.0.0.1' }
}

// IpAddr is Copy in Rust. Canonical bytes in fixed storage preserve that
// ownership behavior without optional owning-string cleanup or shared aliases.
pub struct IpAddress implements Copy {
mut:
	bytes [45]u8
	length int
}

pub fn (address &IpAddress) str() string { return address.bytes[..address.length].bytestr() }
pub fn (address &IpAddress) to_json() string { return json2.encode(address.str()) }
pub fn (mut address IpAddress) from_json_string(text string) ! { address = parse_ip(&text)! }

fn parse_ip(value &string) !IpAddress {
	canonical := canonical_ip(value)!
	if canonical.len > 45 { return error('invalid IP address length') }
	mut address := IpAddress{length: canonical.len}
	for i, byte in canonical { address.bytes[i] = byte }
	return address
}

fn canonical_ip(value &string) !string {
	if value.contains(':') { return net.canonical_ipv6(*value)! }
	parts := value.split('.')
	if parts.len != 4 { return error('invalid IP address') }
	for part in parts {
		if part.len == 0 || part.len > 3 || (part.len > 1 && part[0] == `0`) { return error('invalid IPv4 address') }
		for c in part { if c < `0` || c > `9` { return error('invalid IPv4 address') } }
		if part.int() > 255 { return error('invalid IPv4 address') }
	}
	return value.clone()
}

pub fn tcp_from_proto(proto ProtoTcpHost) !TcpArgumentsTemplate {
	return tcp_from_wire(&proto)!
}

fn tcp_from_wire(proto &ProtoTcpHost) !TcpArgumentsTemplate {
	if port := proto.port { if port > 65535 { return error('TCP port does not fit u16') } }
	return TcpArgumentsTemplate{
		port: if port := proto.port { u16(port) } else { none }
		host_address: if host := proto.host { parse_ip(&host)! } else { none }
		timeout: proto.timeout
	}
}

pub fn (tcp &TcpArgumentsTemplate) to_proto() ProtoTcpHost {
	return ProtoTcpHost{
		port: if port := tcp.port { u32(port) } else { none }
		host: if host := tcp.host_address { host.str() } else { none }
		timeout: tcp.timeout
	}
}

pub struct AttachRequest implements Owned, IClone {
pub:
	process_id ?u32 @[json_null]
}

pub fn deserialize_attach(encoded &string) !AttachRequest {
	helper := json2.decode[AttachRequest](*encoded)!
	if helper.process_id == none { return error('process_id is required') }
	return helper
}

pub struct LaunchRequest implements IClone {
pub:
	program string @[required]
	cwd ?string @[json_null]
	args []string
	env map[string]string
}

pub fn (launch &LaunchRequest) env_json() json2.Any {
	mut values := map[string]json2.Any{}
	for key, value in launch.env { values[key] = json2.Any(value.clone()) }
	return values
}

pub type DebugRequest = LaunchRequest | AttachRequest
pub struct ProtoDebugRequest {
pub:
	request ?DebugRequest
}

pub fn to_proto(request &DebugRequest) ProtoDebugRequest {
	return match request {
		LaunchRequest { proto_from_launch(LaunchRequest{program: request.program.clone(), cwd: if cwd := request.cwd { cwd.clone() } else { none }, args: request.args.clone(), env: request.env.clone()}) }
		AttachRequest {
			assert request.process_id != none, 'The process ID to be already filled out.'
			proto_from_attach(AttachRequest{process_id: request.process_id})
		}
	}
}

fn proto_from_launch(launch LaunchRequest) ProtoDebugRequest {
	payload := DebugRequest(launch)
	return ProtoDebugRequest{request: payload}
}

fn proto_from_attach(attach AttachRequest) ProtoDebugRequest {
	payload := DebugRequest(attach)
	return ProtoDebugRequest{request: payload}
}

pub fn from_proto(proto ProtoDebugRequest) !DebugRequest {
	request := proto.request or { return error('Missing debug request') }
	return match request { LaunchRequest { DebugRequest(LaunchRequest{program: request.program.clone(), cwd: if cwd := request.cwd { cwd.clone() } else { none }, args: request.args.clone(), env: request.env.clone()}) } AttachRequest { DebugRequest(AttachRequest{process_id: request.process_id}) } }
}

pub fn from_launch(launch LaunchRequest) DebugRequest { return launch }
pub fn from_attach(attach AttachRequest) DebugRequest { return attach }

pub fn serialize_request(request &DebugRequest) !string {
	encoded := match request { LaunchRequest { json2.encode(request) } AttachRequest { json2.encode(request) } }
	mut fields := json2.decode[map[string]json2.Any](encoded)!
	fields['request'] = json2.Any(match request { LaunchRequest { 'launch' } AttachRequest { 'attach' } })
	return json2.encode(fields)
}

pub fn deserialize_request(encoded &string) !DebugRequest {
	fields := json2.decode[map[string]json2.Any](*encoded)!
	request := fields['request'] or { return error('missing request tag') }
	return match request.str() {
		'launch' { DebugRequest(json2.decode[LaunchRequest](*encoded)!) }
		'attach' { DebugRequest(deserialize_attach(encoded)!) }
		else { return error('unknown debug request') }
	}
}

pub enum RequestKind { launch attach }

// Rust Request derives Clone, not Copy. Preserve its ownership contract even
// when the discriminant is the only stored value.
pub struct Request implements Owned, IClone {
pub:
	kind RequestKind
}

pub fn (request &Request) str() string {
	return match request.kind { .launch { 'Launch' } .attach { 'Attach' } }
}

pub fn (request &Request) to_json() string { return json2.encode(request.str()) }

pub fn deserialize_request_kind(encoded &string) !Request {
	value := json2.decode[string](*encoded)!
	kind := match value { 'Launch' { RequestKind.launch } 'Attach' { RequestKind.attach } else { return error('unknown request kind') } }
	return Request{kind: kind}
}

pub struct ZedDebugConfig {
pub:
	label string
	adapter string
	request DebugRequest
	stop_on_entry ?bool
}

pub struct TaskTemplate implements IClone {
pub:
	label string
	command string
	args []string
	env map[string]string
	// The typed sibling adapter retains additional task-template settings.
	json string
}

pub struct BuildTemplate {
pub:
	task_template TaskTemplate
	locator_name ?string
}

pub type BuildTaskDefinition = string | BuildTemplate

pub fn deserialize_build(encoded &string) !BuildTaskDefinition {
	value := json2.decode[json2.Any](*encoded)!
	if value is string { return value.clone() }
	if value !is map[string]json2.Any { return error('build task must be a name or object') }
	mut fields := json2.decode[map[string]json2.Any](*encoded)!
	helper_input := json2.decode[BuildHelper](*encoded)!
	fields['label'] = json2.Any(if label := helper_input.label { label.clone() } else { 'debug-build' })
	adjusted := json2.encode(fields)
	helper := json2.decode[TaskTemplateWire](adjusted)!
	return BuildTemplate{task_template: TaskTemplate{label: helper.label.clone(), command: helper.command.clone(), args: helper.args.clone(), env: helper.env.clone(), json: adjusted}}
}

struct BuildHelper {
	label ?string
	command string @[required]
}

struct TaskTemplateWire {
	label string @[required]
	command string @[required]
	args []string
	env map[string]string
}

pub fn serialize_build(build &BuildTaskDefinition) string {
	return match build {
		string { json2.encode(build) }
		BuildTemplate {
			if build.task_template.json.len > 0 { build.task_template.json.clone() }
			else { json2.encode(TaskTemplateWire{label: build.task_template.label.clone(), command: build.task_template.command.clone(), args: build.task_template.args.clone(), env: build.task_template.env.clone()}) }
		}
	}
}

pub struct DebugScenario {
pub:
	adapter string
	label string
	build ?BuildTaskDefinition
	// Arbitrary adapter configuration is a validated, owned JSON object.
	config_json string = '{}'
	tcp_connection ?TcpArgumentsTemplate
}

pub struct DebugTaskFile {
pub:
	scenarios []DebugScenario
}

struct ScenarioWire {
	adapter string @[required]
	label string @[required]
	build ?json2.Any
	tcp_connection ?ProtoTcpHost
}

struct BuildOption { value ?BuildTaskDefinition }
struct TcpOption { value ?TcpArgumentsTemplate }

fn scenario_build(wire &ScenarioWire) !BuildOption {
	if value := wire.build {
		if value is json2.Null { return BuildOption{} }
		text := json2.encode(&value)
		return BuildOption{value: deserialize_build(&text)!}
	}
	return BuildOption{}
}

fn scenario_tcp(wire &ScenarioWire) !TcpOption {
	if connection := wire.tcp_connection {
		return TcpOption{value: tcp_from_wire(&connection)!}
	}
	return TcpOption{}
}

pub fn deserialize_scenario(encoded &string) !DebugScenario {
	wire := json2.decode[ScenarioWire](*encoded)!
	mut fields := json2.decode[map[string]json2.Any](*encoded)!
	fields.delete('adapter'); fields.delete('label'); fields.delete('build'); fields.delete('tcp_connection')
	return DebugScenario{adapter: wire.adapter.clone(), label: wire.label.clone(), build: (scenario_build(&wire)!).value, config_json: json2.encode(fields), tcp_connection: (scenario_tcp(&wire)!).value}
}

pub fn (scenario &DebugScenario) serialize() !string {
	mut fields := json2.decode[map[string]json2.Any](scenario.config_json)!
	fields['adapter'] = json2.Any(scenario.adapter.clone())
	fields['label'] = json2.Any(scenario.label.clone())
	if build := scenario.build { fields['build'] = json2.decode[json2.Any](serialize_build(&build))! }
	if tcp := scenario.tcp_connection { fields['tcp_connection'] = json2.decode[json2.Any](json2.encode(tcp))! }
	return json2.encode(fields)
}

pub fn deserialize_task_file(encoded &string) !DebugTaskFile {
	values := json2.decode[[]json2.Any](*encoded)!
	mut scenarios := []DebugScenario{}
	for value in values { text := json2.encode(value); scenarios << deserialize_scenario(&text)! }
	return DebugTaskFile{scenarios: scenarios}
}

struct ConfigWire {
	label string @[required]
	adapter string @[required]
	stop_on_entry ?bool
}

pub fn deserialize_config(encoded &string) !ZedDebugConfig {
	wire := json2.decode[ConfigWire](*encoded)!
	return ZedDebugConfig{label: wire.label.clone(), adapter: wire.adapter.clone(), request: deserialize_request(encoded)!, stop_on_entry: wire.stop_on_entry}
}

pub fn (config &ZedDebugConfig) serialize() !string {
	mut fields := json2.decode[map[string]json2.Any](serialize_request(&config.request)!)!
	fields['label'] = json2.Any(config.label.clone())
	fields['adapter'] = json2.Any(config.adapter.clone())
	if stop := config.stop_on_entry { fields['stop_on_entry'] = json2.Any(stop) }
	return json2.encode(fields)
}

pub fn (file &DebugTaskFile) serialize() !string {
	mut entries := []string{}
	for scenario in file.scenarios { entries << scenario.serialize()! }
	return '[' + entries.join(',') + ']'
}

pub fn deserialize_tcp(encoded &string) !TcpArgumentsTemplate {
	wire := json2.decode[ProtoTcpHost](*encoded)!
	return tcp_from_wire(&wire)!
}
