module gpuistylemacros

// Parse the optional braced visibility configuration. Rust visibility modes
// other than pub remain module-private when emitted as V declarations.
pub fn parse(input &string) !StyleableMacroInput {
	text := input.trim_space()
	if !text.starts_with('{') { return StyleableMacroInput{} }
	end := text.last_index('}') or { return error('expected closing brace') }
	if text[end + 1..].trim_space() != '' { return error('unexpected tokens after style input') }
	content := text[1..end].trim_space()
	mut position := 0
	for position < content.len && (content[position].is_alnum() || content[position] == `_`) {
		position++
	}
	if position == 0 { return error('expected identifier') }
	identifier := content[..position]
	mut rest := content[position..].trim_space()
	if identifier != 'visibility' {
		if rest.len > 0 { return error('unexpected tokens in style input') }
		return StyleableMacroInput{}
	}
	if !rest.starts_with(':') { return error('expected colon') }
	rest = rest[1..].trim_space()
	if rest == '' { return StyleableMacroInput{} }
	if rest == 'pub' { return StyleableMacroInput{ method_visibility: .public } }
	if rest == 'pub(crate)' { return StyleableMacroInput{ method_visibility: .crate_visible } }
	if rest == 'pub(super)' { return StyleableMacroInput{ method_visibility: .super_visible } }
	if rest == 'pub(self)' { return StyleableMacroInput{} }
	if rest.starts_with('pub(in ') && rest.ends_with(')') {
		path := rest[7..rest.len - 1].trim_space()
		if path.len == 0 || path.contains_any(' \t\n{}(),') {
			return error('expected visibility path')
		}
		return StyleableMacroInput{ method_visibility: .restricted, restriction: path }
	}
	return error('invalid visibility')
}

pub fn style_helpers(input string) ![]Method {
	_ := parse(&input)!
	return generate_methods()
}

pub fn margin_style_methods(input string) ![]Method {
	parsed := parse(&input)!
	return generate_box_style_methods(margin_box_style_prefixes(), box_style_suffixes(), parsed.method_visibility)
}

pub fn padding_style_methods(input string) ![]Method {
	parsed := parse(&input)!
	return generate_box_style_methods(padding_box_style_prefixes(), box_style_suffixes(), parsed.method_visibility)
}

pub fn generate_predefined_setter(visibility Visibility, name &string, length &string,
	fields &[]string, length_tokens Length, negate bool, doc_string &string) Method {
	qualifier := if negate { '_neg' } else { '' }
	method_name := if length.len == 0 {
		'${*name}${qualifier}'
	} else {
		'${*name}${qualifier}_${*length}'
	}
	return Method{
		name:       method_name
		visibility: visibility
		fields:     fields.clone()
		length:     if negate { length_tokens.negated() } else { length_tokens }
		doc_string: doc_string.clone()
	}
}

pub fn generate_custom_value_setter(visibility Visibility, prefix &string,
	length_type LengthType, fields &[]string, doc_string &string) Method {
	if fields.len == 0 { panic('custom style setters require at least one field') }
	return Method{
		name:        prefix.clone()
		visibility:  visibility
		kind:        .custom_length
		fields:      fields.clone()
		length_type: length_type
		doc_string:  doc_string.clone()
	}
}

pub fn generate_box_style_methods(prefixes []BoxStylePrefix, suffixes []BoxStyleSuffix,
	visibility Visibility) []Method {
	mut methods := []Method{}
	for prefix in prefixes {
		methods << generate_custom_value_setter(visibility, &prefix.prefix,
			if prefix.auto_allowed { .length } else { .definite_length }, &prefix.fields, &prefix.doc_string_prefix)
		for suffix in suffixes {
			doc_string := '${prefix.doc_string_prefix}\n\n${suffix.doc_string_suffix}'
			if suffix.suffix != 'auto' || prefix.auto_allowed {
				methods << generate_predefined_setter(visibility, &prefix.prefix, &suffix.suffix,
					&prefix.fields, suffix.length_tokens, false, &doc_string)
			}
			if suffix.suffix != 'auto' {
				methods << generate_predefined_setter(visibility, &prefix.prefix, &suffix.suffix,
					&prefix.fields, suffix.length_tokens, true, &doc_string)
			}
		}
	}
	return methods
}

