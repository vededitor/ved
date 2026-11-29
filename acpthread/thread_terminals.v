// SPDX-License-Identifier: GPL-3.0-or-later
// AcpThread production methods from acp_thread.rs:8466-8834.
module acpthread

import rand

// Rust:8466 AcpThread::create_terminal. Host task adapters complete directory
// environment lookup, shell construction, sandbox preparation and process launch.
pub fn (self &AcpThread) create_terminal(command string, args []string, extra_env []EnvPair, cwd ?string, output_byte_limit ?u64, sandbox_wrap ?SandboxWrap, shell string, mut cx App) TerminalCreationTask {
	// Headless hosts (e.g. the eval CLI) have no controlling TTY, so PTY
	// setup fails with ENOTTY. Run the command non-interactively and
	// without a PTY in that case.
	terminal_id := rand.uuid_v4()
	task := cx.queue_task('create terminal ${terminal_id}')
	// The sandbox owns the network proxy (for restricted-network
	// policies) and injects the child's proxy env vars, returning
	// the env to spawn with. The host must call prepare_terminal_launch and
	// its sandbox adapter before delivering complete_terminal_creation.
	return TerminalCreationTask{
		task:              task
		terminal_id:       terminal_id
		command:           command
		args:              args
		extra_env:         extra_env
		cwd:               cwd
		output_byte_limit: output_byte_limit
		sandbox_wrap:      sandbox_wrap
		shell:             shell
		is_windows:        self.project.path_style.is_windows()
		headless:          cx.headless
	}
}

// Continuation of create_terminal after the external process task completes.
pub fn (mut self AcpThread) complete_terminal_creation(task &TerminalCreationTask, backend &ProcessTerminal, mut cx App) &Terminal {
	entity := &Terminal{
		id:                task.terminal_id.clone()
		command_label:     '${task.command} ${task.args.join(' ')}'
		process_backed:    true
		cwd:               optional_string_clone(task.cwd)
		output_byte_limit: task.output_byte_limit
		backend:           backend
	}
	self.terminals[task.terminal_id.clone()] = entity
	return entity
}

// Rust:8571 AcpThread::kill_terminal.
pub fn (mut self AcpThread) kill_terminal(terminal_id string, mut cx App) ! {
	mut terminal := self.terminals[terminal_id] or { return terminal_not_found(terminal_id) }
	terminal.kill(mut cx)
}

// Rust:8586 AcpThread::release_terminal.
pub fn (mut self AcpThread) release_terminal(terminal_id string, mut cx App) ! {
	mut terminal := self.terminals[terminal_id] or { return terminal_not_found(terminal_id) }
	self.terminals.delete(terminal_id)
	terminal.kill(mut cx)
}

// Rust:8601 AcpThread::terminal.
pub fn (self &AcpThread) terminal(terminal_id string) !&Terminal {
	return self.terminals[terminal_id] or { return terminal_not_found(terminal_id) }
}

// Rust:8608 AcpThread::to_markdown.
pub fn (self &AcpThread) to_markdown(cx &App) string {
	mut markdown := ''
	for entry in self.entries {
		if entry.kind == .elicitation {
			if _, elicitation := self.elicitations.elicitation(entry.elicitation_id.clone()) {
				markdown += '## Input Requested\n\n${elicitation.request.message}\n\n'
			} else {
				markdown += entry.to_markdown(cx)
			}
		} else {
			markdown += entry.to_markdown(cx)
		}
	}
	return markdown
}

// Rust:8624 AcpThread::emit_load_error.
pub fn (mut self AcpThread) emit_load_error(load_error LoadError, mut cx App) {
	cx.emit(AcpThreadEvent{ kind: .load_error, load_error: load_error })
}

// Rust:8628 AcpThread::register_terminal_created.
pub fn (mut self AcpThread) register_terminal_created(terminal_id string, command_label string, working_dir ?string, output_byte_limit ?u64, terminal &ProcessTerminal, mut cx App) &Terminal {
	// External terminal providers manage their own sandboxing
	// (if any). We don't wrap their commands.
	entity := &Terminal{
		id:                terminal_id.clone()
		command_label:     command_label
		cwd:               working_dir
		output_byte_limit: output_byte_limit
		backend:           terminal
		process_backed:    true
	}
	self.terminals[terminal_id] = entity
	return entity
}

// Rust:8657 AcpThread::mark_as_subagent_output.
pub fn (mut self AcpThread) mark_as_subagent_output(mut cx App) {
	for i := self.entries.len - 1; i >= 0; i-- {
		if self.entries[i].kind == .assistant_message {
			self.entries[i].assistant.is_subagent_output = true
			cx.notify()
			return
		}
	}
}

