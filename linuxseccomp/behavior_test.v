// vtest vflags: -ownership
module linuxseccomp

import sync.arc

// A tiny independent interpreter checks emitted bytecode. It never installs it
// on this process or asks the operating system to execute a filter.
fn evaluate(program &FilterProgram, arch u32, number u32, arguments [6]u64) u32 {
	mut accumulator := u32(0)
	mut pc := 0
	for pc < program.instructions.len {
		instruction := program.instructions[pc]
		pc++
		match instruction.code {
			load_opcode {
				if instruction.k == 0 {
					accumulator = number
				} else if instruction.k == 4 {
					accumulator = arch
				} else {
					assert instruction.k >= 16 && instruction.k < 64
					argument := arguments[int((instruction.k - 16) / 8)]
					accumulator = if instruction.k % 8 == 0 {
						u32(argument)
					} else {
						u32(argument >> 32)
					}
				}
			}
			jump_equal_opcode {
				pc += if accumulator == instruction.k {
					int(instruction.jt)
				} else {
					int(instruction.jf)
				}
			}
			jump_at_least_opcode {
				pc += if accumulator >= instruction.k {
					int(instruction.jt)
				} else {
					int(instruction.jf)
				}
			}
			jump_any_bits_opcode {
				pc += if accumulator & instruction.k != 0 {
					int(instruction.jt)
				} else {
					int(instruction.jf)
				}
			}
			and_opcode { accumulator &= instruction.k }
			return_opcode { return instruction.k }
			else { panic('unexpected emitted opcode') }
		}
	}
	panic('filter fell off the end')
}

fn test_architecture_guards_cutoff_and_broker_mappings() {
	for arch in [Architecture.x86_64, .aarch64] {
		program := build_filter(arch)
		identity := audit_arch(arch)
		arguments := [6]u64{}
		assert evaluate(&program, 0, 0, arguments) == kill_process
		assert evaluate(&program, identity, 463, arguments) == errno(38)
		assert evaluate(&program, identity, 9999, arguments) == errno(38)
		assert evaluate(&program, identity, u32(0xffffffff), arguments) == errno(38) || arch == .x86_64
		assert evaluate(&program, identity, 0, arguments) == allow
		if arch == .x86_64 {
			assert evaluate(&program, identity, 0x40000000, arguments) == kill_process
		}
		table := brokered_entries(arch)
		assert table.entries.len == if arch == .x86_64 { 37 } else { 26 }
		for index in 0 .. table.entries.len {
			entry := &table.entries[index]
			assert brokered_syscall(entry.number, arch) == entry.brokered
			assert entry.brokered != none
		}
		assert brokered_syscall(-1, arch) == none
		assert brokered_syscall(463, arch) == none
	}
}

fn test_open_access_and_full_width_pointer_rules() {
	for arch in [Architecture.x86_64, .aarch64] {
		program := build_filter(arch)
		s := syscalls(arch)
		mut args := [6]u64{}
		assert evaluate(&program, audit_arch(arch), u32(s.openat), args) == notify
		args[2] = u64(o_path)
		assert evaluate(&program, audit_arch(arch), u32(s.openat), args) == allow
		args[2] = 0
		assert evaluate(&program, audit_arch(arch), 439, args) == allow
		args[2] = 2
		assert evaluate(&program, audit_arch(arch), u32(s.faccessat), args) == notify
		assert evaluate(&program, audit_arch(arch), 439, args) == notify
		args[1] = 0
		assert evaluate(&program, audit_arch(arch), u32(s.utimensat), args) == allow
		args[1] = u64(1) << 32
		assert evaluate(&program, audit_arch(arch), u32(s.utimensat), args) == notify
		args[1] = 1
		assert evaluate(&program, audit_arch(arch), u32(s.utimensat), args) == notify
		for number in [s.kill, s.tkill, s.tgkill, s.connect, s.bind, i64(434), s.prlimit64] {
			assert evaluate(&program, audit_arch(arch), u32(number), args) == notify
		}
		if arch == .x86_64 {
			args[1] = u64(o_path)
			assert evaluate(&program, audit_arch(arch), u32(s.open), args) == allow
			args[1] = 0
			assert evaluate(&program, audit_arch(arch), u32(s.open), args) == notify
		}
	}
}

