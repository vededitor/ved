// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

import sync.arc

// Only operations owned by other crates/native GPUI cross this typed boundary.
// The default adapter fails explicitly. No GUI, disk, database or network operation
// is reported successful by this module before a host reply has arrived.
pub enum NativeOperation {
	load_panel
	load_agent_thread
	restore_terminal
	focus_panel
	reveal_panel
	rename_thread
	rename_terminal
	cancel_thread
	open_thread_as_markdown
	activate_new_thread
	new_terminal
	close_terminal
	close_terminal_without_draft
	remove_thread
	remove_thread_without_draft
	activate_draft
	activate_terminal
	clear_base_view
	find_or_create_workspace
	connect_remote
	dismiss_connection_modal
	add_panel
	activate_workspace
	retain_active_workspace
	activate_window
	target_sidebar_activation
	remove_workspaces
	close_items
	remove_project_group
	open_project_new_window
	worktree_scans_complete
	repository_barrier
	default_branch
	load_database_thread
	regenerate_panel_title
	stream_thread_title
	save_database_thread
	open_markdown
	get_archived_worktrees
	restore_worktree
	cleanup_archived_record
	persist_worktree_state
	remove_root
	rollback_persist
	channels_with_threads
	create_archive_view
	create_thread_switcher
	create_buffer
	open_readonly_editor
	create_worktree
	hide_modal
	open_worktree_picker
	import_modal
	import_channels
	new_recent_projects_popover
	window_controls
	sidebar_side_menu
	serialize_multi_workspace
	set_title_override
	set_generated_title
	update_interacted_at
	change_thread_paths
	change_terminal_paths
	delete_thread
	delete_threads
	delete_terminal
	archive_thread
	unarchive_thread
	cleanup_completed_archive
	update_restored_paths
	dismiss_acp_onboarding
	dismiss_channel_onboarding
	move_project_up
	move_project_down
	set_overlay
	dismiss_menu
	close_sidebar
	dispatch_open
	dispatch_clone
	set_buffer_text
	switcher_select_next
	switcher_select_previous
}

pub struct NativeCall implements IClone {
pub:
	operation                NativeOperation
	workspace                u64
	project                  u64
	panel                    u64
	window                   u64
	thread_id                u64
	terminal_id              u64
	repository               u64
	entity                   u64
	ids                      []u64
	paths                    []string
	key                      ProjectGroupKey
	remote                   ?RemoteConnection
	metadata                 ThreadMetadata
	terminal                 TerminalThreadMetadata
	text                     string
	title                    ?string
	focus                    bool
	retain                   bool
	open_mode                OpenMode
	removal_intent           string
	source                   string
	branch_target            string
	root                     RootPlan
	archived                 ArchivedWorktree
	persist_id               i64
	model                    ?u64
	temperature              ?f64
	database_thread          ?DatabaseThread
	with_workspace           bool
	switcher_entries         []SwitcherEntry
	select_last              bool
	value_for_default_branch bool
}

pub struct DatabaseThread implements IClone {
pub mut:
	title         string
	messages      []string
	markdown      string
	native_record u64
}

pub struct NativeReply implements IClone {
pub:
	ok                 bool
	cancelled          bool
	error_message      string
	bool_value         bool
	id                 u64
	persist_id         i64
	text               ?string
	strings            []string
	workspace          ?WorkspaceSnapshot
	panel              ?PanelSnapshot
	thread_id          ?u64
	selected_index     ?int
	database_thread    ?DatabaseThread
	archived_worktrees []ArchivedWorktree
	regeneration       RegenerationResult = .not_open
}

pub struct OptionalString implements IClone {
pub:
	value ?string
}

pub struct OptionalPositions implements IClone {
pub:
	value ?[]int
}

pub struct OptionalTitleIcon implements IClone {
pub:
	value ?TitleIcon
}

pub struct TitleIcon implements IClone {
pub:
	icon                string
	title               string
	highlight_positions []int
}

