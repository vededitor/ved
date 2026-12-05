// SPDX-License-Identifier: GPL-3.0-or-later
// Typed native boundaries for crates/git_ui/src/text_diff_view.rs.
module textdiffview

import sync.arc

pub const recalculate_diff_debounce_ms = u64(250)

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end   int
}

pub struct AnchorRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct SelectionData {
pub:
	buffer    arc.Arc[NativeHandle]
	range     PointRange
	max_point Point
}

pub struct DiffClipboardData {
pub:
	editor         arc.Arc[NativeHandle]
	clipboard_text string
}

pub enum BufferEvent {
	edited
	language_changed
	reparsed
	other
}

pub enum WatchPoll {
	pending
	changed
	closed
}

pub enum ItemType {
	text_diff_view
	splittable_editor
	editor
	other
}

pub enum ItemEvent {
	close_item
	update_tab
	update_breadcrumbs
	edit
}

pub enum DiffStyle {
	unified
	split
}

pub enum Capability {
	read_only
	read_write
}

pub enum LogLevel {
	warn
	trace
}

pub struct SaveOptions implements Copy {
pub:
	format       bool = true
	force_format bool
	autosave     bool
}

pub struct TabIcon implements Copy {
pub:
	diff  bool = true
	muted bool = true
}

pub struct ProjectPath {
pub:
	worktree_id u64
	path        arc.Arc[string]
}

pub interface ItemEventSink {
mut:
	emit(event ItemEvent)
}

pub interface ProjectItemVisitor {
mut:
	visit(id u64, item &NativeHandle)
}

pub interface NativeRelease {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releasers []NativeRelease
	dropped   bool
}

pub fn native_handle(id u64, release NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, releasers: [release] })
}

@[markused]
fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releasers.len > 0 {
		mut release := handle.releasers.pop()
		release.release(handle.id)
		drop_owned(release)
	}
	unsafe { handle.releasers.free() }
}

fn release_handles(mut handles []arc.Arc[NativeHandle]) {
	for handles.len > 0 {
		mut value := handles.pop()
		value.drop()
	}
}

@[noinit]
pub struct WatchChannel implements Drop {
mut:
	senders   []arc.Arc[NativeHandle]
	receivers []arc.Arc[NativeHandle]
}

pub fn watch_channel(sender arc.Arc[NativeHandle], receiver arc.Arc[NativeHandle]) WatchChannel {
	return WatchChannel{ senders: [sender], receivers: [receiver] }
}

fn (mut channel WatchChannel) take_sender() arc.Arc[NativeHandle] { return channel.senders.pop() }

fn (mut channel WatchChannel) take_receiver() arc.Arc[NativeHandle] {
	return channel.receivers.pop()
}

@[markused]
fn (mut channel WatchChannel) drop() {
	release_handles(mut channel.senders)
	release_handles(mut channel.receivers)
	unsafe {
		channel.senders.free()
		channel.receivers.free()
	}
}

// A detached subscription is owned by the native view context. It retains only
// a weak view identity; apply is called under that view's synchronous update.
pub struct SourceSubscription implements Drop {
pub mut:
	view arc.Weak[NativeHandle]
}

pub fn (subscription &SourceSubscription) apply(event BufferEvent, mut view TextDiffView, mut host Host) bool {
	mut guard := subscription.view.upgrade() or { return false }
	defer { guard.drop() }
	if guard.get().id != view.identity { return false }
	view.on_source_event(event, mut host)
	return true
}

@[markused]
fn (mut subscription SourceSubscription) drop() { subscription.view.drop() }

pub struct SearchableHandle {
pub:
	editor arc.Arc[NativeHandle]
}

pub struct UpdatePoll {
pub:
	ready bool
	// Exactly one owned update when ready, none while pending.
pub mut:
	updates []arc.Arc[NativeHandle]
}

