module channelview

import sync.arc
import unicode

struct TestHost {
mut:
	log            []string
	next           u64 = 100
	buffers        []arc.Arc[BufferIdentity]
	buffer_index   int
	info           map[u64]BufferSnapshot
	channel_data   ?arc.Arc[Channel]
	views          []ChannelView
	entries        []PaneEntry
	outline        []OutlineItem
	selection      DisplayPoint
	focused        bool
	selected       []DisplayPoint
	clipboard_text string
	toasts         []string
	read_only      bool
	markdown_error bool
	buffer_error   bool
	pane_error     bool
	update_error   bool
	update_calls   []UpdateVariant
	editor_proto   ?ViewState
	leader         ?u64
	weak_owners    []arc.Weak[ViewIdentity]
	leases         []arc.Weak[SubscriptionLease]
}

fn new_test_host() TestHost {
	return TestHost{
		buffers:      [arc.new(BufferIdentity{ id: 1 }), arc.new(BufferIdentity{ id: 2 }),
			arc.new(BufferIdentity{ id: 3 })]
		info:         {
			u64(1): BufferSnapshot{
				remote_id:  90
				channel_id: 7
				epoch:      2
				version:    [
					u64(3),
					4,
				]
			}
			u64(2): BufferSnapshot{ remote_id: 90, channel_id: 7, epoch: 5, version: [u64(9)] }
			u64(3): BufferSnapshot{ remote_id: 91, channel_id: 8 }
		}
		channel_data: arc.new(Channel{ id: 7, name: 'Design', visibility: .public })
	}
}

fn (mut h TestHost) register_followable(name string) { h.log << 'register:${name}' }

fn (mut h TestHost) active_pane(_ u64) u64 {
	h.log << 'active-pane'
	return 12
}

fn (mut h TestHost) pane_entries(_ u64) ![]PaneEntry {
	if h.pane_error { return error('pane gone') }
	return h.entries.clone()
}

fn (mut h TestHost) prepare_pane_update(_ u64) ! { if h.pane_error { return error('pane gone') } }

fn (mut h TestHost) close_item_skip_save(pane u64, view u64) {
	h.log << 'close:${pane}:${view}:skip'
}

fn (mut h TestHost) add_item(pane u64, view &arc.Arc[ViewIdentity], index ?int) {
	h.log << 'add:${pane}:${view.get().id}:${index or { -1 }}'
}

fn (mut h TestHost) focus_link(view u64, position string, first bool) {
	h.log << 'focus:${view}:${position}:${first}'
}

fn (mut h TestHost) register_view(view ChannelView) arc.Arc[ViewIdentity] {
	handle := view.identity.clone()
	h.views << view
	return handle
}

fn (mut h TestHost) new_view_identity() arc.Arc[ViewIdentity] {
	h.next++
	return arc.new(ViewIdentity{ id: h.next })
}

fn (mut h TestHost) project(_ u64) arc.Arc[ProjectIdentity] {
	return arc.new(ProjectIdentity{ id: 20 })
}

fn (mut h TestHost) channel_store() arc.Arc[StoreIdentity] {
	return arc.new(StoreIdentity{ id: 30 })
}

fn (mut h TestHost) language_registry(_ u64) arc.Arc[RegistryIdentity] {
	return arc.new(RegistryIdentity{ id: 40 })
}

fn (mut h TestHost) start_markdown_lookup(_ &arc.Arc[RegistryIdentity]) LoadTask {
	h.log << 'start-markdown'
	return LoadTask{ id: 1 }
}

fn (mut h TestHost) start_open_channel_buffer(channel u64) LoadTask {
	h.log << 'start-buffer:${channel}'
	return LoadTask{ id: 2 }
}

fn (mut h TestHost) await_channel_buffer(_ LoadTask) !arc.Arc[BufferIdentity] {
	h.log << 'await-buffer'
	if h.buffer_error { return error('offline') }
	return h.buffers[h.buffer_index].clone()
}

fn (mut h TestHost) await_markdown(_ LoadTask) !string {
	h.log << 'await-markdown'
	if h.markdown_error { return error('markdown absent') }
	return 'Markdown'
}