pub fn generate_methods() []Method {
	mut methods := generate_box_style_methods(box_prefixes(), box_style_suffixes(), .inherited)
	for prefix in corner_prefixes() {
		methods << generate_custom_value_setter(.inherited, &prefix.prefix, .absolute_length, &prefix.fields, &prefix.doc_string_prefix)
		for suffix in corner_suffixes() {
			doc_string := '${prefix.doc_string_prefix}\n\n${suffix.doc_string_suffix}'
			methods << generate_predefined_setter(.inherited, &prefix.prefix, &suffix.suffix,
				&prefix.fields, suffix.radius_tokens, false, &doc_string)
		}
	}
	return methods
}

pub fn border_style_methods(input string) ![]Method {
	parsed := parse(&input)!
	visibility := parsed.method_visibility
	mut methods := [Method{
		name:       'border_color'
		visibility: visibility
		kind:       .border_color
		doc_string: 'Sets the border color of the element.'
	}]
	for prefix in border_prefixes() {
		methods << generate_custom_value_setter(visibility, &prefix.prefix, .absolute_length, &prefix.fields, &prefix.doc_string_prefix)
		for suffix in border_suffixes() {
			doc_string := '${prefix.doc_string_prefix}\n\n${suffix.doc_string_suffix}'
			methods << generate_predefined_setter(visibility, &prefix.prefix, &suffix.suffix,
				&prefix.fields, suffix.width_tokens, false, &doc_string)
		}
	}
	return methods
}

fn v_quote(value &string) string {
	return "'" + value.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$').replace('\n', '\\n').replace('\r', '\\r') + "'"
}

// Emit a real consuming V method. The receiver supplies a mutable `style Style`
// field. Owning receiver storage transfers into `owner` and then to the caller;
// generated declarations do not need unsafe aliases or disabled ownership.
pub fn (method &Method) v_source(receiver &string) string {
	visibility := if method.visibility == .public { 'pub ' } else { '' }
	argument := match method.kind {
		.custom_length { 'value gpuistylemacros.Length' }
		.cursor { 'value gpuistylemacros.CursorStyle' }
		.border_color { 'value gpuistylemacros.Hsla' }
		.shadow { 'value []gpuistylemacros.BoxShadow' }
		else { '' }
	}
	value := match method.kind {
		.custom_length { 'gpuistylemacros.SetterValue{length: value}' }
		.cursor { 'gpuistylemacros.SetterValue{cursor: value}' }
		.border_color { 'gpuistylemacros.SetterValue{color: value}' }
		.shadow { 'gpuistylemacros.SetterValue{shadows: value}' }
		else { 'gpuistylemacros.SetterValue{}' }
	}
	mut field_values := []string{}
	for field in method.fields { field_values << v_quote(field) }
	mut shadow_values := []string{}
	for shadow in method.shadows {
		shadow_values << 'gpuistylemacros.BoxShadow{x: ${shadow.x}, y: ${shadow.y}, color: gpuistylemacros.Hsla{h: ${shadow.color.h}, s: ${shadow.color.s}, l: ${shadow.color.l}, a: ${shadow.color.a}}, blur_radius: ${shadow.blur_radius}, spread_radius: ${shadow.spread_radius}}'
	}
	fields := if field_values.len > 0 { '[' + field_values.join(', ') + ']' } else { '[]string{}' }
	shadows := if shadow_values.len > 0 {
		'[' + shadow_values.join(', ') + ']'
	} else {
		'[]gpuistylemacros.BoxShadow{}'
	}
	mut docs := ''
	for line in method.doc_string.split('\n') { docs += '// ${line}\n' }
	return docs + '${visibility}fn (self ${*receiver}) ${method.name}(${argument}) ${*receiver} {\n\tmut owner := self\n\tmethod := gpuistylemacros.Method{kind: .${method.kind}, fields: ${fields}, length: gpuistylemacros.Length{kind: .${method.length.kind}, value: ${method.length.value}}, length_type: .${method.length_type}, cursor: .${method.cursor}, shadows: ${shadows}}\n\tmethod.apply(mut owner.style, ${value}) or { panic(err) }\n\treturn owner\n}\n'
}
