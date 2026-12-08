module channelview

import sync.arc

/// Copies a link to the current position in the channel buffer.
pub struct CopyLink {}

pub struct WorkspaceIdentity {
pub:
	id u64
}

pub struct ProjectIdentity {
pub:
	id u64
}

pub struct StoreIdentity {
pub:
	id u64
}

pub struct RegistryIdentity {
pub:
	id u64
}

pub struct BufferIdentity {
pub:
	id u64
}

pub struct ViewIdentity {
pub:
	id u64
}

pub struct EditorIdentity {
pub:
	id    u64
	focus u64
}

pub struct LoadTask implements Owned {
pub:
	id u64
}

fn no_release(_ u64) {}

pub struct SubscriptionLease {
pub:
	id u64
}

pub struct Subscription implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
	lease   ?arc.Arc[SubscriptionLease]
}

fn (mut subscription Subscription) drop() {
	if subscription.id != 0 { subscription.release(subscription.id) }
	if mut lease := subscription.lease { lease.drop() }
}

pub enum Visibility {
	public
	members
}

pub struct Channel {
pub:
	id         u64
	name       string
	visibility Visibility
}

pub struct DisplayPoint {
pub:
	row    u32
	column u32
}

fn before_or_equal(a DisplayPoint, b DisplayPoint) bool {
	return a.row < b.row || (a.row == b.row && a.column <= b.column)
}

pub struct PixelPoint {
pub:
	x f32
	y f32
}

pub struct OutlineItem implements IClone {
pub:
	text  string
	start DisplayPoint
}

pub struct EditorSnapshot {
pub:
	outline          []OutlineItem
	newest_selection DisplayPoint
	focused          bool
}

pub struct BufferSnapshot implements IClone {
pub:
	remote_id  u64
	channel_id u64
	epoch      u64
	version    []u64
	read_only  bool
	connected  bool = true
}

pub enum BufferEvent {
	disconnected
	connected
	channel_changed
	buffer_edited
	collaborators_changed
}

pub enum EditorEvent {
	reparsed
	edited
	local_selection
	remote_selection
	title_changed
	other
}

pub enum Dedup {
	keep_existing
	replace_existing
}

pub enum EntityType {
	channel_view
	editor
	other
}

pub struct Navigation {
pub:
	payload string
}

pub struct Selection {
pub:
	start int
	end   int
}

pub struct EditorState implements IClone {
pub:
	selections        []Selection
	pending_selection ?Selection
	scroll_top_anchor ?u64
	scroll_x          f32
	scroll_y          f32
}

pub enum ProtoKind {
	editor
	channel_view
	other
}

pub struct ViewState implements IClone {
pub:
	kind       ProtoKind
	channel_id u64
	editor     ?EditorState
	opaque     []u8
}

pub struct EditorUpdate implements IClone {
pub:
	selections        []Selection
	pending_selection ?Selection
	scroll_top_anchor ?u64
	scroll_x          f32
	scroll_y          f32
}

pub struct UpdateVariant implements IClone {
pub:
	kind   ProtoKind
	editor ?EditorUpdate
	opaque []u8
}

pub struct EditorUpdateSlot {
pub mut:
	value ?UpdateVariant
}

pub struct ViewStateSlot {
pub mut:
	value ?ViewState
}

pub fn (mut slot ViewStateSlot) replace(value ?ViewState) { slot.value = value }

pub fn (mut slot EditorUpdateSlot) replace(value ?UpdateVariant) { slot.value = value }

pub struct PaneEntry implements IClone {
pub:
	view             arc.Arc[ViewIdentity]
	buffer           arc.Arc[BufferIdentity]
	remote_buffer_id u64
	index            ?int
}

