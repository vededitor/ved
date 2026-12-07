// SPDX-License-Identifier: Apache-2.0
module deriverefineable

pub fn is_refineable_field(field &Field) bool {
	name := 'refineable'
	for attribute in field.attributes { if attribute.path.is_ident(&name) { return true } }
	return false
}

pub fn is_optional_field(field &Field) bool {
	if field.typ.kind != .path || field.typ.qualified_self { return false }
	return field.typ.path.segments.len == 1 && field.typ.path.segments[0].name == 'Option'
}

pub fn get_wrapper_type(field &Field, typ &AstType) !AstType {
	if is_refineable_field(field) {
		if typ.kind != .path { return error('Expected struct type for a refineable field') }
		if typ.path.segments.len == 0 {
			return error('Expected a nonempty struct path for a refineable field')
		}
		last := &typ.path.segments[typ.path.segments.len - 1]
		name := if last.name.ends_with('Refinement') {
			last.name.clone()
		} else {
			'${last.name}Refinement'
		}
		return AstType{ path: AstPath{ segments: [PathSegment{ name: name, arguments: last.arguments.clone() }] } }
	}
	if is_optional_field(field) { return typ.clone() }
	return AstType{ kind: .optional, inner_v: typ.v_type() }
}

pub fn derive_refineable(input DeriveInput) !Generation {
	defer { drop_owned(input) }
	mut debug := false
	mut serialize := false
	mut derivations := []AstPath{}
	refineable := 'refineable'
	debug_name := 'Debug'
	serialize_name := 'Serialize'
	for attribute in input.attributes {
		if !attribute.path.is_ident(&refineable) { continue }
		// parse_nested_meta's result is deliberately ignored by Rust. Keep all
		// paths visited before the parser error and do not inspect later attributes.
		for meta in attribute.nested {
			if meta.kind == .parse_error { break }
			if meta.path.is_ident(&debug_name) {
				debug = true
			} else {
				if meta.path.is_ident(&serialize_name) { serialize = true }
				derivations << meta.path.clone()
			}
		}
		break
	}
	if input.kind != .named_struct {
		return error('This derive macro only supports structs with named fields')
	}
	mut fields := []GeneratedField{}
	mut clone_bounds := []WherePredicate{}
	for field in input.fields {
		if !field.has_ident { return error('Named field is missing its identifier') }
		wrapped := get_wrapper_type(&field, &field.typ)!
		kind := if is_refineable_field(&field) {
			FieldKind.recursive
		} else if is_optional_field(&field) {
			FieldKind.optional
		} else {
			FieldKind.required
		}
		serialization := if !serialize {
			SerializationPolicy.none
		} else if kind == .recursive {
			SerializationPolicy.default_skip_empty
		} else {
			SerializationPolicy.skip_none
		}
		// Create trait bound that each wrapped type must implement Clone
		clone_bounds << WherePredicate{ bounded_type: wrapped.clone(), traits: [path('Clone')] }
		fields << GeneratedField{ original: field.clone(), wrapped: wrapped, kind: kind, serialization: serialization }
	}
	// Append to where_clause or create a new one if it doesn't exist
	mut predicates := input.generics.predicates.clone()
	predicates << clone_bounds.clone()
	mut parameters := []GenericParameter{}
	for parameter in input.generics.parameters {
		parameters << GenericParameter{ name: parameter.name.clone(), kind: parameter.kind, bounds: parameter.bounds.clone() }
	}
	return Generation{ base_name: input.name.clone(), refinement_name: '${input.name}Refinement', fields: fields, generics: Generics{ parameters: parameters, predicates: predicates, has_where_clause: true }, clone_bounds: clone_bounds, derivations: derivations, debug: debug, serialize: serialize }
}