fn (mut h TestHost) log_error(message string) { h.log << 'error:${message}' }

fn (mut h TestHost) set_language_registry(buffer u64, registry &arc.Arc[RegistryIdentity]) {
	h.log << 'registry:${buffer}:${registry.get().id}'
}

fn (mut h TestHost) set_language(buffer u64, language string) {
	h.log << 'language:${buffer}:${language}'
}

fn (mut h TestHost) new_editor(_ &arc.Arc[BufferIdentity]) arc.Arc[EditorIdentity] {
	h.next++
	return arc.new(EditorIdentity{ id: h.next, focus: h.next + 1000 })
}

fn (mut h TestHost) configure_editor(editor u64, buffer &arc.Arc[BufferIdentity], owner arc.Weak[ViewIdentity], bookmarks bool, breakpoints bool, runnables bool) {
	h.log << 'configure:${editor}:${buffer.get().id}:${bookmarks}:${breakpoints}:${runnables}'
	h.weak_owners << owner
}

fn make_subscription(id u64, mut h TestHost) Subscription {
	lease := arc.new(SubscriptionLease{ id: id })
	h.leases << lease.downgrade()
	return Subscription{ id: id, lease: lease }
}

fn (mut h TestHost) subscribe_editor(editor u64, view u64) Subscription {
	h.log << 'subscribe-editor:${editor}:${view}'
	return make_subscription(editor, mut h)
}

fn (mut h TestHost) subscribe_buffer_detached(buffer u64, view u64) {
	h.log << 'subscribe-buffer:${buffer}:${view}'
}

fn (mut h TestHost) subscribe_reparse(editor u64, _ u64) Subscription {
	h.log << 'subscribe-reparse'
	return make_subscription(editor + 100, mut h)
}

fn (mut h TestHost) editor_snapshot(_ u64) EditorSnapshot {
	return EditorSnapshot{ outline: h.outline.clone(), newest_selection: h.selection, focused: h.focused }
}

fn (mut h TestHost) select_cursor_focused(_ u64, position DisplayPoint) { h.selected << position }

fn (mut h TestHost) channel(_ u64) ?arc.Arc[Channel] { return read_test_channel(&h) }

fn read_test_channel(h &TestHost) ?arc.Arc[Channel] {
	channel := h.channel_data or { return none }
	return channel.clone()
}

fn (mut h TestHost) notes_link(channel &Channel, heading ?string) string {
	if title := heading { return 'zed://channel/${channel.id}/notes#${slug_for_test(&title)}' }
	return 'zed://channel/${channel.id}/notes'
}

fn slug_for_test(text &string) string {
	mut out := []rune{}
	for r in text.runes() {
		out << if unicode.is_alphabetic(r) || unicode.is_number(r) { r } else { `-` }
	}
	return out.string().trim('-')
}

fn (mut h TestHost) slug(text &string) string { return slug_for_test(text) }

fn (mut h TestHost) clipboard(text string) { h.clipboard_text = text }

fn (mut h TestHost) toast(workspace u64, text string) { h.toasts << '${workspace}:${text}' }

fn (mut h TestHost) buffer_snapshot(buffer u64) BufferSnapshot {
	value := h.info[buffer] or { panic('unknown buffer') }
	return value.clone()
}

fn (mut h TestHost) set_read_only(_ u64, read_only bool) { h.read_only = read_only }

fn (mut h TestHost) notify_editor(editor u64) { h.log << 'notify:${editor}' }

fn (mut h TestHost) emit_editor_event(editor u64, event EditorEvent) {
	h.log << 'editor-event:${editor}:${event}'
}

fn (mut h TestHost) emit_view_event(view u64, event EditorEvent) {
	h.log << 'view-event:${view}:${event}'
}

fn (mut h TestHost) acknowledge_notes(channel u64, epoch u64, version &[]u64) {
	h.log << 'ack:${channel}:${epoch}:${version.len}'
}

fn (mut h TestHost) update_latest_notes(channel u64, epoch u64, version &[]u64) {
	h.log << 'latest:${channel}:${epoch}:${version.len}'
}