// GPUI's entity registry, editor, channel store and async task executor are
// explicit host contracts. register_view takes ownership of the controller;
// returned view handles refer to that registered state, never a copied state.
pub interface Host {
mut:
	register_followable(name string)
	active_pane(workspace_id u64) u64
	pane_entries(pane_id u64) ![]PaneEntry
	prepare_pane_update(pane_id u64) !
	close_item_skip_save(pane_id u64, view_id u64)
	add_item(pane_id u64, view &arc.Arc[ViewIdentity], index ?int)
	focus_link(view_id u64, position string, first_attempt bool)
	register_view(view ChannelView) arc.Arc[ViewIdentity]
	new_view_identity() arc.Arc[ViewIdentity]
	project(workspace_id u64) arc.Arc[ProjectIdentity]
	channel_store() arc.Arc[StoreIdentity]
	language_registry(workspace_id u64) arc.Arc[RegistryIdentity]
	start_markdown_lookup(registry &arc.Arc[RegistryIdentity]) LoadTask
	start_open_channel_buffer(channel_id u64) LoadTask
	await_channel_buffer(task LoadTask) !arc.Arc[BufferIdentity]
	await_markdown(task LoadTask) !string
	log_error(message string)
	set_language_registry(buffer_id u64, registry &arc.Arc[RegistryIdentity])
	set_language(buffer_id u64, language string)
	new_editor(buffer &arc.Arc[BufferIdentity]) arc.Arc[EditorIdentity]
	configure_editor(editor_id u64, buffer &arc.Arc[BufferIdentity], owner arc.Weak[ViewIdentity], bookmarks bool, breakpoints bool, runnables bool)
	subscribe_editor(editor_id u64, view_id u64) Subscription
	subscribe_buffer_detached(buffer_id u64, view_id u64)
	subscribe_reparse(editor_id u64, view_id u64) Subscription
	editor_snapshot(editor_id u64) EditorSnapshot
	select_cursor_focused(editor_id u64, position DisplayPoint)
	channel(buffer_id u64) ?arc.Arc[Channel]
	notes_link(channel &Channel, heading ?string) string
	slug(text &string) string
	clipboard(text string)
	toast(workspace_id u64, text string)
	buffer_snapshot(buffer_id u64) BufferSnapshot
	set_read_only(editor_id u64, read_only bool)
	notify_editor(editor_id u64)
	emit_editor_event(editor_id u64, event EditorEvent)
	emit_view_event(view_id u64, event EditorEvent)
	acknowledge_notes(channel_id u64, epoch u64, version &[]u64)
	update_latest_notes(channel_id u64, epoch u64, version &[]u64)
	acknowledge_buffer(buffer_id u64)
	telemetry_opened(channel_id u64)
	navigate(editor_id u64, data Navigation) bool
	deactivate(editor_id u64)
	set_nav_history(editor_id u64, history []string)
	pixel_position(editor_id u64) ?PixelPoint
	item_events(event EditorEvent) []int
	editor_state(editor_id u64) ?ViewState
	apply_editor_update(editor_id u64, project_id u64, update UpdateVariant) !
	add_event_to_update(editor_id u64, event EditorEvent, mut update EditorUpdateSlot) bool
	set_leader(editor_id u64, leader_id ?u64)
	follow_event(event EditorEvent) ?int
}

pub fn initialize(mut host Host) { host.register_followable('ChannelView') }

pub struct ChannelView {
pub:
	identity            arc.Arc[ViewIdentity]
	editor              arc.Arc[EditorIdentity]
	workspace           arc.Weak[WorkspaceIdentity]
	project             arc.Arc[ProjectIdentity]
	channel_store       arc.Arc[StoreIdentity]
	channel_buffer      arc.Arc[BufferIdentity]
	editor_subscription Subscription
pub mut:
	remote_view_id       ?u64
	reparse_subscription ?Subscription
	pending_position     ?string
}