fn test_socket_namespace_and_fixed_denial_policies() {
	for arch in [Architecture.x86_64, .aarch64] {
		program := build_filter(arch)
		s := syscalls(arch)
		mut args := [6]u64{}
		for family in [u64(2), 10, 16] {
			args[0] = family
			assert evaluate(&program, audit_arch(arch), u32(s.socket), args) == allow
		}
		args[2] = 1
		assert evaluate(&program, audit_arch(arch), u32(s.socket), args) == errno(13)
		args[2] = 58
		assert evaluate(&program, audit_arch(arch), u32(s.socket), args) == errno(13)
		args[2] = 0
		args[0] = 1
		for number in [s.socket, s.socketpair] {
			args[1] = 1 | 0x80000 | 0x800
			assert evaluate(&program, audit_arch(arch), u32(number), args) == allow
			args[1] = 5
			assert evaluate(&program, audit_arch(arch), u32(number), args) == allow
			args[1] = 2 | 0x80000
			assert evaluate(&program, audit_arch(arch), u32(number), args) == errno(1)
		}
		args[0] = 40
		assert evaluate(&program, audit_arch(arch), u32(s.socket), args) == errno(1)
		args[0] = 2
		assert evaluate(&program, audit_arch(arch), u32(s.socketpair), args) == errno(1)
		for number in [s.clone, s.unshare] {
			args[0] = 0
			assert evaluate(&program, audit_arch(arch), u32(number), args) == allow
			args[0] = u64(clone_newuser)
			assert evaluate(&program, audit_arch(arch), u32(number), args) == errno(1)
		}
		for number in [u32(435), 437, 452] {
			assert evaluate(&program, audit_arch(arch), number, args) == errno(38)
		}
		for number in [s.io_uring_setup, s.io_uring_enter, s.io_uring_register, s.ptrace,
			s.process_vm_readv, s.process_vm_writev, s.setns, s.perf_event_open, s.kcmp,
			s.migrate_pages, s.move_pages, i64(440)] {
			assert evaluate(&program, audit_arch(arch), u32(number), args) == errno(1)
		}
	}
}

struct RecordingApi {
	privileges   NativeResult
	first        NativeResult
	second       NativeResult
	calls        arc.Atomic[int]
	closed       arc.Atomic[int]
	last_fd      arc.Atomic[int]
	first_flags  arc.Atomic[u64]
	second_flags arc.Atomic[u64]
}

fn (api &RecordingApi) no_new_privs() NativeResult { return api.privileges }

fn (api &RecordingApi) install_filter(filter &[]Instruction, length u16, flags u64) NativeResult {
	assert int(length) == filter.len && filter.len > 0
	old := api.calls.add(1)
	if old == 0 {
		api.first_flags.store(flags)
		return api.first
	}
	api.second_flags.store(flags)
	return api.second
}

fn (api &RecordingApi) close_descriptor(fd int) {
	api.closed.add(1)
	api.last_fd.store(fd)
}

fn scoped_listener(program &FilterProgram, backend arc.Arc[Installer]) {
	listener := install(program, backend) or { panic(err) }
	assert listener.raw_fd() == 42
}

fn test_install_fallback_descriptor_drop_and_shared_backend_release() {
	calls := arc.new_atomic(0)
	closed := arc.new_atomic(0)
	last_fd := arc.new_atomic(-1)
	first := arc.new_atomic(u64(0))
	second := arc.new_atomic(u64(0))
	backend := arc.new(Installer{
		api: RecordingApi{
			privileges:   NativeResult{}
			first:        NativeResult{ value: -1, error_number: 22 }
			second:       NativeResult{ value: 42 }
			calls:        calls.clone()
			closed:       closed.clone()
			last_fd:      last_fd.clone()
			first_flags:  first.clone()
			second_flags: second.clone()
		}
	})
	program := build_filter(.x86_64)
	scoped_listener(&program, backend.clone())
	assert calls.load() == 2 && closed.load() == 1 && last_fd.load() == 42
	assert first.load() == new_listener | wait_killable_recv
	assert second.load() == new_listener
	assert backend.strong_count() == 1
}

fn test_install_errors_do_not_retry_except_einval_and_release_backend() {
	for phase in 0 .. 3 {
		calls := arc.new_atomic(0)
		closed := arc.new_atomic(0)
		backend := arc.new(Installer{
			api: RecordingApi{
				privileges:   NativeResult{ value: if phase == 0 { -1 } else { 0 }, error_number: 1 }
				first:        NativeResult{ value: -1, error_number: if phase == 2 { 22 } else { 1 } }
				second:       NativeResult{ value: -1, error_number: 13 }
				calls:        calls.clone()
				closed:       closed.clone()
				last_fd:      arc.new_atomic(-1)
				first_flags:  arc.new_atomic(u64(0))
				second_flags: arc.new_atomic(u64(0))
			}
		})
		program := build_filter(.aarch64)
		install(&program, backend.clone()) or {
			assert err.code() == if phase == 2 { 13 } else { 1 }
			assert calls.load() == phase
			assert closed.load() == 0 && backend.strong_count() == 1
			continue
		}
		assert false
	}
}
