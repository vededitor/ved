// SPDX-License-Identifier: GPL-3.0-or-later
module dapadapterregistry

import json2

pub fn (request &StartDebuggingRequestArgumentsRequest) to_json() string {
	return json2.encode(request.kind.str())
}

pub fn (mut request StartDebuggingRequestArgumentsRequest) from_json_string(text string) ! {
	request = StartDebuggingRequestArgumentsRequest{
		kind: match text {
			'launch' { RequestKind.launch }
			'attach' { RequestKind.attach }
			else { return error('invalid startDebugging request kind') }
		}
	}
}

struct StartArgumentsWire {
	configuration json2.Any @[required]
	request       StartDebuggingRequestArgumentsRequest @[required]
}

pub fn (arguments &StartDebuggingRequestArguments) serialize() !string {
	wire := StartArgumentsWire{
		configuration: json2.decode[json2.Any](arguments.configuration_json)!
		request:       arguments.request
	}
	return json2.encode(wire)
}

pub fn (arguments &StartDebuggingRequestArguments) to_json() string {
	return arguments.serialize() or { panic(err) }
}

pub fn deserialize_start_arguments(encoded &string) !StartDebuggingRequestArguments {
	fields := json2.decode[map[string]json2.Any](*encoded)!
	configuration := fields['configuration'] or { return error('missing configuration field') }
	request_value := fields['request'] or { return error('missing request field') }
	if request_value !is string { return error('request field must be a string') }
	mut request := StartDebuggingRequestArgumentsRequest{}
	request.from_json_string(request_value.str())!
	return StartDebuggingRequestArguments{
		configuration_json: json2.encode(configuration)
		request:            request
	}
}

struct BinaryWire {
	command      ?string @[json_null]
	arguments    []string
	envs         map[string]string
	cwd          ?string       @[json_null]
	connection   ?TcpArguments @[json_null]
	request_args json2.Any
}

pub fn (binary &DebugAdapterBinary) serialize() !string {
	wire := BinaryWire{
		command:      if command := binary.command { command.clone() } else { none }
		arguments:    binary.arguments.clone()
		envs:         binary.envs.clone()
		cwd:          if cwd := binary.cwd { cwd.clone() } else { none }
		connection:   if connection := binary.connection { connection.clone() } else { none }
		request_args: json2.decode[json2.Any](binary.request_args.serialize()!)!
	}
	return json2.encode(wire)
}

pub fn (binary &DebugAdapterBinary) to_json() string {
	return binary.serialize() or { panic(err) }
}