pub fn open(channel_id u64, link_position ?string, workspace &arc.Arc[WorkspaceIdentity], mut host Host) !arc.Arc[ViewIdentity] {
	pane := host.active_pane(workspace.get().id)
	view := open_in_pane(channel_id, link_position, pane, workspace, mut host)!
	host.prepare_pane_update(pane)!
	host.telemetry_opened(channel_id)
	host.add_item(pane, &view, none)
	return view
}

pub fn open_in_pane(channel_id u64, link_position ?string, pane_id u64, workspace &arc.Arc[WorkspaceIdentity], mut host Host) !arc.Arc[ViewIdentity] {
	view := load(channel_id, workspace, mut host)!
	buffer_id := host.buffer_snapshot(view.channel_buffer.get().id).remote_id
	entries := host.pane_entries(pane_id)!
	mut existing := -1
	for i in 0 .. entries.len {
		if entries[i].remote_buffer_id == buffer_id {
			existing = i
			break
		}
	}
	// If this channel buffer is already open in this pane, just return it.
	if existing >= 0 && arc.ptr_eq(&entries[existing].buffer, &view.channel_buffer) {
		if position := link_position {
			host.focus_link(entries[existing].view.get().id, position.clone(), true)
		}
		return entries[existing].view.clone()
	}
	new_handle := host.register_view(view)
	// If the pane contained a disconnected view for this channel buffer,
	// replace that.
	if existing >= 0 {
		if index := entries[existing].index {
			host.close_item_skip_save(pane_id, entries[existing].view.get().id)
			host.add_item(pane_id, &new_handle, index)
		}
	}
	if position := link_position { host.focus_link(new_handle.get().id, position.clone(), true) }
	return new_handle
}

pub struct ChannelLoadTask {
pub:
	project       arc.Arc[ProjectIdentity]
	workspace     arc.Weak[WorkspaceIdentity]
	store         arc.Arc[StoreIdentity]
	registry      arc.Arc[RegistryIdentity]
	markdown_task LoadTask
	buffer_task   LoadTask
}

pub fn begin_load(channel_id u64, workspace &arc.Arc[WorkspaceIdentity], mut host Host) ChannelLoadTask {
	project := host.project(workspace.get().id)
	store := host.channel_store()
	registry := host.language_registry(workspace.get().id)
	markdown_task := host.start_markdown_lookup(&registry)
	buffer_task := host.start_open_channel_buffer(channel_id)
	return ChannelLoadTask{ project: project, workspace: workspace.downgrade(), store: store, registry: registry, markdown_task: markdown_task, buffer_task: buffer_task }
}

pub fn finish_load(task ChannelLoadTask, mut host Host) !ChannelView {
	return finish_load_parts(&task.project, &task.workspace, &task.store, &task.registry, task.markdown_task, task.buffer_task, mut host)
}

fn finish_load_parts(project &arc.Arc[ProjectIdentity], workspace &arc.Weak[WorkspaceIdentity], store &arc.Arc[StoreIdentity], registry &arc.Arc[RegistryIdentity], markdown_task LoadTask, buffer_task LoadTask, mut host Host) !ChannelView {
	buffer := host.await_channel_buffer(buffer_task)!
	markdown := host.await_markdown(markdown_task) or {
		host.log_error(err.msg())
		''
	}
	host.set_language_registry(buffer.get().id, registry)
	if markdown != '' { host.set_language(buffer.get().id, markdown) }
	mut view := new_channel_view(project.clone(), workspace.clone(), store.clone(), buffer, mut host)
	view.acknowledge_buffer_version(mut host)
	return view
}

pub fn load(channel_id u64, workspace &arc.Arc[WorkspaceIdentity], mut host Host) !ChannelView {
	return finish_load(begin_load(channel_id, workspace, mut host), mut host)
}

