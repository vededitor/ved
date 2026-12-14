// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation
import rand
import encoding.utf8

pub const terminal_agent_telemetry_id = 'terminal'
pub const terminal_init_command_startup_timeout_ms = i64(5000)
pub const known_terminal_agent_commands = ['agent', 'agy', 'aider', 'amp', 'claude', 'codex', 'copilot',
	'crush', 'devin', 'droid', 'gemini', 'goose', 'grok', 'openhands', 'opencode', 'pi', 'qwen']

pub type TerminalId = string

// Rust TerminalId::new, agent_panel.rs:225.
pub fn new_terminal_id() TerminalId {
	return TerminalId(rand.uuid_v4())
}

// Rust TerminalId::to_key_string, agent_panel.rs:229.
pub fn (id TerminalId) to_key_string() string {
	return string(id).clone()
}

// Rust TerminalId::from_key_string, agent_panel.rs:233. UUID's parser accepts
// compact, hyphenated, braced, and urn:uuid forms, and normalizes their spelling.
pub fn terminal_id_from_key_string(value string) !TerminalId {
	mut text := value.clone()
	match value.len {
		32, 36 {}
		38 {
			if !value.starts_with('{') || !value.ends_with('}') {
				return error('invalid UUID wrapper')
			}
			text = value[1..37].clone()
		}
		45 {
			if !value.starts_with('urn:uuid:') { return error('invalid UUID URN prefix') }
			text = value[9..].clone()
		}
		else { return error('invalid UUID length') }
	}
	if text.len == 36 {
		for index in [8, 13, 18, 23] {
			if text[index] != `-` { return error('invalid UUID separator') }
		}
	} else if text.len != 32 {
		return error('invalid UUID length')
	}
	mut digits := []u8{cap: 32}
	for index, character in text.bytes() {
		if text.len == 36 && index in [8, 13, 18, 23] { continue }
		if !((character >= `0` && character <= `9`) || (character >= `a` && character <= `f`)
			|| (character >= `A` && character <= `F`)) {
			return error('invalid UUID digit')
		}
		digits << character
	}
	compact := digits.bytestr().to_lower()
	return TerminalId('${compact[..8]}-${compact[8..12]}-${compact[12..16]}-${compact[16..20]}-${compact[20..]}')
}

// Rust fmt::Display, agent_panel.rs:239.
pub fn (id TerminalId) str() string { return string(id).clone() }

// Rust is_known_terminal_agent_command, agent_panel.rs:196.
pub fn is_known_terminal_agent_command(command string) bool {
	return command in known_terminal_agent_commands
}

pub struct TerminalProgramReport implements IClone {
pub mut:
	observed ?string
	report   ?string
}

// Rust terminal_program_to_report, agent_panel.rs:200. The returned observation
// replaces the caller's Option even for unrecognized/absent programs.
pub fn terminal_program_to_report(previous ?string, current ?string) TerminalProgramReport {
	mut result := TerminalProgramReport{}
	if program := current {
		if is_known_terminal_agent_command(program) {
			result.observed = program.clone()
			if prior := previous {
				if prior != program { result.report = program.clone() }
			} else {
				result.report = program.clone()
			}
		}
	}
	return result
}

// Typed snapshots at the terminal and terminal_view module boundary. The host
// refreshes these fields before delivering the associated subscription event.
@[heap]
pub struct TerminalSnapshot {
pub mut:
	id                              string
	available                       bool = true
	breadcrumb_text                 string
	title                           string = 'Terminal'
	working_directory               ?string
	foreground_process_command_name ?string
	is_pty                          bool = true
	init_command_eligible           bool = true
	startup_complete                bool
	written_init_commands           [][]u8
}

@[heap]
pub struct TerminalView {
pub mut:
	id                     string
	focus_handle           string
	terminal               &TerminalSnapshot = &TerminalSnapshot{}
	custom_title           ?string
	show_workspace_actions bool = true
	workspace              string
	workspace_id           ?i64
	project_id             string
}

@[heap]
pub struct TerminalTitleEditor implements IClone {
pub mut:
	id              string
	focus_handle    string
	text            string
	selection_start int
	selection_end   int
}

pub struct TerminalSearchBar implements IClone {
pub mut:
	id                      string
	focus_handle            string
	visible                 bool
	active_terminal_view_id string
	deployed                bool
	query                   string
}

@[heap]
pub struct AgentTerminal {
pub mut:
	view                       &TerminalView = &TerminalView{}
	title_editor               ?&TerminalTitleEditor
	title_editor_initial_title ?string
	title_editor_subscription  ?u64
	last_known_title           string
	last_known_terminal_title  string
	last_observed_program      ?string
	working_directory          ?string
	created_at                 i64
	has_notification           bool
	search_bar                 ?TerminalSearchBar
	notification_windows       []string
	notification_subscriptions []u64
	subscriptions              []u64
	source                     AgentThreadSource
}

