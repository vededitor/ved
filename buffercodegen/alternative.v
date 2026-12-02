// SPDX-License-Identifier: GPL-3.0-or-later
module buffercodegen

import sync.arc

pub fn new_alternative(buffer Resource, range AnchorRange, active bool, builder Resource, session_id string, host Host) !CodegenAlternative {
	initial := snapshot(&host, &buffer)!
	api := host.core.get()
	old_id := api.api.old_buffer(api.id, initial.lease.id(), range)!
	old_owner := resource(host.clone(), .old_buffer, old_id)
	subscription_id := api.api.subscribe_buffer(api.id, buffer.id())!
	shared state := AlternativeState{
		buffer:        buffer
		old_buffer:    old_owner
		builder:       builder
		snapshot:      initial
		range:         range
		active:        active
		session_id:    session_id
		subscriptions: [resource(host.clone(), .subscription, subscription_id)]
	}
	return CodegenAlternative{ core: arc.new(AlternativeCore{ host: host, data: state }) }
}

pub fn (alternative &CodegenAlternative) clone() CodegenAlternative {
	return CodegenAlternative{ core: alternative.core.clone() }
}

pub fn (alternative &CodegenAlternative) downgrade() WeakAlternative {
	return WeakAlternative{ core: alternative.core.downgrade() }
}

pub fn (weak &WeakAlternative) clone() WeakAlternative {
	return WeakAlternative{ core: weak.core.clone() }
}

pub fn (weak &WeakAlternative) upgrade() ?CodegenAlternative {
	return CodegenAlternative{ core: weak.core.upgrade()? }
}

pub fn (alternative &CodegenAlternative) strong_count() u64 {
	return alternative.core.strong_count()
}

@[markused]
pub fn (mut alternative CodegenAlternative) drop() { alternative.core.drop() }

@[markused]
pub fn (mut weak WeakAlternative) drop() { weak.core.drop() }

pub fn (alternative &CodegenAlternative) language_name() !Text {
	core := alternative.core.get()
	rlock core.data {
		host := core.host.core.get()
		return host.api.old_language(host.id, core.data.old_buffer.id())
	}
}

pub fn (alternative &CodegenAlternative) set_active(active bool) ! {
	core := alternative.core.get()
	lock core.data {
		if active != core.data.active {
			core.data.active = active
			if active {
				edits := core.data.edits.clone()
				apply_edits(&core.host, mut core.data, &edits)!
				if core.data.status.kind == .pending {
					operations := core.data.line_operations.clone()
					reapply_line_based_diff(&core.host, mut core.data, &operations)!
				} else {
					reapply_batch_diff(&core.host, mut core.data)!
				}
			} else if core.data.transformation_transaction_id.present {
				transaction := core.data.transformation_transaction_id.value
				core.data.transformation_transaction_id = Number{}
				host := core.host.core.get()
				host.api.undo_transaction(host.id, core.data.buffer.id(), transaction)!
				host.api.forget_transaction(host.id, core.data.buffer.id(), transaction)!
			}
		}
	}
}

pub fn (alternative &CodegenAlternative) handle_buffer_event(transaction_id u64) {
	core := alternative.core.get()
	lock core.data {
		if core.data.transformation_transaction_id.present && core.data.transformation_transaction_id.value == transaction_id {
			core.data.transformation_transaction_id = Number{}
			core.data.generation.clear()
			core.data.epoch++
			core.data.events << CodegenEvent.undone
		}
	}
}

pub fn (alternative &CodegenAlternative) last_equal_ranges() []AnchorRange {
	core := alternative.core.get()
	rlock core.data {
		return core.data.last_equal_ranges.clone()
	}
}

pub fn (alternative &CodegenAlternative) current_completion() Text {
	core := alternative.core.get()
	rlock core.data {
		return core.data.completion.clone()
	}
}

pub fn (alternative &CodegenAlternative) selected_text() Text {
	core := alternative.core.get()
	rlock core.data {
		return core.data.selected_text.clone()
	}
}

pub fn (alternative &CodegenAlternative) status() CodegenStatus {
	core := alternative.core.get()
	rlock core.data {
		return core.data.status.clone()
	}
}

pub fn (alternative &CodegenAlternative) diff() Diff {
	core := alternative.core.get()
	rlock core.data {
		return core.data.diff.clone()
	}
}

pub fn (alternative &CodegenAlternative) buffer() Resource {
	core := alternative.core.get()
	rlock core.data {
		return core.data.buffer.clone()
	}
}

pub fn (alternative &CodegenAlternative) old_buffer() Resource {
	core := alternative.core.get()
	rlock core.data {
		return core.data.old_buffer.clone()
	}
}

pub fn (alternative &CodegenAlternative) snapshot() Snapshot {
	core := alternative.core.get()
	rlock core.data {
		return core.data.snapshot.clone()
	}
}

pub fn (alternative &CodegenAlternative) edit_position() ?Anchor {
	core := alternative.core.get()
	rlock core.data {
		if !core.data.has_edit_position { return none }
		return core.data.edit_position
	}
}

pub fn (alternative &CodegenAlternative) description() Text {
	core := alternative.core.get()
	rlock core.data {
		return core.data.description.clone()
	}
}

pub fn (alternative &CodegenAlternative) failure() Text {
	core := alternative.core.get()
	rlock core.data {
		return core.data.failure.clone()
	}
}

pub fn (alternative &CodegenAlternative) message_id() Text {
	core := alternative.core.get()
	rlock core.data {
		return core.data.message_id.clone()
	}
}

