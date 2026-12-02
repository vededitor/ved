// SPDX-License-Identifier: GPL-3.0-or-later
module messageeditor

import sync.arc

pub fn SessionCapabilities.new(format DescriptionFormat, capabilities PromptCapabilities, commands []Command, skills []AvailableSkill) SessionCapabilities {
	return SessionCapabilities{ description_format: format, capabilities: capabilities, commands: slash_commands(commands), skills: skills }
}

pub fn SessionCapabilities.from_acp_commands(capabilities PromptCapabilities, commands []Command) SessionCapabilities {
	return SessionCapabilities.new(.plain_text, capabilities, commands, []AvailableSkill{})
}

pub fn (s &SessionCapabilities) prompt_capabilities() PromptCapabilities { return s.capabilities }

pub fn (s &SessionCapabilities) supports_images() bool { return s.capabilities.image }

pub fn (s &SessionCapabilities) supports_embedded_context() bool {
	return s.capabilities.embedded_context
}

// The pinned checker does not retain returned array-field loans across a move.
// Export independent immutable catalog snapshots instead of a dangling borrow.
pub fn (s &SessionCapabilities) available_commands() CommandCatalog {
	return CommandCatalog{ values: s.commands.clone() }
}

pub fn (s &SessionCapabilities) available_skills() SkillCatalog {
	return SkillCatalog{ values: s.skills.clone() }
}

pub fn (s &SessionCapabilities) has_slash_completions() bool {
	return s.commands.len > 0 || s.skills.len > 0
}

pub fn (s &SessionCapabilities) supported_modes(has_thread_store bool) []ContextType {
	mut modes := [ContextType.file, .symbol]
	if s.supports_embedded_context() {
		if has_thread_store { modes << .thread }
		modes << [ContextType.diagnostics, .fetch, .skill, .branch_diff]
	}
	return modes
}

pub fn (s &SessionCapabilities) completion_commands() []AvailableCommand {
	mut result := []AvailableCommand{}
	for command in s.commands {
		result << AvailableCommand{ name: command.name.clone(), documentation: command.description.clone(), format: s.description_format, requires_argument: command_input(&command) == .text, category: command.category.clone() }
	}
	return result
}

pub fn (s &SessionCapabilities) completion_skills() []AvailableSkill { return s.skills.clone() }

pub fn (mut s SessionCapabilities) set_prompt_capabilities(capabilities PromptCapabilities) {
	s.capabilities = capabilities
}

pub fn (mut s SessionCapabilities) set_available_commands(commands []Command) {
	s.commands = slash_commands(commands)
}

pub fn (mut s SessionCapabilities) set_available_skills(skills []AvailableSkill) {
	s.skills = skills
}

// Only ACP `command` entries may be invoked as /name. Unknown extension types
// remain in AcpThread's complete catalog and never appear as slash commands here.
// message_editor.rs adapted L270-L272
// Only ACP Command variants are exposed as /name. Unknown or other command types are excluded from this slash catalog; AcpThread retains the complete list.
// end message_editor.rs adapted
pub fn slash_commands(commands []Command) []Command {
	mut result := []Command{}
	// The input vector is consumed. Construct independent retained records while
	// borrowing its elements; this avoids conditional pop/move destructor paths.
	for command in commands {
		if command.kind == .command { result << command.clone() }
	}
	return result
}

pub fn command_input(command &Command) InputKind {
	return if command.kind == .command { command.input_kind } else { .none }
}

pub fn new_shared_capabilities(value SessionCapabilities) SharedSessionCapabilities {
	return SharedSessionCapabilities{ core: arc.new(CapabilityCore{ state: CapabilityStorage{ values: [value] } }) }
}

pub fn (s &SharedSessionCapabilities) clone() SharedSessionCapabilities {
	return SharedSessionCapabilities{ core: s.core.clone() }
}

pub fn (s &SharedSessionCapabilities) snapshot() SessionCapabilities {
	core := s.core.get()
	rlock core.state {
		return core.state.values[0].clone()
	}
}

