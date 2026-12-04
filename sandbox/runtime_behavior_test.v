// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module sandbox

__global (
	runtime_proxy_starts       int
	runtime_proxy_releases     int
	runtime_validator_starts   int
	runtime_validator_releases int
	runtime_fd_releases        int
	runtime_config_releases    int
	runtime_event_index        int
	runtime_forward_calls      int
	runtime_event_releases     int
)

fn runtime_release_proxy(id i64) {
	assert id == 90
	runtime_proxy_releases++
}

fn runtime_release_validator(id i64) {
	assert id >= 101
	runtime_validator_releases++
}

fn runtime_release_fd(id i64) {
	runtime_fd_releases++
}

fn runtime_release_config(id i64) {
	assert id == 55
	runtime_config_releases++
}

fn runtime_duplicate_fd(fd int) !NativeResource {
	if fd == 9 {
		return error('descriptor duplication failed')
	}
	return NativeResource{ id: fd, release: runtime_release_fd }
}

fn runtime_empty_events(id i64) !NextProxyEvent {
	return NextProxyEvent{}
}

fn runtime_parse_host(domain string) !HostPattern {
	return HostPattern{ canonical: domain }
}

fn runtime_parse_upstream(url ?string, no_proxy ?string) !ParsedUpstream {
	if value := url {
		return ParsedUpstream{ value: UpstreamProxy{ url: value.clone(), no_proxy: no_proxy } }
	}
	return ParsedUpstream{}
}

fn runtime_start_proxy(config ProxyConfig, unix_socket bool) !ProxyStart {
	assert unix_socket
	assert config.allowlist.len == 1
	upstream := config.upstream or { panic('upstream proxy should be preserved') }
	assert upstream.url == 'http://outer:3128'
	runtime_proxy_starts++
	return ProxyStart{
		handle: ProxyHandle{
			resource:    NativeResource{ id: 90, release: runtime_release_proxy }
			port:        31337
			socket_path: '/host/proxy.sock'
		}
		events: ProxyEventStream{ next: runtime_empty_events }
	}
}

fn runtime_start_validator(descriptors []NativeResource) !ValidationFdSender {
	assert descriptors.len == 1
	assert descriptors[0].id == 4
	runtime_validator_starts++
	return ValidationFdSender{
		resource:            NativeResource{ id: 100 + runtime_validator_starts, release: runtime_release_validator }
		descriptors:         descriptors
		host_socket_path:    '/host/validator.sock'
		sandbox_socket_path: '/sandbox/validator.sock'
	}
}

fn runtime_current_exe() !string {
	return '/zed'
}

fn runtime_wrap_linux(request &LinuxWrapRequest) !Invocation {
	assert request.writable == ['/verified/grant']
	assert request.permissions.network.mode == .restricted
	assert request.permissions.network.port == 31337
	assert request.proxy_socket_path == ?string('/host/proxy.sock')
	validation := request.validation_socket or { panic('missing validation socket') }
	assert validation.host_socket_path == '/host/validator.sock'
	assert validation.sandbox_socket_path == '/sandbox/validator.sock'
	return Invocation{ program: '/bwrap', args: request.args.clone() }
}

fn runtime_linux_location(fd int, canonical string) HostFilesystemLocation {
	return captured_location(CapturedLocation{
		platform:       .linux
		raw_path:       '/untrusted-name'
		canonical_path: canonical
		identity:       FileIdentity{ device: 8, inode: u64(fd) }
		fd:             fd
		duplicate:      runtime_duplicate_fd
		close:          runtime_release_fd
	})
}

