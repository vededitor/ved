// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.acp.acpthread
import modules.agent.conversation

// Snapshots of the external thread metadata and native thread stores. Hosts
// refresh these before invoking the explicit subscription continuations below.
pub struct ThreadMetadata implements IClone {
pub mut:
	thread_id            string
	session_id           ?string
	agent_id             string
	title                ?string
	title_override       ?string
	folder_paths         []string
	worktree_paths       []string
	worktree_paths_debug ?string
	main_worktree_paths  []string
	delta_clones         map[string]PanelDeltaClone
	archived             bool
	updated_at           i64
	created_at           ?i64
	interacted_at        ?i64
}

pub struct PanelDeltaClone implements IClone {
pub mut:
	path               string
	is_linked_worktree bool
	checkout_path      ?string
}

pub fn (metadata &ThreadMetadata) display_title() string {
	if title := metadata.title_override { return title.clone() }
	if title := metadata.title { return title.clone() }
	return conversation.default_thread_title
}

pub fn (metadata &ThreadMetadata) is_draft() bool { return metadata.session_id == none }

pub fn (metadata &ThreadMetadata) title() ?string {
	if title := metadata.title_override { return title.clone() }
	if title := metadata.title { return title.clone() }
	return none
}

pub struct NativeThreadEntry implements IClone {
pub mut:
	session_id string
	title      string
}

pub struct NativeTitleSnapshot implements IClone {
pub mut:
	generating              bool
	error                   ?string
	has_summarization_model bool
	regeneration_accepts    bool = true
}

pub struct NativeDefaultsSnapshot implements IClone {
pub mut:
	profile    string
	model      ?conversation.ProfileModel
	downgraded bool
}

pub enum ThreadObservationKind {
	conversation
	root_thread
	editor
	focus
	thread_interaction
}

pub struct ThreadObservation implements IClone {
pub mut:
	id           u64
	kind         ThreadObservationKind
	view_id      string
	session_id   string
	thread_id    string
	focus_handle string
}

pub struct SummaryOpenRequest implements IClone {
pub mut:
	task_id         u64
	initial_content conversation.AgentInitialContent
}

pub struct ThreadTitleRequest implements IClone {
pub mut:
	task_id    u64
	thread_id  string
	session_id string
}

pub struct ThreadSearchRequest implements IClone {
pub mut:
	task_id       u64
	terminal_id   string
	view_id       string
	search_bar_id string
	window_id     string
}

// The outer option means “not in memory”; its inner option distinguishes an
// empty in-memory editor from one containing text.
pub struct EditorTextSnapshot implements IClone {
pub mut:
	text ?string
}

pub struct AgentThread {
pub mut:
	conversation_view &conversation.ConversationView = &conversation.ConversationView{}
}

pub struct VisibleSurface {
pub mut:
	kind         BaseViewKind
	conversation &conversation.ConversationView = &conversation.ConversationView{}
	terminal     ?&TerminalView
}

pub struct PanelThreadState {
pub mut:
	draft_observation           ?ThreadObservation
	active_draft_observation    ?ThreadObservation
	retained_observations       map[string]ThreadObservation
	conversation_observations   map[string]ThreadObservation
	base_observation            ?ThreadObservation
	thread_view_subscription    ?ThreadObservation
	active_focus_subscription   ?ThreadObservation
	pending_model_overrides     map[string]string
	persist_selected_agent_task u64
	pending_summary_opens       map[u64]SummaryOpenRequest
	cancelled_observation_ids   []u64
}

pub struct PanelThreadContext {
pub mut:
	metadata_store_available bool = true
	metadata                 map[string]ThreadMetadata
	draft_prompts            map[string][]acpthread.AcpContentBlock
	installed_agents         map[string]bool
	native_entries           map[string]NativeThreadEntry
	native_titles            map[string]NativeTitleSnapshot
	native_defaults          map[string]NativeDefaultsSnapshot
	title_requests           map[u64]ThreadTitleRequest
	search_requests          map[u64]ThreadSearchRequest
	sibling_hosts            map[string]string
	workspace_panel_ids      map[string]string
	visible_dock_panel_ids   map[string][]string
	panel_alive              bool = true
}
