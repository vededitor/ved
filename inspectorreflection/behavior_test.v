module inspectorreflection

fn fixture_method(name string, parameters []Parameter, output ReturnType) TraitItem {
	return TraitItem{kind: .method, name: name.clone(), parameters: parameters, output: output, tokens: TokenStream{text: 'fn ${name}(self) -> Self;'}}
}
fn fixture_self() ReturnType { return ReturnType{is_path: true, segments: ['Self']} }
fn fixture_parse_item(input TokenStream) !Item {
	if input.text == 'bad syntax' { return error('parser failed at input') }
	if input.text == 'struct Other;' { return Item{kind: .other} }
	return Item{kind: .trait_decl, traits: [Trait{name: 'HTTPStyle', visibility: 'pub', header: 'pub trait HTTPStyle {', items: [
		TraitItem{kind: .method, name: 'show', parameters: [Parameter{kind: .value_receiver}], output: fixture_self(), tokens: TokenStream{text: 'fn show(mut self) -> Self { self }'}, attributes: [
			Attribute{path: ['doc'], name_value: true, literal_string: true, value: ' Display "quoted"'},
			Attribute{path: ['doc'], name_value: true, literal_string: true, value: '  second'},
			Attribute{path: ['cfg'], tokens: '#[cfg(feature = "inspector")]'},
			Attribute{path: ['cfg_attr'], tokens: '#[cfg_attr(feature = "other", inline)]'},
		]},
		fixture_method('reference', [Parameter{kind: .reference_receiver}], fixture_self()),
		fixture_method('extra', [Parameter{kind: .value_receiver}, Parameter{kind: .typed}], fixture_self()),
		fixture_method('typed', [Parameter{kind: .typed}], fixture_self()),
		fixture_method('wrong_return', [Parameter{kind: .value_receiver}], ReturnType{is_path: true, segments: ['other', 'Self']}),
		fixture_method('absolute', [Parameter{kind: .value_receiver}], ReturnType{is_path: true, absolute: true, segments: ['Self']}),
		TraitItem{kind: .macro_call, path: ['style_helpers'], tokens: TokenStream{text: 'style_helpers!();'}},
		TraitItem{kind: .macro_call, path: ['external', 'unknown'], tokens: TokenStream{text: 'external::unknown!();'}},
	]}]}
}
fn fixture_parse_trait(input TokenStream) !Trait {
	assert input.text.starts_with('trait Dummy {\n')
	name := input.text.all_after('fn ').all_before('(')
	return Trait{name: 'Dummy', header: 'trait Dummy {', items: [fixture_method(name, [Parameter{kind: .value_receiver}], fixture_self())]}
}
fn fixture_print(declaration &Trait) TokenStream {
	mut parts := []string{}
	for item in declaration.items { parts << item.tokens.text.clone() }
	return TokenStream{text: '${declaration.header}\n${parts.join('\n')}\n}'}
}
fn fixture_snake(name &string) string {
	assert *name == 'HTTPStyle'
	return 'http_style'
}
fn fixture_expand(kind StyleMacro, input TokenStream) TokenStream {
	assert input.text.len > 0
	return TokenStream{text: 'fn expanded_${kind}(self) -> Self;'}
}
fn fixture_syntax() Syntax { return Syntax{parse_item: fixture_parse_item, parse_trait: fixture_parse_trait, print_trait: fixture_print, to_snake_case: fixture_snake} }
fn fixture_styles() Styles { return Styles{expand: fixture_expand} }
fn fixture_internal() !string { return 'gpui' }
fn fixture_external() !string { return 'another_crate' }
fn fixture_missing() !string { return error('missing environment variable') }