pub struct AgentPanelTerminalInfo implements IClone {
pub mut:
	id                string
	title             string
	created_at        i64
	has_notification  bool
	custom_title      ?string
	working_directory ?string
}

// External terminal_thread_metadata_store record. Paths and remote connection
// retain the host's serialized representations rather than discarding them.
pub struct TerminalThreadMetadata implements IClone {
pub mut:
	terminal_id         string
	title               string
	custom_title        ?string
	created_at          i64
	worktree_paths      []string
	main_worktree_paths []string
	remote_connection   ?string
	working_directory   ?string
}

pub struct TerminalSpawnRequest implements IClone {
pub mut:
	task_id           u64
	terminal_id       string
	working_directory ?string
	custom_title      ?string
	initial_title     ?string
	created_at        ?i64
	select_terminal   bool
	focus             bool
	source            AgentThreadSource
	init_command      ?string
	workspace         string
	workspace_id      ?i64
	project_id        string
}

pub struct TerminalShellRequest implements IClone {
pub mut:
	task_id           u64
	working_directory ?string
	project_id        string
}

pub struct TerminalInitCommandWait implements IClone {
pub mut:
	task_id            u64
	terminal_entity_id string
	command            string
	deadline_ms        i64
}

pub enum TerminalWriteKind {
	direct
	startup_handshake
	after_startup
}

pub struct TerminalWriteRequest implements IClone {
pub mut:
	task_id            u64
	terminal_entity_id string
	kind               TerminalWriteKind
	input              []u8
	timeout_ms         i64
}

pub enum TerminalMetadataRequestKind {
	save
	delete
}

pub struct TerminalMetadataRequest implements IClone {
pub mut:
	kind        TerminalMetadataRequestKind
	terminal_id string
	metadata    ?TerminalThreadMetadata
}

pub struct DeferredTerminalTitle implements IClone {
pub mut:
	task_id      u64
	terminal_id  string
	view_id      string
	view         &TerminalView = &TerminalView{}
	custom_title ?string
}

pub struct TerminalPopupRequest implements IClone {
pub mut:
	task_id                 u64
	terminal_id             string
	display_id              string
	title                   string
	project_name            ?string
	icon                    string = 'terminal'
	caption                 ?string
	source_window_id        string
	observe_multi_workspace bool
}

pub struct TerminalPopup implements IClone {
pub mut:
	id                      string
	terminal_id             string
	display_id              string
	available               bool = true
	observe_multi_workspace bool
}

pub struct TerminalPopupCompletion implements IClone {
pub mut:
	window_id        string
	error_message    ?string
	entity_available bool = true
}

pub struct DeferredTerminalActivation implements IClone {
pub mut:
	task_id     u64
	terminal_id string
	workspace   string
	window_id   string
}

pub struct PanelTerminalState {
pub mut:
	pending_spawns map[u64]TerminalSpawnRequest
}

// Host boundary for services outside agent_panel.rs. Requests carry all
// arguments; completion methods below implement the Rust continuation bodies.
pub struct TerminalContext {
pub mut:
	now_ms                      i64
	now                         i64
	terminal_init_command       ?string
	workspace_default_directory ?string
	metadata_store_available    bool
	panel_alive                 bool = true
	shell_requests              []TerminalShellRequest
	write_requests              []TerminalWriteRequest
	metadata_requests           []TerminalMetadataRequest
	popup_requests              []TerminalPopupRequest
	pending_popups              map[u64]TerminalPopupRequest
	popups                      map[string]TerminalPopup
	pending_init_commands       map[u64]TerminalInitCommandWait
	deferred_titles             map[u64]DeferredTerminalTitle
	deferred_activations        map[u64]DeferredTerminalActivation
	terminal_entities           map[string]&TerminalSnapshot
	terminal_views              map[string]&TerminalView
}

pub enum TerminalItemEvent {
	update_tab
	update_breadcrumbs
	close_item
	edit
}

pub enum TerminalEvent {
	title_changed
	wakeup
	breadcrumbs_changed
	bell
	close_terminal
	blink_changed
	output_replaced
	selections_changed
	new_navigation_target
	open
}

pub enum TerminalTitleEditorEvent {
	buffer_edited
	blurred
	other
}

pub enum TerminalNotificationEvent {
	accepted
	dismissed
}

pub enum TerminalVisibilityEvent {
	window_activation
	multi_workspace
	active_view_changed
	active_view_focused
	other
}

