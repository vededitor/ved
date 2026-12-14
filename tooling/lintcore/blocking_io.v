// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of tooling/lints/src/blocking_io_on_foreground.rs.
module lintcore

/// ### What it does
///
/// Flags calls to known blocking IO functions from the standard library
/// (`std::fs`, `std::thread::sleep`, `std::process::Command`, `std::net`)
/// when they appear inside a function that receives a synchronous GPUI
/// context parameter (`&App`, `&mut App`, `&Context<T>`,
/// `&mut Context<T>`, `&mut Window`) or directly inside a
/// `Render::render` / `RenderOnce::render` method.
///
/// ### Why is this bad?
///
/// In GPUI, code that receives a synchronous context type runs on the
/// foreground (UI) thread. A blocking IO call on this thread freezes the
/// application until the syscall returns.
pub struct BlockingIoOnForeground {}

const blocking_fn_paths = [
	// std::fs free functions
	'std::fs::read',
	'std::fs::read_to_string',
	'std::fs::write',
	'std::fs::read_dir',
	'std::fs::read_link',
	'std::fs::metadata',
	'std::fs::symlink_metadata',
	'std::fs::set_permissions',
	'std::fs::canonicalize',
	'std::fs::create_dir',
	'std::fs::create_dir_all',
	'std::fs::remove_file',
	'std::fs::remove_dir',
	'std::fs::remove_dir_all',
	'std::fs::copy',
	'std::fs::rename',
	'std::fs::hard_link',
	// std::fs::File associated functions
	'std::fs::File::open',
	'std::fs::File::create',
	'std::fs::File::create_new',
	// std::thread
	'std::thread::sleep',
	// std::path::Path methods (resolved via method call def_id)
	'std::path::Path::metadata',
	'std::path::Path::symlink_metadata',
	'std::path::Path::read_link',
	'std::path::Path::read_dir',
	'std::path::Path::exists',
	'std::path::Path::try_exists',
	'std::path::Path::is_file',
	'std::path::Path::is_dir',
	'std::path::Path::is_symlink',
	'std::path::Path::canonicalize',
	// std::net associated functions
	'std::net::TcpStream::connect',
	'std::net::TcpStream::connect_timeout',
	'std::net::TcpListener::bind',
	'std::net::UdpSocket::bind',
]

fn blocking_method(receiver &TypeInfo, method string) bool {
	if !receiver.is_adt { return false }
	return match receiver.item_name {
		// std::process
		'Command' { method in ['output', 'status', 'spawn'] }
		'Child' { method in ['wait', 'wait_with_output'] }
		// std::fs::File instance methods
		'File' { method in ['sync_all', 'sync_data', 'set_len', 'metadata', 'try_clone', 'set_permissions'] }
		// std::net — TCP
		'TcpStream' { method in ['connect', 'peek'] }
		'TcpListener' { method in ['bind', 'accept', 'incoming'] }
		// std::net — UDP
		'UdpSocket' { method in ['send', 'send_to', 'recv', 'recv_from', 'peek', 'peek_from'] }
		// std::sync
		'Mutex' { method == 'lock' }
		'RwLock' { method in ['read', 'write'] }
		'Condvar' { method in ['wait', 'wait_timeout', 'wait_while'] }
		'Barrier' { method == 'wait' }
		// std::sync::mpsc
		'Receiver' { method in ['recv', 'recv_timeout'] }
		'SyncSender' { method == 'send' }
		else { false }
	}
}

fn has_blocking_path(cx &Context, expr &Expr) bool {
	index := expr.definition or { return false }
	return index >= 0 && index < cx.definitions.len && cx.definitions[index].path in blocking_fn_paths
}

fn is_blocking_call(cx &Context, expr &Expr) bool {
	match expr.kind {
		.call {
			if expr.callee < 0 || expr.callee >= cx.expressions.len { return false }
			callee := &cx.expressions[expr.callee]
			return callee.kind == .path && has_blocking_path(cx, callee)
		}
		.method_call {
			if has_blocking_path(cx, expr) { return true }
			if expr.receiver < 0 || expr.receiver >= cx.expressions.len { return false }
			return blocking_method(&cx.expressions[expr.receiver].type_info, expr.method_name)
		}
		else { return false }
	}
}

/// Returns `true` if `ty` (after peeling references) is a synchronous GPUI
/// foreground type: `App`, `Context`, or `Window`.
fn is_gpui_foreground_type(ty &TypeInfo) bool {
	return ty.is_adt && ty.crate_name == 'gpui' && ty.item_name in ['App', 'Context', 'Window']
}

/// Walks up the HIR parent chain from `hir_id` to find the enclosing
/// function. Returns `true` if that function has a parameter whose type is a
/// synchronous GPUI context type. Returns `false` if a closure boundary is
/// crossed first (the closure might run on a background thread).
fn is_in_foreground_fn(cx &Context, expr &Expr) bool {
	for parent in expr.parents {
		match parent.kind {
			.closure, .non_function_item { return false }
			.function, .impl_function, .trait_function {
				return owner_has_foreground_param(cx, parent.owner)
			}
			.other {}
		}
	}
	return false
}

/// Checks whether the function identified by `local_def_id` has any parameter
/// whose type is a synchronous GPUI foreground type.
fn owner_has_foreground_param(cx &Context, owner int) bool {
	if owner < 0 || owner >= cx.definitions.len { return false }
	for input in cx.definitions[owner].inputs {
		if is_gpui_foreground_type(&input) { return true }
	}
	return false
}

// render_helpers.rs checks the implementing trait independently of the signature.
fn is_directly_in_render_method(cx &Context, expr &Expr) bool {
	for parent in expr.parents {
		if parent.kind == .closure { return false }
		if parent.kind != .impl_function || parent.owner < 0 || parent.owner >= cx.definitions.len {
			continue
		}
		owner := &cx.definitions[parent.owner]
		if owner.name == 'render' {
			return owner.trait_path in ['gpui::Render', 'gpui::RenderOnce']
		}
	}
	return false
}

pub fn (_ BlockingIoOnForeground) check_expr(cx &Context, id int) ?Diagnostic {
	expr := &cx.expressions[id]
	if expr.span.from_expansion || !is_blocking_call(cx, expr) { return none }
	if !is_directly_in_render_method(cx, expr) && !is_in_foreground_fn(cx, expr) { return none }
	return Diagnostic{
		lint: 'BLOCKING_IO_ON_FOREGROUND'
		span: expr.span
		message: 'blocking IO call on the GPUI foreground thread'
	}
}