pub struct NativeAdapters implements IClone {
pub:
	// Executes resource lifetime changes synchronously, including scope-exit
	// cleanup. The matching effects are observations, not a second command.
	lifecycle fn (Effect) = ignore_lifecycle
	empty_draft_placeholder fn (?u64, string) !string                             = missing_draft_placeholder
	call                    fn (NativeCall) !NativeReply                          = missing_call
	terminal_title_prefix   fn (string) !OptionalString                           = missing_prefix
	first_grapheme          fn (string) !OptionalString                           = missing_grapheme
	fuzzy_match_positions   fn (string, string) !OptionalPositions                = missing_fuzzy
	group_display_name      fn (ProjectGroupKey, []string) !string                = missing_group_label
	worktree_info           fn (WorktreePaths, map[string]string) ![]WorktreeInfo = missing_worktree_info
	timestamp               fn (i64) !string                              = missing_timestamp
	compact_path            fn (string) !string                           = missing_compact_path
	parse_remote_branch     fn (string) !OptionalString                   = missing_remote_branch
	worktree_create_targets fn (bool, ?string, ?string) ![]WorktreeTarget = missing_worktree_targets
}

pub struct WorktreeTarget implements IClone {
pub:
	label         string
	branch_target string
}

fn missing_draft_placeholder(_ ?u64, _ string) !string {
	return error('draft_prompt_store::empty_draft_placeholder_label adapter unavailable')
}

fn missing_call(call NativeCall) !NativeReply {
	return error('sidebar native adapter unavailable: ${call.operation}')
}

fn missing_prefix(_ string) !OptionalString {
	return error('terminal_title_prefix adapter unavailable')
}

fn missing_grapheme(_ string) !OptionalString {
	return error('Unicode grapheme adapter unavailable')
}

fn missing_fuzzy(_ string, _ string) !OptionalPositions {
	return error('fuzzy_match_positions adapter unavailable')
}

fn missing_group_label(_ ProjectGroupKey, _ []string) !string {
	return error('ProjectGroupKey::display_name adapter unavailable')
}

fn missing_worktree_info(_ WorktreePaths, _ map[string]string) ![]WorktreeInfo {
	return error('worktree_info_from_thread_paths adapter unavailable')
}

fn missing_timestamp(_ i64) !string {
	return error('format_history_entry_timestamp adapter unavailable')
}

fn missing_compact_path(_ string) !string { return error('PathExt::compact adapter unavailable') }

fn missing_remote_branch(_ string) !OptionalString {
	return error('RemoteBranchName::parse adapter unavailable')
}

fn missing_worktree_targets(_ bool, _ ?string, _ ?string) ![]WorktreeTarget {
	return error('worktree_create_targets adapter unavailable')
}

pub enum EffectKind {
	notify
	notify_multi_workspace
	serialize_needed
	focus
	scroll_reveal
	subscribe
	unsubscribe
	watch_feature_flag
	native_call
	stop_propagation
	prevent_default
	telemetry
	log
	set_key_context
	retain_entity
	release_entity
	release_frame
	cancel_request
	set_overlay
}

pub struct Effect implements IClone {
pub:
	kind      EffectKind
	id        u64
	workspace u64
	index     int
	text      string
	focus     FocusTarget
	call      NativeCall
	value     bool
}

pub enum TaskKind {
	initial_subscribe
	update_entries
	channels
	open_group
	open_create
	open_thread
	open_terminal
	load_thread_panel
	load_terminal_panel
	markdown
	regenerate
	default_branch
	restore
	open_archive
	close_terminal
	remove_draft
	archive_thread
	remove_then
	archive_roots
	archive_view
	switcher
	dump_workspace
	defer_dismiss
	defer_picker
	defer_archive
	close_items
	native_detached
}

