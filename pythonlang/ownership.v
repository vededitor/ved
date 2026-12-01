// SPDX-License-Identifier: GPL-3.0-or-later
module pythonlang

import sync.arc

pub fn new_native(id u64, release fn (u64)) Native {
	$if !ownership ? {
		$compile_error('pythonlang requires V -ownership')
	}
	return Native{ id: id, owner: arc.new(NativeResource{ id: id, release: release }) }
}

@[markused]
fn (mut value NativeResource) drop() { value.release(value.id) }

pub fn native_count(value &Native) u64 { return value.owner.strong_count() }

pub fn consume_native(value Native) { _ = value.id }

pub fn consume_adapter(value Adapter) { _ = value.kind }

pub fn consume_toolchain(value Toolchain) { _ = value.path.len }

fn missing_request(_ u64, request &Request) !Reply {
	return error('missing Python native/sibling adapter: ${request.op}')
}

pub fn validate_host(host &Host) ! {
	if !host.static_context && host.owners.len == 0 {
		return error('Python Host requires owned callback context or explicit static_context')
	}
}

fn call(host &Host, request &Request) !Reply { return host.request(host.context_id, request) }

fn log_message(host &Host, level string, message string) {
	call(host, &Request{ op: .log, text: message.clone(), args: [level.clone()] }) or {}
}

pub fn new_adapter(kind ServerKind, host Host) !Adapter {
	validate_host(&host)!
	return Adapter{ kind: kind, host: host.clone() }
}

pub fn new_ty(host Host) !Adapter { return new_adapter(.ty, host) }

pub fn new_pyright(host Host) !Adapter { return new_adapter(.pyright, host) }

pub fn new_pylsp(host Host) !Adapter { return new_adapter(.pylsp, host) }

pub fn new_basedpyright(host Host) !Adapter { return new_adapter(.basedpyright, host) }

pub fn new_ruff(host Host) !Adapter { return new_adapter(.ruff, host) }

pub fn new_pyrefly(host Host) !Adapter { return new_adapter(.pyrefly, host) }

pub fn new_toolchain_provider(host Host) !PythonToolchainProvider {
	validate_host(&host)!
	return PythonToolchainProvider{ host: host.clone() }
}

pub fn (adapter &Adapter) name() string { return adapter.kind.str() }

pub fn (adapter &Adapter) is_opt_in_for(language &string) bool {
	return adapter.kind in [.ty, .pyright, .pylsp] && *language == 'Python'
}

pub fn consume_environment(value EnvironmentApi) { _ = value.global_search_locations.len }

pub fn new_cached_binary_guard(native Native) CachedBinaryGuard {
	return CachedBinaryGuard{ native: native }
}

pub fn consume_cached_binary_guard(guard CachedBinaryGuard) { _ = guard.native.id }
