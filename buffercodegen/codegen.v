// SPDX-License-Identifier: GPL-3.0-or-later
module buffercodegen

pub fn new_codegen(buffer Resource, range AnchorRange, initial_transaction_id Number, session_id string, builder Resource, host Host) !BufferCodegen {
	first := new_alternative(buffer.clone(), range, false, builder.clone(), session_id.clone(), host.clone())!
	current := snapshot(&host, &buffer)!
	is_insertion := current.resolve(range.start)! == current.resolve(range.end)!
	mut codegen := BufferCodegen{
		alternatives:           [first]
		buffer:                 buffer
		range:                  range
		initial_transaction_id: initial_transaction_id
		builder:                builder
		session:                session_id
		is_insertion:           is_insertion
	}
	codegen.activate(0)!
	return codegen
}

fn (mut codegen BufferCodegen) subscribe_to_alternative() ! {
	alternative := codegen.active_alternative().clone()
	codegen.subscriptions.clear()
	owner := codegen.buffer.core.get()
	host := owner.host.core.get()
	for events in [false, true] {
		id := host.api.subscribe_alternative(host.id, &alternative, events)!
		codegen.subscriptions << resource(owner.host.clone(), .subscription, id)
	}
	// Rust subscriptions observe future notifications, never replay old ones.
	alternative.take_events()
	alternative.take_notifications()
}

pub fn (codegen &BufferCodegen) active_completion() Text {
	return codegen.active_alternative().current_completion()
}

// Retain the shared entity rather than returning a raw reference into an array.
// The lease remains valid if BufferCodegen is moved, switched, or destroyed.
pub fn (codegen &BufferCodegen) active_alternative() CodegenAlternative {
	return codegen.alternatives[codegen.active_index].clone()
}

pub fn (codegen &BufferCodegen) active_index() int { return codegen.active_index }

pub fn (codegen &BufferCodegen) language_name() !Text {
	return codegen.active_alternative().language_name()
}

pub fn (codegen &BufferCodegen) status() CodegenStatus {
	return codegen.active_alternative().status()
}

pub fn (codegen &BufferCodegen) alternative_count() int {
	owner := codegen.buffer.core.get()
	host := owner.host.core.get()
	models := host.api.alternative_models(host.id)
	return models.len + 1
}

pub fn (mut codegen BufferCodegen) cycle_prev() ! {
	index := if codegen.active_index == 0 {
		codegen.alternatives.len - 1
	} else {
		codegen.active_index - 1
	}
	codegen.activate(index)!
}

pub fn (mut codegen BufferCodegen) cycle_next() ! {
	codegen.activate((codegen.active_index + 1) % codegen.alternatives.len)!
}

fn (mut codegen BufferCodegen) activate(index int) ! {
	if index < 0 || index >= codegen.alternatives.len {
		return error('alternative index is out of bounds')
	}
	previous := codegen.active_alternative().clone()
	previous.set_active(false)!
	codegen.seen_alternatives[index] = true
	codegen.active_index = index
	current := codegen.active_alternative().clone()
	current.set_active(true)!
	codegen.subscribe_to_alternative()!
	owner := codegen.buffer.core.get()
	host := owner.host.core.get()
	host.api.notify(host.id)
}

pub fn (mut codegen BufferCodegen) start(primary_model Model, user_prompt string, context Resource) ! {
	owner := codegen.buffer.core.get()
	host := owner.host.clone()
	core := host.core.get()
	models := core.api.alternative_models(core.id)
	codegen.active_alternative().undo()!
	codegen.activate(0)!
	for codegen.alternatives.len > 1 {
		mut discarded := codegen.alternatives.pop()
		discarded.drop()
	}
	for _ in 0 .. models.len {
		codegen.alternatives << new_alternative(codegen.buffer.clone(), codegen.range, false,
			codegen.builder.clone(), codegen.session.clone(), host.clone())!
	}
	codegen.alternatives[0].start(user_prompt.clone(), context.clone(), primary_model)!
	for index, model in models {
		codegen.alternatives[index + 1].start(user_prompt.clone(), context.clone(), model.clone())!
	}
}

pub fn (codegen &BufferCodegen) stop() {
	for alternative in codegen.alternatives { alternative.stop() }
	codegen.forward_events()
}

pub fn (mut codegen BufferCodegen) undo() ! {
	codegen.active_alternative().undo()!
	if codegen.initial_transaction_id.present {
		transaction := codegen.initial_transaction_id.value
		codegen.initial_transaction_id = Number{}
		owner := codegen.buffer.core.get()
		host := owner.host.core.get()
		host.api.undo_transaction(host.id, owner.id, transaction)!
		host.api.refresh_preview(host.id, owner.id)!
	}
}

pub fn (codegen &BufferCodegen) buffer() Resource { return codegen.active_alternative().buffer() }

pub fn (codegen &BufferCodegen) old_buffer() Resource {
	return codegen.active_alternative().old_buffer()
}

pub fn (codegen &BufferCodegen) snapshot() Snapshot {
	return codegen.active_alternative().snapshot()
}

pub fn (codegen &BufferCodegen) edit_position() ?Anchor {
	return codegen.active_alternative().edit_position()
}

pub fn (codegen &BufferCodegen) diff() Diff { return codegen.active_alternative().diff() }

pub fn (codegen &BufferCodegen) last_equal_ranges() []AnchorRange {
	return codegen.active_alternative().last_equal_ranges()
}

pub fn (codegen &BufferCodegen) selected_text() Text {
	return codegen.active_alternative().selected_text()
}

pub fn (codegen &BufferCodegen) session_id() string { return codegen.session.clone() }

pub fn (codegen &BufferCodegen) poll() PollKind {
	mut result := PollKind.done
	for alternative in codegen.alternatives {
		current := alternative.poll()
		if current == .item {
			result = .item
		} else if current == .pending && result == .done {
			result = .pending
		}
	}
	codegen.forward_events()
	return result
}

pub fn (codegen &BufferCodegen) handle_buffer_event(transaction_id u64) {
	for alternative in codegen.alternatives { alternative.handle_buffer_event(transaction_id) }
	codegen.forward_events()
}

fn (codegen &BufferCodegen) forward_events() {
	alternative := codegen.active_alternative()
	owner := codegen.buffer.core.get()
	host := owner.host.core.get()
	for event in alternative.take_events() { host.api.emit(host.id, event) }
	for _ in 0 .. alternative.take_notifications() { host.api.notify(host.id) }
}