fn test_proxy_is_lazy_reused_and_validator_resources_are_replaced() {
	runtime_proxy_starts = 0
	runtime_proxy_releases = 0
	runtime_validator_starts = 0
	runtime_validator_releases = 0
	runtime_fd_releases = 0
	policy := SandboxPolicy{
		fs:      SandboxFsPolicy{
			mode:           .restricted
			writable_paths: [runtime_linux_location(4, '/verified/grant'),
				runtime_linux_location(9, '/must-not-bind')]
		}
		network: SandboxNetPolicy{ mode: .restricted, allowed_domains: ['allowed.test'] }
	}
	host := NativeHost{
		parse_host:         runtime_parse_host
		parse_upstream:     runtime_parse_upstream
		spawn_proxy:        runtime_start_proxy
		start_validator:    runtime_start_validator
		current_executable: runtime_current_exe
		wrap_linux:         runtime_wrap_linux
	}
	mut owner := new_sandbox(policy, .linux, host) or { panic(err) }
	assert runtime_proxy_starts == 0
	command := CommandAndArgs{
		program: '/bin/echo'
		args:    ['hello']
		env:     {
			'HTTPS_PROXY': 'http://outer:3128'
			'NO_PROXY':    'inherited.test'
		}
	}
	first := owner.wrap(&command) or { panic(err) }
	assert first.env['HTTPS_PROXY'] == 'http://127.0.0.1:31337'
	assert first.env['https_proxy'] == 'http://127.0.0.1:31337'
	assert first.env['NO_PROXY'] == ''
	assert first.env['no_proxy'] == ''
	second := owner.wrap(&command) or { panic(err) }
	assert second.args == ['hello']
	assert runtime_proxy_starts == 1
	assert runtime_validator_starts == 2
	assert runtime_validator_releases == 1
	owner.drop_on_current_thread()
	assert runtime_proxy_releases == 1
	assert runtime_validator_releases == 2
	assert runtime_fd_releases == 4
}

fn runtime_wrap_macos(request &MacosWrapRequest) !MacosInvocation {
	assert request.permissions.network.mode == .unrestricted
	assert request.permissions.allow_system_network_services
	assert request.writable == ['/captured-target']
	return MacosInvocation{
		invocation: Invocation{ program: '/sandbox-exec', args: request.args.clone() }
		config:     SeatbeltConfigFile{
			resource: NativeResource{ id: 55, release: runtime_release_config }
			path:     '/tmp/policy.sb'
		}
	}
}

fn test_seatbelt_policy_file_lives_until_replacement_or_sandbox_drop() {
	runtime_config_releases = 0
	location := captured_location(CapturedLocation{ platform: .macos, raw_path: '/alias', canonical_path: '/captured-target' })
	policy := SandboxPolicy{
		fs:      SandboxFsPolicy{ mode: .restricted, writable_paths: [location] }
		network: SandboxNetPolicy{ mode: .unrestricted }
	}
	mut owner := new_sandbox(policy, .macos, NativeHost{ wrap_macos: runtime_wrap_macos }) or { panic(err) }
	command := CommandAndArgs{ program: '/bin/echo', args: ['hello'] }
	first := owner.wrap(&command) or { panic(err) }
	assert first.program == '/sandbox-exec'
	assert runtime_config_releases == 0
	second := owner.wrap(&command) or { panic(err) }
	assert second.program == '/sandbox-exec'
	assert runtime_config_releases == 1
	owner.drop_on_current_thread()
	assert runtime_config_releases == 2
}

fn runtime_probe_failed(permissions SandboxPermissions) !LinuxProbeResult {
	assert permissions.network.mode == .restricted
	assert permissions.network.port == 0
	assert !permissions.allow_fs_write
	return LinuxProbeResult{ status: .setuid_rejected }
}

fn test_probe_maps_launcher_status_without_starting_a_proxy() {
	policy := SandboxPolicy{
		fs:      SandboxFsPolicy{ mode: .restricted }
		network: SandboxNetPolicy{ mode: .restricted, allowed_domains: ['not-parsed-by-probe'] }
	}
	host := NativeHost{ probe_linux: runtime_probe_failed }
	can_create(&policy, .linux, &host) or {
		assert err.code() == int(ErrorKind.bwrap_setuid_rejected)
		return
	}
	assert false
}

fn runtime_next_event(id i64) !NextProxyEvent {
	runtime_event_index++
	if runtime_event_index > 3 { return NextProxyEvent{} }
	return NextProxyEvent{ value: ProxyEvent{ kind: .ready, port: 8080 } }
}

fn runtime_send_failure(id i64, event ProxyEvent) ! {
	runtime_forward_calls++
	return error('receiver disconnected')
}

fn runtime_release_event_resource(id i64) {
	runtime_event_releases++
}

fn test_event_forwarding_disconnect_releases_sender_and_keeps_draining() {
	runtime_event_index = 0
	runtime_forward_calls = 0
	runtime_event_releases = 0
	events := ProxyEventStream{
		resource: NativeResource{ id: 1, release: runtime_release_event_resource }
		next:     runtime_next_event
	}
	sink := new_event_sink(EventSinkResource{
		resource: NativeResource{ id: 2, release: runtime_release_event_resource }
		send:     runtime_send_failure
	})
	drain_proxy_events(events, [sink])
	assert runtime_event_index == 4
	assert runtime_forward_calls == 1
	assert runtime_event_releases == 2
}