pub fn new_channel_view(project arc.Arc[ProjectIdentity], workspace arc.Weak[WorkspaceIdentity], store arc.Arc[StoreIdentity], buffer arc.Arc[BufferIdentity], mut host Host) ChannelView {
	identity := host.new_view_identity()
	editor := host.new_editor(&buffer)
	host.configure_editor(editor.get().id, &buffer, identity.downgrade(), false, false, false)
	subscription := host.subscribe_editor(editor.get().id, identity.get().id)
	host.subscribe_buffer_detached(buffer.get().id, identity.get().id)
	return ChannelView{ identity: identity, editor: editor, workspace: workspace, project: project, channel_store: store, channel_buffer: buffer, editor_subscription: subscription }
}

pub fn (mut view ChannelView) focus_position_from_link(position string, first_attempt bool, mut host Host) {
	focus_link_impl(mut view, position, first_attempt, mut host)
}

fn focus_link_impl(mut view ChannelView, position string, first_attempt bool, mut host Host) {
	normalized := unicode_lowercase(host.slug(&position))
	snapshot := host.editor_snapshot(view.editor.get().id)
	for index in 0 .. snapshot.outline.len {
		item := &snapshot.outline[index]
		if unicode_lowercase(host.slug(&item.text)) == normalized {
			host.select_cursor_focused(view.editor.get().id, item.start)
			return
		}
	}
	if !first_attempt { return }
	view.pending_position = normalized
	view.reparse_subscription = host.subscribe_reparse(view.editor.get().id, view.identity.get().id)
}

pub fn (mut view ChannelView) on_editor_event(event EditorEvent, mut host Host) {
	handle_editor_event(mut view, event, mut host)
}

pub fn (view &ChannelView) forward_editor_event(event EditorEvent, mut host Host) {
	host.emit_view_event(view.identity.get().id, event)
}

fn handle_editor_event(mut view ChannelView, event EditorEvent, mut host Host) {
	if event == .reparsed {
		if position := view.pending_position {
			view.focus_position_from_link(position.clone(), false, mut host)
		}
		view.reparse_subscription = none
		view.pending_position = none
	} else if event in [.edited, .local_selection] {
		view.reparse_subscription = none
		view.pending_position = none
	}
}

pub fn (view &ChannelView) copy_link(mut host Host) { copy_selected_link(view, mut host) }

fn copy_selected_link(view &ChannelView, mut host Host) {
	snapshot := host.editor_snapshot(view.editor.get().id)
	position := snapshot.newest_selection
	view.copy_link_for_position(position, mut host)
}

pub fn (view &ChannelView) copy_link_for_position(position DisplayPoint, mut host Host) {
	copy_position_link(view, position, mut host)
}

fn copy_position_link(view &ChannelView, position DisplayPoint, mut host Host) {
	snapshot := host.editor_snapshot(view.editor.get().id)
	channel := view.channel(mut host) or { return }
	mut closest_heading := ?string(none)
	for index in 0 .. snapshot.outline.len {
		item := &snapshot.outline[index]
		if !before_or_equal(item.start, position) { break }
		closest_heading = item.text.clone()
	}
	link := host.notes_link(channel.get(), closest_heading)
	host.clipboard(link)
	if workspace := view.workspace.upgrade() {
		host.toast(workspace.get().id, 'Link copied to clipboard')
	}
}

pub fn (view &ChannelView) channel(mut host Host) ?arc.Arc[Channel] {
	return host.channel(view.channel_buffer.get().id)
}

pub fn (mut view ChannelView) handle_channel_buffer_event(event BufferEvent, mut host Host) {
	handle_buffer_event(mut view, event, mut host)
}

fn handle_buffer_event(mut view ChannelView, event BufferEvent, mut host Host) {
	match event {
		.disconnected {
			host.set_read_only(view.editor.get().id, true)
			host.notify_editor(view.editor.get().id)
		}
		.connected {
			host.set_read_only(view.editor.get().id, false)
			host.notify_editor(view.editor.get().id)
		}
		.channel_changed {
			host.emit_editor_event(view.editor.get().id, .title_changed)
			host.notify_editor(view.editor.get().id)
		}
		.buffer_edited {
			snapshot := host.editor_snapshot(view.editor.get().id)
			if snapshot.focused {
				view.acknowledge_buffer_version(mut host)
			} else {
				buffer := host.buffer_snapshot(view.channel_buffer.get().id)
				host.update_latest_notes(buffer.channel_id, buffer.epoch, &buffer.version)
			}
		}
		.collaborators_changed {}
	}
}

