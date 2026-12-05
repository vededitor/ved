module sandboxbroker

pub fn (broker &Broker) continue_if_member(pid int, code int) !Response {
	if broker.shared_state.services.get().api.tree_contains(broker.execution.tree, pid) {
		return continue_response()
	}
	return errno(code)
}

pub fn (broker &Broker) kill(pid int, signal int) !Response {
	if pid > 0 { return broker.continue_if_member(pid, eperm) }
	caller := broker.tgid()!
	api := broker.shared_state.native.get()
	group := if pid == 0 {
		info := api.api.process_info(caller) or { return errno(esrch) }
		info.group
	} else if pid == -1 {
		0
	} else {
		if pid == -2147483648 { return errno(einval) }
		-pid
	}
	mut in_scope := []int{}
	for process in api.api.all_processes() {
		if pid == -1 || process.group == group { in_scope << process.pid }
	}
	mut members := map[int]bool{}
	for process in broker.shared_state.services.get().api.tree_members(broker.execution.tree) {
		members[process.pid] = true
	}
	if pid != -1 && in_scope.len > 0 && in_scope.all(it in members) { return continue_response() }
	mut targets := []int{}
	for target in in_scope {
		if target in members && !(pid == -1 && target == caller) { targets << target }
	}
	if targets.len == 0 { return errno(esrch) }
	if signal != 0 {
		for target in targets { api.api.kill(target, signal) }
	}
	return success_response()
}

pub fn (broker &Broker) process_or_group(which int, who int, process int, group_kind int) !Response {
	if which == process {
		if who == 0 { return continue_response() }
		return broker.continue_if_member(who, eperm)
	}
	if which != group_kind { return errno(eperm) }
	api := broker.shared_state.native.get()
	group := if who == 0 {
		info := api.api.process_info(broker.tgid()!) or { return errno(esrch) }
		info.group
	} else {
		who
	}
	services := broker.shared_state.services.get()
	for member in api.api.all_processes() {
		if member.group == group && !services.api.tree_contains(broker.execution.tree, member.pid) {
			return errno(eperm)
		}
	}
	return continue_response()
}

pub fn (broker &Broker) handle_syscall(syscall Brokered) !Response {
	r := broker.request
	return match syscall {
		.open_at { broker.open_file(r.int_arg(0), 1, r.int_arg(2), u32(r.args[3])) }
		.open { broker.open_file(at_fdcwd, 0, r.int_arg(1), u32(r.args[2])) }
		.creat { broker.open_file(at_fdcwd, 0, o_creat | o_wronly | o_trunc, u32(r.args[1])) }
		.mkdir_at { broker.mkdir(r.int_arg(0), 1, u32(r.args[2])) }
		.mkdir { broker.mkdir(at_fdcwd, 0, u32(r.args[1])) }
		.unlink_at { broker.unlink(r.int_arg(0), 1, r.int_arg(2)) }
		.unlink { broker.unlink(at_fdcwd, 0, 0) }
		.rmdir { broker.unlink(at_fdcwd, 0, at_removedir) }
		.rename_at { broker.rename(PathArg{r.int_arg(0), 1}, PathArg{r.int_arg(2), 3}, 0) }
		.rename_at2 {
			broker.rename(PathArg{r.int_arg(0), 1}, PathArg{r.int_arg(2), 3}, u32(r.args[4]))
		}
		.rename { broker.rename(PathArg{at_fdcwd, 0}, PathArg{at_fdcwd, 1}, 0) }
		.link_at { broker.link(PathArg{r.int_arg(0), 1}, PathArg{r.int_arg(2), 3}, r.int_arg(4)) }
		.link { broker.link(PathArg{at_fdcwd, 0}, PathArg{at_fdcwd, 1}, 0) }
		.symlink_at { broker.symlink(0, PathArg{r.int_arg(1), 2}) }
		.symlink { broker.symlink(0, PathArg{at_fdcwd, 1}) }
		.fchmod_at { broker.chmod(r.int_arg(0), 1, u32(r.args[2])) }
		.chmod { broker.chmod(at_fdcwd, 0, u32(r.args[1])) }
		.truncate { broker.truncate(i64(r.args[1])) }
		.faccess_at { broker.access(r.int_arg(0), 1, r.int_arg(2), 0) }
		.faccess_at2 { broker.access(r.int_arg(0), 1, r.int_arg(2), r.int_arg(3)) }
		.access { broker.access(at_fdcwd, 0, r.int_arg(1), 0) }
		.utimens_at { broker.utimens() }
		.kill { broker.kill(r.int_arg(0), r.int_arg(1)) }
		.tkill {
			group := broker.shared_state.native.get().api.thread_group(r.int_arg(0)) or { return errno(esrch) }
			broker.continue_if_member(group, eperm)
		}
		.tgkill, .rt_sigqueueinfo, .rt_tgsigqueueinfo {
			broker.continue_if_member(r.int_arg(0), eperm)
		}
		.pidfd_open { broker.continue_if_member(r.int_arg(0), esrch) }
		.prlimit64, .sched_setaffinity, .sched_setscheduler, .sched_setparam, .sched_setattr {
			if r.int_arg(0) == 0 {
				continue_response()
			} else {
				broker.continue_if_member(r.int_arg(0), eperm)!
			}
		}
		.setpriority { broker.process_or_group(r.int_arg(0), r.int_arg(1), 0, 1) }
		.ioprio_set { broker.process_or_group(r.int_arg(0), r.int_arg(1), 1, 2) }
		.connect { broker.connect(r.int_arg(0), r.args[1], u32(r.args[2])) }
		.bind { broker.bind(r.int_arg(0), r.args[1], u32(r.args[2])) }
	}
}
