// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module sandbox

fn location_for_test(platform Platform, raw string, canonical string) HostFilesystemLocation {
	return captured_location(CapturedLocation{
		platform: platform
		raw_path: raw
		canonical_path: canonical
	})
}

fn test_protected_names_validate_single_component() {
	for input in ['', '.', '..', 'a/b', 'a\x00b'] {
		new_protected_file_name(input.clone()) or {
			assert err.code() == int(ErrorKind.invalid_request)
			continue
		}
		assert false
	}
	name := new_protected_file_name('.ENVRC') or { panic(err) }
	assert *name.as_str() == '.ENVRC'
	wrapped := new_sandbox_filesystem_location('/inside'.to_owned())
	assert *wrapped.as_path() == '/inside'
	path := wrapped.into_path_buf()
	assert path == '/inside'
}

fn test_filesystem_merge_retains_protections_and_minimal_cover() {
	first := SandboxFsPolicy{
		mode: .restricted
		writable_paths: [location_for_test(.macos, '/work/sub', '/work/sub')]
		protected_paths: [location_for_test(.macos, '/secret', '/secret')]
		protected_file_names: [new_protected_file_name('.envrc') or { panic(err) }]
	}
	second := SandboxFsPolicy{
		mode: .restricted
		writable_paths: [location_for_test(.macos, '/work', '/work')]
		protected_paths: [location_for_test(.macos, '/secret/a', '/secret/a')]
	}
	merged := first.merge(second)
	assert merged.mode == .restricted
	assert merged.writable_paths.len == 1
	assert *merged.writable_paths[0].canonical_path() == '/work'
	assert merged.protected_paths.len == 1
	assert merged.protected_file_names.len == 1
	broad := SandboxFsPolicy{mode: .unrestricted}
	union := merged.merge(broad)
	assert union.mode == .unrestricted
	assert union.writable_paths.len == 0
	assert union.protected_paths.len == 1
	assert union.protected_file_names.len == 1
}

fn test_read_exceptions_require_both_layers() {
	first := SandboxFsPolicy{
		mode: .restricted
		paths_disallowing_reads: [location_for_test(.macos, '/hidden', '/hidden')]
		paths_allowing_reads: [location_for_test(.macos, '/hidden/public', '/hidden/public')]
	}
	second := SandboxFsPolicy{
		mode: .unrestricted
		paths_disallowing_reads: [location_for_test(.macos, '/hidden/public/secret', '/hidden/public/secret')]
	}
	merged := first.merge(second)
	assert merged.paths_disallowing_reads.len == 1
	assert merged.paths_allowing_reads.len == 0
	denied := [location_for_test(.macos, '/private/x', '/private/x')]
	allowed := [location_for_test(.macos, '/private', '/private')]
	validate_paths_disallowing_reads_have_effect(&denied, &allowed) or {
		assert err.code() == int(ErrorKind.invalid_request)
		return
	}
	assert false
}

fn test_validation_uses_captured_paths_not_raw_names() {
	writable := [location_for_test(.macos, '/innocent-link', '/secret/inside')]
	protected := [location_for_test(.macos, '/secret', '/secret')]
	validate_writable_paths_do_not_overlap_protected_paths(&writable, &protected) or {
		assert err.code() == int(ErrorKind.invalid_request)
		return
	}
	assert false
}

fn close_test_fd(id i64) {}

fn duplicate_test_fd(fd int) !NativeResource {
	return NativeResource{id: fd, release: close_test_fd}
}

fn parent_test_fd(fd int) !NativeResource {
	return NativeResource{id: if fd > 1 { fd - 1 } else { 1 }, release: close_test_fd}
}

fn identity_test_fd(fd int) !FileIdentity {
	return FileIdentity{device: 4, inode: u64(fd)}
}

fn linux_test_location(fd int, raw string) HostFilesystemLocation {
	return captured_location(CapturedLocation{
		platform: .linux
		raw_path: raw
		canonical_path: '/captured-${fd}'
		identity: FileIdentity{device: 4, inode: u64(fd)}
		fd: fd
		duplicate: duplicate_test_fd
		open_parent: parent_test_fd
		fd_identity: identity_test_fd
		close: close_test_fd
	})
}

fn test_linux_ancestry_walks_pinned_fds() {
	child := linux_test_location(4, '/misleading/outside')
	parent := linux_test_location(2, '/protected')
	unrelated := linux_test_location(6, '/misleading/outside/child')
	assert location_is_within(&child, &parent)
	assert !location_is_within(&child, &unrelated)
	clone := child.clone()
	assert location_is_within(&child, &clone)
	assert !location_is_within(&parent, &child)
}

fn parse_test_host(domain string) !HostPattern {
	if domain.contains('/') {
		return error('invalid host pattern')
	}
	return HostPattern{canonical: domain}
}

