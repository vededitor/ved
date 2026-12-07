module deriverefineable

import os
import sync.arc

fn make_attributes() []Attribute {
	return [Attribute{ path: path('refineable'), nested: [
		NestedMeta{ path: path('Debug') },
		NestedMeta{ path: path('Serialize') },
	] }]
}

fn config_ast() DeriveInput {
	return DeriveInput{
		name:       'Config'
		attributes: make_attributes()
		fields:     [
			Field{ name: 'title', typ: named_type('string'), visibility: .public },
			Field{ name: 'enabled', typ: named_type('bool') },
			Field{ name: 'child', typ: named_type('Child'), attributes: [Attribute{ path: path('refineable') }] },
			Field{ name: 'note', typ: optional_type('string') },
			Field{ name: 'nested', typ: optional_type('deriverefineable.Optional[string]') },
		]
	}
}

fn test_field_classification_and_wrapper_qualification() {
	field := Field{ name: 'value', typ: optional_type('int') }
	assert is_optional_field(&field)
	wrapper := get_wrapper_type(&field, &field.typ) or { panic(err) }
	assert wrapper == field.typ
	qualified := Field{ name: 'value', typ: AstType{ path: AstPath{ segments: [
		PathSegment{ name: 'std' },
		PathSegment{ name: 'option' },
		PathSegment{ name: 'Option', arguments: PathArguments{ kind: .angle, values: ['int'] } },
	] }, v_syntax: 'deriverefineable.Optional[int]' } }
	assert !is_optional_field(&qualified)
	wrapped := get_wrapper_type(&qualified, &qualified.typ) or { panic(err) }
	assert wrapped.v_type() == 'deriverefineable.Optional[deriverefineable.Optional[int]]'
	recursive := Field{ name: 'child', typ: AstType{ path: AstPath{ segments: [
		PathSegment{ name: 'a' },
		PathSegment{ name: 'Node', arguments: PathArguments{ kind: .angle, values: ['T'] } },
	] } }, attributes: [Attribute{ path: path('refineable') }] }
	assert is_refineable_field(&recursive)
	result := get_wrapper_type(&recursive, &recursive.typ) or { panic(err) }
	assert result.v_type() == 'NodeRefinement[T]'
	already := Field{ name: 'child', typ: named_type('NodeRefinement'), attributes: [Attribute{ path: path('refineable') }] }
	assert (get_wrapper_type(&already, &already.typ) or { panic(err) }).v_type() == 'NodeRefinement'
	non_path := Field{ name: 'child', typ: AstType{ kind: .opaque, v_syntax: '(int, int)' }, attributes: [Attribute{ path: path('refineable') }] }
	if _ := get_wrapper_type(&non_path, &non_path.typ) {
		assert false
	} else {
		assert err.msg() == 'Expected struct type for a refineable field'
	}
	qself := Field{ name: 'qualified', typ: AstType{ path: path('Option'), qualified_self: true } }
	assert !is_optional_field(&qself)
}

fn test_first_attribute_parse_failure_and_trait_preservation() {
	generation := derive_refineable(DeriveInput{
		name:       'State'
		fields:     [Field{ name: 'n', typ: named_type('int') }]
		attributes: [
			Attribute{ path: path('refineable'), nested: [
				NestedMeta{ path: path('Debug') },
				NestedMeta{ path: path('Serialize') },
				NestedMeta{ path: path('Custom') },
				NestedMeta{ path: path('Custom') },
				NestedMeta{ kind: .parse_error, diagnostic: 'invalid trailing tokens' },
				NestedMeta{ path: path('Ignored') },
			] },
			Attribute{ path: path('refineable'), nested: [NestedMeta{ path: path('NeverVisited') }] },
		]
	}) or { panic(err) }
	assert generation.debug && generation.serialize
	assert generation.derivations.len == 3
	assert generation.derivations[1].segments[0].name == 'Custom'
	assert generation.derivations[2].segments[0].name == 'Custom'
	assert generation.fields[0].serialization == .skip_none
	if _ := generation.v_source(&BuiltinBackend{}) {
		assert false
	} else {
		assert err.msg().contains('Custom')
	}
}

fn test_generics_clone_bounds_visibility_and_invalid_shapes() {
	generation := derive_refineable(DeriveInput{ name: 'Generic', generics: Generics{ parameters: [GenericParameter{ name: 'T', bounds: [path('Clone')], default_value: 'int' }], predicates: [WherePredicate{ bounded_type: named_type('T'), traits: [path('Existing')] }], has_where_clause: true }, fields: [
		Field{ name: 'first', typ: named_type('T'), visibility: .restricted, restriction: 'super::scope' },
		Field{ name: 'second', typ: named_type('T'), visibility: .public },
	] }) or { panic(err) }
	assert generation.generics.parameters[0].default_value == ''
	assert generation.generics.parameters[0].bounds[0].segments[0].name == 'Clone'
	assert generation.generics.has_where_clause
	assert generation.generics.predicates.len == 3 && generation.clone_bounds.len == 2
	assert generation.clone_bounds[0] == generation.clone_bounds[1]
	assert generation.generics.predicates[0].traits[0].segments[0].name == 'Existing'
	definitions := generation.field_definitions()
	assert (*definitions)[0].original.restriction == 'super::scope'
	assert generation.emit_struct().contains('GenericRefinement[T]')
	for kind in [DataKind.tuple_struct, .unit_struct, .enum_data, .union_data] {
		if _ := derive_refineable(DeriveInput{ name: 'Bad', kind: kind }) {
			assert false
		} else {
			assert err.msg() == 'This derive macro only supports structs with named fields'
		}
	}
	empty := derive_refineable(DeriveInput{ name: 'Empty' }) or { panic(err) }
	if _ := empty.emit_is_empty() {
		assert false
	} else {
		assert err.msg().contains('without fields')
	}
	assert empty.emit_is_some().contains('return false')
}