pub enum TaskStage {
	start
	opening
	scans
	barriers
	removing_workspaces
	closing_items
	database_first
	title_stream
	database_reload
	database_save
	archived_rows
	restoring
	cleanup_restore
	persist
	remove
	rollback
	markdown_open
	buffer_open
}

pub struct PathReplacement implements IClone {
pub:
	old_path string
	new_path string
}

pub struct PersistedRoot implements IClone {
pub:
	id   i64
	root RootPlan
}

pub struct Continuation implements IClone {
pub mut:
	id                   u64
	kind                 TaskKind
	stage                TaskStage
	owner                u64
	generation           u64
	workspace            u64
	modal_workspace      u64
	metadata             ThreadMetadata
	terminal             TerminalThreadMetadata
	entry_workspace      ThreadEntryWorkspace
	key                  ProjectGroupKey
	paths                []string
	remote               ?RemoteConnection
	thread_id            ?u64
	session_id           string
	focus                bool
	retain               bool
	target               NewEntryTarget
	select_first         bool
	neighbor             ?ActivatableEntry
	was_active           bool
	activate_panel_draft bool
	workspace_removed    bool
	roots                []RootPlan
	index                int
	barriers             []u64
	remove_workspaces    []u64
	close_tasks          []u64
	waiting_request      ?u64
	completed_persists   []PersistedRoot
	archived_rows        []ArchivedWorktree
	path_replacements    []PathReplacement
	archive_view         ?u64
	database_thread      ?DatabaseThread
	title                string
	text                 string
	error_message        string
	cancelled            bool
	owned_by_store       bool
	parent_task          ?u64
	then_kind            TaskKind
	window               u64
	deferred_reply       ?NativeReply
	temperature          ?f64
	held_entities        []u64
}

pub struct AdapterRequest implements IClone {
pub:
	id      u64
	task_id u64
	call    NativeCall
}

pub struct Subscription implements IClone {
pub:
	id         u64
	entity     u64
	kind       SubscriptionKind
	workspace  u64
	owner      u64
	generation u64
	view ?arc.Weak[SidebarLifetime]
}

pub enum SubscriptionKind {
	focus
	settings
	multi_workspace
	filter_editor
	rename_editor
	thread_store
	terminal_store
	project
	git
	workspace_panel
	agent_panel
	dock
	message_editor
	conversation
	archive
	switcher
	switcher_dismiss
	menu_dismiss
}

pub struct Sidebar implements Owned {
pub:
	adapters NativeAdapters
mut:
	// Keep recursive compiler-generated destruction: cancel native requests
	// before releasing their captured resources, then drop all owned state.
	lifetime arc.Arc[SidebarLifetime] = arc.new(SidebarLifetime{})
	request_leases map[u64]NativeLease
	subscription_leases map[u64]NativeLease
	frame_leases map[u64]NativeLease
	entity_leases map[u64]NativeLease
	entity_lease_ids map[u64][]u64
pub mut:
	state              SidebarState
	world              World
	effects            []Effect
	requests           []AdapterRequest
	pending            map[u64]Continuation
	subscriptions      map[u64]Subscription
	bindings           map[u64]ActionBinding
	frames             map[u64][]u64
	external_frames    map[u64]bool
	binding_references map[u64]int
	entity_references  map[u64]int
	generation         u64  = 1
	owner              u64  = 1
	alive              bool = true
	// Host entity handles occupy the lower half; local logical resources use the upper half.
	next_id u64 = 9223372036854775808
}

pub fn (s &Sidebar) snapshot() SidebarState { return s.state.clone() }

pub fn (s &Sidebar) world_snapshot() World { return s.world.clone() }

pub fn (s &Sidebar) pending_snapshot(id u64) ?Continuation {
	if t := s.pending[id] { return t.clone() }
	return none
}

pub fn (s &Sidebar) workspace_snapshot(id u64) ?WorkspaceSnapshot {
	if w := s.world.workspace_snapshot(id) { return w.clone() }
	return none
}

