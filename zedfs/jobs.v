// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

import sync.arc

fn (sender &JobSender) clone() JobSender { return clone_sender(sender) }

fn clone_sender(sender &JobSender) JobSender { return JobSender{ core: sender.core.clone() } }

@[markused]
fn (mut sender JobSender) drop() { drop_sender(mut sender) }

fn drop_sender(mut sender JobSender) { sender.core.drop() }

@[markused]
pub fn (mut receiver JobEventReceiver) drop() { drop_receiver(mut receiver) }

fn drop_receiver(mut receiver JobEventReceiver) {
	core := receiver.core.get()
	core.alive.store(false)
	lock core.queue {
		core.queue.events.clear()
	}
	receiver.core.drop()
}

@[markused]
fn (mut core JobChannelCore) drop() { drop_job_channel(mut core) }

fn drop_job_channel(mut core JobChannelCore) {
	lock core.queue {
		core.queue.events.clear()
	}
	core.alive.drop()
}

@[markused]
fn (mut core SubscriberCore) drop() { drop_subscribers(mut core) }

fn drop_subscribers(mut core SubscriberCore) {
	lock core.state {
		core.state.senders.clear()
	}
}

fn send_job_event(sender &JobSender, event &JobEvent) bool {
	core := sender.core.get()
	if !core.alive.load() { return false }
	lock core.queue {
		if !core.alive.load() { return false }
		core.queue.events << clone_job_event(event)
	}
	return true
}

fn broadcast(subscribers &arc.Arc[SubscriberCore], event &JobEvent) {
	core := subscribers.get()
	lock core.state {
		mut index := 0
		for index < core.state.senders.len {
			if send_job_event(&core.state.senders[index], event) {
				index++
			} else {
				core.state.senders.delete(index)
			}
		}
	}
}

fn new_job_tracker(info JobInfo, subscribers arc.Arc[SubscriberCore]) JobTracker {
	event := JobEvent{ kind: .started, info: [clone_job_info(&info)], id: info.id }
	broadcast(&subscribers, &event)
	return JobTracker{ id: info.id, subscribers: subscribers }
}

fn update_job_tracker(tracker &JobTracker, message string) {
	event := JobEvent{ kind: .updated, id: tracker.id, message: message }
	broadcast(&tracker.subscribers, &event)
}

@[markused]
fn (mut tracker JobTracker) drop() { drop_job_tracker(mut tracker) }

fn drop_job_tracker(mut tracker JobTracker) {
	event := JobEvent{ kind: .completed, id: tracker.id }
	broadcast(&tracker.subscribers, &event)
	tracker.subscribers.drop()
}

pub fn subscribe_to_jobs(fs &Fs) JobEventReceiver {
	core := fs.core.get()
	channel := arc.new(JobChannelCore{ alive: arc.new_atomic(true), queue: JobQueue{} })
	subscribers := core.subscribers.get()
	lock subscribers.state {
		subscribers.state.senders << JobSender{ core: channel.clone() }
	}
	return JobEventReceiver{ core: channel }
}

pub fn take_job_events(receiver &JobEventReceiver) []JobEvent {
	core := receiver.core.get()
	lock core.queue {
		events := core.queue.events.clone()
		core.queue.events.clear()
		return events
	}
}

fn progress_push(mut frame Frame, bytes &[]u8) {
	for i in 0 .. bytes.len {
		byte := bytes[i]
		if byte == `\r` || byte == `\n` {
			progress_flush(mut frame)
		} else {
			frame.progress_pending << byte
		}
	}
}

fn progress_flush(mut frame Frame) {
	if frame.progress_pending.len == 0 { return }
	raw_message := lossy_utf8(&frame.progress_pending)
	message := rust_trim(&raw_message)
	if message.len > 0 && (frame.progress_last.len == 0 || frame.progress_last[0] != message) {
		frame.progress_last = [message.clone()]
		if frame.tracker.len > 0 { update_job_tracker(&frame.tracker[0], message.clone()) }
	}
	frame.progress_pending.clear()
}

fn git_failure_message(bytes &[]u8) string {
	text := lossy_utf8(bytes)
	lines := text.replace('\r', '\n').split('\n')
	for i := lines.len - 1; i >= 0; i-- {
		line := rust_trim(&lines[i])
		if line.len > 0 { return line }
	}
	return 'unknown error'
}