pub fn (view &ChannelView) acknowledge_buffer_version(mut host Host) {
	acknowledge_version(view, mut host)
}

fn acknowledge_version(view &ChannelView, mut host Host) {
	buffer := host.buffer_snapshot(view.channel_buffer.get().id)
	host.acknowledge_notes(buffer.channel_id, buffer.epoch, &buffer.version)
	host.acknowledge_buffer(view.channel_buffer.get().id)
}

pub fn (view &ChannelView) get_channel(mut host Host) (string, ?string) {
	return channel_status(view, mut host)
}

fn channel_status(view &ChannelView, mut host Host) (string, ?string) {
	if channel := view.channel(mut host) {
		buffer := host.buffer_snapshot(view.channel_buffer.get().id)
		status := if !buffer.connected {
			?string('disconnected')
		} else if buffer.read_only {
			?string('read-only')
		} else {
			?string(none)
		}
		return channel.get().name.clone(), status
	}
	return '<unknown>', ?string('disconnected')
}

pub struct RenderedView {
pub:
	full_size        bool
	copy_link_action bool
	editor           arc.Arc[EditorIdentity]
}

pub fn (view &ChannelView) render() RenderedView {
	return RenderedView{ full_size: true, copy_link_action: true, editor: view.editor.clone() }
}

pub fn (view &ChannelView) focus_handle() u64 { return view.editor.get().focus }

pub struct EntityView {
pub:
	view   ?arc.Arc[ChannelView]
	editor ?arc.Arc[EditorIdentity]
}

pub fn (view &ChannelView) act_as_type(kind EntityType, self_handle ?&arc.Arc[ChannelView]) ?EntityView {
	if kind == .channel_view {
		handle := self_handle or { return none }
		return EntityView{ view: handle.clone() }
	}
	if kind == .editor { return EntityView{ editor: view.editor.clone() } }
	return none
}

pub fn (view &ChannelView) tab_icon(mut host Host) ?string {
	return channel_tab_icon(view, mut host)
}

fn channel_tab_icon(view &ChannelView, mut host Host) ?string {
	channel := view.channel(mut host) or { return none }
	return if channel.get().visibility == .public { 'Hash' } else { 'Lock' }
}

pub fn (view &ChannelView) tab_content_text(mut host Host) string {
	return channel_tab_text(view, mut host)
}

fn channel_tab_text(view &ChannelView, mut host Host) string {
	name, status := view.get_channel(mut host)
	if suffix := status { return '${name} - ${suffix}' }
	return name
}

pub struct TabContent {
pub:
	name         string
	status       ?string
	color        string
	italic       bool
	status_style string = 'xsmall muted'
	gap          int    = 2
}

pub fn (view &ChannelView) tab_content(preview bool, color string, mut host Host) TabContent {
	return channel_tab_content(view, preview, color, mut host)
}

fn channel_tab_content(view &ChannelView, preview bool, color string, mut host Host) TabContent {
	name, status := view.get_channel(mut host)
	return TabContent{ name: name, status: status, color: color, italic: preview }
}

pub fn (view &ChannelView) telemetry_event_text() ?string { return none }

pub fn (view &ChannelView) can_split() bool { return true }

pub fn (view &ChannelView) clone_on_split(mut host Host) ChannelView {
	return new_channel_view(view.project.clone(), view.workspace.clone(), view.channel_store.clone(), view.channel_buffer.clone(), mut host)
}