// These small terminal_thread_metadata_store adapters preserve its title
// normalization, including Unicode prefix characters and whitespace.
pub fn terminal_title_prefix(title string) ?string {
	mut prefix_bytes := 0
	mut saw_prefix_character := false
	characters := title.runes()
	for index, character in characters {
		if utf8.is_letter(character) || utf8.is_number(character) { return none }
		if utf8.is_space(character) {
			if !saw_prefix_character { return none }
			prefix_bytes += character.str().len
			for following in characters[index + 1..] {
				if !utf8.is_space(following) { break }
				prefix_bytes += following.str().len
			}
			return title[..prefix_bytes].clone()
		}
		saw_prefix_character = true
		prefix_bytes += character.str().len
	}
	return none
}

pub fn terminal_title_without_prefix(title string) string {
	if prefix := terminal_title_prefix(title) { return title[prefix.len..].clone() }
	return title.clone()
}

pub fn compose_terminal_thread_title(terminal_title string, custom_title ?string) string {
	if custom := custom_title {
		if custom.trim_space() != '' {
			if prefix := terminal_title_prefix(terminal_title) { return prefix + custom }
			return custom.clone()
		}
	}
	return terminal_title.clone()
}

pub fn normalize_terminal_custom_title(terminal_title string, edited_title string) ?string {
	if edited_title.trim_space() == '' || edited_title == terminal_title_without_prefix(terminal_title) {
		return none
	}
	return edited_title.clone()
}

pub fn (metadata &TerminalThreadMetadata) display_title() string {
	return compose_terminal_thread_title(metadata.title, metadata.custom_title)
}

pub fn (metadata &TerminalThreadMetadata) editable_title() string {
	if custom := metadata.custom_title { return custom.clone() }
	return terminal_title_without_prefix(metadata.title)
}

// Rust AgentTerminal::terminal_title_for_view, agent_panel.rs:1082.
pub fn terminal_title_for_view(view &TerminalView) string {
	if view.terminal.breadcrumb_text != '' { return view.terminal.breadcrumb_text.clone() }
	if view.terminal.title == 'Terminal' { return '' }
	return view.terminal.title.clone()
}

pub fn (terminal &AgentTerminal) current_terminal_title(cx &PanelContext) string {
	return terminal_title_for_view(terminal.view)
}

pub fn (terminal &AgentTerminal) terminal_title(cx &PanelContext) string {
	title := terminal.current_terminal_title(cx)
	if title == '' && terminal.last_known_terminal_title != '' {
		return terminal.last_known_terminal_title.clone()
	}
	return title
}

pub fn (terminal &AgentTerminal) title(cx &PanelContext) string {
	return compose_terminal_thread_title(terminal.terminal_title(cx), terminal.custom_title(cx))
}

pub fn (terminal &AgentTerminal) editable_title(cx &PanelContext) string {
	if custom := terminal.custom_title(cx) { return custom.clone() }
	return terminal_title_without_prefix(terminal.terminal_title(cx))
}

pub fn (mut terminal AgentTerminal) refresh_title(mut cx PanelContext) bool {
	current := terminal.current_terminal_title(cx)
	if current != '' { terminal.last_known_terminal_title = current.clone() }
	title := terminal.title(cx)
	changed := terminal.last_known_title != title
	if changed { terminal.last_known_title = title.clone() }
	return changed
}

pub fn (mut terminal AgentTerminal) refresh_metadata(mut cx PanelContext) bool {
	title_changed := terminal.refresh_title(mut cx)
	mut directory_changed := false
	if current := terminal.view.terminal.working_directory {
		if previous := terminal.working_directory {
			directory_changed = current != previous
		} else {
			directory_changed = true
		}
		if directory_changed { terminal.working_directory = current.clone() }
	}
	return title_changed || directory_changed
}

pub fn (terminal &AgentTerminal) custom_title(cx &PanelContext) ?string {
	if title := terminal.view.custom_title { return title.clone() }
	return none
}

pub fn (mut terminal AgentTerminal) report_started_terminal_program(terminal_id string, source AgentThreadSource, mut cx PanelContext) {
	result := terminal_program_to_report(terminal.last_observed_program, terminal.view.terminal.foreground_process_command_name)
	terminal.last_observed_program = result.observed
	if program := result.report {
		cx.effect(conversation.HostEffect{
			kind:    'telemetry'
			payload: {
				'event':           'Agent Terminal Program Started'
				'agent':           terminal_agent_telemetry_id
				'terminal_id':     terminal_id
				'program':         program
				'source':          source.as_str()
				'side':            cx.conv.ui.settings.sidebar_side.clone()
				'thread_location': 'current_worktree'
			}
		})
	}
}