// All external operations are required. No default native implementation is
// supplied; the platform adapter supplies real snapshots, entities and tasks.
pub interface Host {
mut:
	newest_buffer_selection(editor_id u64) ?SelectionData
	buffer_range_in_multibuffer(editor_id u64, buffer_id u64, range PointRange) ?PointRange
	select_source_range(editor_id u64, range PointRange)
	snapshot(buffer_id u64) arc.Arc[NativeHandle]
	snapshot_text(snapshot_id u64) string
	snapshot_point_to_offset(snapshot_id u64, point Point) int
	snapshot_anchor_range_outside(snapshot_id u64, range PointRange) AnchorRange
	anchor_range_to_points(buffer_id u64, range AnchorRange) PointRange
	new_local_buffer(text string) arc.Arc[NativeHandle]
	buffer_language(buffer_id u64) ?arc.Arc[NativeHandle]
	buffer_language_registry(buffer_id u64) ?arc.Arc[NativeHandle]
	set_language_registry(buffer_id u64, registry arc.Arc[NativeHandle])
	set_language(buffer_id u64, language ?arc.Arc[NativeHandle])
	edit_buffer(buffer_id u64, range OffsetRange, text string)
	set_capability(buffer_id u64, capability Capability)
	new_diff(source_snapshot &NativeHandle, clipboard_buffer arc.Arc[NativeHandle]) arc.Arc[NativeHandle]
	set_restore_operations(diff_id u64)
	start_diff_update(diff_id u64, source_snapshot arc.Arc[NativeHandle], base_snapshot arc.Arc[NativeHandle], base_text arc.Arc[string]) arc.Arc[NativeHandle]
	poll_diff_update(task_id u64) UpdatePoll
	set_diff_snapshot(diff_id u64, update arc.Arc[NativeHandle])
	workspace_project(workspace_id u64) arc.Arc[NativeHandle]
	allocate_view_identity() arc.Arc[NativeHandle]
	install_view(identity &NativeHandle, view TextDiffView)
	add_to_active_pane(workspace_id u64, view arc.Arc[NativeHandle], activate bool, focus bool)
	new_multibuffer(capability Capability) arc.Arc[NativeHandle]
	set_excerpts(multibuffer_id u64, buffer arc.Arc[NativeHandle], ranges []PointRange, context_lines u32)
	add_diff(multibuffer_id u64, diff arc.Arc[NativeHandle])
	diff_view_style() DiffStyle
	new_splittable_editor(style DiffStyle, multibuffer arc.Arc[NativeHandle], project arc.Arc[NativeHandle], workspace arc.Arc[NativeHandle]) arc.Arc[NativeHandle]
	set_hidden_unstaged_renderer(editor_id u64)
	new_watch_channel() WatchChannel
	diff_version_matches_source(diff_id u64, buffer_id u64) bool
	send_buffer_changes(sender_id u64) bool
	poll_buffer_changes(receiver_id u64) WatchPoll
	subscribe_source_buffer(buffer_id u64, subscription SourceSubscription)
	source_editor_title(editor_id u64) string
	first_disjoint_selection(editor_id u64) ?PointRange
	singleton_compact_file_path(editor_id u64) ?string
	default_multibuffer_title() string
	spawn_recalculate(task RecalculateTask) arc.Arc[NativeHandle]
	start_timer(milliseconds u64) arc.Arc[NativeHandle]
	poll_timer(timer_id u64) bool
	// Schedule another poll of the current task even if it returns pending.
	// The scheduler must not discard this wake while the task is still polling.
	wake_current_task()
	focus_handle(editor_id u64) arc.Arc[NativeHandle]
	editor_item_events(event &NativeHandle, mut sink ItemEventSink)
	deactivate_editor(editor_id u64)
	rhs_editor(editor_id u64) arc.Arc[NativeHandle]
	for_each_project_item(editor_id u64, mut visitor ProjectItemVisitor)
	active_project_path(editor_id u64) ?ProjectPath
	set_editor_nav_history(editor_id u64, history arc.Arc[NativeHandle])
	navigate_editor(editor_id u64, data arc.Arc[NativeHandle]) bool
	editor_added_to_workspace(editor_id u64, workspace_id u64)
	editor_can_save(editor_id u64) bool
	save_editor(editor_id u64, options SaveOptions, project arc.Arc[NativeHandle]) arc.Arc[NativeHandle]
	log(level LogLevel, message string)
}