fn test_expansion_selects_exact_methods_and_emits_real_wrappers_and_metadata() {
	syntax := fixture_syntax()
	styles := fixture_styles()
	internal := Environment{package_name: fixture_internal}
	result := derive_inspector_reflection(TokenStream{}, TokenStream{text: 'trait input'}, &syntax, &styles, &internal)
	assert result.text.contains('pub mod http_style_reflection')
	assert result.text.contains('fn __wrapper_show<T: HTTPStyle + \'static>')
	assert result.text.contains('value.downcast::<T>()')
	assert result.text.contains('Box::new(concrete.show())')
	assert result.text.contains('panic!("Type mismatch in reflection wrapper")')
	assert result.text.contains('crate::inspector_reflection::FunctionReflection')
	assert result.text.contains('documentation: Some("Display \\"quoted\\"\\n second")')
	assert result.text.count('#[cfg(feature = "inspector")]') == 2
	assert !result.text.contains('#[cfg_attr(')
	assert result.text.contains('pub fn methods<T: HTTPStyle + \'static>()')
	assert result.text.contains('methods::<T>().into_iter().find(|m| m.name == name)')
	assert result.text.contains('fn __wrapper_expanded_style_helpers')
	for name in ['reference', 'extra', 'typed', 'wrong_return', 'absolute'] {
		assert !result.text.contains('fn __wrapper_${name}')
	}
	assert result.text.contains('external::unknown!();')
	expanded_index := result.text.index('fn expanded_style_helpers') or { panic('missing expansion') }
	original_index := result.text.index('fn show') or { panic('missing original method') }
	assert expanded_index < original_index
}
fn test_external_crate_errors_and_empty_documentation() {
	syntax := fixture_syntax()
	styles := fixture_styles()
	environment := Environment{package_name: fixture_external}
	result := derive_inspector_reflection(TokenStream{}, TokenStream{text: 'trait input'}, &syntax, &styles, &environment)
	assert result.text.contains('::gpui::inspector_reflection::FunctionReflection')
	nontrait := derive_inspector_reflection(TokenStream{}, TokenStream{text: 'struct Other;'}, &syntax, &styles, &environment)
	assert nontrait.text == 'compile_error!("#[derive_inspector_reflection] can only be applied to traits");'
	invalid := derive_inspector_reflection(TokenStream{}, TokenStream{text: 'bad syntax'}, &syntax, &styles, &environment)
	assert invalid.text == 'compile_error!("parser failed at input");'
	missing := Environment{package_name: fixture_missing}
	assert !is_called_from_gpui_crate(&missing)
	attributes := [Attribute{path: ['doc'], value: 'ignored'}, Attribute{path: ['cfg_attr'], tokens: 'ignored'}]
	assert extract_doc_comment(&attributes) == none
	assert extract_cfg_attributes(&attributes).len == 0
	precise := [Attribute{path: ['doc'], name_value: true, literal_string: true, value: '  two leading\t'}, Attribute{path: ['doc'], name_value: true, literal_string: true, value: '\tuntouched'}]
	assert extract_doc_comment(&precise) or { panic('missing docs') } == ' two leading\t\n\tuntouched'
}
fn test_known_macro_dispatch_order_and_nested_visitation() {
	syntax := fixture_syntax()
	styles := fixture_styles()
	names := ['style_helpers', 'visibility_style_methods', 'margin_style_methods', 'padding_style_methods', 'position_style_methods', 'overflow_style_methods', 'cursor_style_methods', 'border_style_methods', 'box_shadow_style_methods']
	mut items := [fixture_method('original_first', [Parameter{kind: .value_receiver}], fixture_self())]
	for name in names {
		for prefix in [false, true] {
			path := if prefix { ['gpui_macros', name.clone()] } else { [name.clone()] }
			items << TraitItem{kind: .macro_call, path: path, tokens: TokenStream{text: 'input'}}
		}
	}
	items << TraitItem{kind: .method, name: 'nested', nested_traits: [Trait{name: 'Nested', items: [TraitItem{kind: .macro_call, path: ['padding_style_methods'], tokens: TokenStream{text: 'nested input'}}]}]}
	mut declaration := Trait{name: 'HTTPStyle', items: items}
	visit_item_trait_mut(mut declaration, &syntax, &styles)
	assert declaration.items.len == 20
	for index in 0 .. names.len {
		assert declaration.items[index * 2].name == 'expanded_${names[index]}'
		assert declaration.items[index * 2 + 1].name == 'expanded_${names[index]}'
	}
	assert declaration.items[18].name == 'original_first'
	assert declaration.items[19].nested_traits[0].items[0].name == 'expanded_padding_style_methods'
}