pub fn (alternative &CodegenAlternative) elapsed_time() Seconds {
	core := alternative.core.get()
	rlock core.data {
		return core.data.elapsed_time
	}
}

pub fn (alternative &CodegenAlternative) stop() {
	core := alternative.core.get()
	lock core.data {
		core.data.last_equal_ranges.clear()
		core.data.status = CodegenStatus{
			kind: if core.data.diff.is_empty() {
				CodegenStatusKind.idle
			} else {
				CodegenStatusKind.done
			}
		}
		core.data.generation.clear()
		core.data.epoch++
		core.data.events << CodegenEvent.finished
		core.data.notifications++
	}
}

pub fn (alternative &CodegenAlternative) undo() ! {
	core := alternative.core.get()
	lock core.data {
		if core.data.transformation_transaction_id.present {
			id := core.data.transformation_transaction_id.value
			core.data.transformation_transaction_id = Number{}
			host := core.host.core.get()
			host.api.undo_transaction(host.id, core.data.buffer.id(), id)!
			host.api.refresh_preview(host.id, core.data.buffer.id())!
		}
	}
}

pub fn (alternative &CodegenAlternative) take_events() []CodegenEvent {
	core := alternative.core.get()
	lock core.data {
		mut events := []CodegenEvent{}
		for core.data.events.len > 0 { events << core.data.events.pop_left() }
		return events
	}
}

fn (alternative &CodegenAlternative) take_notifications() u64 {
	core := alternative.core.get()
	lock core.data {
		count := core.data.notifications
		core.data.notifications = 0
		return count
	}
}

pub fn use_streaming_tools(model &Model, host &Host) bool {
	core := host.core.get()
	return model.supports_streaming_tools && core.api.settings(core.id, model).use_streaming_tools
}

pub fn (alternative &CodegenAlternative) start(user_prompt string, context Resource, model Model) ! {
	core := alternative.core.get()
	lock core.data {
		// Clear the prior explanation and failure when the user starts again.
		// BEGIN adapted buffer_codegen L416-L416
		// Starting a new generation clears the prior explanation and failure.
		// END adapted buffer_codegen
		core.data.description = Text{}
		core.data.failure = Text{}
		if core.data.transformation_transaction_id.present {
			transaction := core.data.transformation_transaction_id.value
			core.data.transformation_transaction_id = Number{}
			host := core.host.core.get()
			host.api.undo_transaction(host.id, core.data.buffer.id(), transaction)!
		}
		offset := core.data.snapshot.resolve(core.data.range.start)!
		core.data.edit_position = core.data.snapshot.anchor(offset, .right)!
		core.data.has_edit_position = true
		host := core.host.core.get()
		host.api.provider_for_model(host.id, &model)!
		tools := use_streaming_tools(&model, &core.host)
		delete_only := !tools && trim_rust_whitespace(&user_prompt).to_lower() == 'delete'
		request := if delete_only {
			Request{}
		} else {
			build_request(&core.host, &core.data, &model, &user_prompt, tools)!
		}
		core.data.generation.clear()
		core.data.epoch++
		mut generation := Generation{
			epoch:       core.data.epoch
			model:       model
			context:     context
			request:     request
			snapshot:    core.data.snapshot.clone()
			use_tools:   tools
			// BEGIN adapted buffer_codegen L453-L453
			// Ordinary text streams strip invalid spans; tool replacement text does not.
			// END adapted buffer_codegen
			strip_spans: !tools
			delete_only: delete_only
			started:     now(&core.host)
		}
		if tools {
			// Keep preprocessing inside the owned generation so Stop also
			// cancels the context wait and the first-tool search.
			core.data.diff = Diff{}
			core.data.status = CodegenStatus{ kind: .pending }
			core.data.notifications++
		} else {
			initialize_text(&core.host, mut core.data, mut generation)!
		}
		core.data.generation << generation
	}
}

// A direct LanguageModelTextStream entry point, as used by sibling modules.
// The supplied stream lease is owned and cancelled on Stop/drop.
pub fn (alternative &CodegenAlternative) handle_stream(model Model, strip_invalid_spans bool, stream Resource) ! {
	core := alternative.core.get()
	lock core.data {
		core.data.generation.clear()
		core.data.epoch++
		mut generation := Generation{
			epoch:       core.data.epoch
			phase:       .text
			model:       model
			context:     resource(core.host.clone(), .context, 0)
			snapshot:    core.data.snapshot.clone()
			stream:      [stream]
			strip_spans: strip_invalid_spans
			started:     now(&core.host)
		}
		initialize_text(&core.host, mut core.data, mut generation)!
		read_metadata(&core.host, mut generation)!
		core.data.generation << generation
	}
}

// Event-based completion uses the same preamble/text continuation as start().
// BEGIN adapted buffer_codegen L1152-L1153
// Keep completion-event preprocessing in the owned generation. Stop or a
// matching undo cancels it even while the stream has not produced rewrite text.
// END adapted buffer_codegen
pub fn (alternative &CodegenAlternative) handle_completion(model Model, stream Resource) {
	core := alternative.core.get()
	lock core.data {
		core.data.generation.clear()
		core.data.epoch++
		core.data.diff = Diff{}
		core.data.status = CodegenStatus{ kind: .pending }
		core.data.notifications++
		core.data.generation << Generation{
			epoch:     core.data.epoch
			phase:     .preamble
			model:     model
			context:   resource(core.host.clone(), .context, 0)
			snapshot:  core.data.snapshot.clone()
			stream:    [stream]
			use_tools: true
			started:   now(&core.host)
		}
	}
}
