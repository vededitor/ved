module linuxseccomp

pub enum Architecture {
	x86_64
	aarch64
}

pub const allow = u32(0x7fff0000)
pub const notify = u32(0x7fc00000)
pub const kill_process = u32(0x80000000)
pub const first_unreviewed_syscall = u32(463)
pub const o_path = u32(0x200000)
pub const clone_newuser = u32(0x10000000)
pub const new_listener = u64(1 << 3)
pub const wait_killable_recv = u64(1 << 5)
pub const load_opcode = u16(0x20)
pub const jump_equal_opcode = u16(0x15)
pub const jump_at_least_opcode = u16(0x35)
pub const jump_any_bits_opcode = u16(0x45)
pub const and_opcode = u16(0x54)
pub const return_opcode = u16(0x06)

pub enum Brokered {
	open_at
	open
	creat
	mkdir_at
	mkdir
	unlink_at
	unlink
	rmdir
	rename_at
	rename_at2
	rename
	link_at
	link
	symlink_at
	symlink
	fchmod_at
	chmod
	truncate
	faccess_at
	faccess_at2
	access
	utimens_at
	kill
	tkill
	tgkill
	rt_sigqueueinfo
	rt_tgsigqueueinfo
	pidfd_open
	prlimit64
	sched_setaffinity
	sched_setscheduler
	sched_setparam
	sched_setattr
	setpriority
	ioprio_set
	connect
	bind
}

pub enum ActionKind {
	return_value
	argument_in
	argument_has_bits
	argument_non_null
}

// Rust's immutable static action DAG becomes an owning immutable tree. Borrowed
// compilation keeps its vectors and child actions alive without copying them.
pub struct Action implements Owned {
	kind     ActionKind
	arg      int
	mask     u32
	values   []u32
	branches []Action
	value    u32
	set      u32
	clear    u32
}

pub fn errno(code int) u32 { return u32(0x50000) | (u32(code) & u32(0xffff)) }

pub fn return_action(value u32) Action { return Action{ kind: .return_value, value: value } }

pub fn argument_in(arg int, mask u32, values []u32, matched Action, otherwise Action) Action {
	return Action{ kind: .argument_in, arg: arg, mask: mask, values: values, branches: [
		matched,
		otherwise,
	] }
}

pub fn argument_has_bits(arg int, mask u32, set u32, clear u32) Action {
	return Action{ kind: .argument_has_bits, arg: arg, mask: mask, set: set, clear: clear }
}

pub fn argument_non_null(arg int, non_null u32, null u32) Action {
	return Action{ kind: .argument_non_null, arg: arg, set: non_null, clear: null }
}

pub fn opens_contents(arg int) Action { return argument_has_bits(arg, o_path, allow, notify) }

pub fn checks_write_access(arg int) Action { return argument_has_bits(arg, 2, notify, allow) }

pub struct Rule implements Owned {
pub:
	number   i64
	brokered ?Brokered
	action   Action
}

pub struct RuleTable implements Owned {
pub:
	entries []Rule
}

fn broker(number i64, operation Brokered, action Action) Rule {
	return Rule{ number: number, brokered: operation, action: action }
}

fn always(number i64, operation Brokered) Rule {
	return broker(number, operation, return_action(notify))
}

fn denied(number i64, action Action) Rule { return Rule{ number: number, action: action } }

pub fn brokered_entries(architecture Architecture) RuleTable {
	s := syscalls(architecture)
	mut entries := [
		broker(s.openat, .open_at, opens_contents(2)),
		always(s.mkdirat, .mkdir_at),
		always(s.unlinkat, .unlink_at),
		always(s.renameat2, .rename_at2),
		always(s.linkat, .link_at),
		always(s.symlinkat, .symlink_at),
		always(s.fchmodat, .fchmod_at),
		always(s.truncate, .truncate),
		broker(s.faccessat, .faccess_at, checks_write_access(2)),
		broker(439, .faccess_at2, checks_write_access(2)),
		// `utimensat(fd, NULL, ...)` is `futimens` on an already-open fd.
		broker(s.utimensat, .utimens_at, argument_non_null(1, notify, allow)),
		always(s.kill, .kill),
		always(s.tkill, .tkill),
		always(s.tgkill, .tgkill),
		always(s.rt_sigqueueinfo, .rt_sigqueueinfo),
		always(s.rt_tgsigqueueinfo, .rt_tgsigqueueinfo),
		always(434, .pidfd_open),
		always(s.prlimit64, .prlimit64),
		always(s.sched_setaffinity, .sched_setaffinity),
		always(s.sched_setscheduler, .sched_setscheduler),
		always(s.sched_setparam, .sched_setparam),
		always(s.sched_setattr, .sched_setattr),
		always(s.setpriority, .setpriority),
		always(s.ioprio_set, .ioprio_set),
		always(s.connect, .connect),
		always(s.bind, .bind),
	]
	if architecture == .x86_64 {
		entries << [
			broker(s.open, .open, opens_contents(1)),
			always(s.creat, .creat),
			always(s.mkdir, .mkdir),
			always(s.unlink, .unlink),
			always(s.rmdir, .rmdir),
			always(s.renameat, .rename_at),
			always(s.rename, .rename),
			always(s.link, .link),
			always(s.symlink, .symlink),
			always(s.chmod, .chmod),
			broker(s.access, .access, checks_write_access(1)),
		]
	}
	return RuleTable{ entries: entries }
}