pub fn (view &ChannelView) navigate(data Navigation, mut host Host) bool {
	return host.navigate(view.editor.get().id, data)
}

pub fn (view &ChannelView) deactivated(mut host Host) { host.deactivate(view.editor.get().id) }

pub fn (view &ChannelView) set_nav_history(history []string, mut host Host) {
	host.set_nav_history(view.editor.get().id, history)
}

pub fn (view &ChannelView) as_searchable() ?arc.Arc[EditorIdentity] { return view.editor.clone() }

pub fn (view &ChannelView) show_toolbar() bool { return true }

pub fn (view &ChannelView) pixel_position_of_cursor(mut host Host) ?PixelPoint {
	return host.pixel_position(view.editor.get().id)
}

pub fn to_item_events(event EditorEvent, emit fn (int), mut host Host) {
	for item_event in host.item_events(event) { emit(item_event) }
}

pub fn (view &ChannelView) remote_id() ?u64 { return view.remote_view_id }

pub fn (view &ChannelView) to_state_proto(mut host Host) ?ViewState {
	return channel_state(view, mut host)
}

fn channel_state(view &ChannelView, mut host Host) ?ViewState {
	buffer := host.buffer_snapshot(view.channel_buffer.get().id)
	if !buffer.connected { return none }
	mut editor := ?EditorState(none)
	if state := host.editor_state(view.editor.get().id) {
		if state.kind == .editor {
			if value := state.editor { editor = value.clone() }
		}
	}
	return ViewState{ kind: .channel_view, channel_id: buffer.channel_id, editor: editor }
}

pub struct FollowLoadTask {
pub:
	load      ChannelLoadTask
	remote_id u64
	state     ViewState
}

pub fn from_state_proto(workspace &arc.Arc[WorkspaceIdentity], remote_id u64, mut state ViewStateSlot, mut host Host) ?FollowLoadTask {
	current := state.value or { return none }
	if current.kind != .channel_view { return none }
	payload := current.clone()
	state.value = none
	return FollowLoadTask{ load: begin_load(payload.channel_id, workspace, mut host), remote_id: remote_id, state: payload }
}

pub fn (task FollowLoadTask) complete(mut host Host) !arc.Arc[ViewIdentity] {
	return complete_follow_load(task, mut host)
}

fn complete_follow_load(task FollowLoadTask, mut host Host) !arc.Arc[ViewIdentity] {
	mut view := finish_load_parts(&task.load.project, &task.load.workspace, &task.load.store, &task.load.registry, task.load.markdown_task, task.load.buffer_task, mut host)!
	view.remote_view_id = task.remote_id
	if state := task.state.editor {
		host.apply_editor_update(view.editor.get().id, view.project.get().id, UpdateVariant{ kind: .editor, editor: EditorUpdate{ selections: state.selections.clone(), pending_selection: state.pending_selection, scroll_top_anchor: state.scroll_top_anchor, scroll_x: state.scroll_x, scroll_y: state.scroll_y } })!
	}
	return host.register_view(view)
}

pub fn (view &ChannelView) add_event_to_update_proto(event EditorEvent, mut update EditorUpdateSlot, mut host Host) bool {
	return host.add_event_to_update(view.editor.get().id, event, mut update)
}

pub fn (view &ChannelView) apply_update_proto(project &arc.Arc[ProjectIdentity], message UpdateVariant, mut host Host) ! {
	host.apply_editor_update(view.editor.get().id, project.get().id, message)!
}

pub fn (view &ChannelView) set_leader_id(leader_id ?u64, mut host Host) {
	host.set_leader(view.editor.get().id, leader_id)
}

pub fn (view &ChannelView) is_project_item() bool { return false }

pub fn to_follow_event(event EditorEvent, mut host Host) ?int { return host.follow_event(event) }

pub fn (view &ChannelView) dedup(existing &ChannelView, mut host Host) ?Dedup {
	return dedup_views(view, existing, mut host)
}