pub fn (s &Sidebar) active_entry_snapshot() ?ActiveEntry {
	if a := s.state.active_entry { return a.clone() }
	return none
}

pub fn (s &Sidebar) switcher_snapshot() ?ThreadSwitcherState {
	if x := s.state.thread_switcher { return x.clone() }
	return none
}

pub fn (s &Sidebar) metadata_snapshot(id u64) ?ThreadMetadata {
	for m in s.world.threads { if m.thread_id == id { return m.clone() } }
	return none
}

pub fn (s &Sidebar) entry_snapshot(index int) ?ListEntry {
	if index >= 0 && index < s.state.contents.entries.len {
		return s.state.contents.entries[index].clone()
	}
	return none
}

pub fn (s &Sidebar) selection() ?int { return s.state.selection }

pub fn (s &Sidebar) rename_target_snapshot() ?RenameTarget { return s.state.rename_target }

pub fn (s &Sidebar) pending_activation() ?u64 { return s.state.pending_thread_activation }

pub fn (s &Sidebar) update_task_id() ?u64 { return s.state.update_task }

pub fn (s &Sidebar) archive_id() ?u64 { return s.state.archive_view }

pub fn (mut s Sidebar) allocate_id() u64 {
	id := s.next_id
	s.next_id++
	return id
}

pub fn (mut s Sidebar) notify() { s.effects << Effect{ kind: .notify, id: s.owner } }

pub fn (mut s Sidebar) log(message string) { s.effects << Effect{ kind: .log, text: message } }

pub fn (mut s Sidebar) focus(target FocusTarget) {
	window := s.world.window.clone()
	s.world.window = NativeWindow{ ...window, focused: target }
	s.effects << Effect{ kind: .focus, focus: target }
}

pub fn (mut s Sidebar) scroll_reveal(index int) {
	s.effects << Effect{ kind: .scroll_reveal, index: index }
}

pub fn (mut s Sidebar) emit_call(call NativeCall) {
	s.effects << Effect{ kind: .native_call, call: call }
}

pub fn (mut s Sidebar) invoke(call NativeCall) ?NativeReply {
	s.emit_call(call.clone())
	reply := s.adapters.call(call) or {
		s.log(err.msg())
		return none
	}
	if !reply.ok {
		s.log(reply.error_message)
		return none
	}
	return reply
}

pub fn (mut s Sidebar) retain_entity(id u64) {
	if id == 0 { return }
	s.entity_references[id] = (s.entity_references[id] or { 0 }) + 1
	s.lifecycle(Effect{ kind: .retain_entity, id: id })
	lease_id := s.allocate_id()
	s.entity_leases[lease_id] = NativeLease{ callback: s.adapters.lifecycle, kind: .release_entity, id: id }
	s.entity_lease_ids[id] << lease_id
}

pub fn (mut s Sidebar) release_entity(id u64) {
	if id == 0 { return }
	n := s.entity_references[id] or { return }
	if n <= 1 { s.entity_references.delete(id) } else { s.entity_references[id] = n - 1 }
	lease_id := s.entity_lease_ids[id].pop()
	s.entity_leases[lease_id].drop()
	s.entity_leases.delete(lease_id)
	if n <= 1 { s.entity_lease_ids.delete(id) }
	s.effects << Effect{ kind: .release_entity, id: id }
}

pub fn (mut s Sidebar) subscribe(entity u64, kind SubscriptionKind, workspace u64) u64 {
	id := s.allocate_id()
	s.subscriptions[id] = Subscription{ id: id, entity: entity, kind: kind, workspace: workspace, owner: s.owner, generation: s.generation, view: s.downgrade() }
	s.subscription_leases[id] = NativeLease{ callback: s.adapters.lifecycle, kind: .unsubscribe, id: id }
	s.lifecycle(Effect{ kind: .subscribe, id: id, workspace: workspace, text: kind.str() })
	return id
}

