// SPDX-License-Identifier: Apache-2.0
module deriverefineable

// proc_macro2/quote are replaced by deterministic V source emission. Rust
// references stay references and consuming methods accept owning arguments.
fn snake_name(name &string) string {
	mut out := []u8{}
	bytes := name.bytes()
	for i, c in bytes {
		if c >= `A` && c <= `Z` {
			if i > 0 && bytes[i - 1] != `.` && (bytes[i - 1] < `A` || bytes[i - 1] > `Z` || (i + 1 < bytes.len && bytes[i + 1] >= `a` && bytes[i + 1] <= `z`)) {
				out << `_`
			}
			out << c + 32
		} else {
			out << c
		}
	}
	return out.bytestr()
}

fn generated_call(name &string, suffix string, expression &string) string {
	stem := name.all_before('[')
	generics := if name.contains('[') { '[${name.all_after('[')}' } else { '' }
	return '${snake_name(&stem)}${suffix}${generics}(${*expression})'
}

fn (generation &Generation) generic_suffix() string {
	if generation.generics.parameters.len == 0 { return '' }
	mut names := []string{}
	for parameter in generation.generics.parameters {
		names << if parameter.kind == .lifetime {
			"'${parameter.name}"
		} else {
			parameter.name.clone()
		}
	}
	return '[${names.join(', ')}]'
}

fn (generation &Generation) base_type() string {
	return generation.base_name + generation.generic_suffix()
}

fn (generation &Generation) refinement_type() string {
	return generation.refinement_name + generation.generic_suffix()
}

fn value_type(field &GeneratedField) string {
	if field.wrapped.kind == .optional { return field.wrapped.inner_v.clone() }
	if field.kind == .optional && field.original.typ.path.segments[0].arguments.values.len == 1 {
		return field.original.typ.path.segments[0].arguments.values[0].clone()
	}
	return field.original.typ.v_type()
}

fn (generation &Generation) emit_struct() string {
	mut code := []string{}
	/// A refinable version of [`#ident`], see that documentation for details.
	code << '// A refinable version of ${generation.base_name}; see that type for details.'
	code << 'pub struct ${generation.refinement_type()} implements IClone {'
	for field in generation.fields {
		code << if field.original.visibility == .public { 'pub mut:' } else { 'mut:' }
		code << ' ${field.original.name} ${field.wrapped.v_type()}'
	}
	code << '}'
	return code.join('\n') + '\n'
}

pub fn (generation &Generation) emit_base_refine() string { return generation.emit_refine(false) }

pub fn (generation &Generation) emit_refinement_refine() string {
	return generation.emit_refine(true)
}

fn (generation &Generation) emit_refine(refinement bool) string {
	owner := if refinement { generation.refinement_type() } else { generation.base_type() }
	mut code := ['pub fn (mut value ${owner}) refine(patch &${generation.refinement_type()}) {']
	for field in generation.fields {
		name := field.original.name.clone()
		if field.kind == .recursive {
			code << ' value.${name}.refine(&patch.${name})'
		} else {
			code << ' if item:=patch.${name}.get() {'
			if refinement || field.kind == .optional {
				code << '  value.${name}.set(deriverefineable.clone_value(item))'
			} else {
				code << '  value.${name}=deriverefineable.clone_value(item)'
			}
			code << ' }'
		}
	}
	code << '}'
	return code.join('\n') + '\n'
}

pub fn (generation &Generation) emit_base_refined() string { return generation.emit_refined(false) }

pub fn (generation &Generation) emit_refinement_refined() string {
	return generation.emit_refined(true)
}

fn (generation &Generation) emit_refined(refinement bool) string {
	owner := if refinement { generation.refinement_type() } else { generation.base_type() }
	mut code := [
		'pub fn (value ${owner}) refined(patch ${generation.refinement_type()}) ${owner} {',
		' mut result:=value',
	]
	// Each patch field is moved exactly once. Optional owns the outer allocation;
	// popping transfers its payload, then dropping the empty owner releases it.
	for field in generation.fields {
		name := field.original.name.clone()
		if field.kind == .recursive {
			code << ' result.${name}=result.${name}.refined(patch.${name})'
		} else {
			code << ' mut field_${name}:=patch.${name}'
			code << ' if item:=field_${name}.take() {'
			if refinement || field.kind == .optional {
				code << '  result.${name}.set(item)'
			} else {
				code << '  result.${name}=item'
			}
			code << ' }'
			code << ' drop_owned(field_${name})'
		}
	}
	code << ' return result'
	code << '}'
	return code.join('\n') + '\n'
}

pub fn (generation &Generation) emit_base_superset() string {
	return generation.emit_superset(false)
}

pub fn (generation &Generation) emit_refinement_superset() string {
	return generation.emit_superset(true)
}

fn (generation &Generation) emit_superset(refinement bool) string {
	owner := if refinement { generation.refinement_type() } else { generation.base_type() }
	mut code := ['pub fn (value &${owner}) is_superset_of(patch &${generation.refinement_type()}) bool {']
	for field in generation.fields {
		name := field.original.name.clone()
		if field.kind == .recursive {
			code << ' if !value.${name}.is_superset_of(&patch.${name}) {return false}'
		} else if refinement || field.kind == .optional {
			code << ' if patch.${name}.is_some() && !value.${name}.equals(&patch.${name}) {return false}'
		} else {
			code << ' if item:=patch.${name}.get() {if value.${name}!=*item {return false}}'
		}
	}
	code << ' return true'
	code << '}'
	return code.join('\n') + '\n'
}

pub fn (generation &Generation) emit_base_subtract() string {
	return generation.emit_subtract(false)
}

pub fn (generation &Generation) emit_refinement_subtract() string {
	return generation.emit_subtract(true)
}

fn (generation &Generation) emit_subtract(refinement bool) string {
	owner := if refinement { generation.refinement_type() } else { generation.base_type() }
	mut code := ['pub fn (value &${owner}) subtract(patch &${generation.refinement_type()}) ${generation.refinement_type()} {']
	for field in generation.fields {
		name := field.original.name.clone()
		if field.kind == .recursive {
			code << ' field_${name}:=value.${name}.subtract(&patch.${name})'
		} else if refinement || field.kind == .optional {
			code << ' field_${name}:=if value.${name}.equals(&patch.${name}) {deriverefineable.absent[${value_type(&field)}]()}else{value.${name}.clone()}'
		} else {
			code << ' mut field_${name}:=deriverefineable.absent[${value_type(&field)}]()'
			code << ' if item:=patch.${name}.get() {'
			code << '  if value.${name}!=*item {field_${name}.set(deriverefineable.clone_value(&value.${name}))}'
			code << ' }else{field_${name}.set(deriverefineable.clone_value(&value.${name}))}'
		}
	}
	code << ' return ${generation.refinement_type()}{'
	for field in generation.fields {
		code << '  ${field.original.name}:field_${field.original.name}'
	}
	code << ' }'
	code << '}'
	return code.join('\n') + '\n'
}

pub fn (generation &Generation) emit_is_empty() !string {
	// Upstream emits an empty bool body for an empty named struct. Diagnose the
	// same invalid expansion explicitly instead of silently defining new behavior.
	if generation.fields.len == 0 {
		return error('Upstream IsEmpty expansion has no bool expression for a struct without fields')
	}
	mut conditions := []string{}
	for field in generation.fields {
		conditions << 'value.${field.original.name}.' + if field.kind == .recursive {
			'is_empty()'
		} else {
			'is_none()'
		}
	}
	return 'pub fn (value &${generation.refinement_type()}) is_empty() bool {return ${conditions.join(' && ')}}\n'
}

pub fn (generation &Generation) emit_from(backend &VBackend) !string {
	mut code := ['pub fn ${snake_name(&generation.base_name)}_from_refinement${generation.generic_suffix()}(patch ${generation.refinement_type()}) ${generation.base_type()} {']
	for field in generation.fields {
		name := field.original.name.clone()
		if field.kind == .recursive {
			expression := 'patch.${name}'
			code << ' field_${name}:=${backend.conversion_expression(&field.original.typ, &expression)!}'
		} else if field.kind == .optional {
			// Option::map(Into::into) is the blanket identity conversion for the
			// unchanged inner type, retaining the owner and its None/Some state.
			code << ' field_${name}:=patch.${name}'
		} else {
			code << ' mut owner_${name}:=patch.${name}'
			code << ' field_${name}:=owner_${name}.take() or {${backend.default_expression(&field.original.typ)!}}'
			code << ' drop_owned(owner_${name})'
		}
	}
	code << ' return ${generation.base_type()}{'
	for field in generation.fields {
		code << '  ${field.original.name}:field_${field.original.name}'
	}
	code << ' }'
	code << '}'
	return code.join('\n') + '\n'
}

pub fn (generation &Generation) emit_default(backend &VBackend) !string {
	mut code := [
		'pub fn ${snake_name(&generation.refinement_name)}_default${generation.generic_suffix()}() ${generation.refinement_type()} {',
		' return ${generation.refinement_type()}{',
	]
	for field in generation.fields {
		expression := if field.kind == .recursive {
			backend.default_expression(&field.wrapped)!
		} else {
			'deriverefineable.absent[${value_type(&field)}]()'
		}
		code << '  ${field.original.name}:${expression}'
	}
	code << ' }'
	code << '}'
	return code.join('\n') + '\n'
}

pub fn (generation &Generation) emit_is_some() string {
	/// Returns `true` if all fields are `Some`
	// The source body is existential despite its documentation: preserve ANY.
	mut code := ['// Returns true if all fields are Some (upstream documentation).',
		'pub fn (value &${generation.refinement_type()}) is_some() bool {']
	for field in generation.fields {
		code << ' if value.${field.original.name}.is_some() {return true}'
	}
	code << ' return false'
	code << '}'
	return code.join('\n') + '\n'
}

pub fn (generation &Generation) emit_debug() string {
	if !generation.debug { return '' }
	mut code := ['pub fn (value &${generation.refinement_type()}) str() string {',
		' mut fields:=[]string{}', ' mut all_some:=true']
	for field in generation.fields {
		name := field.original.name.clone()
		code << " if value.${name}.is_some() {fields<<'${name}: '+value.${name}.str()}else{all_some=false}"
	}
	code << " if !all_some {fields<<'..'}"
	code << " return '${generation.refinement_name} { '+fields.join(', ')+' }'"
	code << '}'
	return code.join('\n') + '\n'
}

fn (generation &Generation) emit_serialize() string {
	if !generation.serialize { return '' }
	mut code := ['pub fn (value &${generation.refinement_type()}) to_json() string {',
		' mut fields:=[]string{}']
	for field in generation.fields {
		name := field.original.name.clone()
		condition := if field.kind == .recursive {
			'!value.${name}.is_empty()'
		} else {
			'value.${name}.is_some()'
		}
		code << ' if ${condition} {fields<<\'"${name}":\'+value.${name}.to_json()}'
	}
	code << " return '{'+fields.join(',')+'}'"
	code << '}'
	return code.join('\n') + '\n'
}

// Returns declarations for the caller's V module. The caller imports this
// module and supplies the existing base struct (with the original fields).
pub fn (generation &Generation) v_source(backend &VBackend) !string {
	mut code := []string{}
	for parameter in generation.generics.parameters {
		if parameter.kind == .const_parameter {
			return error('V const-generic lowering requires the native AST adapter for ${parameter.name}')
		}
		for bound in parameter.bounds {
			code << backend.lower_predicate(&WherePredicate{ bounded_type: named_type(parameter.name.clone()), traits: [bound.clone()] }, generation)!
		}
	}
	for predicate in generation.generics.predicates {
		code << backend.lower_predicate(&predicate, generation)!
	}
	code << generation.emit_struct()
	for trait in generation.derivations {
		serialize := 'Serialize'
		// Clone is already implemented by the generated owning structure.
		clone := 'Clone'
		if trait.is_ident(&serialize) || trait.is_ident(&clone) { continue }
		code << backend.derive_trait(&trait, generation)!
	}
	code << generation.emit_base_refine()
	code << generation.emit_base_refined()
	code << generation.emit_base_superset()
	code << generation.emit_base_subtract()
	code << generation.emit_refinement_refine()
	code << generation.emit_refinement_refined()
	code << generation.emit_refinement_superset()
	code << generation.emit_refinement_subtract()
	code << generation.emit_is_empty()!
	code << generation.emit_from(backend)!
	code << generation.emit_default(backend)!
	code << generation.emit_is_some()
	code << generation.emit_debug()
	code << generation.emit_serialize()
	return code.join('\n')
}