fn (mut h TestHost) acknowledge_buffer(buffer u64) { h.log << 'ack-buffer:${buffer}' }

fn (mut h TestHost) telemetry_opened(channel u64) { h.log << 'telemetry:${channel}' }

fn (mut h TestHost) navigate(editor u64, data Navigation) bool {
	h.log << 'navigate:${editor}:${data.payload}'
	return true
}

fn (mut h TestHost) deactivate(editor u64) { h.log << 'deactivate:${editor}' }

fn (mut h TestHost) set_nav_history(editor u64, history []string) {
	h.log << 'history:${editor}:${history.len}'
}

fn (mut h TestHost) pixel_position(_ u64) ?PixelPoint { return PixelPoint{1, 2} }

fn (mut h TestHost) item_events(_ EditorEvent) []int { return [1, 2] }

fn (mut h TestHost) editor_state(_ u64) ?ViewState { return read_test_editor_state(&h) }

fn read_test_editor_state(h &TestHost) ?ViewState {
	state := h.editor_proto or { return none }
	return state.clone()
}

fn (mut h TestHost) apply_editor_update(editor u64, project u64, update UpdateVariant) ! {
	h.log << 'update:${editor}:${project}'
	if h.update_error { return error('invalid anchor') }
	h.update_calls << update
}

fn (mut h TestHost) add_event_to_update(_ u64, event EditorEvent, mut update EditorUpdateSlot) bool {
	if event != .local_selection { return false }
	update.replace(UpdateVariant{ kind: .editor, editor: EditorUpdate{ scroll_x: 3 } })
	return true
}

fn (mut h TestHost) set_leader(_ u64, leader ?u64) { h.leader = leader }

fn (mut h TestHost) follow_event(event EditorEvent) ?int {
	return if event == .local_selection { ?int(7) } else { ?int(none) }
}

fn test_load_starts_both_tasks_before_awaiting_and_keeps_registry_on_language_error() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	initialize(mut h)
	h.markdown_error = true
	view := load(7, &workspace, mut h) or { panic(err) }
	assert h.log[..5] == ['register:ChannelView', 'start-markdown', 'start-buffer:7', 'await-buffer',
		'await-markdown']
	assert 'error:markdown absent' in h.log && 'registry:1:40' in h.log
	assert 'language:1:Markdown' !in h.log
	assert 'ack:7:2:2' in h.log && 'ack-buffer:1' in h.log
	assert workspace.strong_count() == 1
	assert view.focus_handle() == 1102
	assert 'configure:102:1:false:false:false' in h.log
	h.buffer_error = true
	if _ := load(7, &workspace, mut h) {
		assert false
	} else {
		assert err.msg() == 'offline'
	}
}

fn test_link_focus_matches_first_slug_and_retries_only_after_reparse() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	mut view := load(7, &workspace, mut h) or { panic(err) }
	h.outline = [OutlineItem{ text: 'Hello World', start: DisplayPoint{2, 0} },
		OutlineItem{ text: 'hello world', start: DisplayPoint{9, 0} }]
	view.focus_position_from_link('HELLO-WORLD', true, mut h)
	assert h.selected == [DisplayPoint{2, 0}]
	assert view.reparse_subscription == none
	view.focus_position_from_link('Later', true, mut h)
	assert view.reparse_subscription != none
	view.on_editor_event(.remote_selection, mut h)
	assert view.reparse_subscription != none
	h.outline << OutlineItem{ text: 'Later', start: DisplayPoint{12, 1} }
	view.on_editor_event(.reparsed, mut h)
	assert h.selected == [DisplayPoint{2, 0}, DisplayPoint{12, 1}]
	assert view.reparse_subscription == none && view.pending_position == none
	assert h.leases[1].upgrade() == none
	view.focus_position_from_link('Absent', true, mut h)
	view.on_editor_event(.local_selection, mut h)
	assert view.reparse_subscription == none
	view.focus_position_from_link('Absent', false, mut h)
	assert view.reparse_subscription == none
	view.focus_position_from_link('Absent', true, mut h)
	view.on_editor_event(.edited, mut h)
	assert view.reparse_subscription == none
}

