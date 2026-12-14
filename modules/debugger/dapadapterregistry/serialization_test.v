// SPDX-License-Identifier: GPL-3.0-or-later
module dapadapterregistry

import json2
import modules.tasks.taskdebugformat

fn test_binary_serde_fields_and_absent_values() {
	binary := DebugAdapterBinary{ request_args: StartDebuggingRequestArguments{ configuration_json: '{"null_value":null,"zero":0,"flag":false}', request: StartDebuggingRequestArgumentsRequest{ kind: .attach } } }
	encoded := binary.serialize() or { panic(err) }
	assert json2.encode(binary) == encoded
	fields := json2.decode[map[string]json2.Any](encoded.clone()) or { panic(err) }
	assert fields.len == 6
	for key in ['command', 'cwd', 'connection'] {
		assert wire_field(&fields, key) is json2.Null
	}
	assert json2.encode(wire_field(&fields, 'arguments')) == '[]'
	assert json2.encode(wire_field(&fields, 'envs')) == '{}'
	args := json2.decode[map[string]json2.Any](json2.encode(wire_field(&fields, 'request_args'))) or { panic(err) }
	assert args.len == 2
	assert wire_field(&args, 'request').str() == 'attach'
	assert wire_field(&args, 'configuration') is map[string]json2.Any
	assert !encoded.contains('configuration_json')
	assert encoded.contains('"null_value":null')
	assert encoded.contains('"zero":0')
	assert encoded.contains('"flag":false')
}

fn test_binary_present_empty_values_and_tcp_proxy_serialization() {
	base := tcp_from_proto(taskdebugformat.ProtoTcpHost{ host: '127.0.0.1', port: u32(0), timeout: u64(0) }) or { panic(err) }
	connection := TcpArguments{ host: base.host, port: base.port, timeout: base.timeout, stdio_proxy: StdioProxy{ command: 'proxy', arguments: ['a'] } }
	binary := DebugAdapterBinary{ command: '', cwd: '', arguments: ['--flag'], envs: {
		'A': ''
	}, connection: connection, request_args: StartDebuggingRequestArguments{ configuration_json: 'null', request: StartDebuggingRequestArgumentsRequest{ kind: .launch } } }
	encoded := binary.serialize() or { panic(err) }
	fields := json2.decode[map[string]json2.Any](encoded.clone()) or { panic(err) }
	assert wire_field(&fields, 'command') is string
	assert wire_field(&fields, 'command').str() == ''
	assert wire_field(&fields, 'cwd') is string
	assert wire_field(&fields, 'cwd').str() == ''
	tcp := json2.decode[map[string]json2.Any](json2.encode(wire_field(&fields, 'connection'))) or { panic(err) }
	assert wire_field(&tcp, 'host').str() == '127.0.0.1'
	assert json2.encode(wire_field(&tcp, 'port')) == '0'
	assert json2.encode(wire_field(&tcp, 'timeout')) == '0'
	proxy := json2.decode[map[string]json2.Any](json2.encode(wire_field(&tcp, 'stdio_proxy'))) or { panic(err) }
	assert wire_field(&proxy, 'command').str() == 'proxy'
	assert json2.encode(wire_field(&proxy, 'arguments')) == '["a"]'
	without_proxy := tcp_from_proto(taskdebugformat.ProtoTcpHost{ host: '::1', port: u32(1) }) or { panic(err) }
	without_proxy_json := json2.encode(without_proxy)
	assert without_proxy_json.contains('"timeout":null')
	assert !without_proxy_json.contains('stdio_proxy')
}

fn test_start_arguments_serialization_validation_and_copy_request() {
	request := StartDebuggingRequestArgumentsRequest{ kind: .launch }
	copy := request
	assert request.kind == copy.kind
	assert json2.encode(request) == '"launch"'
	for configuration in ['null', 'false', '0', '[1,"two"]', '{"key":"value"}'] {
		arguments := StartDebuggingRequestArguments{ configuration_json: configuration.clone(), request: request }
		encoded := arguments.serialize() or { panic(err) }
		decoded := deserialize_start_arguments(&encoded) or { panic(err) }
		assert decoded.configuration_json == configuration
		assert decoded.request.kind == .launch
	}
	for encoded in ['{}', '{"configuration":null}', '{"configuration":{},"request":"bad"}'] {
		if _ := deserialize_start_arguments(&encoded) {
			assert false
		} else {
			assert err.msg().len > 0
		}
	}
	invalid := StartDebuggingRequestArguments{ configuration_json: '{broken' }
	if _ := invalid.serialize() {
		assert false
	} else {
		assert err.msg().len > 0
	}
}

fn wire_field(fields &map[string]json2.Any, key string) json2.Any {
	value := fields[key] or { panic('missing key: ' + key) }
	return json2.decode[json2.Any](json2.encode(value)) or { panic(err) }
}
