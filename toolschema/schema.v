// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/language_model_core/src/tool_schema.rs at 1ee5d079.
module toolschema

import json2

pub enum Kind { null_value object array string_value number boolean }

// A schema owns its entire JSON tree. Borrowed recursive walks never share
// mutable map/array storage with the input or a definitions tree.
pub struct Value implements IClone {
pub mut:
	kind Kind
	object map[string]Value
	items []Value
	text string
	boolean bool
}

pub fn object_value(values map[string]Value) Value { return Value{kind: .object, object: values} }
pub fn string_value(value string) Value { return Value{kind: .string_value, text: value} }
pub fn array_value(values []Value) Value { return Value{kind: .array, items: values} }
pub fn (value &Value) property(key &string) ?Value {
	if value.kind != .object { return none }
	if item := value.object[*key] { return item.clone() }
	return none
}

pub fn parse(input &string) !Value {
	decoded := json2.decode[json2.Any](input)!
	return from_json(&decoded)
}

fn from_json(value &json2.Any) Value {
	match value {
		map[string]json2.Any {
			mut fields := map[string]Value{}
			for key, child in value { fields[key] = from_json(&child) }
			return object_value(fields)
		}
		[]json2.Any {
			mut items := []Value{}
			for child in value { items << from_json(&child) }
			return array_value(items)
		}
		string { return string_value(value.clone()) }
		bool { return Value{kind: .boolean, boolean: value} }
		json2.Null { return Value{} }
		else { return Value{kind: .number, text: json2.encode(value)} }
	}
}

pub fn (value &Value) json() string {
	match value.kind {
		.null_value { return 'null'.to_owned() }
		.string_value { return json2.encode(value.text) }
		.boolean { return value.boolean.str() }
		.number { return value.text.clone() }
		.array {
			mut parts := []string{}
			for child in value.items { parts << child.json() }
			return '[' + parts.join(',') + ']'
		}
		.object {
			mut parts := []string{}
			for key, child in value.object { parts << json2.encode(key) + ':' + child.json() }
			return '{' + parts.join(',') + '}'
		}
	}
}

pub struct SchemaSettings {
pub:
	draft string = 'draft07'
	meta_schema ?string
	inline_subschemas bool = true
}
pub interface SchemaGenerator {
	root_schema(settings &SchemaSettings) !Value
}
pub struct MissingSchemaGenerator {}
pub fn (_ &MissingSchemaGenerator) root_schema(_ &SchemaSettings) !Value {
	return error('schemars root-schema generator adapter is not connected')
}
pub fn root_schema_for(generator &SchemaGenerator) !Value {
	settings := SchemaSettings{}
	return generator.root_schema(&settings)
}

// Removes redundant root metadata, inlines same-document references, and makes
// empty object inputs explicit.
pub fn normalize_tool_schema(mut schema Value) {
	inline_refs(mut schema)
	if schema.kind != .object { return }
	schema.object.delete('\$schema')
	schema.object.delete('title')
	schema.object.delete('description')
	if typ := schema.object['type'] {
		if typ.kind == .string_value && typ.text == 'object' && 'properties' !in schema.object {
			schema.object['properties'] = object_value(map[string]Value{})
		}
	}
}

pub fn inline_refs(mut schema Value) {
	if schema.kind != .object || ('\$defs' !in schema.object && 'definitions' !in schema.object) { return }
	// Resolve an independent candidate. Failed resolution leaves the source tree
	// exactly intact instead of publishing a partially rewritten schema.
	inlined := inline_refs_fallibly(&schema) or {
		eprintln('leaving tool schema references unresolved: ${err.msg()}')
		return
	}
	schema = inlined
}

pub fn inline_refs_fallibly(schema &Value) !Value {
	if schema.kind != .object { return schema.clone() }
	definitions_key := '\$defs'
	legacy_key := 'definitions'
	defs := schema.property(&definitions_key) or { Value{} }
	legacy_defs := schema.property(&legacy_key) or { Value{} }
	mut root := schema.clone()
	root.object.delete('\$defs')
	root.object.delete('definitions')
	visiting := []string{}
	return inline_refs_recursive(&root, &defs, &legacy_defs, &visiting)
}

pub fn inline_refs_recursive(value &Value, defs &Value, legacy_defs &Value, visiting &[]string) !Value {
	if value.kind == .object {
		if reference := value.object['\$ref'] {
			if reference.kind == .string_value {
				// A self-referential schema, such as a tree node whose children
				// are trees, cannot be inlined to any finite depth; an empty
				// schema accepts anything, which is the closest available
				// approximation.
				if reference.text in *visiting { return object_value(map[string]Value{}) }
				definitions_key, name := parse_ref(&reference.text)!
				definitions := if definitions_key == '\$defs' { defs } else { legacy_defs }
				mut resolved := definitions.property(&name) or {
					return error('no ${definitions_key} entry for ${reference.text}')
				}
				if resolved.kind == .object {
					for key, sibling in value.object {
						if key != '\$ref' { resolved.object[key] = sibling.clone() }
					}
				}
				mut next_visiting := visiting.clone()
				next_visiting << reference.text.clone()
				return inline_refs_recursive(&resolved, defs, legacy_defs, &next_visiting)
			}
		}
		mut fields := map[string]Value{}
		for key, child in value.object {
			fields[key] = inline_refs_recursive(&child, defs, legacy_defs, visiting)!
		}
		return object_value(fields)
	}
	if value.kind == .array {
		mut items := []Value{}
		for child in value.items { items << inline_refs_recursive(&child, defs, legacy_defs, visiting)! }
		return array_value(items)
	}
	return value.clone()
}

pub fn parse_ref(reference &string) !(string, string) {
	if reference.starts_with('#/\$defs/') { return '\$defs'.to_owned(), reference[8..] }
	if reference.starts_with('#/definitions/') { return 'definitions'.to_owned(), reference[14..] }
	return error('only `#/\$defs/<name>` and `#/definitions/<name>` are supported, got ${*reference}')
}
