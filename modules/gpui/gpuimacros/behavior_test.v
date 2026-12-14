module gpuimacros

struct Probe {
mut:
	kinds []MacroKind
	arguments []string
	inputs []string
	releases int
}

fn expand_probe(context voidptr, kind MacroKind, arguments TokenStream, input TokenStream) TokenStream {
	mut probe := unsafe { &Probe(context) }
	probe.kinds << kind
	probe.arguments << arguments.text.clone()
	probe.inputs << input.text.clone()
	return TokenStream{text: input.text.clone(), spans: input.spans.clone()}
}

fn release_probe(context voidptr) {
	mut probe := unsafe { &Probe(context) }
	probe.releases++
}

fn fixture_macros(probe &Probe) Macros {
	return new_macros(Generator{context: unsafe { voidptr(probe) }, expand: expand_probe, release: release_probe})
}

fn test_each_entry_point_forwards_the_exact_kind_and_owned_payload() {
	mut probe := Probe{}
	macros := fixture_macros(&probe)
	assert derive_action(&macros, tokens('action'.to_owned())).text == 'action'
	assert register_action(&macros, tokens('register'.to_owned())).text == 'register'
	assert derive_into_element(&macros, tokens('into'.to_owned())).text == 'into'
	assert derive_render(&macros, tokens('render'.to_owned())).text == 'render'
	assert derive_app_context(&macros, tokens('app'.to_owned())).text == 'app'
	assert derive_visual_context(&macros, tokens('visual'.to_owned())).text == 'visual'
	assert style_helpers(&macros, tokens('styles'.to_owned())).text == 'styles'
	assert visibility_style_methods(&macros, tokens('visibility'.to_owned())).text == 'visibility'
	assert margin_style_methods(&macros, tokens('margin'.to_owned())).text == 'margin'
	assert padding_style_methods(&macros, tokens('padding'.to_owned())).text == 'padding'
	assert position_style_methods(&macros, tokens('position'.to_owned())).text == 'position'
	assert overflow_style_methods(&macros, tokens('overflow'.to_owned())).text == 'overflow'
	assert cursor_style_methods(&macros, tokens('cursor'.to_owned())).text == 'cursor'
	assert border_style_methods(&macros, tokens('border'.to_owned())).text == 'border'
	assert box_shadow_style_methods(&macros, tokens('shadow'.to_owned())).text == 'shadow'
	assert test(&macros, tokens('iterations = 5'.to_owned()), tokens('test body'.to_owned())).text == 'test body'
	assert bench(&macros, tokens('inputs = values()'.to_owned()), tokens('bench body'.to_owned())).text == 'bench body'
	assert property_test(&macros, tokens('strategy'.to_owned()), tokens('property body'.to_owned())).text == 'property body'
	assert derive_inspector_reflection(&macros, tokens('preserved args'.to_owned()), tokens('trait'.to_owned())).text == 'trait'
	assert probe.kinds.len == 19
	for i in 0 .. 19 { assert int(probe.kinds[i]) == i }
	for i in 0 .. 15 { assert probe.arguments[i] == '' }
	assert probe.arguments[15..] == ['iterations = 5', 'inputs = values()', 'strategy', 'preserved args']
	drop_owned(macros)
	assert probe.releases == 1
}

fn test_property_conversion_preserves_tokens_and_spans() {
	mut probe := Probe{}
	macros := fixture_macros(&probe)
	output := property_test(&macros, TokenStream{}, TokenStream{text: 'a /* trivia */ + b'.to_owned(), spans: [u64(7), 19]})
	assert output.text == 'a /* trivia */ + b'
	assert output.spans == [u64(7), 19]
}

fn test_cloned_generator_survives_original_and_releases_once() {
	mut probe := Probe{}
	first := fixture_macros(&probe)
	second := first.clone()
	weak := first.generator.downgrade()
	drop_owned(first)
	assert probe.releases == 0
	assert derive_action(&second, tokens('still available'.to_owned())).text == 'still available'
	drop_owned(second)
	assert probe.releases == 1
	assert weak.upgrade() == none
}

fn test_missing_generators_emit_an_explicit_compile_error() {
	macros := new_macros(Generator{})
	result := derive_action(&macros, tokens('struct Item;'.to_owned()))
	assert result.text.contains('compile_error!')
	assert result.text.contains('derive_action')
}

fn field_named(name string, paths []AttributePath) Field {
	return Field{ident: Ident{name: name, span: 87}, attributes: paths}
}

fn test_simple_attribute_matches_only_unqualified_paths_and_first_field() {
	ast := DeriveInput{fields: [
		field_named('absolute'.to_owned(), [AttributePath{absolute: true, segments: ['app'.to_owned()]}]),
		field_named('qualified'.to_owned(), [AttributePath{segments: ['gpui'.to_owned(), 'app'.to_owned()]}]),
		field_named('first'.to_owned(), [AttributePath{segments: ['other'.to_owned()]}, AttributePath{segments: ['app'.to_owned()]}]),
		field_named('second'.to_owned(), [AttributePath{segments: ['app'.to_owned()]}]),
	]}
	ident := get_simple_attribute_field(&ast, 'app') or { panic('expected field') }
	assert ident.name == 'first'
	assert ident.span == 87
	drop_owned(ast)
	assert ident.name == 'first'
}

fn test_non_struct_and_missing_fields_return_none() {
	enum_ast := DeriveInput{kind: .enumeration}
	union_ast := DeriveInput{kind: .union_type}
	empty_ast := DeriveInput{}
	assert get_simple_attribute_field(&enum_ast, 'app') == none
	assert get_simple_attribute_field(&union_ast, 'app') == none
	assert get_simple_attribute_field(&empty_ast, 'app') == none
}