fn test_copy_link_uses_closest_preceding_heading_and_weak_workspace() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	view := load(7, &workspace, mut h) or { panic(err) }
	h.outline = [OutlineItem{ text: 'First Heading', start: DisplayPoint{2, 4} },
		OutlineItem{ text: 'Second Heading', start: DisplayPoint{9, 0} }]
	view.copy_link_for_position(DisplayPoint{2, 3}, mut h)
	assert h.clipboard_text == 'zed://channel/7/notes'
	h.selection = DisplayPoint{9, 0}
	view.copy_link(mut h)
	assert h.clipboard_text == 'zed://channel/7/notes#Second-Heading'
	assert h.toasts == ['10:Link copied to clipboard', '10:Link copied to clipboard']
	assert workspace.strong_count() == 1
	h.channel_data = none
	view.copy_link_for_position(DisplayPoint{50, 0}, mut h)
	assert h.toasts.len == 2
	assert h.clipboard_text == 'zed://channel/7/notes#Second-Heading'
}

fn test_heading_links_preserve_full_unicode_lowercase() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	mut view := load(7, &workspace, mut h) or { panic(err) }
	h.outline = [OutlineItem{ text: 'ΟΣ', start: DisplayPoint{1, 0} },
		OutlineItem{ text: 'İstanbul', start: DisplayPoint{5, 0} }]
	view.focus_position_from_link('ος', true, mut h)
	view.focus_position_from_link('İSTANBUL', true, mut h)
	assert h.selected == [DisplayPoint{1, 0}, DisplayPoint{5, 0}]
	assert unicode_lowercase('İ') == 'i\u0307'
	assert unicode_lowercase('ΟΣ') == 'ος'
}

fn test_events_acknowledge_only_focused_edits_and_change_connection_state() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	mut view := load(7, &workspace, mut h) or { panic(err) }
	h.log.clear()
	view.handle_channel_buffer_event(.disconnected, mut h)
	assert h.read_only && h.log == ['notify:102']
	view.handle_channel_buffer_event(.connected, mut h)
	assert !h.read_only
	view.handle_channel_buffer_event(.channel_changed, mut h)
	assert 'editor-event:102:title_changed' in h.log
	view.handle_channel_buffer_event(.buffer_edited, mut h)
	assert 'latest:7:2:2' in h.log
	h.focused = true
	view.handle_channel_buffer_event(.buffer_edited, mut h)
	assert h.log[h.log.len - 2..] == ['ack:7:2:2', 'ack-buffer:1']
	before := h.log.len
	view.handle_channel_buffer_event(.collaborators_changed, mut h)
	assert h.log.len == before
	view.forward_editor_event(.edited, mut h)
	assert h.log.last() == 'view-event:101:edited'
}

fn test_tab_labels_visibility_and_split_entity_ownership() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	view := arc.new(load(7, &workspace, mut h) or { panic(err) })
	assert view.get().tab_content_text(mut h) == 'Design'
	assert view.get().tab_icon(mut h) or { '' } == 'Hash'
	h.info[1] = BufferSnapshot{ remote_id: 90, channel_id: 7, read_only: true }
	assert view.get().tab_content_text(mut h) == 'Design - read-only'
	h.info[1] = BufferSnapshot{ remote_id: 90, channel_id: 7, connected: false }
	assert view.get().tab_content_text(mut h) == 'Design - disconnected'
	h.channel_data = arc.new(Channel{ id: 7, name: 'Secret', visibility: .members })
	assert view.get().tab_icon(mut h) or { '' } == 'Lock'
	label := view.get().tab_content(true, 'accent', mut h)
	assert label.italic && label.name == 'Secret' && label.color == 'accent'
	other := view.get().clone_on_split(mut h)
	assert arc.ptr_eq(&view.get().channel_buffer, &other.channel_buffer)
	assert view.get().editor.get().id != other.editor.get().id
	alias := view.get().act_as_type(.channel_view, &view) or { panic('missing alias') }
	assert alias.view != none && view.strong_count() == 2
	assert view.get().act_as_type(.other, &view) == none
	h.channel_data = none
	assert view.get().tab_content_text(mut h) == '<unknown> - disconnected'
	assert view.get().tab_icon(mut h) == none
}