pub fn (s &SharedSessionCapabilities) replace(value SessionCapabilities) {
	mut core := s.core.get()
	lock core.state {
		core.state.values.clear()
		core.state.values << value
	}
}

pub fn (s &SharedSessionCapabilities) strong_count() u64 { return s.core.strong_count() }

@[markused]
pub fn (mut s SharedSessionCapabilities) drop() { s.core.drop() }

@[markused]
fn (mut s CapabilityCore) drop() {
	lock s.state {
		s.state.values.clear()
	}
}

pub fn new_local_commands() SharedLocalCommands {
	return SharedLocalCommands{ core: arc.new(LocalCore{ state: LocalStorage{} }) }
}

pub fn (s &SharedLocalCommands) clone() SharedLocalCommands {
	return SharedLocalCommands{ core: s.core.clone() }
}

pub fn (s &SharedLocalCommands) snapshot() []LocalCommand {
	core := s.core.get()
	rlock core.state {
		return core.state.values.clone()
	}
}

pub fn (s &SharedLocalCommands) replace(commands []LocalCommand) {
	mut core := s.core.get()
	lock core.state {
		core.state.values = commands
	}
}

@[markused]
pub fn (mut s SharedLocalCommands) drop() { s.core.drop() }

@[markused]
fn (mut s LocalCore) drop() {
	lock s.state {
		s.state.values.clear()
	}
}

pub fn (d &MessageEditorCompletionDelegate) supports_images() bool {
	return d.session_capabilities.snapshot().supports_images()
}

pub fn (d &MessageEditorCompletionDelegate) supported_modes() []ContextType {
	return d.session_capabilities.snapshot().supported_modes(d.has_thread_store)
}

pub fn (d &MessageEditorCompletionDelegate) available_commands() []AvailableCommand {
	return d.session_capabilities.snapshot().completion_commands()
}

pub fn (d &MessageEditorCompletionDelegate) available_skills() []AvailableSkill {
	return d.session_capabilities.snapshot().completion_skills()
}

pub fn (d &MessageEditorCompletionDelegate) available_local_commands() []LocalCommand {
	return d.local_commands.snapshot()
}

// message_editor.rs adapted L257-L260
// Confirming a local slash command emits LocalCommandInvoked with its owned command. ThreadView handles scrolling, exporting, feedback and the corresponding action in handle_message_editor_event.
// end message_editor.rs adapted
pub fn (d &MessageEditorCompletionDelegate) run_local_command(command LocalCommand) {
	if mut editor := d.message_editor.upgrade() {
		d.host.emit(&editor, Event{ kind: .local_command_invoked, local_command: command })
		editor.drop()
	}
}

// message_editor.rs adapted L209-L211
// A completion callback can run synchronously inside a MessageEditor update, including a paste. Upgrade and retain the entity, then defer its event so updating it is not reentrant.
// end message_editor.rs adapted
// message_editor.rs adapted L253-L255
// SlashAutocompleteOpened tells ThreadView to trigger NativeAgent.ensure_skills_scan_started for the global skills scan.
// end message_editor.rs adapted
pub fn (d &MessageEditorCompletionDelegate) slash_autocomplete_invoked() {
	// A paste can invoke this callback synchronously inside an editor update.
	// Defer the event, retaining the upgraded entity, to avoid reentrant updates.
	if mut editor := d.message_editor.upgrade() {
		d.host.effect(NativeRequest{ op: .defer_emit, handles: [editor.clone()], event: Event{ kind: .slash_autocomplete_opened } })
		editor.drop()
	}
}

pub fn (d &MessageEditorCompletionDelegate) confirm_command() {
	if mut editor := d.message_editor.upgrade() {
		d.host.effect(NativeRequest{ op: .send_message, handles: [editor.clone()] })
		editor.drop()
	}
}

pub fn (c &CommandCatalog) len() int { return c.values.len }

pub fn (c &SkillCatalog) len() int { return c.values.len }
