// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

import sync.arc

pub fn completion_channel() (CompletionSender, CompletionReceiver) {
	core := arc.new(CompletionCore{ state: CompletionStorage{} })
	return CompletionSender{ core: core.clone() }, CompletionReceiver{ core: core }
}

pub fn (s &CompletionSender) try_send(status ?ExitStatus) bool {
	c := s.core.get()
	lock c.state {
		if c.state.sent || c.state.closed { return false }
		c.state.sent = true
		c.state.status = status
	}
	return true
}

pub fn (r &CompletionReceiver) clone() CompletionReceiver {
	c := r.core.get()
	lock c.state {
		c.state.receivers++
	}
	return CompletionReceiver{ core: r.core.clone() }
}

pub fn (r &CompletionReceiver) poll() CompletionPoll {
	c := r.core.get()
	lock c.state {
		if c.state.sent {
			status := c.state.status
			c.state.sent = false
			c.state.status = none
			return CompletionPoll{ ready: true, status: status }
		}
		return CompletionPoll{ ready: c.state.closed }
	}
}

@[markused]
pub fn (mut s CompletionSender) drop() {
	if s.released { return }
	s.released = true
	c := s.core.get()
	lock c.state {
		c.state.senders--
		if c.state.senders == 0 { c.state.closed = true }
	}
	s.core.drop()
}

@[markused]
pub fn (mut r CompletionReceiver) drop() {
	if r.released { return }
	r.released = true
	c := r.core.get()
	lock c.state {
		c.state.receivers--
		if c.state.receivers == 0 { c.state.closed = true }
	}
	r.core.drop()
}

pub fn (mut p PendingCompletion) poll() CompletionPoll {
	if p.ready { return CompletionPoll{ ready: true, status: p.status } }
	if receiver := p.receiver_owner() {
		defer { drop_owned(receiver) }
		result := receiver.poll()
		if result.ready {
			p.ready = true
			p.status = result.status
		}
		return result
	}
	return CompletionPoll{ ready: true }
}

@[markused]
pub fn (mut p PendingCompletion) drop() { p.receiver = none }

// Translated terminal.rs:L925:C040
// Configures whether a terminal runs an interactive shell or a tracked task.
// Translated terminal.rs:L926:C041
// Source comment separator retained.
// Translated terminal.rs:L927:C042
// Task modes must be created with [`TerminalMode.task`] so their completion
// Translated terminal.rs:L928:C043
// sender and receiver remain paired.
// Translated terminal.rs:L947:C044
// Creates a terminal for an interactive shell.
pub fn TerminalMode.interactive() TerminalMode { return TerminalMode{ kind: .interactive } }

// Translated terminal.rs:L952:C045
// Creates an interactive terminal that reports when its shell exits.
pub fn TerminalMode.interactive_with_completion(sender CompletionSender) TerminalMode {
	return TerminalMode{ kind: .interactive_with_completion, completion_tx: sender }
}

// Translated terminal.rs:L957:C046
// Creates a running task terminal with an internally paired completion channel.
pub fn TerminalMode.task(spawned SpawnInTerminal) TerminalMode {
	sender, receiver := completion_channel()
	return TerminalMode{ kind: .task, task_state: TaskState{ status: TaskStatus{ kind: .running }, spawned_task: spawned, completion_rx: receiver }, completion_tx: sender }
}

fn (p &PendingCompletion) receiver_owner() ?CompletionReceiver {
	if value := p.receiver { return value.clone() }
	return none
}

pub fn (s &CompletionSender) clone() CompletionSender {
	c := s.core.get()
	lock c.state {
		c.state.senders++
	}
	return CompletionSender{ core: s.core.clone() }
}
