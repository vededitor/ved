// SPDX-License-Identifier: GPL-3.0-or-later
module watcherdebug

import sync.arc
import math.unsigned

pub interface Release {
mut:
	release(id u64)
	drop()
}
pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releases []Release @[required]
	dropped bool
}
pub fn native_handle(id u64, release Release) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{id:id,releases:[release]})
}
fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releases.len > 0 {
		mut release := handle.releases.pop()
		release.release(handle.id)
		drop_owned(release)
	}
	unsafe { handle.releases.free() }
}

pub enum OsWatcherKind { native poll }
pub fn (backend OsWatcherKind) debug_name() string { return if backend == .native { 'Native' } else { 'Poll' } }
pub struct WatchDiagnosticEvent {
pub:
	timestamp_unix_millis unsigned.Uint128
	backend OsWatcherKind
	operation string
	event_kind ?string
	paths []string
	detail string
	rescan bool
}
pub struct WatchRoot implements IClone {
pub:
	path string
	registrations u64
}
pub struct WatcherSnapshot implements IClone {
pub:
	backend OsWatcherKind
	recursive bool
	roots []WatchRoot
	cooldown_remaining_millis ?unsigned.Uint128
}
pub struct WatchSnapshot {
pub:
	started_at_unix_millis unsigned.Uint128
	captured_at_unix_millis unsigned.Uint128
	capacity u64
	dropped_events u64
	watchers []WatcherSnapshot
	events []arc.Arc[WatchDiagnosticEvent]
}
pub fn (snapshot &WatchSnapshot) clone() WatchSnapshot {
	mut watchers := []WatcherSnapshot{}
	for index in 0 .. snapshot.watchers.len { watchers << snapshot.watchers[index].clone() }
	mut events := []arc.Arc[WatchDiagnosticEvent]{}
	for index in 0 .. snapshot.events.len { events << snapshot.events[index].clone() }
	return WatchSnapshot{started_at_unix_millis:snapshot.started_at_unix_millis,captured_at_unix_millis:snapshot.captured_at_unix_millis,capacity:snapshot.capacity,dropped_events:snapshot.dropped_events,watchers:watchers,events:events}
}
pub struct WorktreeExclusions implements IClone {
pub:
	root string
	file_scan_exclusions []string
}
pub struct WorktreeInfo implements IClone {
pub:
	entity_id u64
	local bool
	root string
	file_scan_exclusions []string
}
pub struct WorkspaceInfo {
pub:
	live bool
	worktrees []WorktreeInfo
}
pub struct Export {
pub:
	zed_version string
	os_name string
	os_version string
	watcher WatchSnapshot
	worktree_scan_exclusions []WorktreeExclusions
	exclusion_scope string
}
pub struct Selection implements Copy {
pub:
	id u64
	start u64
	end u64
	reversed bool
}
pub struct ScrollPosition implements Copy {
pub:
	x f32
	y f32
}
pub struct EditorState {
pub:
	text string
	selections []Selection
	scroll_position ScrollPosition
	focused bool
}
pub struct BufferEdit {
pub:
	start u64
	end u64
	text string
}
pub struct EditorOptions {
pub:
	read_only bool = true
	input_enabled bool
	modal_editing bool
	show_gutter bool
	hide_minimap bool = true
	show_edit_predictions bool
	soft_wrap_none bool = true
	placeholder string
}
pub struct WindowOptions {
pub:
	width f32 = 1000
	height f32 = 700
	centered bool = true
	default_titlebar bool = true
	display_id ?u64
	title string = 'Debug Filesystem Watching'
}
pub struct OpenWatcherAction {
	app_state arc.Arc[NativeHandle]
}
pub struct PollJob {
	owner arc.Weak[NativeHandle]
}
pub struct SaveJob {
	owner arc.Weak[NativeHandle]
	filesystem arc.Arc[NativeHandle]
	path_prompt arc.Arc[NativeHandle]
	watcher WatchSnapshot
	worktree_scan_exclusions []WorktreeExclusions
	zed_version string
	os_name string
}
pub struct TabView {
pub:
	label string
	position string
	comparison int
	selected bool
	action WatcherTab
}
pub struct RenderedView {
pub:
	vertical bool = true
	size_full bool = true
	overflow_hidden bool = true
	background string = 'editor_background'
	text_color string = 'text'
	tab_bar_id string = 'watcher-tabs'
	tabs []TabView
	content_overflow_hidden bool = true
	content_flex_1 bool = true
	content_min_height_zero bool = true
	content_padding int = 3
	content_gap int = 2
	description string
	description_size string = 'Small'
	description_color string = 'Muted'
	error_text ?string
	error_size string = 'Small'
	error_color string = 'Error'
	editor arc.Arc[NativeHandle]
	editor_flex_1 bool = true
	editor_min_height_zero bool = true
	editor_width_full bool = true
	footer_selector string = 'watcher-footer'
	footer_horizontal bool = true
	footer_flex_none bool = true
	footer_justify_end bool = true
	footer_background string = 'elevated_surface_background'
	footer_padding string = 'Base04'
	save_id string = 'save-watcher-json'
	save_label string = 'Export as JSON'
	save_disabled bool
}

// Required adapters for sibling GPUI, filesystem, language/editor and workspace
// APIs. Owned jobs are queued by the executor and released on cancellation.
pub interface Host {
mut:
	register_action(action OpenWatcherAction)
	local_clock(unix_millis i64) ?LocalClock
	existing_watcher_window() ?arc.Arc[NativeHandle]
	activate_and_focus(window_id u64) !
	active_display() ?u64
	open_window(options WindowOptions, app_state arc.Arc[NativeHandle]) !
	create_editor(text string, options EditorOptions) arc.Arc[NativeHandle]
	editor_text(editor_id u64) string
	normalize_line_endings(text &string) string
	text_diff(previous &string, current &string) []BufferEdit
	edit_buffer(editor_id u64, edits []BufferEdit)
	workspaces(app_state_id u64) []WorkspaceInfo
	record_watcher_diagnostics(app_state_id u64) ?arc.Arc[NativeHandle]
	recording_snapshot(recording_id u64) WatchSnapshot
	spawn_poll(job PollJob) arc.Arc[NativeHandle]
	wait_millis(duration u64)
	poll_view(owner_id u64) !
	editor_length(editor_id u64) u64
	editor_state(editor_id u64) EditorState
	restore_editor(editor_id u64, selections []Selection, scroll ScrollPosition, focused bool)
	editor_focus(editor_id u64) arc.Arc[NativeHandle]
	focus(handle_id u64)
	notify(owner_id u64)
	zed_version() string
	os_name() string
	os_version() string
	home_directory() string
	prompt_for_new_path(directory &string, filename &string) arc.Arc[NativeHandle]
	await_path(prompt_id u64) !PathSelection
	filesystem(app_state_id u64) arc.Arc[NativeHandle]
	write_file(filesystem_id u64, path &string, contents &string) !
	spawn_save(job SaveJob)
	finish_save(owner_id u64, error_message ?string) !
	log_error(message &string)
}

pub struct PathSelection {
pub:
 path ?string
}

pub struct LocalClock implements Copy {
pub:
 hour int
 minute int
 second int
 millisecond int
}