// Rust:8667 AcpThread::upsert_display_terminal.
pub fn (mut self AcpThread) upsert_display_terminal(terminal_id string, patch &DisplayTerminalPatch, mut cx App) ! {
	mut terminal := self.ensure_display_terminal(terminal_id.clone(), mut cx)
	terminal.apply_display_patch(patch, mut cx)!
	self.terminal_display_changed(terminal_id, mut cx)
}

// Rust:8677 AcpThread::append_display_terminal_output.
pub fn (mut self AcpThread) append_display_terminal_output(terminal_id string, data &[]u8, mut cx App) ! {
	mut terminal := self.ensure_display_terminal(terminal_id.clone(), mut cx)
	terminal.append_display_bytes(data, mut cx)!
	self.terminal_display_changed(terminal_id, mut cx)
}

// Rust:8687 AcpThread::ensure_display_terminal.
fn (mut self AcpThread) ensure_display_terminal(terminal_id string, mut cx App) &Terminal {
	if terminal := self.terminals[terminal_id] { return terminal }
	// Placeholder for TerminalBuilder::new_display_only(...).subscribe(cx).
	// The headless backend retains output and title while GUI subscription is external.
	terminal := &ProcessTerminal{ id: terminal_id.clone() }
	return self.register_display_terminal(terminal_id, none, none, none, terminal, mut cx)
}

// Rust:8707 AcpThread::register_display_terminal.
fn (mut self AcpThread) register_display_terminal(terminal_id string, command ?string, cwd ?string, output_byte_limit ?u64, terminal &ProcessTerminal, mut cx App) &Terminal {
	mut entity := &Terminal{
		id:                terminal_id.clone()
		command_label:     command or { 'Terminal' }
		cwd:               cwd
		output_byte_limit: output_byte_limit
		backend:           terminal
	}
	// Provider state can change without another tool-call update.
	// The external observer invokes terminal_display_changed; all translated
	// provider callbacks below also invoke it after changing the shared handle.
	self.terminals[terminal_id.clone()] = entity
	if chunks := self.pending_terminal_output[terminal_id] {
		retained := chunks.clone()
		self.pending_terminal_output.delete(terminal_id)
		for data in retained { entity.write_display_output(&data, mut cx) }
	}
	if status := self.pending_terminal_exit[terminal_id] {
		retained := status.clone()
		self.pending_terminal_exit.delete(terminal_id)
		entity.finish_display(retained, mut cx)
	}
	return entity
}

pub fn (self &AcpThread) terminal_display_changed(terminal_id string, mut cx App) {
	terminal := self.terminals[terminal_id] or { return }
	for index, entry in self.entries {
		for entry_terminal in entry.terminals() {
			if entry_terminal == terminal {
				cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
				break
			}
		}
	}
	cx.notify()
}

// Rust:8755 AcpThread::on_terminal_provider_event.
pub fn (mut self AcpThread) on_terminal_provider_event(event &TerminalProviderEvent, mut cx App) {
	terminal_id := event.terminal_id.clone()
	match event.kind {
		.created {
			mut entity := self.terminals[terminal_id] or {
				self.register_display_terminal(terminal_id.clone(), event.label.clone(), optional_string_clone(event.cwd), event.output_byte_limit, event.terminal, mut cx)
			}
			// A prior reference may already have a view; keep its renderer when metadata arrives.
			entity.initialize_legacy_display(event.label.clone(), optional_string_clone(event.cwd), event.output_byte_limit, mut cx)
			self.terminal_display_changed(terminal_id, mut cx)
			cx.notify()
		}
		.output {
			if mut entity := self.terminals[terminal_id] {
				entity.write_display_output(&event.data, mut cx)
				self.terminal_display_changed(terminal_id, mut cx)
			} else {
				self.pending_terminal_output[terminal_id] << event.data.clone()
			}
		}
		.title_changed {
			if mut entity := self.terminals[terminal_id] {
				entity.breadcrumb_title = event.title.clone()
				entity.backend.breadcrumb_text = event.title.clone()
				self.terminal_display_changed(terminal_id, mut cx)
			}
		}
		.exit {
			if mut entity := self.terminals[terminal_id] {
				entity.finish_display(event.status.clone(), mut cx)
				self.terminal_display_changed(terminal_id, mut cx)
			} else if terminal_id !in self.pending_terminal_exit {
				self.pending_terminal_exit[terminal_id] = event.status.clone()
			}
		}
	}
}