fn test_emitted_branches_are_borrowing_and_consuming_and_debug_is_any() {
	generation := derive_refineable(config_ast()) or { panic(err) }
	assert generation.fields[0].wrapped.v_type() == 'deriverefineable.Optional[string]'
	assert generation.fields[2].serialization == .default_skip_empty
	assert generation.fields[3].kind == .optional
	assert generation.emit_base_refine().contains('clone_value(item)')
	assert !generation.emit_base_refined().contains('clone_value')
	assert generation.emit_base_refined().contains('result.child=result.child.refined(patch.child)')
	assert generation.emit_base_superset().contains('patch.note.is_some() && !value.note.equals')
	assert generation.emit_base_subtract().contains('value.title!=*item')
	assert generation.emit_refinement_subtract().contains('value.title.equals(&patch.title)')
	assert generation.emit_debug().contains("fields<<'..'")
	assert generation.emit_is_some().contains('if value.title.is_some() {return true}')
	assert generation.emit_serialize().contains('!value.child.is_empty()')
	assert generation.emit_serialize().contains('value.note.is_some()')
}

fn test_owned_optional_clones_moves_nested_none_and_resource_release() {
	mut value := some('alpha'.clone())
	assert value.is_some()
	ptr := value.get() or { panic('missing') }
	assert *ptr == 'alpha'
	cloned := value.clone()
	assert value.equals(&cloned)
	moved := value.take() or { panic('missing') }
	assert moved == 'alpha' && value.is_none()
	value.set('beta'.clone())
	assert value.str() == 'Some(beta)'
	nested := some(absent[string]())
	assert nested.is_some() && nested.to_json() == 'null'
	owner := arc.new('shared'.clone())
	weak := owner.downgrade()
	{
		mut container := some(owner.clone())
		assert owner.strong_count() == 2
		copy := container.clone()
		assert owner.strong_count() == 3
		drop_owned(copy)
		assert owner.strong_count() == 2
		extracted := container.take() or { panic('missing') }
		drop_owned(extracted)
		assert owner.strong_count() == 1
		container.set(owner.clone())
		container.set(owner.clone())
		assert owner.strong_count() == 2
		drop_owned(container)
	}
	assert owner.strong_count() == 1
	drop_owned(owner)
	assert weak.upgrade() == none
}

struct NativeParser {}

fn (parser &NativeParser) parse(tokens TokenStream) !DeriveInput {
	defer { drop_owned(tokens) }
	if tokens.source != 'struct Native { n: i32 }' { return error('native parse error') }
	return DeriveInput{ name: 'Native', fields: [Field{ name: 'n', typ: named_type('int') }] }
}

fn test_parser_boundary_error_and_default_into_adapters() {
	generation := derive_tokens(TokenStream{ source: 'struct Native { n: i32 }' }, &NativeParser{}) or { panic(err) }
	assert generation.base_name == 'Native'
	if _ := derive_tokens(TokenStream{ source: 'bad tokens' }, &NativeParser{}) {
		assert false
	} else {
		assert err.msg() == 'native parse error'
	}
	backend := BuiltinBackend{}
	primitive := named_type('string')
	custom := named_type('CustomNonzeroDefault')
	assert (backend.default_expression(&primitive) or { panic(err) }) == "''"
	if _ := backend.default_expression(&custom) {
		assert false
	} else {
		assert err.msg().contains('Default backend required')
	}
	code := generation.v_source(&backend) or { panic(err) }
	assert code.contains('native_from_refinement')
	assert code.contains('owner_n.take() or {int(0)}')
	assert !code.contains('fn (value &NativeRefinement) str()')
}

fn test_compile_and_run_generated_methods_under_ownership_and_sanitizers() {
	child := derive_refineable(DeriveInput{ name: 'Child', attributes: make_attributes(), fields: [Field{ name: 'count', typ: named_type('int') }] }) or { panic(err) }
	config := derive_refineable(config_ast()) or { panic(err) }
	prefix := 'module main\nimport deriverefineable\nstruct Child implements IClone {mut: count int}\nstruct Config implements IClone {mut: title string enabled bool child Child note deriverefineable.Optional[string] nested deriverefineable.Optional[deriverefineable.Optional[string]]}\n'
	child_source := child.v_source(&BuiltinBackend{}) or { panic(err) }
	config_source := config.v_source(&BuiltinBackend{}) or { panic(err) }
	body := $embed_file('generated_consumer.v.txt').to_string()
	source := prefix + child_source + config_source + body
	os.mkdir_all('build/deriverefineable_generated') or { panic(err) }
	os.write_file('build/deriverefineable_generated/main.v', source) or { panic(err) }
	configured := os.getenv('V_COMPILER')
	compiler := if configured == '' {
		os.real_path('build/toolchain/v/v3_ownership')
	} else {
		configured.clone()
	}
	for sanitize in [false, true] {
		mut command := [compiler.clone(), '-ownership', '-nocache', '-b', 'c', '-cc', 'gcc', '-gc',
			'none', '-no-parallel', '-W', '-no-skip-unused']
		if sanitize {
			command << ['-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer', '-ldflags',
				'-fsanitize=address,undefined']
		}
		command << ['-o', 'build/deriverefineable_generated/consumer',
			'build/deriverefineable_generated/main.v']
		compiled := os.exec(command)
		assert compiled.exit_code == 0, compiled.output
		run := os.exec(['build/deriverefineable_generated/consumer'])
		assert run.exit_code == 0, run.output
		assert !run.output.contains('double string.free()') && !run.output.contains('runtime error:')
	}
}
