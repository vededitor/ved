// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// Rust AgentPanel::terminal_init_command, agent_panel.rs:2259.
pub fn terminal_init_command(run_init_command bool, cx &PanelContext) ?string {
	if !run_init_command { return none }
	if command := cx.terminal_host.terminal_init_command {
		if command.trim_space() != '' { return command.clone() }
	}
	return none
}

// Rust AgentPanel::terminal_init_command_input, agent_panel.rs:2313.
pub fn terminal_init_command_input(command string) []u8 {
	mut input := command.bytes()
	// CR, not "\r\n": "\r\n" puts PowerShell into continuation
	// mode (same convention as the activation-script writes in
	// `TerminalBuilder::new`).
	input << u8(0x0d)
	return input
}

// Rust AgentPanel::write_terminal_init_command, agent_panel.rs:2266. Pending
// handshakes live with the host, so releasing the panel does not cancel a write.
pub fn write_terminal_init_command(terminal &TerminalSnapshot, init_command ?string, mut cx PanelContext) {
	command := init_command or { return }
	cx.terminal_host.terminal_entities[terminal.id.clone()] = terminal
	if !terminal.is_pty {
		input := terminal_init_command_input(command)
		cx.terminal_host.write_requests << TerminalWriteRequest{
			terminal_entity_id: terminal.id.clone()
			kind:               .direct
			input:              input.clone()
		}
		if mut entity := cx.terminal_host.terminal_entities[terminal.id] {
			entity.written_init_commands << input.clone()
		}
		return
	}
	task_id := cx.allocate_task_id()
	cx.terminal_host.pending_init_commands[task_id] = TerminalInitCommandWait{
		task_id:            task_id
		terminal_entity_id: terminal.id.clone()
		command:            command.clone()
		deadline_ms:        cx.terminal_host.now_ms + terminal_init_command_startup_timeout_ms
	}
	cx.terminal_host.write_requests << TerminalWriteRequest{
		task_id:            task_id
		terminal_entity_id: terminal.id.clone()
		kind:               .startup_handshake
		timeout_ms:         terminal_init_command_startup_timeout_ms
	}
}

// Resumes the select_biased startup/timeout continuation. Startup wins when
// both are ready; there is one write at most even if both completions arrive.
pub fn complete_terminal_init_command(task_id u64, startup_completed bool, now_ms i64, mut cx PanelContext) {
	wait := cx.terminal_host.pending_init_commands[task_id] or { return }
	if !startup_completed && now_ms < wait.deadline_ms { return }
	cx.terminal_host.pending_init_commands.delete(task_id)
	// Fall back to the timeout so the init command is still delivered if
	// the shell never echoes the marker.
	mut terminal := cx.terminal_host.terminal_entities[wait.terminal_entity_id] or {
		cx.effect(conversation.HostEffect{ kind: 'debug', payload: {
			'message': 'skipping terminal init command because the terminal closed: entity released'
		} })
		return
	}
	if !terminal.available {
		cx.effect(conversation.HostEffect{ kind: 'debug', payload: {
			'message': 'skipping terminal init command because the terminal closed: entity released'
		} })
		return
	}
	input := terminal_init_command_input(wait.command)
	if !terminal.init_command_eligible {
		cx.effect(conversation.HostEffect{ kind: 'debug', payload: {
			'message': 'skipping terminal init command because the terminal is no longer eligible'
		} })
		return
	}
	cx.terminal_host.write_requests << TerminalWriteRequest{
		task_id:            task_id
		terminal_entity_id: terminal.id.clone()
		kind:               .after_startup
		input:              input.clone()
	}
	terminal.written_init_commands << input.clone()
	terminal.init_command_eligible = false
}

pub struct TerminalShellCompletion {
pub mut:
	terminal      &TerminalSnapshot = &TerminalSnapshot{}
	error_message ?string
}
