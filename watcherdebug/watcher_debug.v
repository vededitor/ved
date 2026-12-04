// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/zed/src/watcher_debug.rs.
module watcherdebug

import sync.arc

/// Open an app-wide recording of raw local filesystem watcher events.
pub struct DebugFilesystemWatching implements Copy {}

pub const exclusion_scope = 'Patterns Zed skips when scanning your open local projects. Excluded files may still produce watcher events.'
pub enum WatcherTab { raw_events watch_roots scan_exclusions }
pub const all_tabs = [WatcherTab.raw_events, .watch_roots, .scan_exclusions]!

pub fn init(app_state arc.Arc[NativeHandle], mut host Host) {
	host.register_action(OpenWatcherAction{app_state:app_state})
}
pub fn (action &OpenWatcherAction) invoke(mut host Host) {
	if existing := host.existing_watcher_window() {
		host.activate_and_focus(existing.get().id) or { message:=err.msg(); host.log_error(&message) }
		return
	}
	host.open_window(WindowOptions{display_id:host.active_display()},action.app_state.clone()) or { message:=err.msg(); host.log_error(&message) }
}
pub fn (tab WatcherTab) label() string { return match tab { .raw_events {'Raw Events'} .watch_roots {'Watch Roots'} .scan_exclusions {'Scan Exclusions'} } }
pub fn (tab WatcherTab) description() string {
	return match tab {
		.raw_events { 'Raw watcher notifications, oldest first. Times are shown in your local time zone.' }
		.watch_roots { 'Live native and polling watch roots across the app.' }
		.scan_exclusions { exclusion_scope }
	}
}
pub fn (tab WatcherTab) empty_message() string {
	return match tab { .raw_events {'Waiting for filesystem watcher events…'} .watch_roots {'No watch roots.'} .scan_exclusions {'No local projects are open.'} }
}
pub fn format_event(event &WatchDiagnosticEvent, mut host Host) string {
	mut timestamp := '--:--:--.---'
	if event.timestamp_unix_millis.hi == 0 && event.timestamp_unix_millis.lo <= u64(0x7fffffffffffffff) {
		if clock := host.local_clock(i64(event.timestamp_unix_millis.lo)) {
			timestamp = '${clock.hour:02}:${clock.minute:02}:${clock.second:02}.${clock.millisecond:03}'
		}
	}
	mut name := if event.rescan { 'Rescan' } else if event.event_kind != none { event.event_kind.clone() } else { event.operation.clone() }
	if index := name.index('(') { name = name[..index] }
	name = name.to_lower()
	mut row := '${timestamp}  ${name}'
	for path in event.paths { row += '  ${path}' }
	return row
}
pub fn create_editor(tab WatcherTab, text string, mut host Host) arc.Arc[NativeHandle] {
	return host.create_editor(text,EditorOptions{placeholder:tab.empty_message()})
}
pub fn update_editor_text(editor &arc.Arc[NativeHandle], text string, mut host Host) u64 {
	normalized := host.normalize_line_endings(&text)
	previous := host.editor_text(editor.get().id)
	if previous == normalized { return 0 }
	edits := host.text_diff(&previous,&normalized)
	mut edited_bytes := u64(0)
	for edit in edits { edited_bytes += edit.end - edit.start + u64(edit.text.len) }
	host.edit_buffer(editor.get().id,edits)
	return edited_bytes
}
pub fn worktree_exclusions(app_state &arc.Arc[NativeHandle], mut host Host) []WorktreeExclusions {
	mut seen := map[u64]bool{}
	mut exclusions := []WorktreeExclusions{}
	workspaces := host.workspaces(app_state.get().id)
	for workspace in workspaces {
		if !workspace.live { continue }
		for worktree in workspace.worktrees {
			if worktree.entity_id in seen { continue }
			seen[worktree.entity_id] = true
			if !worktree.local { continue }
			exclusions << WorktreeExclusions{root:worktree.root.clone(),file_scan_exclusions:worktree.file_scan_exclusions.clone()}
		}
	}
	exclusions.sort(a.root < b.root)
	return exclusions
}