fn test_open_reuses_identical_buffers_and_replaces_disconnected_entities_in_place() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	first := open_in_pane(7, none, 12, &workspace, mut h) or { panic(err) }
	h.entries << PaneEntry{ view: first.clone(), buffer: h.buffers[0].clone(), remote_buffer_id: 90, index: 4 }
	second := open_in_pane(7, 'section', 12, &workspace, mut h) or { panic(err) }
	assert arc.ptr_eq(&first, &second)
	assert h.views.len == 1
	assert 'focus:101:section:true' in h.log
	h.buffer_index = 1
	replacement := open(7, 'new', &workspace, mut h) or { panic(err) }
	assert !arc.ptr_eq(&first, &replacement)
	assert h.views.len == 2
	assert 'close:12:101:skip' in h.log
	assert 'add:12:${replacement.get().id}:4' in h.log
	assert h.log[h.log.len - 2..] == ['telemetry:7', 'add:12:${replacement.get().id}:-1']
	h.pane_error = true
	if _ := open_in_pane(7, none, 12, &workspace, mut h) {
		assert false
	} else {
		assert err.msg() == 'pane gone'
	}
}

fn test_follow_state_consumes_only_channel_variant_and_awaits_editor_update() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	mut state := ViewStateSlot{ value: ViewState{ kind: .other, opaque: [u8(4)] } }
	assert from_state_proto(&workspace, 55, mut state, mut h) == none
	assert state.value != none && h.log.len == 0
	state.replace(ViewState{ kind: .channel_view, channel_id: 7, editor: EditorState{ selections: [Selection{2, 5}], pending_selection: Selection{7, 8}, scroll_top_anchor: 19, scroll_x: 1.25, scroll_y: 6.5 } })
	task := from_state_proto(&workspace, 55, mut state, mut h) or { panic('missing load task') }
	assert state.value == none
	assert h.log == ['start-markdown', 'start-buffer:7']
	assert workspace.strong_count() == 1
	_ = task.complete(mut h) or { panic(err) }
	assert h.views[0].remote_id() or { u64(0) } == 55
	assert h.update_calls.len == 1 && h.update_calls[0].kind == .editor
	update := h.update_calls[0].editor or { panic('missing editor update') }
	assert update.selections == [Selection{2, 5}]
	assert update.pending_selection or { Selection{} } == Selection{7, 8}
	assert update.scroll_top_anchor or { u64(0) } == 19
	assert update.scroll_x == 1.25 && update.scroll_y == 6.5
	state.replace(ViewState{ kind: .channel_view, channel_id: 7, editor: EditorState{} })
	failed := from_state_proto(&workspace, 56, mut state, mut h) or { panic('missing task') }
	h.update_error = true
	if _ := failed.complete(mut h) {
		assert false
	} else {
		assert err.msg() == 'invalid anchor'
	}
	assert h.views.len == 1
}

