// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

// Unwrap options through immutable receiver borrows. Under -ownership, an owned
// option field moves on destructuring even when its payload is a scalar handle.
pub fn (w &World) active_id() ?u64 { return w.active_workspace }

pub fn (w &ThreadEntryWorkspace) open_id() ?u64 { return w.open }

pub fn (m &ThreadMetadata) session_snapshot() ?string {
	if x := m.session_id { return x.clone() }
	return none
}

pub fn (a &ActiveEntry) session_snapshot() ?string {
	if x := a.session_id { return x.clone() }
	return none
}

pub fn (m &ThreadMetadata) title_snapshot() ?string {
	if x := m.title { return x.clone() }
	return none
}

pub fn (c &ConversationSnapshot) title_snapshot() ?string {
	if x := c.title { return x.clone() }
	return none
}

pub fn (m &ThreadMetadata) interacted_snapshot() ?i64 { return m.interacted_at }

pub fn (e &ThreadEntry) draft_kind() ?DraftKind { return e.draft }

pub fn (p &PanelSnapshot) active_thread_snapshot() ?u64 { return p.active_thread_id }

pub fn (p &PanelSnapshot) active_terminal_snapshot() ?u64 { return p.active_terminal_id }

pub fn (p &PanelSnapshot) active_conversation_snapshot() ?u64 { return p.active_conversation_id }

pub fn (p &PanelSnapshot) active_session_snapshot() ?string {
	if x := p.active_session_id { return x.clone() }
	return none
}

pub fn (w &WorkspaceSnapshot) active_repository_id() ?u64 { return w.active_repository }

pub fn (g &GroupSnapshot) last_active_id() ?u64 { return g.last_active }

pub fn (r &RepositorySnapshot) branch_snapshot() ?string {
	if x := r.branch { return x.clone() }
	return none
}

pub fn (r &RepositorySnapshot) main_path_snapshot() ?string {
	if x := r.main_worktree_abs_path { return x.clone() }
	return none
}

pub fn (b &DefaultBranchCache) branch_snapshot() ?string {
	if x := b.branch { return x.clone() }
	return none
}

pub fn (w &LinkedWorktree) branch_snapshot() ?string {
	if x := w.branch_name { return x.clone() }
	return none
}

pub fn (w &WorktreeInfo) worktree_name_snapshot() ?string {
	if x := w.worktree_name { return x.clone() }
	return none
}

pub fn (p &PaneItem) worktree_id_snapshot() ?u64 { return p.worktree_id }

pub fn (d &DraftSnapshot) label_snapshot() ?string {
	if x := d.label { return x.clone() }
	return none
}

pub fn (d &DraftSnapshot) workspace_id() ?u64 { return d.workspace }

pub fn (r &NativeReply) text_snapshot() ?string {
	if x := r.text { return x.clone() }
	return none
}

pub fn (r &NativeReply) panel_snapshot() ?PanelSnapshot {
	if x := r.panel { return x.clone() }
	return none
}

pub fn (r &NativeReply) workspace_snapshot() ?WorkspaceSnapshot {
	if x := r.workspace { return x.clone() }
	return none
}

pub fn (r &NativeReply) database_snapshot() ?DatabaseThread {
	if x := r.database_thread { return x.clone() }
	return none
}

pub fn (r &NativeReply) optional_thread_id() ?u64 { return r.thread_id }

pub fn (r &NativeReply) selected_index_snapshot() ?int { return r.selected_index }

pub fn (t &Continuation) optional_thread_id() ?u64 { return t.thread_id }

pub fn (t &Continuation) deferred_reply_snapshot() ?NativeReply {
	if x := t.deferred_reply { return x.clone() }
	return none
}

pub fn (t &Continuation) neighbor_snapshot() ?ActivatableEntry {
	if x := t.neighbor { return x.clone() }
	return none
}

pub fn (t &Continuation) archive_view_id() ?u64 { return t.archive_view }

pub fn (t &ThreadSwitcherState) original_active_snapshot() ?ActiveEntry {
	if x := t.original_active_entry { return x.clone() }
	return none
}

pub fn (t &ThreadSwitcherState) original_metadata_snapshot() ?ThreadMetadata {
	if x := t.original_metadata { return x.clone() }
	return none
}

pub fn (t &ThreadSwitcherState) original_workspace_id() ?u64 { return t.original_workspace }

pub fn (a &ActionBinding) active_id() ?u64 { return a.active_workspace }

pub fn (a &ActionBinding) session_snapshot() ?string {
	if x := a.session_id { return x.clone() }
	return none
}

pub fn (w &World) workspace_snapshot(id u64) ?WorkspaceSnapshot {
	if x := w.workspaces[id] { return x.clone() }
	return none
}

pub fn (s &SidebarState) active_snapshot() ?ActiveEntry {
	if x := s.active_entry { return x.clone() }
	return none
}

pub fn (s &SidebarState) status_snapshot(session string) ?LiveStatus {
	if x := s.live_thread_statuses[session] { return x }
	return none
}

pub fn (k &ProjectGroupKey) remote_snapshot() ?RemoteConnection {
	if x := k.host { return x.clone() }
	return none
}

pub fn (w &WorkspaceSnapshot) remote_snapshot() ?RemoteConnection {
	if x := w.remote_connection { return x.clone() }
	return none
}

pub fn (e &ThreadEntry) svg_snapshot() ?string {
	if x := e.icon_from_external_svg { return x.clone() }
	return none
}

pub fn (i &ActiveThreadInfo) svg_snapshot() ?string {
	if x := i.icon_from_external_svg { return x.clone() }
	return none
}

pub fn (c &ConversationSnapshot) svg_snapshot() ?string {
	if x := c.icon_from_external_svg { return x.clone() }
	return none
}

pub fn (s &Sidebar) binding_snapshot(id u64) ?ActionBinding {
	if x := s.bindings[id] { return x.clone() }
	return none
}

pub fn (s &Sidebar) subscription_snapshot(id u64) ?Subscription {
	if x := s.subscriptions[id] { return x }
	return none
}

fn clone_string(value ?&string) ?string {
	if x := value { return x.clone() }
	return none
}

fn clone_group(value ?&ProjectGroupKey) ?ProjectGroupKey {
	if x := value { return x.clone() }
	return none
}

fn copy_id(value ?&u64) ?u64 {
	if x := value { return *x }
	return none
}

pub fn (r &RootPlan) remote_snapshot() ?RemoteConnection {
	if x := r.remote_connection { return x.clone() }
	return none
}