pub fn brokered_syscall(number i64, architecture Architecture) ?Brokered {
	table := brokered_entries(architecture)
	for index in 0 .. table.entries.len {
		if table.entries[index].number == number { return table.entries[index].brokered }
	}
	return none
}

fn unix_unless_datagram() Action {
	return argument_in(1, 0xf, [u32(2)], return_action(errno(1)), return_action(allow))
}

fn new_user_namespace() Action { return argument_has_bits(0, clone_newuser, errno(1), allow) }

pub fn denied_entries(architecture Architecture) RuleTable {
	s := syscalls(architecture)
	return RuleTable{
		entries: [
			denied(s.socket, argument_in(2, u32(0xffffffff), [u32(1), 58], return_action(errno(13)),
				argument_in(0, u32(0xffffffff), [u32(2), 10, 16], return_action(allow),
					argument_in(0, u32(0xffffffff), [u32(1)], unix_unless_datagram(), return_action(errno(1)))))),
			denied(s.socketpair, argument_in(0, u32(0xffffffff), [u32(1)], unix_unless_datagram(), return_action(errno(1)))),
			denied(s.unshare, new_user_namespace()),
			denied(s.clone, new_user_namespace()),
			denied(435, return_action(errno(38))),
			denied(437, return_action(errno(38))),
			denied(452, return_action(errno(38))),
			denied(s.io_uring_setup, return_action(errno(1))),
			denied(s.io_uring_enter, return_action(errno(1))),
			denied(s.io_uring_register, return_action(errno(1))),
			denied(s.ptrace, return_action(errno(1))),
			denied(s.process_vm_readv, return_action(errno(1))),
			denied(s.process_vm_writev, return_action(errno(1))),
			denied(s.setns, return_action(errno(1))),
			denied(s.perf_event_open, return_action(errno(1))),
			denied(s.kcmp, return_action(errno(1))),
			denied(s.migrate_pages, return_action(errno(1))),
			denied(s.move_pages, return_action(errno(1))),
			denied(440, return_action(errno(1))),
		]
	}
}

pub struct Instruction implements Copy {
pub:
	code u16
	jt   u8
	jf   u8
	k    u32
}

pub struct FilterProgram implements Owned {
pub:
	instructions []Instruction
}

pub fn into_instructions(program FilterProgram) []Instruction { return program.instructions }

pub fn statement(code u16, k u32) Instruction { return Instruction{ code: code, k: k } }

pub fn jump(code u16, k u32, jt u8, jf u8) Instruction {
	return Instruction{ code: code, k: k, jt: jt, jf: jf }
}

pub fn argument_offset(index int) u32 { return 16 + 8 * u32(index) }

pub fn compile_action(action &Action) []Instruction {
	match action.kind {
		.return_value { return [statement(return_opcode, action.value)] }
		.argument_in {
			// Comparisons, then `otherwise` (reached by falling through
			// them all), then `matched`. Both end in a return.
			otherwise := compile_action(&action.branches[1])
			mut program := [statement(load_opcode, argument_offset(action.arg))]
			if action.mask != u32(0xffffffff) { program << statement(and_opcode, action.mask) }
			for index, value in action.values {
				// Jump over the remaining comparisons and `otherwise`.
				skip := action.values.len - index - 1 + otherwise.len
				program << jump(jump_equal_opcode, value, u8(skip), 0)
			}
			program << otherwise
			program << compile_action(&action.branches[0])
			return program
		}
		.argument_has_bits {
			return [statement(load_opcode, argument_offset(action.arg)),
				jump(jump_any_bits_opcode, action.mask, 0, 1), statement(return_opcode, action.set),
				statement(return_opcode, action.clear)]
		}
		.argument_non_null {
			return [statement(load_opcode, argument_offset(action.arg)),
				jump(jump_equal_opcode, 0, 0, 2),
				statement(load_opcode, argument_offset(action.arg) + 4),
				jump(jump_equal_opcode, 0, 1, 0), statement(return_opcode, action.set),
				statement(return_opcode, action.clear)]
		}
	}
}

pub fn audit_arch(architecture Architecture) u32 {
	return if architecture == .x86_64 { u32(0xc000003e) } else { u32(0xc00000b7) }
}

fn append_rules(table &RuleTable, mut program []Instruction) {
	for index in 0 .. table.entries.len {
		entry := &table.entries[index]
		// Every compiled action ends in a return, so the accumulator (the
		// syscall number) is intact on the fall-through path.
		body := compile_action(&entry.action)
		program << jump(jump_equal_opcode, u32(entry.number), 0, u8(body.len))
		program << body
	}
}

pub fn build_filter(architecture Architecture) FilterProgram {
	mut program := [statement(load_opcode, 4), jump(jump_equal_opcode, audit_arch(architecture), 1, 0),
		statement(return_opcode, kill_process), statement(load_opcode, 0)]
	if architecture == .x86_64 {
		program << [jump(jump_any_bits_opcode, 0x40000000, 0, 1),
			statement(return_opcode, kill_process)]
	}
	program << [jump(jump_at_least_opcode, first_unreviewed_syscall, 0, 1),
		statement(return_opcode, errno(38))]
	denied := denied_entries(architecture)
	brokers := brokered_entries(architecture)
	append_rules(&denied, mut program)
	append_rules(&brokers, mut program)
	program << statement(return_opcode, allow)
	return FilterProgram{ instructions: program }
}