fn dedup_views(view &ChannelView, existing &ChannelView, mut host Host) ?Dedup {
	old := host.buffer_snapshot(existing.channel_buffer.get().id)
	current := host.buffer_snapshot(view.channel_buffer.get().id)
	if current.channel_id == old.channel_id {
		return if old.connected { Dedup.keep_existing } else { Dedup.replace_existing }
	}
	return none
}

pub struct Collaborator {
pub:
	user_id    u64
	replica_id u64
}

pub struct CollaborationState {
pub:
	collaborators       map[u64]Collaborator
	participant_indices map[u64]int
	names               map[u64]string
}

pub struct ChannelBufferCollaborationHub implements Drop {
pub:
	state arc.Arc[CollaborationState]
}

@[markused]
pub fn (mut hub ChannelBufferCollaborationHub) drop() { hub.state.drop() }

pub struct CollaboratorsView implements IClone, Drop {
	state arc.Arc[CollaborationState]
}

pub struct ParticipantIndicesView implements IClone, Drop {
	state arc.Arc[CollaborationState]
}

@[markused]
pub fn (mut view CollaboratorsView) drop() { view.state.drop() }

@[markused]
pub fn (mut view ParticipantIndicesView) drop() { view.state.drop() }

pub fn (view &CollaboratorsView) clone() CollaboratorsView {
	return CollaboratorsView{ state: view.state.clone() }
}

pub fn (view &ParticipantIndicesView) clone() ParticipantIndicesView {
	return ParticipantIndicesView{ state: view.state.clone() }
}

// A retained read view keeps the shared map alive. Raw borrows remain private:
// current upstream V does not reject every loan through an Arc map accessor.
pub fn (hub &ChannelBufferCollaborationHub) collaborators() CollaboratorsView {
	return CollaboratorsView{ state: hub.state.clone() }
}

pub fn (hub &ChannelBufferCollaborationHub) user_participant_indices() ParticipantIndicesView {
	return ParticipantIndicesView{ state: hub.state.clone() }
}

fn (view &'a CollaboratorsView) borrowed_map['a]() &'a map[u64]Collaborator {
	return &view.state.get().collaborators
}

fn (view &'a ParticipantIndicesView) borrowed_map['a]() &'a map[u64]int {
	return &view.state.get().participant_indices
}

pub fn (view &CollaboratorsView) len() int { return view.state.get().collaborators.len }

pub fn (view &ParticipantIndicesView) len() int { return view.state.get().participant_indices.len }

pub fn (view &CollaboratorsView) get(peer u64) ?Collaborator {
	values := view.borrowed_map()
	return (*values)[peer] or { return none }
}

pub fn (view &ParticipantIndicesView) get(user u64) ?int {
	values := view.borrowed_map()
	return (*values)[user] or { return none }
}

pub fn (view &CollaboratorsView) snapshot() map[u64]Collaborator {
	return view.state.get().collaborators.clone()
}

pub fn (view &ParticipantIndicesView) snapshot() map[u64]int {
	return view.state.get().participant_indices.clone()
}

pub fn (view &CollaboratorsView) for_each(visit fn (u64, Collaborator)) {
	for peer, collaborator in view.state.get().collaborators { visit(peer, collaborator) }
}

pub fn (view &ParticipantIndicesView) for_each(visit fn (u64, int)) {
	for user, index in view.state.get().participant_indices { visit(user, index) }
}

pub fn (hub &ChannelBufferCollaborationHub) user_names() map[u64]string {
	return collaboration_user_names(hub)
}

fn collaboration_user_names(hub &ChannelBufferCollaborationHub) map[u64]string {
	mut names := map[u64]string{}
	for _, collaborator in hub.state.get().collaborators {
		if name := hub.state.get().names[collaborator.user_id] {
			names[collaborator.user_id] = name.clone()
		}
	}
	return names
}
