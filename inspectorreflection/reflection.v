module inspectorreflection

import os

// Token streams and syntax trees own their text. The parser, printer and known
// style macros are typed boundaries to syn, quote, heck and sibling modules.
pub struct TokenStream implements IClone {
pub:
	text string
}
pub struct Attribute implements IClone {
pub:
	path []string
	name_value bool
	literal_string bool
	value string
	tokens string
}
pub enum ParameterKind { value_receiver reference_receiver typed }
pub struct Parameter { pub: kind ParameterKind }
pub struct ReturnType implements IClone {
pub:
	is_path bool
	absolute bool
	segments []string
}
pub enum ItemKind { trait_decl method macro_call other }
pub struct TraitItem implements IClone {
pub:
	kind ItemKind
	name string
	parameters []Parameter
	output ReturnType
	attributes []Attribute
	path []string
	tokens TokenStream
pub mut:
	nested_traits []Trait
}
pub struct Trait implements IClone {
pub:
	name string
	visibility string
	header string
pub mut:
	items []TraitItem
}
pub struct Item {
pub:
	kind ItemKind
pub mut:
	traits []Trait
}
pub struct Syntax {
pub:
	@[required]
	parse_item fn (TokenStream) !Item
	@[required]
	parse_trait fn (TokenStream) !Trait
	@[required]
	print_trait fn (&Trait) TokenStream
	@[required]
	to_snake_case fn (&string) string
}
pub enum StyleMacro {
	style_helpers
	visibility_style_methods
	margin_style_methods
	padding_style_methods
	position_style_methods
	overflow_style_methods
	cursor_style_methods
	border_style_methods
	box_shadow_style_methods
}
pub struct Styles {
pub:
	@[required]
	expand fn (StyleMacro, TokenStream) TokenStream
}
pub struct Environment {
pub:
	package_name fn () !string = current_package_name
}
pub struct MethodInfo implements IClone {
pub:
	name string
	documentation ?string
	configuration []Attribute
}

fn current_package_name() !string {
	return os.getenv_opt('CARGO_PKG_NAME') or { return error('CARGO_PKG_NAME is unavailable') }
}
pub fn error_to_stream(message string) TokenStream {
	return TokenStream{text: 'compile_error!(${rust_string(&message)});'}
}
fn rust_string(value &string) string {
	mut out := '"'
	for ch in value.runes() {
		match ch {
			`\\` { out += '\\\\' }
			`"` { out += '\\"' }
			`\n` { out += '\\n' }
			`\r` { out += '\\r' }
			`\t` { out += '\\t' }
			else {
				if ch < 32 || ch == 127 { out += '\\u{${u32(ch).hex()}}' }
				else { out += ch.str() }
			}
		}
	}
	return out + '"'
}

pub fn derive_inspector_reflection(_args TokenStream, input TokenStream, syntax &Syntax, styles &Styles, environment &Environment) TokenStream {
	mut item := syntax.parse_item(input) or { return error_to_stream(err.msg()) }
	// First, expand any macros in the trait
	if item.kind != .trait_decl {
		return error_to_stream('#[derive_inspector_reflection] can only be applied to traits')
	}
	assert item.traits.len == 1
	mut declaration := item.traits.pop()
	visit_item_trait_mut(mut declaration, syntax, styles)
	// Now process the expanded trait
	return generate_reflected_trait(declaration, syntax, environment)
}

pub fn generate_reflected_trait(declaration Trait, syntax &Syntax, environment &Environment) TokenStream {
	// Determine if we're being called from within the gpui crate
	reflection_path := if is_called_from_gpui_crate(environment) { 'crate::inspector_reflection' } else { '::gpui::inspector_reflection' }
	mut infos := []MethodInfo{}
	for index in 0 .. declaration.items.len {
		item := &declaration.items[index]
		if item.kind != .method { continue }
		mut has_value_self := false
		for parameter in item.parameters {
			if parameter.kind == .value_receiver { has_value_self = true }
		}
		returns_self := item.output.is_path && !item.output.absolute && item.output.segments == ['Self']
		if has_value_self && returns_self && item.parameters.len == 1 {
			infos << MethodInfo{name: item.name.clone(), documentation: extract_doc_comment(&item.attributes), configuration: extract_cfg_attributes(&item.attributes)}
		}
	}
	module_name := syntax.to_snake_case(&declaration.name) + '_reflection'
	mut wrappers := []string{}
	for index in 0 .. infos.len {
		info := unsafe { &infos[index] }
		cfg := configuration_tokens(&info.configuration)
		wrappers << '${cfg}\nfn __wrapper_${info.name}<T: ${declaration.name} + \'static>(value: Box<dyn std::any::Any>) -> Box<dyn std::any::Any> {\nif let Ok(concrete) = value.downcast::<T>() { Box::new(concrete.${info.name}()) } else { panic!("Type mismatch in reflection wrapper"); }\n}'
	}
	original := syntax.print_trait(&declaration)
	method_tokens := methods(&infos, &declaration.name, &reflection_path)
	find_tokens := find_method(&declaration.name, &reflection_path)
	return TokenStream{text: '${original.text}\n/// Implements function reflection\n${declaration.visibility} mod ${module_name} {\nuse super::*;\n${wrappers.join('\n')}\n${method_tokens.text}\n${find_tokens.text}\n}'}
}

