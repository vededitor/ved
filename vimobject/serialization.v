// SPDX-License-Identifier: GPL-3.0-or-later
module vimobject

// Serde JSON tokenization and schemars construction are external dependencies.
// These typed records preserve their field/type/default/unknown-field contracts;
// a native decoder supplies fields without silently coercing non-boolean values.
pub enum FieldType { boolean other }

pub struct BooleanField implements Owned, IClone {
pub:
	name string
	kind FieldType
	value bool
}

pub struct ObjectSchema implements Owned, IClone {
pub:
	variant string
	rust_name string
	kind ObjectKind
	required_field string
	deny_unknown_fields bool
}

pub fn object_schemas() []ObjectSchema {
	return [
		ObjectSchema{variant: 'word', rust_name: 'Word', kind: .word, required_field: 'ignore_punctuation'},
		ObjectSchema{variant: 'subword', rust_name: 'Subword', kind: .subword, required_field: 'ignore_punctuation'},
		ObjectSchema{variant: 'sentence', rust_name: 'Sentence', kind: .sentence},
		ObjectSchema{variant: 'paragraph', rust_name: 'Paragraph', kind: .paragraph},
		ObjectSchema{variant: 'quotes', rust_name: 'Quotes', kind: .quotes},
		ObjectSchema{variant: 'back_quotes', rust_name: 'BackQuotes', kind: .back_quotes},
		ObjectSchema{variant: 'any_quotes', rust_name: 'AnyQuotes', kind: .any_quotes},
		ObjectSchema{variant: 'mini_quotes', rust_name: 'MiniQuotes', kind: .mini_quotes},
		ObjectSchema{variant: 'double_quotes', rust_name: 'DoubleQuotes', kind: .double_quotes},
		ObjectSchema{variant: 'vertical_bars', rust_name: 'VerticalBars', kind: .vertical_bars},
		ObjectSchema{variant: 'any_brackets', rust_name: 'AnyBrackets', kind: .any_brackets},
		ObjectSchema{variant: 'mini_brackets', rust_name: 'MiniBrackets', kind: .mini_brackets},
		ObjectSchema{variant: 'any_pair', rust_name: 'AnyPair', kind: .any_pair},
		ObjectSchema{variant: 'parentheses', rust_name: 'Parentheses', kind: .parentheses},
		ObjectSchema{variant: 'square_brackets', rust_name: 'SquareBrackets', kind: .square_brackets},
		ObjectSchema{variant: 'curly_brackets', rust_name: 'CurlyBrackets', kind: .curly_brackets},
		ObjectSchema{variant: 'angle_brackets', rust_name: 'AngleBrackets', kind: .angle_brackets},
		ObjectSchema{variant: 'argument', rust_name: 'Argument', kind: .argument},
		ObjectSchema{variant: 'indent_obj', rust_name: 'IndentObj', kind: .indent_obj, required_field: 'include_below'},
		ObjectSchema{variant: 'tag', rust_name: 'Tag', kind: .tag},
		ObjectSchema{variant: 'method', rust_name: 'Method', kind: .method},
		ObjectSchema{variant: 'class', rust_name: 'Class', kind: .class},
		ObjectSchema{variant: 'comment', rust_name: 'Comment', kind: .comment},
		ObjectSchema{variant: 'entire_file', rust_name: 'EntireFile', kind: .entire_file},
	]
}

pub fn decode_object_fields(variant string, fields []BooleanField) !Object {
	for schema in object_schemas() {
		if schema.variant != variant { continue }
		if schema.required_field.len == 0 {
			if fields.len > 0 { return error('expected a unit Object variant') }
			return Object{kind: schema.kind}
		}
		mut found := false
		mut value := false
		for field in fields {
			// Object has no deny_unknown_fields; unrelated payload keys are ignored.
			if field.name != schema.required_field { continue }
			if found { return error('duplicate field ${field.name}') }
			if field.kind != .boolean { return error('expected boolean ${field.name}') }
			found = true
			value = field.value
		}
		if !found { return error('missing field ${schema.required_field}') }
		return Object{kind: schema.kind, ignore_punctuation: if schema.kind == .indent_obj { false } else { value }, include_below: if schema.kind == .indent_obj { value } else { false }}
	}
	return error('unknown Object variant ${variant}')
}

pub fn decode_action_fields(kind ObjectKind, fields []BooleanField) !ActionInput {
	parameter := match kind {
		.word, .subword { 'ignore_punctuation' }
		.indent_obj { 'include_below' }
		.parentheses, .square_brackets, .curly_brackets, .angle_brackets { 'opening' }
		else { '' }
	}
	mut seen := false
	mut value := false
	for field in fields {
		if field.name != parameter || parameter.len == 0 { return error('unknown action field ${field.name}') }
		if seen { return error('duplicate action field ${field.name}') }
		if field.kind != .boolean { return error('expected boolean ${field.name}') }
		seen = true
		value = field.value
	}
	return ActionInput{kind: kind, ignore_punctuation: if parameter == 'ignore_punctuation' { value } else { false }, include_below: if parameter == 'include_below' { value } else { false }, opening: if parameter == 'opening' { value } else { false }}
}

pub fn object_equal(left Object, right Object) bool {
	if left.kind != right.kind { return false }
	return match left.kind {
		.word, .subword { left.ignore_punctuation == right.ignore_punctuation }
		.indent_obj { left.include_below == right.include_below }
		else { true }
	}
}

pub fn action_equal(left ActionInput, right ActionInput) bool {
	if left.kind != right.kind { return false }
	return match left.kind {
		.word, .subword { left.ignore_punctuation == right.ignore_punctuation }
		.indent_obj { left.include_below == right.include_below }
		.parentheses, .square_brackets, .curly_brackets, .angle_brackets { left.opening == right.opening }
		else { true }
	}
}

pub fn object_debug(object Object) string {
	for schema in object_schemas() {
		if schema.kind == object.kind {
			if schema.required_field.len == 0 { return schema.rust_name.clone() }
			value := if object.kind == .indent_obj { object.include_below } else { object.ignore_punctuation }
			return '${schema.rust_name} { ${schema.required_field}: ${value} }'
		}
	}
	return ''
}
