// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

pub fn parse_launcher_args(args []string) LauncherParse {
	defer { drop_owned(args) }
	if args.len < 2 || args[1] != launcher_flag { return LauncherParse{} }
	invocation := decode_launcher_args(&args[2..]) or {
		return LauncherParse{ invoked: true, errors: [err.msg()] }
	}
	return LauncherParse{ invoked: true, invocations: [invocation] }
}

pub fn optional_field(value string) []string {
	if value == launcher_none {
		drop_owned(value)
		return []string{}
	}
	return [value]
}

struct ArgumentCursor {
mut:
	index int
}

fn pop_invocation(mut values []LauncherInvocation) LauncherInvocation { return values.pop() }

fn next_argument(args &[]string, mut cursor ArgumentCursor, context string) !string {
	defer { drop_owned(context) }
	if cursor.index >= args.len { return error(context.clone()) }
	result := (*args)[cursor.index].clone()
	cursor.index++
	return result
}

pub fn decode_launcher_args(args &[]string) !LauncherInvocation {
	mut at := ArgumentCursor{}
	validation := optional_field(next_argument(args, mut at, 'missing validation socket field')!)
	bridge_socket := optional_field(next_argument(args, mut at, 'missing bridge socket field')!)
	port_field := optional_field(next_argument(args, mut at, 'missing bridge port field')!)
	mut port := ?u16(none)
	defer { drop_owned(port_field) }
	defer { drop_owned(bridge_socket) }
	if port_field.len > 0 {
		value := &port_field[0]
		if !valid_utf8(value) { return error('bridge port is not valid UTF-8') }
		port = u16(parse_unsigned(value, 65535, 'invalid bridge port')!)
	}
	mut bridge := []Bridge{}
	if bridge_socket.len > 0 {
		if number := port {
			bridge << Bridge{ socket_path: bridge_socket[0].clone(), port: number }
		} else {
			return error('bridge socket and port must be set together')
		}
	} else if port != none {
		return error('bridge socket and port must be set together')
	}
	count_text := next_argument(args, mut at, 'missing validation path count')!
	defer { drop_owned(count_text) }
	if !valid_utf8(&count_text) { return error('validation path count is not valid UTF-8') }
	native_usize_max := if sizeof(voidptr) == 4 { u64(0xffffffff) } else { ~u64(0) }
	count := parse_unsigned(&count_text, native_usize_max, 'invalid validation path count')!
	if count > max_validated_binds {
		return error('validation path count ${count} exceeds ${max_validated_binds}')
	}
	mut paths := []string{cap: int(count)}
	for _ in 0 .. int(count) { paths << next_argument(args, mut at, 'missing validation path')! }
	separator := next_argument(args, mut at, 'missing launcher argument separator')!
	defer { drop_owned(separator) }
	if separator != '--' { return error('missing launcher argument separator') }
	program := next_argument(args, mut at, 'missing program to run')!
	return LauncherInvocation{ validation_socket: validation, validation_paths: paths, bridge: bridge, program: program, args: clone_strings(&(*args)[at.index..]) }
}

pub fn launcher_outcome(host &Host, args []string) ProcessOutcome {
	mut parsed := parse_launcher_args(args)
	defer { drop_owned(parsed) }
	if !parsed.invoked { return ProcessOutcome{ kind: .not_invoked } }
	if parsed.errors.len > 0 {
		host.stderr('zed: malformed sandbox launcher invocation: ${parsed.errors[0]}')
		return ProcessOutcome{ kind: .exit, code: 127 }
	}
	return run_launcher(host, pop_invocation(mut parsed.invocations))
}

pub fn run_launcher_if_invoked(host &Host) {
	reply := host.request(NativeCall{ op: .args_env }) or { panic(err) }
	defer { drop_owned(reply) }
	outcome := launcher_outcome(host, clone_strings(&reply.strings))
	if outcome.kind == .exit { host.owner.get().exit(&host.owner.get().resource, outcome.code) }
}

pub fn run_launcher(host &Host, invocation LauncherInvocation) ProcessOutcome {
	defer { drop_owned(invocation) }
	if invocation.validation_socket.len > 0 {
		validate_binds(host, &invocation.validation_socket[0], &invocation.validation_paths) or {
			host.stderr('zed: sandbox bind validation failed: ${err}')
			return ProcessOutcome{ kind: .exit, code: sandbox_setup_failed_exit_code }
		}
	}
	if invocation.bridge.len > 0 {
		return run_bridge(host, invocation.bridge[0].socket_path.clone(), invocation.bridge[0].port, &invocation.program, &invocation.args)
	}
	return exec_command(host, &invocation.program, &invocation.args)
}

pub fn exec_command(host &Host, program &string, args &[]string) ProcessOutcome {
	install_command_seccomp_filter(host) or {
		host.stderr('zed: failed to install sandbox seccomp filter: ${err}')
		return ProcessOutcome{ kind: .exit, code: sandbox_setup_failed_exit_code }
	}
	reply := host.request(NativeCall{ op: .exec_command, path: program.clone(), args: clone_strings(args) }) or {
		host.stderr('zed: failed to exec sandboxed command: ${err}')
		return ProcessOutcome{ kind: .exit, code: sandbox_setup_failed_exit_code }
	}
	drop_owned(reply)
	// A real exec adapter never returns on success. The explicit outcome permits
	// an injected process adapter to prove all preceding decisions without exec.
	return ProcessOutcome{ kind: .replaced }
}