// These two helpers emit the generic functions nested in the Rust quote block.
pub fn methods(infos &[]MethodInfo, trait_name &string, reflection_path &string) TokenStream {
	mut entries := []string{}
	for index in 0 .. infos.len {
		info := unsafe { &infos[index] }
		doc := if documentation := info.documentation { 'Some(${rust_string(&documentation)})' } else { 'None' }
		entries << '${configuration_tokens(&info.configuration)}\n${*reflection_path}::FunctionReflection { name: ${rust_string(&info.name)}, function: __wrapper_${info.name}::<T>, documentation: ${doc}, _type: ::std::marker::PhantomData }'
	}
	return TokenStream{text: '/// Get all reflectable methods for a concrete type implementing the trait\npub fn methods<T: ${*trait_name} + \'static>() -> Vec<${*reflection_path}::FunctionReflection<T>> { vec![${entries.join(',\n')}] }'}
}
pub fn find_method(trait_name &string, reflection_path &string) TokenStream {
	return TokenStream{text: '/// Find a method by name for a concrete type implementing the trait\npub fn find_method<T: ${*trait_name} + \'static>(name: &str) -> Option<${*reflection_path}::FunctionReflection<T>> { methods::<T>().into_iter().find(|m| m.name == name) }'}
}
fn configuration_tokens(attributes &[]Attribute) string {
	mut result := []string{}
	for index in 0 .. attributes.len { result << attributes[index].tokens.clone() }
	return result.join('\n')
}
pub fn extract_doc_comment(attributes &[]Attribute) ?string {
	mut lines := []string{}
	for index in 0 .. attributes.len {
		attribute := unsafe { &attributes[index] }
		if attribute.path == ['doc'] && attribute.name_value && attribute.literal_string {
			if attribute.value.starts_with(' ') { lines << attribute.value[1..] }
			else { lines << attribute.value.clone() }
		}
	}
	if lines.len == 0 { return none }
	return lines.join('\n')
}
pub fn extract_cfg_attributes(attributes &[]Attribute) []Attribute {
	mut result := []Attribute{}
	for index in 0 .. attributes.len {
		if attributes[index].path == ['cfg'] { result << attributes[index].clone() }
	}
	return result
}
pub fn is_called_from_gpui_crate(environment &Environment) bool {
	name := environment.package_name() or { return false }
	return name == 'gpui'
}

pub fn visit_item_trait_mut(mut declaration Trait, syntax &Syntax, styles &Styles) {
	mut expanded_items := []TraitItem{}
	mut items_to_keep := []TraitItem{}
	for declaration.items.len > 0 {
		item := declaration.items.pop_left()
		if item.kind == .macro_call {
			if expanded := try_expand_macro(&item, syntax, styles) { expanded_items << expanded }
			else { items_to_keep << item }
		} else { items_to_keep << item }
	}
	expanded_items << items_to_keep
	declaration.items = expanded_items
	// Continue visiting the nested traits represented by the syntax adapter.
	for index in 0 .. declaration.items.len {
		for nested_index in 0 .. declaration.items[index].nested_traits.len {
			visit_item_trait_mut(mut declaration.items[index].nested_traits[nested_index], syntax, styles)
		}
	}
}
pub fn try_expand_macro(item &TraitItem, syntax &Syntax, styles &Styles) ?[]TraitItem {
	name := path_to_string(&item.path)
	kind := match name {
		'gpui_macros::style_helpers', 'style_helpers' { StyleMacro.style_helpers }
		'gpui_macros::visibility_style_methods', 'visibility_style_methods' { StyleMacro.visibility_style_methods }
		'gpui_macros::margin_style_methods', 'margin_style_methods' { StyleMacro.margin_style_methods }
		'gpui_macros::padding_style_methods', 'padding_style_methods' { StyleMacro.padding_style_methods }
		'gpui_macros::position_style_methods', 'position_style_methods' { StyleMacro.position_style_methods }
		'gpui_macros::overflow_style_methods', 'overflow_style_methods' { StyleMacro.overflow_style_methods }
		'gpui_macros::cursor_style_methods', 'cursor_style_methods' { StyleMacro.cursor_style_methods }
		'gpui_macros::border_style_methods', 'border_style_methods' { StyleMacro.border_style_methods }
		'gpui_macros::box_shadow_style_methods', 'box_shadow_style_methods' { StyleMacro.box_shadow_style_methods }
		else { return none }
	}
	expanded := styles.expand(kind, item.tokens.clone())
	return parse_expanded_items(expanded, syntax)
}
pub fn path_to_string(path &[]string) string { return path.join('::') }
pub fn parse_expanded_items(expanded TokenStream, syntax &Syntax) []TraitItem {
	wrapped := TokenStream{text: 'trait Dummy {\n${expanded.text}\n}'}
	mut declaration := syntax.parse_trait(wrapped) or { panic(err) }
	mut result := []TraitItem{}
	for declaration.items.len > 0 { result << declaration.items.pop_left() }
	return result
}
