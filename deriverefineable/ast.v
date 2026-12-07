// SPDX-License-Identifier: Apache-2.0
module deriverefineable

// The missing syn/proc_macro host parses native tokens into this owned AST.
// Generic arguments carry their already-lowered V syntax; the source macro
// itself only preserves these arguments and never parses their internals.
pub enum ArgumentsKind {
	none
	angle
	parenthesized
}

pub struct PathArguments implements IClone {
pub:
	kind   ArgumentsKind
	values []string
}

pub struct PathSegment implements IClone {
pub:
	name      string
	arguments PathArguments
}

pub struct AstPath implements IClone {
pub:
	leading_colon bool
	segments      []PathSegment
}

pub fn path(name string) AstPath { return AstPath{ segments: [PathSegment{ name: name }] } }

pub fn (value &AstPath) is_ident(name &string) bool {
	return !value.leading_colon && value.segments.len == 1 && value.segments[0].name == *name && value.segments[0].arguments.kind == .none
}

pub enum TypeKind {
	path
	opaque
	optional
}

pub struct AstType implements IClone {
pub:
	kind           TypeKind
	path           AstPath
	qualified_self bool
	// Native lowering for syntax that V spells differently, e.g. tuple/reference
	// types and fully qualified Rust paths. Wrapping never discards this payload.
	v_syntax string
	inner_v  string
}

pub fn named_type(name string) AstType { return AstType{ path: path(name) } }

pub fn optional_type(inner string) AstType {
	return AstType{ path: AstPath{ segments: [PathSegment{ name: 'Option', arguments: PathArguments{ kind: .angle, values: [inner] } }] } }
}

pub fn (typ &AstType) v_type() string {
	if typ.kind == .optional { return 'deriverefineable.Optional[${typ.inner_v}]' }
	if typ.v_syntax != '' { return typ.v_syntax.clone() }
	if typ.kind == .opaque { return '' }
	mut parts := []string{}
	for segment in typ.path.segments {
		suffix := if segment.arguments.kind == .none {
			''
		} else {
			'[${segment.arguments.values.join(', ')}]'
		}
		if segment.name == 'Option' && typ.path.segments.len == 1 && segment.arguments.values.len == 1 {
			return 'deriverefineable.Optional[${segment.arguments.values[0]}]'
		}
		parts << segment.name + suffix
	}
	return parts.join('.')
}

pub enum MetaKind {
	path
	parse_error
}

pub struct NestedMeta implements IClone {
pub:
	kind       MetaKind
	path       AstPath
	diagnostic string
}

pub struct Attribute implements IClone {
pub:
	path   AstPath
	nested []NestedMeta
}

pub enum Visibility {
	inherited
	public
	crate_visible
	super_visible
	restricted
}

pub struct Field implements IClone {
pub:
	name        string
	has_ident   bool = true
	visibility  Visibility
	restriction string
	typ         AstType
	attributes  []Attribute
}

pub enum DataKind {
	named_struct
	tuple_struct
	unit_struct
	enum_data
	union_data
}

pub enum GenericKind {
	type_parameter
	lifetime
	const_parameter
}

pub struct GenericParameter implements IClone {
pub:
	name          string
	kind          GenericKind
	bounds        []AstPath
	default_value string
}

pub struct WherePredicate implements IClone {
pub:
	bounded_type  AstType
	traits        []AstPath
	source_syntax string
}

pub struct Generics implements IClone {
pub:
	parameters       []GenericParameter
	predicates       []WherePredicate
	has_where_clause bool
}

pub struct DeriveInput implements IClone {
pub:
	name       string
	kind       DataKind
	fields     []Field
	generics   Generics
	attributes []Attribute
}

pub struct TokenStream {
pub:
	source string
}

pub interface Parser {
	parse(tokens TokenStream) !DeriveInput
}

pub fn derive_tokens(tokens TokenStream, parser &Parser) !Generation {
	return derive_refineable(parser.parse(tokens)!)!
}

pub enum FieldKind {
	required
	optional
	recursive
}

pub enum SerializationPolicy {
	none
	skip_none
	default_skip_empty
}

pub struct GeneratedField implements IClone {
pub:
	original      Field
	wrapped       AstType
	kind          FieldKind
	serialization SerializationPolicy
}

pub struct Generation implements IClone {
pub:
	base_name       string
	refinement_name string
	fields          []GeneratedField
	generics        Generics
	clone_bounds    []WherePredicate
	derivations     []AstPath
	debug           bool
	serialize       bool
}

pub fn (generation &'a Generation) field_definitions['a]() &'a []GeneratedField {
	return &generation.fields
}

// Missing arbitrary trait macros and Rust where-predicate lowering are typed
// boundaries. Unsupported requests return errors, never unchecked output.
pub interface VBackend {
	derive_trait(path &AstPath, generation &Generation) !string
	lower_predicate(predicate &WherePredicate, generation &Generation) !string
	default_expression(typ &AstType) !string
	conversion_expression(typ &AstType, expression &string) !string
}

pub struct BuiltinBackend {}

pub fn (backend &BuiltinBackend) derive_trait(trait &AstPath, generation &Generation) !string {
	name := trait.segments.map(it.name).join('::')
	return error('V derivation backend required for ${name} on ${generation.refinement_name}')
}

pub fn (backend &BuiltinBackend) lower_predicate(predicate &WherePredicate, generation &Generation) !string {
	for bound in predicate.traits {
		name := 'Clone'
		if !bound.is_ident(&name) {
			return error('V predicate backend required for ${predicate.bounded_type.v_type()} on ${generation.refinement_name}')
		}
	}
	if predicate.source_syntax != '' {
		return error('V predicate backend required for ${predicate.source_syntax}')
	}
	return ''
}

// Native Rust Default/Into implementations can override these two hooks. The
// built-in lowering covers primitives, Option, and other generated refinements.
pub fn (backend &BuiltinBackend) default_expression(typ &AstType) !string {
	name := typ.v_type()
	if name in ['int', 'i8', 'i16', 'i32', 'i64', 'u8', 'u16', 'u32', 'u64', 'usize', 'isize',
		'f32', 'f64', 'rune'] {
		return '${name}(0)'
	}
	if name == 'bool' { return 'false' }
	if name == 'string' { return "''" }
	if name.starts_with('deriverefineable.Optional[') { return '${name}{}' }
	stem := name.all_before('[')
	if stem.ends_with('Refinement') {
		empty := ''
		return generated_call(&name, '_default', &empty)
	}
	return error('V Default backend required for ${name}')
}

pub fn (backend &BuiltinBackend) conversion_expression(typ &AstType, expression &string) !string {
	name := typ.v_type()
	if name.all_before('[').ends_with('Refinement') { return expression.clone() }
	return generated_call(&name, '_from_refinement', expression)
}
