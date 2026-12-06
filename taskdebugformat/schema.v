// SPDX-License-Identifier: GPL-3.0-or-later
module taskdebugformat

import json2

pub struct AdapterSchema {
pub:
	adapter string
	schema_json string
}

pub struct AdapterSchemas {
pub:
	entries []AdapterSchema
	// Typed placeholder for the sibling TaskTemplate's schemars output. Hosts
	// can supply its full schema without changing this translation's logic.
	task_template_schema string = '{"type":"object","properties":{"label":{"type":"string"},"command":{"type":"string"},"args":{"type":"array","items":{"type":"string"}}},"required":["label","command"]}'
}

pub fn generate_json_schema(schemas &AdapterSchemas) !json2.Any {
	mut template := json2.decode[map[string]json2.Any](schemas.task_template_schema)!
	if properties := field_copy(&template, 'properties') {
		mut fields := json2.decode[map[string]json2.Any](json2.encode(properties))!
		if 'label' !in fields { return error("Generated TaskTemplate json schema did not have expected 'label' field.") }
		fields.delete('label')
		template['properties'] = json2.Any(fields)
	}
	if required := field_copy(&template, 'required') {
		values := json2.decode[[]json2.Any](json2.encode(required))!
		mut filtered := []json2.Any{}
		for value in values {
			if value is string && value == 'label' { continue }
			filtered << json2.decode[json2.Any](json2.encode(value))!
		}
		template['required'] = json2.Any(filtered)
	}
	mut definitions := []string{}
	mut conditions := []string{}
	for schema in schemas.entries {
		// Validate the host's schema before embedding it in generated JSON.
		_ = json2.decode[json2.Any](schema.schema_json)!
		name := schema.adapter + 'DebugSettings'
		definitions << json2.encode(name) + ':{"if":{"properties":{"adapter":{"const":' + json2.encode(schema.adapter) + '}}},"then":' + schema.schema_json + '}'
		conditions << '{"$ref":' + json2.encode('#/$defs/' + name) + '}'
	}
	definitions << '"BuildTaskDefinition":{"anyOf":[{"type":"string"},' + json2.encode(template) + ']}'
	text := '{"$schema":"https://json-schema.org/draft/2019-09/schema","title":"Debug Configurations","description":"Configuration for debug scenarios","allowTrailingCommas":true,"type":"array","items":{"type":"object","required":["adapter","label"],"properties":{"adapter":{"type":"string","description":"The name of the debug adapter"},"label":{"type":"string","description":"The name of the debug configuration"},"build":{"$ref":"#/$defs/BuildTaskDefinition"},"tcp_connection":{"type":"object","description":"Optional TCP connection information for connecting to an already running debug adapter","properties":{"port":{"type":"integer","description":"The port that the debug adapter is listening on (default: auto-find open port)"},"host":{"type":"string","description":"The host that the debug adapter is listening to, as an IPv4 or IPv6 address (default: 127.0.0.1)"},"timeout":{"type":"integer","description":"The max amount of time in milliseconds to connect to a tcp DAP before returning an error (default: 2000ms)"}}}},"allOf":[' + conditions.join(',') + ']},"$defs":{' + definitions.join(',') + '}}'
	return json2.decode[json2.Any](text)!
}

fn field_copy(fields &map[string]json2.Any, key string) ?json2.Any {
	if value := (*fields)[key] { return json2.decode[json2.Any](json2.encode(&value)) or { return none } }
	return none
}