pub fn (mut s Sidebar) unsubscribe(id u64) {
	if id in s.subscriptions {
		s.subscriptions.delete(id)
		s.subscription_leases[id].drop()
		s.subscription_leases.delete(id)
		s.effects << Effect{ kind: .unsubscribe, id: id }
	}
}

pub fn (mut s Sidebar) begin_task(input Continuation) u64 {
	id := s.allocate_id()
	mut t := input.clone()
	t.id = id
	t.owner = s.owner
	t.generation = s.generation
	for entity in t.held_entities { s.retain_entity(entity) }
	s.pending[id] = t
	return id
}

pub fn (mut s Sidebar) request(task_id u64, call NativeCall) u64 {
	id := s.allocate_id()
	mut t := s.pending_snapshot(task_id) or { return 0 }
	t.waiting_request = id
	s.pending[task_id] = t
	s.request_leases[id] = NativeLease{ callback: s.adapters.lifecycle, kind: .cancel_request, id: id }
	s.requests << AdapterRequest{id, task_id, call}
	return id
}

pub fn (mut s Sidebar) finish_task(id u64) {
	t := s.pending_snapshot(id) or { return }
	// Stop native work before releasing the resources captured by its future.
	for request in s.requests {
		if request.task_id == id {
			s.request_leases[request.id].drop()
			s.request_leases.delete(request.id)
		}
	}
	for entity in t.held_entities { s.release_entity(entity) }
	s.requests = s.requests.filter(it.task_id != id)
	s.pending.delete(id)
}

pub fn (mut s Sidebar) cancel_task(id u64) {
	if t := s.pending_snapshot(id) {
		if t.kind == .archive_roots {
			mut changed := t.clone()
			changed.cancelled = true
			s.pending[id] = changed
			return
		}
		s.finish_task(id)
	}
}

pub fn (s &Sidebar) settings_snapshot() NativeSettings { return s.world.settings.clone() }

pub fn (s &Sidebar) verbose_labels() ?bool { return s.state.import_banners_use_verbose_labels }

pub fn (mut s Sidebar) release() {
	if !s.alive { return }
	// Only view-owned tasks cancel on entity release. Detached native tasks and
	// metadata-store-owned archives continue until their captured work finishes.
	for id in s.pending.keys() {
		t := s.pending_snapshot(id) or { continue }
		if t.kind in [.initial_subscribe, .update_entries, .restore, .defer_archive] {
			s.finish_task(id)
		}
	}
	s.dismiss_thread_switcher()
	s.set_active_entry(none)
	s.replace_contents(SidebarContents{})
	if archive := s.archive_id() { s.release_entity(archive) }
	for id in [s.state.focus_handle, s.state.filter_editor, s.state.rename_editor,
		s.state.recent_projects_popover_handle] {
		s.release_entity(id)
	}
	for id in s.subscriptions.keys() { s.unsubscribe(id) }
	for id in s.frames.keys() { if id !in s.external_frames { s.release_frame(id) } }
	mut retained_bindings := map[u64]bool{}
	for _, ids in s.frames {
		for id in ids { retained_bindings[id] = true }
	}
	for id in s.bindings.keys() { if id !in retained_bindings { s.release_binding(id) } }
	s.state = SidebarState{}
	s.alive = false
	s.lifetime.drop()
	s.generation++
}

// Disposing the host runtime differs from releasing its Sidebar entity: this
// explicitly abandons all outstanding requests and drops their owned captures.
pub fn (mut s Sidebar) shutdown() {
	s.release()
	for id in s.frames.keys() { s.release_frame(id) }
	for id in s.bindings.keys() { s.release_binding(id) }
	for id in s.pending.keys() { s.finish_task(id) }
	for id, n in s.entity_references.clone() {
		for _ in 0 .. n { s.release_entity(id) }
	}
	s.world = World{ multi_workspace_alive: false }
}
