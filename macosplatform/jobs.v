// SPDX-License-Identifier: Apache-2.0
module macosplatform

import encoding.utf8
import sync.arc

enum JobKind {
	callback
	quit
	reveal
	open_system
	write_credentials
	write_credentials_if_missing
	read_credentials
	delete_credentials
	open_panel
	save_panel
	await_receiver
}

struct JobData implements Owned {
	kind          JobKind
	callback_kind CallbackKind
	texts         []string
	bytes         []u8
	objects       []arc.Arc[macosplatform.Resource]
	options       PathPromptOptions
	receivers     []Receiver
}

pub struct Job implements Owned, Drop {
	target  arc.Weak[macosplatform.PlatformCell]
	control arc.Arc[macosplatform.Signal]
	data    arc.Arc[macosplatform.JobData]
	host    Host
mut:
	senders  []Sender
	released bool
}

@[markused]
fn (mut job Job) drop() {
	if job.released { return }
	job.released = true
	job.target.drop()
	job.control.drop()
	job.data.drop()
	release_senders(mut job.senders)
}

fn release_senders(mut senders []Sender) { drop_owned(senders) }

fn take_sender(mut senders []Sender) Sender { return senders.pop() }

fn schedule(target arc.Weak[macosplatform.PlatformCell], data JobData, host &Host, executor ExecutorKind, senders []Sender) Task {
	control := new_signal()
	job := Job{ target: target, control: control.clone(), data: arc.new(data), host: *host, senders: senders }
	native := host.enqueue(job, executor) or {
		control.get().finish(failure(err.msg()))
		return Task{ lease: arc.new(TaskLease{ signal: control }) }
	}
	return Task{ lease: arc.new(TaskLease{ signal: control, native: native }) }
}

fn (job &Job) cancelled() bool {
	guard := job.control.get().borrow_mut()
	cancelled := guard.data.cancelled
	drop_owned(guard)
	return cancelled
}

pub fn run_job(input Job) {
	mut job := input
	defer { drop_owned(job) }
	if job.cancelled() { return }
	result := execute_job(mut job) or {
		job.control.get().finish(failure(err.msg()))
		return
	}
	job.control.get().finish(result)
}

fn execute_job(mut job Job) !TaskResult {
	data := job.data.get()
	match data.kind {
		.callback {
			owner := Platform{ inner: job.target.upgrade() or { return TaskResult{ done: true } } }
			invoke_stored(&owner, data.callback_kind, CallbackArgs{}, false)
			drop_owned(owner)
		}
		.quit {
			// AppKit closes windows synchronously. The main-queue hop is what
			// prevents reentering an application-state borrow held by quit's caller.
			app := job.host.object(NativeCall{ op: .shared_application })
			job.host.perform(NativeCall{ op: .terminate, objects: [app] })
		}
		.reveal {
			path := if utf8.validate_str(data.texts[0]) { data.texts[0].clone() } else { '' }
			job.host.perform(NativeCall{ op: .reveal_path, texts: [path, ''] })
		}
		.open_system {
			reply := job.host.native_result(NativeCall{ op: .run_open_command, texts: [
				'open',
				'--',
				data.texts[0].clone(),
			] }) or {
				job.host.log_message('invoking open command: ${err.msg()}')
				return TaskResult{ done: true }
			}
			drop_owned(reply)
		}
		.write_credentials, .write_credentials_if_missing, .read_credentials, .delete_credentials {
			op := match data.kind {
				.write_credentials { NativeOp.write_credentials }
				.write_credentials_if_missing { NativeOp.write_credentials_if_not_exists }
				.read_credentials { NativeOp.read_credentials }
				else { NativeOp.delete_credentials }
			}
			reply := job.host.native_result(NativeCall{ op: op, texts: data.texts.clone(), bytes: data.bytes.clone() })!
			defer { drop_owned(reply) }
			if data.kind == .read_credentials {
				if reply.get().texts.len == 0 { return TaskResult{ done: true } }
				return TaskResult{ done: true, credentials_present: true, username: reply.get().texts[0].clone(), password: reply.get().bytes.clone() }
			}
			return TaskResult{ done: true, boolean: reply.get().flag }
		}
		.open_panel, .save_panel { begin_panel(mut job) }
		.await_receiver {
			for {
				if job.cancelled() { return TaskResult{ done: true, cancelled: true } }
				result := data.receivers[0].poll()
				if result.done { return result }
				drop_owned(result)
				job.host.wait_io()!
			}
		}
	}
	return TaskResult{ done: true }
}

pub fn quit(owner &Platform) {
	owner.get().host.detach(schedule(owner.downgrade(), JobData{ kind: .quit }, &owner.get().host, .main_queue, []Sender{}))
}

pub fn reveal_path(owner &Platform, path &string) {
	owner.get().host.detach(schedule(owner.downgrade(), JobData{ kind: .reveal, texts: [path.clone()] }, &owner.get().host, .background, []Sender{}))
}

pub fn open_with_system(owner &Platform, path &string) {
	owner.get().host.detach(schedule(owner.downgrade(), JobData{ kind: .open_system, texts: [path.clone()] }, &owner.get().host, .background, []Sender{}))
}

pub fn write_credentials(owner &Platform, url &string, username &string, password &[]u8) Task {
	return schedule(owner.downgrade(), JobData{ kind: .write_credentials, texts: [
		url.clone(),
		username.clone(),
	], bytes: password.clone() }, &owner.get().host, .background, []Sender{})
}

pub fn write_credentials_if_not_exists(owner &Platform, url &string, username &string, password &[]u8) Task {
	return schedule(owner.downgrade(), JobData{ kind: .write_credentials_if_missing, texts: [
		url.clone(),
		username.clone(),
	], bytes: password.clone() }, &owner.get().host, .background, []Sender{})
}

pub fn read_credentials(owner &Platform, url &string) Task {
	return schedule(owner.downgrade(), JobData{ kind: .read_credentials, texts: [url.clone()] }, &owner.get().host, .background, []Sender{})
}

pub fn delete_credentials(owner &Platform, url &string) Task {
	return schedule(owner.downgrade(), JobData{ kind: .delete_credentials, texts: [url.clone()] }, &owner.get().host, .background, []Sender{})
}
