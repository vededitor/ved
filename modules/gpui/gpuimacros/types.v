module gpuimacros

import sync.arc

// A lossless owned token payload crosses the proc_macro/proc_macro2 boundary.
// Parsing, spans and expansion belong to the sibling generator adapter.
pub struct TokenStream implements Owned {
pub:
	text string
	spans []u64
}

pub fn tokens(text string) TokenStream {
	return TokenStream{text: text}
}

pub fn (stream &TokenStream) clone() TokenStream {
	return TokenStream{text: stream.text.clone(), spans: stream.spans.clone()}
}

pub enum MacroKind {
	derive_action
	register_action
	derive_into_element
	derive_render
	derive_app_context
	derive_visual_context
	style_helpers
	visibility_style_methods
	margin_style_methods
	padding_style_methods
	position_style_methods
	overflow_style_methods
	cursor_style_methods
	border_style_methods
	box_shadow_style_methods
	test
	bench
	property_test
	derive_inspector_reflection
}

pub struct Generator implements Owned, Drop {
pub:
	context voidptr
	expand fn (voidptr, MacroKind, TokenStream, TokenStream) TokenStream = missing_generator
	release fn (voidptr) = no_release
}

fn no_release(_ voidptr) {}

pub fn (mut generator Generator) drop() {
	generator.release(generator.context)
}

// Missing sibling generators produce an explicit compiler diagnostic, never
// a fabricated successful expansion or an empty token stream.
pub fn missing_generator(_ voidptr, kind MacroKind, arguments TokenStream, input TokenStream) TokenStream {
	drop_owned(arguments)
	drop_owned(input)
	return tokens('compile_error!("missing gpui_macros sibling generator: ${kind}");')
}

pub struct Macros implements Owned {
pub:
	generator arc.Arc[Generator]
}

pub fn new_macros(generator Generator) Macros {
	return Macros{generator: arc.new(generator)}
}

pub fn (macros &Macros) clone() Macros {
	return Macros{generator: macros.generator.clone()}
}

pub fn (macros &'a Macros) borrow['a]() &'a Generator {
	return macros.generator.get()
}

fn dispatch(macros &Macros, kind MacroKind, arguments TokenStream, input TokenStream) TokenStream {
	generator := macros.generator.get()
	return generator.expand(generator.context, kind, arguments, input)
}

pub struct Ident implements Owned {
pub:
	name string
	span u64
}

pub fn (ident &Ident) clone() Ident {
	return Ident{name: ident.name.clone(), span: ident.span}
}

pub struct AttributePath implements Owned {
pub:
	absolute bool
	segments []string
}

pub struct Field implements Owned {
pub:
	ident ?Ident
	attributes []AttributePath
}

pub enum DataKind { structure enumeration union_type }

pub struct DeriveInput implements Owned {
pub:
	kind DataKind
	fields []Field
}

fn clone_field_ident(field &Field) ?Ident {
	return (field.ident or { return none }).clone()
}

pub fn get_simple_attribute_field(ast &DeriveInput, name string) ?Ident {
	if ast.kind != .structure { return none }
	for i in 0 .. ast.fields.len {
		field := &ast.fields[i]
		for j in 0 .. field.attributes.len {
			attribute := &field.attributes[j]
			if !attribute.absolute && attribute.segments.len == 1 && attribute.segments[0] == name {
				return clone_field_ident(field) or { panic('called Option::unwrap() on a None value') }
			}
		}
	}
	return none
}
