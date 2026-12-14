module taskdebugformat

import json2

fn test_tcp_defaults_and_checked_proto_conversion() {
	assert TcpArgumentsTemplate{}.host() == '127.0.0.1'
	input := ProtoTcpHost{port: u32(1234), host: '0:0:0:0:0:0:0:1', timeout: u64(2000)}
	tcp := tcp_from_proto(input) or { panic(err) }
	assert tcp.host() == '::1'
	assert (tcp.to_proto().port or { panic('port') }) == 1234
	if _ := tcp_from_proto(ProtoTcpHost{port: u32(65536)}) { assert false }
	if _ := tcp_from_proto(ProtoTcpHost{host: 'localhost'}) { assert false }
	if _ := tcp_from_proto(ProtoTcpHost{host: '127.00.0.1'}) { assert false }
}

fn test_attach_requires_process_id_and_launch_round_trips() {
	empty := '{}'
	if _ := deserialize_attach(&empty) { assert false } else { assert err.msg() == 'process_id is required' }
	null_id := '{"process_id":null}'
	if _ := deserialize_attach(&null_id) { assert false }
	launch := LaunchRequest{program: 'program', cwd: '/tmp', args: ['a'], env: {'KEY': 'value'}}
	request := from_launch(launch)
	proto := to_proto(&request)
	copy := from_proto(proto) or { panic(err) }
	encoded := serialize_request(&copy) or { panic(err) }
	decoded := deserialize_request(&encoded) or { panic(err) }
	assert decoded is LaunchRequest
	if decoded is LaunchRequest { assert decoded.program == 'program'; assert decoded.env_json().as_map()['KEY'] or { panic('env') } == json2.Any('value') }
	if _ := from_proto(ProtoDebugRequest{}) { assert false }
}

fn test_build_names_and_templates_default_label() {
	name := '"Build project"'
	build := deserialize_build(&name) or { panic(err) }
	assert build is string
	text := '{"command":"rust","args":["build"],"custom_setting":true}'
	template := deserialize_build(&text) or { panic(err) }
	assert template is BuildTemplate
	if template is BuildTemplate {
		assert template.task_template.label == 'debug-build'
		assert template.task_template.command == 'rust'
		assert template.task_template.args == ['build']
		assert template.task_template.json.contains('custom_setting')
		assert template.locator_name == none
	}
	invalid := '42'
	if _ := deserialize_build(&invalid) { assert false }
}

fn test_scenario_keeps_adapter_configuration_flat() {
	text := '{"adapter":"CodeLLDB","label":"Build & debug rust","build":{"command":"rust","args":["build"]},"request":"launch","program":"./target/app","tcp_connection":{"host":"127.0.0.1","port":4567}}'
	scenario := deserialize_scenario(&text) or { panic(err) }
	assert scenario.adapter == 'CodeLLDB'
	assert scenario.build != none
	assert scenario.config_json.contains('"request":"launch"')
	assert !scenario.config_json.contains('"label"')
	roundtrip := scenario.serialize() or { panic(err) }
	decoded := deserialize_scenario(&roundtrip) or { panic(err) }
	assert decoded.adapter == scenario.adapter
	assert decoded.config_json == scenario.config_json
	array := '[' + roundtrip + ']'
	file := deserialize_task_file(&array) or { panic(err) }
	assert file.scenarios.len == 1
}

fn test_schema_removes_build_label_and_adds_adapter_conditions() {
	schemas := AdapterSchemas{entries: [AdapterSchema{adapter: 'CodeLLDB', schema_json: '{"properties":{"program":{"type":"string"}}}'}]}
	value := generate_json_schema(&schemas) or { panic(err) }
	encoded := json2.encode(value)
	assert encoded.contains('https://json-schema.org/draft/2019-09/schema')
	assert encoded.contains('"allowTrailingCommas":true')
	assert encoded.contains('CodeLLDBDebugSettings')
	assert encoded.contains('"required":["command"]')
	assert encoded.contains('"required":["adapter","label"]')
	assert !encoded.contains('"unevaluatedProperties"')
}

fn test_config_flattening_and_invalid_tcp_wire_types() {
	text := '{"adapter":"CodeLLDB","label":"Debug","request":"attach","process_id":42,"stop_on_entry":true}'
	config := deserialize_config(&text) or { panic(err) }
	encoded := config.serialize() or { panic(err) }
	assert encoded.contains('"request":"attach"')
	assert encoded.contains('"stop_on_entry":true')
	assert !encoded.contains('"LaunchRequest"')
	invalid := '{"host":{}}'
	if _ := deserialize_tcp(&invalid) { assert false }
	too_large := '{"port":65536}'
	if _ := deserialize_tcp(&too_large) { assert false }
	file_text := '[]'
	file := deserialize_task_file(&file_text) or { panic(err) }
	assert (file.serialize() or { panic(err) }) == '[]'
}

fn test_optional_fields_match_serde_null_and_omission() {
	tcp := TcpArgumentsTemplate{}
	tcp_json := json2.encode(tcp)
	assert tcp_json.contains('"port":null')
	assert tcp_json.contains('"host":null')
	assert tcp_json.contains('"timeout":null')
	scenario := DebugScenario{adapter: 'CodeLLDB', label: 'debug'}
	encoded := scenario.serialize() or { panic(err) }
	assert !encoded.contains('"build"')
	assert !encoded.contains('"tcp_connection"')
}

fn test_present_zero_false_and_empty_optional_fields() {
	text := '{"port":0,"timeout":0}'
	tcp := deserialize_tcp(&text) or { panic(err) }
	encoded := json2.encode(tcp)
	assert encoded.contains('"port":0')
	assert encoded.contains('"timeout":0')
	attach_text := '{"adapter":"CodeLLDB","label":"","request":"attach","process_id":0,"stop_on_entry":false}'
	config := deserialize_config(&attach_text) or { panic(err) }
	config_json := config.serialize() or { panic(err) }
	assert config_json.contains('"process_id":0')
	assert config_json.contains('"stop_on_entry":false')
	assert config_json.contains('"label":""')
	build_text := '{"label":"","command":"build"}'
	build := deserialize_build(&build_text) or { panic(err) }
	if build is BuildTemplate { assert build.task_template.label == '' } else { assert false }
	request_kind := Request{kind: .attach}
	kind_json := request_kind.to_json()
	assert kind_json == '"Attach"'
	assert (deserialize_request_kind(&kind_json) or { panic(err) }).kind == .attach
}
