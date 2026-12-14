// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// Operations implemented by the unported application, settings, persistence,
// clipboard, and project modules. Pending operations retain their inputs and
// resume through the completion functions in this module.
pub enum PanelUiOperation {
	dispatch_action
	propagate_action
	stop_propagation
	toggle_menu
	panel_zoom_in
	panel_zoom_out
	update_settings
	adjust_agent_fonts
	reset_agent_fonts
	refresh_windows
	wait_native_connection
	refresh_project_skills
	serialize_shared_thread
	parse_shared_thread
	save_imported_thread
	write_clipboard
	defer_toast
	show_toast
	load_json_language
	create_buffer
	initialize_json_buffer
	open_json_editor
	resolve_external_paths
	add_terminal_paths
	remove_pane_item
	terminal_workspace_actions
	telemetry
	set_dismissed
	defer_initial_terminal
	open_rules
	render_external
}

pub struct PanelUiEffect implements IClone {
pub mut:
	kind       PanelUiOperation
	task_id    u64
	workspace  string
	window     string
	session_id string
	value      string
	paths      []string
	bytes      []u8
	payload    map[string]string
}

pub struct UiThemeSnapshot implements IClone {
pub mut:
	agent_ui_font_size             f64 = 14.0
	agent_buffer_font_size         f64 = 14.0
	default_agent_ui_font_size     f64 = 14.0
	default_agent_buffer_font_size f64 = 14.0
	agent_ui_font_family           string
	agent_ui_font_override         ?f64
	agent_buffer_font_override     ?f64
	opaque_window                  bool   = true
	tab_bar_background             string = 'tab_bar_background'
	panel_background               string = 'panel_background'
	editor_background              string = 'editor_background'
	toolbar_background             string = 'toolbar_background'
	border                         string = 'border'
	border_variant                 string = 'border_variant'
	drop_target_background         string = 'drop_target_background'
	tab_container_height           f64    = 32.0
	base04_rems                    f64    = 0.25
	base06_rems                    f64    = 0.375
	base08_rems                    f64    = 0.5
}

pub enum UiPlan {
	zed_free
	zed_pro
	other
}

pub struct UiProviderSnapshot implements IClone {
pub mut:
	id            string
	authenticated bool
}

pub struct UiAgentSnapshot implements IClone {
pub mut:
	id                    string
	display_name          ?string
	icon_path             ?string
	registry_display_name ?string
	registry_icon_path    ?string
}

pub struct UiClipboardItem implements IClone {
pub mut:
	text ?string
}

pub struct UiNativeConnectionEntry implements IClone {
pub mut:
	key string
}

pub struct UiToast implements IClone {
pub mut:
	workspace      string
	message        string
	id             string = 'clipboard_toast'
	autohide       bool   = true
	icon           string
	dismiss_button bool
}

pub enum UiFontSettingKind {
	adjust
	reset
}

pub struct UiFontSettingsRequest implements IClone {
pub mut:
	kind  UiFontSettingKind
	delta f64
}

pub struct UiClipboardExport implements IClone {
pub mut:
	workspace  string
	session_id string
	window     string
}

pub enum UiClipboardImportPhase {
	parsing
	saving
}

pub struct UiClipboardImport implements IClone {
pub mut:
	phase      UiClipboardImportPhase
	workspace  string
	window     string
	session_id string
	title      string
	db_thread  []u8
}

pub enum UiJsonBufferPhase {
	language
	buffer
}

pub struct UiJsonBufferRequest implements IClone {
pub mut:
	phase      UiJsonBufferPhase
	workspace  string
	project_id string
	window     string
	title      string
	text       string
	language   ?string
}

pub struct UiDropRequest {
pub mut:
	conversation &conversation.ConversationView = &conversation.ConversationView{}
	window       string
	paths        []string
}

pub struct UiResolvedDropPath implements IClone {
pub mut:
	project_path   ?string
	added_worktree ?string
	failure        ?string
}