fn test_protocol_delegates_preserve_variant_and_connected_dedup_policy() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	view := load(7, &workspace, mut h) or { panic(err) }
	h.editor_proto = ViewState{ kind: .editor, editor: EditorState{ selections: [Selection{1, 3}] } }
	state := view.to_state_proto(mut h) or { panic('missing state') }
	assert state.kind == .channel_view && state.channel_id == 7 && state.editor != none
	h.editor_proto = ViewState{ kind: .other, opaque: [u8(9)] }
	without_editor := view.to_state_proto(mut h) or { panic('missing state') }
	assert without_editor.editor == none
	h.buffer_index = 1
	other := load(7, &workspace, mut h) or { panic(err) }
	assert other.dedup(&view, mut h) or { Dedup.replace_existing } == .keep_existing
	h.info[1] = BufferSnapshot{ remote_id: 90, channel_id: 7, connected: false }
	assert view.to_state_proto(mut h) == none
	assert other.dedup(&view, mut h) or { Dedup.keep_existing } == .replace_existing
	h.info[1] = BufferSnapshot{ remote_id: 90, channel_id: 8 }
	assert other.dedup(&view, mut h) == none
	view.apply_update_proto(&view.project, UpdateVariant{ kind: .other, opaque: [u8(8)] }, mut h) or { panic(err) }
	assert h.update_calls[0].opaque == [u8(8)]
	mut update := EditorUpdateSlot{}
	assert view.add_event_to_update_proto(.local_selection, mut update, mut h)
	assert update.value != none
	view.set_leader_id(42, mut h)
	assert h.leader or { u64(0) } == 42
	assert to_follow_event(.local_selection, mut h) or { 0 } == 7
	assert !view.is_project_item() && view.show_toolbar() && view.can_split()
	assert view.navigate(Navigation{ payload: 'back' }, mut h)
	view.deactivated(mut h)
	view.set_nav_history(['path'], mut h)
	assert 'navigate:102:back' in h.log && 'deactivate:102' in h.log && 'history:102:1' in h.log
}

fn test_collaboration_read_views_share_state_and_names_filter_collaborators() {
	state := arc.new(CollaborationState{
		collaborators:       {
			u64(1): Collaborator{ user_id: 8, replica_id: 20 }
			u64(2): Collaborator{ user_id: 9, replica_id: 21 }
		}
		participant_indices: {
			u64(8): 2
			u64(9): 3
		}
		names:               {
			u64(8):  'Ada'
			u64(10): 'Unrelated'
		}
	})
	hub := ChannelBufferCollaborationHub{ state: state.clone() }
	collaborators := hub.collaborators()
	assert (collaborators.get(1) or { panic('missing peer') }).replica_id == 20
	assert collaborators.get(100) == none && collaborators.len() == 2
	indices := hub.user_participant_indices()
	assert indices.get(9) or { 0 } == 3
	assert indices.get(100) == none && indices.len() == 2
	assert hub.user_names() == {
		u64(8): 'Ada'
	}
	assert state.strong_count() == 4
}

fn test_retained_read_views_outlive_hub_and_release_shared_state() {
	weak := scoped_read_views()
	assert weak.upgrade() == none
}

fn scoped_read_views() arc.Weak[CollaborationState] {
	state := arc.new(CollaborationState{ collaborators: {
		u64(1): Collaborator{ user_id: 8, replica_id: 20 }
	}, participant_indices: {
		u64(8): 3
	} })
	weak := state.downgrade()
	exercise_retained_reads(&state)
	assert state.strong_count() == 1
	return weak
}

fn exercise_retained_reads(state &arc.Arc[CollaborationState]) {
	people, indices := read_views_from_temporary_hub(state)
	assert state.strong_count() == 3
	assert (people.get(1) or { panic('missing peer') }).user_id == 8
	assert indices.get(8) or { 0 } == 3
	assert people.snapshot()[1].replica_id == 20
	assert indices.snapshot() == {
		u64(8): 3
	}
}

fn read_views_from_temporary_hub(state &arc.Arc[CollaborationState]) (CollaboratorsView, ParticipantIndicesView) {
	hub := ChannelBufferCollaborationHub{ state: state.clone() }
	return hub.collaborators(), hub.user_participant_indices()
}

fn test_owned_subscriptions_and_weak_context_callbacks_expire_on_view_drop() {
	mut h := new_test_host()
	workspace := arc.new(WorkspaceIdentity{ id: 10 })
	create_then_drop_view(&workspace, mut h)
	assert h.leases.len == 2
	assert h.leases[0].upgrade() == none && h.leases[1].upgrade() == none
	assert h.weak_owners[0].upgrade() == none
	assert workspace.strong_count() == 1
}

fn create_then_drop_view(workspace &arc.Arc[WorkspaceIdentity], mut h TestHost) {
	mut view := load(7, workspace, mut h) or { panic(err) }
	view.focus_position_from_link('later', true, mut h)
	view.copy_link(mut h)
	assert workspace.strong_count() == 1
}
