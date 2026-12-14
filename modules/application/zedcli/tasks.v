module zedcli

import sync.arc

struct ExitValue {
mut:
	code ?int
}

pub struct ExitState {
mut:
	value shared ExitValue
}

pub struct SenderTask implements Drop {
mut:
	host        arc.Arc[Runtime]
	exit_status arc.Arc[ExitState]
	server      []OwnedResource
	senders     []OwnedResource
	receivers   []OwnedResource
	request     CliRequest
	sent        bool
	done        bool
	failure     string
}

fn new_sender(host &arc.Arc[Runtime], exit_status &arc.Arc[ExitState], server OwnedResource) SenderTask {
	return SenderTask{ host: host.clone(), exit_status: exit_status.clone(), server: [server] }
}

pub fn (mut task SenderTask) poll(wake &arc.Arc[WakeSignal]) bool {
	if task.done { return true }
	complete := task.poll_inner(wake) or {
		task.failure = err.msg()
		task.done = true
		task.release_transport()
		return true
	}
	if complete {
		task.done = true
		task.release_transport()
	}
	return task.done
}

fn (mut task SenderTask) poll_inner(wake &arc.Arc[WakeSignal]) !bool {
	if task.server.len > 0 {
		accepted := task.host.get().api.poll_accept(task.server[0].raw()) or { return error('Handshake after Zed spawn: ${err.msg()}') }
		if accepted.pending {
			task.host.get().api.register_wait(.server, task.server[0].raw(), wake)
			return false
		}
		task.senders = [own_resource(&task.host, .sender, accepted.sender)]
		task.receivers = [own_resource(&task.host, .receiver, accepted.receiver)]
		task.server = []OwnedResource{}
	}
	if !task.sent {
		task.host.get().api.send_request(task.senders[0].raw(), &task.request)!
		task.sent = true
	}
	for {
		response := task.host.get().api.poll_response(task.receivers[0].raw()) or { return true }
		match response.kind {
			.pending {
				task.host.get().api.register_wait(.receiver, task.receivers[0].raw(), wake)
				return false
			}
			.disconnected { return true }
			.ping {}
			.stdout { task.host.get().api.print_line(&response.message, false) }
			.stderr { task.host.get().api.print_line(&response.message, true) }
			.exit_status {
				value := task.exit_status.get()
				lock value.value {
					value.value.code = response.status
				}
				return true
			}
			.prompt_open_behavior {
				behavior := prompt_open_behavior(&task.host) or { CliBehaviorSetting.existing_window }
				task.host.get().api.send_request(task.senders[0].raw(), &CliRequest{ kind: .set_open_behavior, behavior: behavior })!
			}
		}
	}
	return true
}

fn (mut task SenderTask) release_transport() {
	task.server = []OwnedResource{}
	task.senders = []OwnedResource{}
	task.receivers = []OwnedResource{}
}

@[markused]
pub fn (mut task SenderTask) drop() {
	task.release_transport()
	task.host.drop()
	task.exit_status.drop()
	task.request = CliRequest{}
	task.failure = ''.to_owned()
}

pub struct CopyTask implements Drop {
mut:
	host    arc.Arc[Runtime]
	files   []OwnedResource
	workers []OwnedResource
	stdin   bool
	done    bool
	failure string
}

fn (mut task CopyTask) start() ! {
	if task.stdin && task.host.get().api.is_terminal(true) {
		task.done = true
		task.files = []OwnedResource{}
		return
	}
	input := if task.stdin { u64(0) } else { task.files[0].raw() }
	output := task.files[task.files.len - 1].raw()
	task.workers = [own_resource(&task.host, .copy_task, task.host.get().api.start_copy(input, output, task.stdin)!)]
}

pub fn (mut task CopyTask) poll(wake &arc.Arc[WakeSignal]) bool {
	if task.done { return true }
	result := task.host.get().api.poll_copy(task.workers[0].raw()) or {
		task.failure = err.msg()
		task.finish()
		return true
	}
	if result.pending {
		task.host.get().api.register_wait(.copy_task, task.workers[0].raw(), wake)
		return false
	}
	task.finish()
	return true
}

fn (mut task CopyTask) finish() {
	task.done = true
	task.workers = []OwnedResource{}
	task.files = []OwnedResource{}
}

@[markused]
pub fn (mut task CopyTask) drop() {
	task.finish()
	task.host.drop()
	task.failure = ''.to_owned()
}

pub struct RunOutcome implements Copy {
pub:
	pending       bool
	exit_code     int
	explicit_exit bool
}

pub struct RunTask implements Owned, Drop {
mut:
	host        arc.Arc[Runtime]
	exit_status arc.Arc[ExitState]
	wake        arc.Arc[WakeSignal]
	senders     []SenderTask
	copies      []CopyTask
	foreground  []OwnedResource
	complete    bool
	dropped     bool
	outcome     RunOutcome
}

fn new_run_task(host &arc.Arc[Runtime]) RunTask {
	return RunTask{ host: host.clone(), exit_status: arc.new(ExitState{}), wake: arc.new(WakeSignal{}) }
}

fn completed_task(host &arc.Arc[Runtime], code int, explicit_exit bool) RunTask {
	mut task := new_run_task(host)
	task.complete = true
	task.outcome = RunOutcome{ exit_code: code, explicit_exit: explicit_exit }
	return task
}

pub fn (task &RunTask) wake_generation() u64 { return task.wake.get().generation() }

pub fn (mut task RunTask) poll() !RunOutcome {
	if task.complete { return task.outcome }
	mut sender_done := true
	for i in 0 .. task.senders.len { if !task.senders[i].poll(&task.wake) { sender_done = false } }
	mut copies_done := true
	for i in 0 .. task.copies.len { if !task.copies[i].poll(&task.wake) { copies_done = false } }
	if task.foreground.len > 0 {
		status := task.host.get().api.process_poll(task.foreground[0].raw())!
		if status.pending {
			task.host.get().api.register_wait(.process, task.foreground[0].raw(), &task.wake)
			return RunOutcome{ pending: true }
		}
		task.foreground = []OwnedResource{}
	} else {
		if !sender_done { return RunOutcome{ pending: true } }
		for i in 0 .. task.senders.len {
			if task.senders[i].failure.len > 0 { return error(task.senders[i].failure.clone()) }
		}
		if !copies_done { return RunOutcome{ pending: true } }
		for i in 0 .. task.copies.len {
			if task.copies[i].failure.len > 0 { return error(task.copies[i].failure.clone()) }
		}
	}
	value := task.exit_status.get()
	mut outcome := RunOutcome{}
	lock value.value {
		if code := value.value.code {
			outcome = RunOutcome{ exit_code: code, explicit_exit: true }
			value.value.code = none
		}
	}
	task.complete = true
	task.outcome = outcome
	return outcome
}

@[markused]
pub fn (mut task RunTask) drop() {
	if task.dropped { return }
	task.dropped = true
	task.senders = []SenderTask{}
	task.copies = []CopyTask{}
	task.foreground = []OwnedResource{}
	task.wake.get().close()
	task.wake.drop()
	task.exit_status.drop()
	task.host.drop()
}

pub fn main_poll(mut task RunTask) RunOutcome {
	return task.poll() or {
		message := 'error: ${err.msg()}'
		task.host.get().api.print_line(&message, true)
		task.complete = true
		task.outcome = RunOutcome{ exit_code: 1, explicit_exit: true }
		task.outcome
	}
}
