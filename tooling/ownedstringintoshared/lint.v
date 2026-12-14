// Zed tooling/lints/src/owned_string_into_shared.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module ownedstringintoshared

// ### What it does
//
// Flags expressions that build an owned String from a string literal
// and then immediately convert it with .into() into one of the
// refcounted/shared string types: gpui::SharedString, Arc<str>,
// Rc<str>, or Cow<'_, str>.
//
// The flagged shapes are:
// let label: SharedString = String::from("foo").into();
// let key:   Arc<str>     = "foo".to_string().into();
// let value: Rc<str>      = "foo".to_owned().into();
//
// ### Why is this bad?
//
// Two heap allocations and two copies of the literal happen where one is
// enough: String::from (or to_string/to_owned) allocates a String
// and copies the bytes; the .into() conversion into the refcounted
// destination then allocates an Arc<str>-like buffer and copies the
// bytes a second time. For string literals the destination can be built
// directly from 'static data with no allocation at all.

pub const lint_name = 'OWNED_STRING_INTO_SHARED'
pub const lint_description = 'an owned String is built from a string literal only to be converted into a refcounted string'
pub const lint_level = 'Warn'

pub enum ExprKind { other method_call call path address_of string_literal }
pub enum DefKind { other function associated_function }

pub struct TypeInfo {
pub:
	is_adt bool
	crate_name string
	item_name string
	path string
	first_type_argument_is_str bool
}

// The compiler frontend supplies resolved expressions and types, using
// stable IDs rather than lending Rust HIR pointers across a callback.
pub struct Expr {
pub:
	id u64
	span u64
	from_expansion bool
	kind ExprKind
	name string
	receiver u64
	args []u64
	def_kind DefKind
}

pub interface LintContext {
	expression(id u64) Expr
	expression_type(id u64) TypeInfo
mut:
	warn(span u64, message string)
}

pub struct OwnedStringIntoShared {}

pub fn (l OwnedStringIntoShared) check_expr(expr &Expr, mut cx LintContext) {
	if expr.from_expansion || expr.kind != .method_call || expr.args.len != 0 || expr.name != 'into' { return }
	dest := cx.expression_type(expr.id)
	if !is_refcounted_string_destination(&dest) { return }
	// The receiver must produce an owned String. Confirming this rules
	// out custom into impls on unrelated types that just happen to look
	// similar.
	receiver_ty := cx.expression_type(expr.receiver)
	if !is_std_string(&receiver_ty) { return }
	receiver := cx.expression(expr.receiver)
	if !is_owned_string_built_from_literal(cx, &receiver) { return }
	cx.warn(expr.span, 'this allocates an owned String from a string literal only to convert it into a refcounted string')
}

// Returns true when ty is one of the refcounted/shared string types this
// lint targets: gpui::SharedString, Arc<str>, Rc<str>, or
// Cow<'_, str>.
fn is_refcounted_string_destination(ty &TypeInfo) bool {
	if !ty.is_adt { return false }
	if ty.crate_name == 'gpui_shared_string' && ty.item_name == 'SharedString' { return true }
	return ty.path in ['alloc::sync::Arc', 'std::sync::Arc', 'alloc::rc::Rc', 'std::rc::Rc', 'alloc::borrow::Cow', 'std::borrow::Cow'] && ty.first_type_argument_is_str
}

// Returns true when ty is alloc::string::String.
fn is_std_string(ty &TypeInfo) bool {
	return ty.is_adt && ty.path in ['alloc::string::String', 'std::string::String']
}

// Returns true if expr matches one of:
// * String::from(<string literal>)
// * <string literal>.to_string()
// * <string literal>.to_owned()
fn is_owned_string_built_from_literal(cx &LintContext, expr &Expr) bool {
	match expr.kind {
		.call {
			if expr.args.len != 1 { return false }
			func := cx.expression(expr.receiver)
			if func.kind != .path || func.def_kind !in [.function, .associated_function] || func.name != 'from' { return false }
			arg := cx.expression(expr.args[0])
			return is_string_literal(cx, &arg)
		}
		.method_call {
			if expr.args.len != 0 || expr.name !in ['to_string', 'to_owned'] { return false }
			receiver := cx.expression(expr.receiver)
			return is_string_literal(cx, &receiver)
		}
		else { return false }
	}
}

// Returns true if expr is a string-literal expression, optionally wrapped
// in a single layer of reference (&"lit").
fn is_string_literal(cx &LintContext, expr &Expr) bool {
	if expr.kind == .address_of {
		inner := cx.expression(expr.receiver)
		return inner.kind == .string_literal
	}
	return expr.kind == .string_literal
}
