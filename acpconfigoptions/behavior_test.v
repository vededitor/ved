// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module acpconfigoptions

import json2

fn options(text string) []json2.Any {
	return json2.decode[[]json2.Any](text) or { panic(err) }
}

fn test_legacy_options_preserve_fields_in_v2() {
	input := options('[
		{"id":"enabled","name":"Enabled","type":"boolean","currentValue":false,"_meta":{}},
		{"id":"mode","name":"Mode","type":"select","currentValue":"fast","description":"",
		 "category":"_custom","options":[{"value":"fast","name":"Fast","description":"","_meta":{}}],
		 "_meta":{"nested":[1,true,null]}},
		{"id":"model","name":"Model","type":"select","currentValue":"large","category":"model",
		 "options":[{"group":"provider","name":"Provider","options":[{"value":"large","name":"Large"}],
		 "_meta":{"group":"metadata"}}]}
	]')
	expected := options('[
		{"configId":"enabled","name":"Enabled","type":"boolean","currentValue":false,"_meta":{}},
		{"configId":"mode","name":"Mode","description":"","category":"_custom","type":"select",
		 "currentValue":"fast","options":[{"value":"fast","name":"Fast","description":"","_meta":{}}],
		 "_meta":{"nested":[1,true,null]}},
		{"configId":"model","name":"Model","category":"model","type":"select","currentValue":"large",
		 "options":[{"groupId":"provider","name":"Provider","options":[{"value":"large","name":"Large"}],
		 "_meta":{"group":"metadata"}}]}
	]')
	actual := from_v1(&input)!
	assert actual == expected
	assert input[0].json_str().contains('"id":"enabled"')
}

fn test_categories_and_optional_fields() {
	for category in ['mode', 'model', 'model_config', 'speed', 'thought_level', '_custom'] {
		input := options('[{"id":"x","name":"X","category":"${category}","type":"boolean","currentValue":true}]')
		actual := from_v1(&input)!
		assert actual == options('[{"configId":"x","name":"X","category":"${category}","type":"boolean","currentValue":true}]')
	}
	empty := options('[]')
	assert from_v1(&empty)!.len == 0
	input := options('[{"id":"x","name":"X","type":"select","currentValue":"a","options":[],"category":null,"description":null,"_meta":null}]')
	assert from_v1(&input)! == options('[{"configId":"x","name":"X","type":"select","currentValue":"a","options":[]}]')
}

fn test_legacy_values_preserve_false_and_opaque_ids() {
	for source, expected in {
		'{"type":"id","value":"opaque-id"}': '{"value":"opaque-id"}'
		'{"type":"boolean","value":false}': '{"type":"boolean","value":false}'
		'{"type":"boolean","value":true}': '{"type":"boolean","value":true}'
	} {
		input := json2.decode[json2.Any](source)!
		assert value_to_v1(&input)! == json2.decode[map[string]json2.Any](expected)!
	}
	for source in ['{"type":"_custom","value":"private-value"}', '{"type":"boolean","value":"private-value"}',
		'{"type":"id","value":false}'] {
		input := json2.decode[json2.Any](source)!
		if _ := value_to_v1(&input) {
			assert false
		} else {
			assert err.msg() == 'This configuration value is not supported by ACP v1'
		}
	}
}

fn test_unsupported_shapes_fail_the_batch() {
	for fields, message in {
		'"type":"_custom","currentValue":"private-value"': 'Unsupported legacy configuration option'
		'"type":"boolean","currentValue":false,"category":{}': 'Unsupported legacy configuration category'
		'"type":"select","currentValue":"x","options":[{"group":"g","name":"G","options":[]},{"value":"x","name":"X"}]': 'Unsupported legacy configuration choices'
		'"type":"select","currentValue":"x","options":[{"group":"g","name":"G","options":[{"name":"X"}]}]': 'Missing or invalid field: value'
	} {
		input := options('[{"id":"a","name":"A","type":"boolean","currentValue":true},{"id":"b","name":"B",${fields}}]')
		if _ := from_v1(&input) {
			assert false
		} else {
			assert err.msg() == message
		}
	}
}