fn parse_test_upstream(url ?string, no_proxy ?string) !?UpstreamProxy {
	if value := url {
		if !value.starts_with('http://') {
			return error('unsupported proxy scheme')
		}
		return UpstreamProxy{url: value.clone(), no_proxy: no_proxy}
	}
	return none
}

fn test_network_union_and_validation() {
	a := SandboxNetPolicy{mode: .restricted, allowed_domains: ['one.test'], allowed_tcp_ports: [u16(22)]}
	b := SandboxNetPolicy{mode: .restricted, allowed_domains: ['two.test', 'one.test'], allowed_tcp_ports: [u16(443)], allow_system_network_services: true}
	union := a.merge(b)
	assert union.allowed_domains == ['one.test', 'two.test']
	assert union.allowed_tcp_ports == [u16(22), 443]
	assert union.allow_system_network_services
	domains := []string{}
	ports := [u16(0)]
	host := NativeHost{parse_host: parse_test_host}
	resolve_restricted_network(&domains, &ports, false, &host) or {
		assert err.code() == int(ErrorKind.invalid_request)
		return
	}
	assert false
}

fn test_new_sandbox_fails_closed_for_unsupported_grants() {
	name := new_protected_file_name('.envrc') or { panic(err) }
	policy := SandboxPolicy{fs: SandboxFsPolicy{mode: .restricted, protected_file_names: [name]}}
	new_sandbox(policy, .linux, NativeHost{}) or {
		assert err.code() == int(ErrorKind.unsupported_policy)
		return
	}
	assert false
}

fn test_proxy_environment_precedence_and_case_handling() {
	mut env := {
		'HTTPS_PROXY': '   '
		'https_proxy': 'http://first:81'
		'ALL_PROXY': 'http://second:82'
		'no_proxy': 'localhost'
		'HtTp_PrOxY': 'http://bypass:80'
	}
	host := NativeHost{parse_upstream: parse_test_upstream}
	proxy := upstream_proxy_from_env(&env, &host) or { panic('expected proxy') }
	assert proxy.url == 'http://first:81'
	assert proxy.no_proxy == ?string('localhost')
	apply_proxy_env(mut env, 3210, .windows)
	assert env['HTTPS_PROXY'] == 'http://127.0.0.1:3210'
	assert env['HTTP_PROXY'] == 'http://127.0.0.1:3210'
	assert env['NO_PROXY'] == ''
	assert 'https_proxy' !in env
	assert 'HtTp_PrOxY' !in env
	assert 'no_proxy' !in env
	apply_proxy_env(mut env, 3211, .linux)
	assert env['https_proxy'] == 'http://127.0.0.1:3211'
	assert env['no_proxy'] == ''
}

fn current_exe_for_test() !string {
	return '/zed'
}

fn linux_wrap_for_test(request &LinuxWrapRequest) !Invocation {
	assert request.bridge_program == '/zed'
	assert request.permissions.network.mode == .blocked
	assert !request.permissions.allow_fs_write
	assert request.program == '/bin/echo'
	assert request.args == ['ok']
	assert request.cwd == ?string('/work')
	return Invocation{program: '/usr/bin/bwrap', args: ['--', '/bin/echo', 'ok']}
}

fn test_wrapping_retains_command_data_and_calls_only_native_boundary() {
	mut sandbox := new_sandbox(SandboxPolicy{fs: SandboxFsPolicy{mode: .restricted}},
		.linux, NativeHost{current_executable: current_exe_for_test, wrap_linux: linux_wrap_for_test}) or { panic(err) }
	command := CommandAndArgs{program: '/bin/echo', args: ['ok'], env: {'K': 'V'}, cwd: '/work'}
	wrapped := sandbox.wrap(&command) or { panic(err) }
	assert wrapped.program == '/usr/bin/bwrap'
	assert wrapped.env['K'] == 'V'
	assert command.program == '/bin/echo'
	assert command.args == ['ok']
}

fn test_missing_native_backend_returns_error() {
	mut sandbox := new_sandbox(SandboxPolicy{}, .linux, NativeHost{}) or { panic(err) }
	command := CommandAndArgs{program: '/bin/echo'}
	sandbox.wrap(&command) or {
		assert err.code() == int(ErrorKind.bridge_executable_unavailable)
		return
	}
	assert false
}

fn test_grant_path_components_preserve_parent_components() {
	path := '/existing/new/../next'
	parts := path_components(&path, false)
	assert parts.map(it.path) == ['/', '/existing', '/existing/new', '/existing/new/..', '/existing/new/../next']
	assert parts.map(it.normal) == [false, true, true, false, true]
	windows_path := 'C:\\existing\\new'
	win := path_components(&windows_path, true)
	assert win.map(it.path) == ['C:', 'C:/existing', 'C:/existing/new']
}
