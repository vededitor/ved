// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

pub fn command_seccomp_spec(architecture &Architecture) FilterSpec {
	mut rules := []SyscallRules{}
	rules << SyscallRules{
		number: architecture.syscalls[int(Syscall.socket)]
		rules:  [SeccompRule{
			conditions: [
				Condition{ argument: 0, bits: 32, not_equal: 2 },
				Condition{ argument: 0, bits: 32, not_equal: 10 },
				Condition{ argument: 0, bits: 32, not_equal: 16 },
			]
		}]
	}
	rules << SyscallRules{ number: architecture.syscalls[int(Syscall.socketpair)], rules: [SeccompRule{ conditions: [Condition{ argument: 0, bits: 32, not_equal: 1 }] }] }
	for syscall in [Syscall.io_uring_setup, .io_uring_enter, .io_uring_register, .ptrace,
		.process_vm_readv, .process_vm_writev] {
		rules << SyscallRules{ number: architecture.syscalls[int(syscall)] }
	}
	rules.sort(a.number < b.number)
	return FilterSpec{ architecture: architecture.name.clone(), rules: rules, default_allow: true, match_errno: 1 }
}

pub fn build_command_seccomp_program(host &Host) !ProgramBatch {
	architecture := host.request(NativeCall{ op: .architecture })!
	defer { drop_owned(architecture) }
	if !architecture.architecture.supported { return ProgramBatch{} }
	filter := request_resource(host, NativeCall{ op: .build_filter, filters: [command_seccomp_spec(&architecture.architecture)] }) or {
		return error('building sandbox command seccomp filter: ${err}')
	}
	defer { drop_owned(filter) }
	program := resource_result(host, &filter, NativeCall{ op: .compile_filter }) or {
		return error('compiling sandbox command seccomp filter: ${err}')
	}
	return ProgramBatch{ programs: [program] }
}

pub fn install_command_seccomp_filter(host &Host) ! {
	programs := build_command_seccomp_program(host)!
	defer { drop_owned(programs) }
	if programs.programs.len > 0 {
		host.owner.get().apply_filter(&host.owner.get().resource, &programs.programs[0]) or {
			return error('installing sandbox command seccomp filter: ${err}')
		}
	} else {
		architecture := host.request(NativeCall{ op: .architecture })!
		defer { drop_owned(architecture) }
		host.warn('[sandbox] seccomp is unavailable on ${architecture.architecture.name}; the unix-socket syscall guard was not installed')
	}
}

pub fn (hook &PreExec) apply() ! {
	if hook.programs.len > 0 {
		hook.host.owner.get().apply_filter(&hook.host.owner.get().resource, &hook.programs[0]) or {
			return error('seccomp: ${err}')
		}
	}
}
