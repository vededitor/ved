// vtest vflags: -ownership
module toolschema

fn test_schema_normalization_recursion_and_sibling_override() {
	mut schema := parse(&borrowed_test_input_1) or { panic(err) }
	normalize_tool_schema(mut schema)
	assert '\$defs' !in schema.object
	assert 'title' !in schema.object
	properties := schema.property(&borrowed_test_input_2) or { panic('properties') }
	root := properties.property(&borrowed_test_input_3) or { panic('root') }
	assert root.object['description'].text == 'kept'
	assert root.object['properties'].object['child'].kind == .object
	assert root.object['properties'].object['child'].object.len == 0
	first := schema.json()
	normalize_tool_schema(mut schema)
	assert schema.json() == first
}

fn test_unresolved_reference_is_transactional_and_metadata_is_normalized() {
	mut schema := parse(&borrowed_test_input_4) or { panic(err) }
	before := schema.json()
	inline_refs(mut schema)
	assert schema.json() == before
	normalize_tool_schema(mut schema)
	assert '\$defs' in schema.object
	assert 'title' !in schema.object
	assert schema.object['properties'].object['ok'].object['\$ref'].text == '#/\$defs/Known'
	mut empty := parse(&borrowed_test_input_5) or { panic(err) }
	normalize_tool_schema(mut empty)
	assert empty.object['properties'].kind == .object
	mut scalar := parse(&borrowed_test_input_6) or { panic(err) }
	normalize_tool_schema(mut scalar)
	assert scalar.kind == .boolean && !scalar.boolean
}

const borrowed_test_input_1 = '{"\$defs":{"Node":{"type":"object","properties":{"child":{"\$ref":"#/\$defs/Node"}}}},"title":"remove","type":"object","properties":{"root":{"\$ref":"#/\$defs/Node","description":"kept"}}}'
const borrowed_test_input_2 = 'properties'
const borrowed_test_input_3 = 'root'
const borrowed_test_input_4 = '{"\$defs":{"Known":{"type":"string"}},"title":"remove","type":"object","properties":{"ok":{"\$ref":"#/\$defs/Known"},"bad":{"\$ref":"#/\$defs/Missing"}}}'
const borrowed_test_input_5 = '{"type":"object"}'
const borrowed_test_input_6 = 'false'