pub struct UiDraggedTab {
pub mut:
	pane_id      string
	item_id      string
	item_index   int
	terminal     ?&TerminalView
	project_path ?string
}

pub struct SourcePanelInitialization {
pub mut:
	agent           Agent
	initial_content ?conversation.AgentInitialContent
}

pub struct UiInitialTerminalRequest implements IClone {
pub mut:
	terminal_id string
	window      string
}

pub struct PanelUiState {
pub mut:
	options_menu_open         bool
	new_thread_menu_open      bool
	pending_imports           map[u64]UiClipboardImport
	pending_initial_terminals map[u64]UiInitialTerminalRequest
}

pub struct PanelUiContext {
pub mut:
	effects                          []PanelUiEffect
	theme                            UiThemeSnapshot
	persisted_agent_ui_font_size     ?f64
	persisted_agent_buffer_font_size ?f64
	clipboard                        ?UiClipboardItem
	native_connection_entry          ?UiNativeConnectionEntry
	skill_refresh_requests           map[u64]string
	json_buffer_requests             map[u64]UiJsonBufferRequest
	font_settings_requests           map[u64]UiFontSettingsRequest
	clipboard_exports                map[u64]UiClipboardExport
	drop_requests                    map[u64]UiDropRequest
	live_workspaces                  map[string]bool
	pending_toasts                   map[u64]UiToast
	toasts                           []UiToast
	visible_providers                []UiProviderSnapshot
	external_agents                  []UiAgentSnapshot
	default_model_provider           ?string
	zed_cloud_provider_id            string = 'zed.dev'
	plan                             ?UiPlan
	trial_started_at                 ?i64
	subscription_period_start        ?i64
	now                              i64
	thread_history_empty             bool = true
	trial_end_dismissed              bool
	onboarding_persisted_dismissed   bool
	onboarding_view_id               string = 'new_user_onboarding'
	global_agents_md_loaded          bool
	platform_os                      string
	project_paths_for_entry          map[string]string
	dragged_tabs                     map[string]UiDraggedTab
	dragged_selections               map[string][]string
	external_path_drops              map[string][]string
	callback_conversations           map[string]&conversation.ConversationView
	callback_threads                 map[string]&conversation.ThreadView
	callback_conversation_owners     map[string]string
	callback_thread_owners           map[string]string
	account_status                   map[string]AccountStatusSnapshot
	account_labels                   map[string]AgentAccountLabels
	account_label_owners             map[string]string
}

pub fn (mut cx PanelContext) ui_effect(effect PanelUiEffect) {
	cx.ui.effects << effect
}

pub fn (cx &PanelContext) ui_workspace_live(workspace string) bool {
	if alive := cx.ui.live_workspaces[workspace] { return alive }
	if current := cx.workspaces[workspace] { return current.available }
	return false
}

fn ui_action(kind string, payload map[string]string) conversation.UiAction {
	return conversation.UiAction{ kind: kind, payload: payload }
}

fn ui_button(id string, label string, icon string, action conversation.UiAction) conversation.UiElement {
	return conversation.UiElement{
		kind:    'icon_button'
		id:      id
		text:    label
		style:   {
			'icon':      icon
			'icon_size': 'small'
		}
		actions: [action]
	}
}

fn ui_menu_entry(label string, action conversation.UiAction) conversation.UiElement {
	return conversation.UiElement{ kind: 'menu_entry', text: label, actions: [action] }
}

fn ui_menu_separator() conversation.UiElement {
	return conversation.UiElement{ kind: 'separator' }
}

fn ui_menu_header(text string) conversation.UiElement {
	return conversation.UiElement{ kind: 'header', text: text }
}

fn ui_weak_conversation(panel &AgentPanel, entity_id string) ?&conversation.ConversationView {
	if current := panel.active_conversation_view() {
		if current.entity_id == entity_id { return current }
	}
	if draft := panel.draft_thread {
		if draft.entity_id == entity_id { return draft }
	}
	for _, retained in panel.retained_threads {
		if retained.entity_id == entity_id { return retained }
	}
	return none
}