pub struct WatcherDebug {
mut:
	app_state arc.Arc[NativeHandle]
	recording []arc.Arc[NativeHandle]
	snapshot []WatchSnapshot
	active_tab WatcherTab
	editors []arc.Arc[NativeHandle]
	editor_edit_bytes [3]u64
	event_lengths []u64
	save_error ?string
	saving bool
	poll_task arc.Arc[NativeHandle]
}
pub fn new_view(app_state arc.Arc[NativeHandle], owner &arc.Arc[NativeHandle], mut host Host) WatcherDebug {
	mut editors := []arc.Arc[NativeHandle]{}
	for tab in all_tabs { editors << create_editor(tab,'',mut host) }
	mut recordings := []arc.Arc[NativeHandle]{}
	if recording := host.record_watcher_diagnostics(app_state.get().id) { recordings << recording }
	poll_task := host.spawn_poll(PollJob{owner:owner.downgrade()})
	mut view := WatcherDebug{app_state:app_state,recording:recordings,editors:editors,poll_task:poll_task}
	view.refresh(mut host)
	return view
}
pub fn (job PollJob) run(mut host Host) {
	defer { drop_owned(job) }
	for {
		host.wait_millis(250)
		owner := job.owner.upgrade() or { return }
		host.poll_view(owner.get().id) or { return }
	}
}
pub fn (mut view WatcherDebug) poll(owner_id u64, mut host Host) {
	view.refresh(mut host)
	view.compact_editors(owner_id,mut host)
	host.notify(owner_id)
}
pub fn (mut view WatcherDebug) refresh(mut host Host) {
	mut snapshots := []WatchSnapshot{}
	mut watch_roots := ''
	if view.recording.len > 0 {
		snapshot := host.recording_snapshot(view.recording[0].get().id)
		view.refresh_events(&snapshot,mut host)
		for watcher in snapshot.watchers {
			cooldown := if watcher.cooldown_remaining_millis != none { 'Some(${watcher.cooldown_remaining_millis.str()})' } else { 'None' }
			watch_roots += '${watcher.backend.debug_name()}: recursive=${watcher.recursive}, cooldown remaining=${cooldown} ms\n'
			for root in watcher.roots { watch_roots += '  ${root.path} (${root.registrations} registrations)\n' }
		}
		snapshots << snapshot
	}
	view.snapshot = snapshots
	view.editor_edit_bytes[1] += update_editor_text(&view.editors[1],watch_roots,mut host)
	mut scan_exclusions := ''
	exclusions := worktree_exclusions(&view.app_state,mut host)
	for worktree in exclusions {
		scan_exclusions += worktree.root + '\n'
		if worktree.file_scan_exclusions.len == 0 { scan_exclusions += '  (none)\n' }
		for pattern in worktree.file_scan_exclusions { scan_exclusions += '  ${pattern}\n' }
	}
	view.editor_edit_bytes[2] += update_editor_text(&view.editors[2],scan_exclusions,mut host)
}
pub fn (mut view WatcherDebug) refresh_events(snapshot &WatchSnapshot, mut host Host) {
	previous_dropped := if view.snapshot.len > 0 { view.snapshot[0].dropped_events } else { u64(0) }
	dropped := if snapshot.dropped_events > previous_dropped { snapshot.dropped_events - previous_dropped } else { u64(0) }
	removed := if dropped > u64(view.event_lengths.len) { view.event_lengths.len } else { int(dropped) }
	mut removed_bytes := u64(0)
	for _ in 0 .. removed { removed_bytes += view.event_lengths.pop_left() }
	retained := view.event_lengths.len
	mut appended := ''
	for index in retained .. snapshot.events.len {
		formatted := format_event(snapshot.events[index].get(),mut host) + '\n'
		line := host.normalize_line_endings(&formatted)
		view.event_lengths << u64(line.len)
		appended += line
	}
	if removed_bytes == 0 && appended.len == 0 { return }
	view.editor_edit_bytes[0] += removed_bytes + u64(appended.len)
	length := host.editor_length(view.editors[0].get().id)
	// Keep anchors in retained events intact when the recording rolls over.
	host.edit_buffer(view.editors[0].get().id,[BufferEdit{start:0,end:removed_bytes,text:''},BufferEdit{start:length,end:length,text:appended}])
}
pub fn (mut view WatcherDebug) compact_editors(owner_id u64, mut host Host) {
	for tab in all_tabs {
		index := int(tab)
		length := host.editor_length(view.editors[index].get().id)
		doubled := if length > u64(0x7fffffffffffffff) { u64(0xffffffffffffffff) } else { length * 2 }
		threshold := if doubled > 64 * 1024 { doubled } else { u64(64 * 1024) }
		if view.editor_edit_bytes[index] < threshold { continue }
		// Deletions leave CRDT tombstones and undo history behind. Replacing
		// the editor releases that storage without invalidating live selections.
		state := host.editor_state(view.editors[index].get().id)
		editor := create_editor(tab,state.text,mut host)
		host.restore_editor(editor.get().id,state.selections,state.scroll_position,state.focused)
		view.editors[index] = editor
		view.editor_edit_bytes[index] = 0
		host.notify(owner_id)
	}
}
pub fn (view &'a WatcherDebug) editor['a](tab WatcherTab) &'a arc.Arc[NativeHandle] { return &view.editors[int(tab)] }
pub fn (mut view WatcherDebug) select_tab(tab WatcherTab, owner_id u64, mut host Host) {
	view.active_tab = tab
	focus := view.focus_handle(mut host)
	host.focus(focus.get().id)
	host.notify(owner_id)
}
pub fn (mut view WatcherDebug) save(owner &arc.Arc[NativeHandle], mut host Host) {
	if view.recording.len == 0 { return }
	watcher := host.recording_snapshot(view.recording[0].get().id)
	exclusions := worktree_exclusions(&view.app_state,mut host)
	zed_version := host.zed_version()
	os_name := host.os_name()
	directory := host.home_directory()
	filename := 'filesystem-watcher.json'
	prompt := host.prompt_for_new_path(&directory,&filename)
	filesystem := host.filesystem(view.app_state.get().id)
	view.saving = true
	view.save_error = none
	host.notify(owner.get().id)
	host.spawn_save(SaveJob{owner:owner.downgrade(),filesystem:filesystem,path_prompt:prompt,watcher:watcher,worktree_scan_exclusions:exclusions,zed_version:zed_version,os_name:os_name})
}
pub fn (job SaveJob) run(mut host Host) {
	defer { drop_owned(job) }
	mut error_message := ?string(none)
	job.write_export(mut host) or { error_message = 'Save failed: ${err.msg()}' }
	owner := job.owner.upgrade() or { return }
	host.finish_save(owner.get().id,error_message) or { message:=err.msg(); host.log_error(&message) }
}
fn (job &SaveJob) write_export(mut host Host) ! {
	selection := host.await_path(job.path_prompt.get().id)!
	if selection.path == none { return }
	path := selection.path.clone()
	export := Export{zed_version:job.zed_version.clone(),os_name:job.os_name.clone(),os_version:host.os_version(),watcher:job.watcher.clone(),worktree_scan_exclusions:job.worktree_scan_exclusions.clone(),exclusion_scope:exclusion_scope}
	contents := export.to_json()
	host.write_file(job.filesystem.get().id,&path,&contents)!
}
pub fn (mut view WatcherDebug) finish_save(owner_id u64, error_message ?string, mut host Host) {
	view.saving = false
	view.save_error = error_message
	host.notify(owner_id)
}
pub fn (view &WatcherDebug) focus_handle(mut host Host) arc.Arc[NativeHandle] { return host.editor_focus(view.editors[int(view.active_tab)].get().id) }
pub fn (view &WatcherDebug) render() RenderedView {
	mut tabs := []TabView{}
	for tab in all_tabs {
		position := match tab { .raw_events {'First'} .watch_roots {'Middle'} .scan_exclusions {'Last'} }
		comparison := if int(tab) < int(view.active_tab) { -1 } else if int(tab) > int(view.active_tab) { 1 } else { 0 }
		tabs << TabView{label:tab.label(),position:position,comparison:comparison,selected:view.active_tab==tab,action:tab}
	}
	mut error_text := ?string(none)
	if view.save_error != none { error_text = view.save_error.clone() }
	return RenderedView{tabs:tabs,description:view.active_tab.description(),error_text:error_text,editor:view.editors[int(view.active_tab)].clone(),save_disabled:view.saving || view.recording.len == 0}
}
