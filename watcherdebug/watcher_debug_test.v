// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module watcherdebug

import sync.arc
import math.unsigned

struct TestRelease implements Drop {}
fn (mut _ TestRelease) release(_ u64) {}
fn (mut _ TestRelease) drop() {}
fn handle(id u64) arc.Arc[NativeHandle] { return native_handle(id,TestRelease{}) }
struct TestHost {
mut:
	clock_valid bool = true
	existing bool
	recording bool = true
	next_id u64 = 100
	texts map[u64]string
	options []EditorOptions
	actions []OpenWatcherAction
	polls []PollJob
	saves []SaveJob
	opened []WindowOptions
	logs []string
	last_edits []BufferEdit
	snapshot WatchSnapshot
	worktrees []WorktreeInfo
	restores int
	restored_selections []Selection
	focused u64
	path ?string = '/tmp/watcher.json'
	save_failure bool
	prompt_failure bool
	saved string
	finished []string
	notified int
}
fn (mut h TestHost) register_action(action OpenWatcherAction) { h.actions << action }
fn (mut h TestHost) local_clock(_ i64) ?LocalClock {
	if !h.clock_valid { return none }
	return LocalClock{hour:14,minute:5,second:6,millisecond:7}
}
fn (mut h TestHost) existing_watcher_window() ?arc.Arc[NativeHandle] { if h.existing { return handle(999) }; return none }
fn (mut h TestHost) activate_and_focus(id u64) ! { h.focused = id }
fn (mut h TestHost) active_display() ?u64 { return u64(42) }
fn (mut h TestHost) open_window(options WindowOptions, _ arc.Arc[NativeHandle]) ! { h.opened << options }
fn (mut h TestHost) create_editor(text string, options EditorOptions) arc.Arc[NativeHandle] {
	h.next_id++
	h.texts[h.next_id] = text
	h.options << options
	return handle(h.next_id)
}
fn (mut h TestHost) editor_text(id u64) string { return h.texts[id].clone() }
fn (mut h TestHost) normalize_line_endings(text &string) string { return text.replace('\r\n','\n').replace('\r','\n') }
fn (mut h TestHost) text_diff(previous &string, current &string) []BufferEdit {
	return [BufferEdit{start:0,end:u64(previous.len),text:current.clone()}]
}
fn (mut h TestHost) edit_buffer(id u64, edits []BufferEdit) {
	mut next := h.texts[id].clone()
	for back in 0 .. edits.len {
		edit := &edits[edits.len - 1 - back]
		next = next[..int(edit.start)] + edit.text + next[int(edit.end)..]
	}
	h.texts[id] = next
	h.last_edits = edits
}
fn (mut h TestHost) workspaces(_ u64) []WorkspaceInfo {
	mut worktrees := []WorktreeInfo{}
	for item in h.worktrees { worktrees << item.clone() }
	return [WorkspaceInfo{live:true,worktrees:worktrees}]
}
fn (mut h TestHost) record_watcher_diagnostics(_ u64) ?arc.Arc[NativeHandle] { if h.recording { return handle(8) };return none }
fn (mut h TestHost) recording_snapshot(_ u64) WatchSnapshot { return h.snapshot.clone() }
fn (mut h TestHost) spawn_poll(job PollJob) arc.Arc[NativeHandle] { h.polls << job;return handle(9) }
fn (mut h TestHost) wait_millis(duration u64) { h.logs << 'wait:${duration}' }
fn (mut h TestHost) poll_view(_ u64) ! { return error('view released') }
fn (mut h TestHost) editor_length(id u64) u64 { return u64(h.texts[id].len) }
fn (mut h TestHost) editor_state(id u64) EditorState {
	return EditorState{text:h.texts[id].clone(),selections:[Selection{id:1,start:2,end:4}],scroll_position:ScrollPosition{x:3,y:4},focused:true}
}
fn (mut h TestHost) restore_editor(_ u64, selections []Selection, scroll ScrollPosition, focused bool) {
	h.restores++
	h.restored_selections = selections
	assert scroll.y == 4 && focused
}
fn (mut h TestHost) editor_focus(id u64) arc.Arc[NativeHandle] { return handle(id + 1000) }
fn (mut h TestHost) focus(id u64) { h.focused = id }
fn (mut h TestHost) notify(_ u64) { h.notified++ }
fn (mut h TestHost) zed_version() string { return '1.2.3' }
fn (mut h TestHost) os_name() string { return 'Linux' }
fn (mut h TestHost) os_version() string { return 'test' }
fn (mut h TestHost) home_directory() string { return '/home/test' }
fn (mut h TestHost) prompt_for_new_path(directory &string, filename &string) arc.Arc[NativeHandle] {
	assert *directory == '/home/test' && *filename == 'filesystem-watcher.json'
	return handle(10)
}
fn (mut h TestHost) await_path(_ u64) !PathSelection {
	if h.prompt_failure { return error('prompt failed') }
	mut path := ?string(none)
	if h.path != none { path = h.path.clone() }
	return PathSelection{path:path}
}
fn (mut h TestHost) filesystem(_ u64) arc.Arc[NativeHandle] { return handle(11) }
fn (mut h TestHost) write_file(_ u64, path &string, contents &string) ! {
	assert *path == '/tmp/watcher.json'
	if h.save_failure { return error('disk failed') }
	h.saved = contents.clone()
}
fn (mut h TestHost) spawn_save(job SaveJob) { h.saves << job }
fn (mut h TestHost) finish_save(_ u64, error_message ?string) ! {
	if error_message != none { h.finished << error_message.clone() } else { h.finished << '' }
}
fn (mut h TestHost) log_error(message &string) { h.logs << message.clone() }
fn event(operation string, path string) arc.Arc[WatchDiagnosticEvent] {
	return arc.new(WatchDiagnosticEvent{operation:operation,paths:[path]})
}
fn test_tab_and_event_formatting() {
	mut host := TestHost{}
	event := WatchDiagnosticEvent{timestamp_unix_millis:unsigned.Uint128{lo:1},operation:'event',event_kind:'Create(File)',paths:['/a','/b c']}
	assert format_event(&event,mut host) == '14:05:06.007  create  /a  /b c'
	rescan := WatchDiagnosticEvent{timestamp_unix_millis:unsigned.Uint128{hi:1},operation:'ignored',rescan:true}
	assert format_event(&rescan,mut host) == '--:--:--.---  rescan'
	host.clock_valid = false
	assert format_event(&event,mut host).starts_with('--:--:--.---')
	assert WatcherTab.raw_events.label() == 'Raw Events'
	assert WatcherTab.scan_exclusions.description() == exclusion_scope
	assert WatcherTab.watch_roots.empty_message() == 'No watch roots.'
}
fn test_action_reuses_existing_window_or_opens_centered_window() {
	mut host := TestHost{}
	init(handle(1),mut host)
	action := host.actions.pop()
	action.invoke(mut host)
	assert host.opened.len == 1
	assert host.opened[0].width == 1000 && host.opened[0].height == 700
	assert host.opened[0].display_id or { 0 } == u64(42)
	host.existing = true
	action.invoke(mut host)
	assert host.opened.len == 1 && host.focused == 999
}
fn test_readonly_editor_and_normalized_updates() {
	mut host := TestHost{}
	editor := create_editor(.raw_events,'old',mut host)
	assert host.options[0].read_only && !host.options[0].input_enabled && !host.options[0].modal_editing
	assert host.options[0].hide_minimap && host.options[0].soft_wrap_none
	assert update_editor_text(&editor,'old',mut host) == 0
	assert update_editor_text(&editor,'new\r\nline',mut host) == 11
	assert host.texts[editor.get().id] == 'new\nline'
}
fn test_exclusions_deduplicate_and_sort_local_worktrees() {
	mut host := TestHost{worktrees:[WorktreeInfo{entity_id:1,local:true,root:'/z',file_scan_exclusions:['node_modules']},WorktreeInfo{entity_id:2,local:false,root:'/remote'},WorktreeInfo{entity_id:1,local:true,root:'/duplicate'},WorktreeInfo{entity_id:3,local:true,root:'/a'}]}
	app := handle(1)
	exclusions := worktree_exclusions(&app,mut host)
	assert exclusions.len == 2
	assert exclusions[0].root == '/a' && exclusions[1].root == '/z'
}
fn test_event_rollover_uses_two_edits_to_preserve_retained_anchors() {
	mut host := TestHost{snapshot:WatchSnapshot{events:[event('create','/a'),event('modify','/b')]}}
	owner := handle(2)
	mut view := new_view(handle(1),&owner,mut host)
	id := view.editors[0].get().id
	old := host.texts[id].clone()
	first_length := view.event_lengths[0]
	host.snapshot = WatchSnapshot{dropped_events:1,events:[event('modify','/b'),event('remove','/c')]}
	view.refresh(mut host)
	assert host.texts[id].contains('modify  /b') && host.texts[id].contains('remove  /c')
	assert !host.texts[id].contains('/a')
	assert view.event_lengths.len == 2
	// refresh of unchanged empty roots/exclusions does not replace the event edits.
	assert host.last_edits.len == 2
	assert host.last_edits[0].end == first_length
	assert host.last_edits[1].start == u64(old.len)
}
fn test_compaction_preserves_selection_scroll_focus_and_releases_old_editor() {
	mut host := TestHost{}
	owner := handle(2)
	mut view := new_view(handle(1),&owner,mut host)
	weak := view.editors[0].downgrade()
	view.editor_edit_bytes[0] = 65535
	view.compact_editors(2,mut host)
	assert host.restores == 0
	view.editor_edit_bytes[0]++
	view.compact_editors(2,mut host)
	assert host.restores == 1
	assert host.restored_selections[0].start == 2
	assert weak.upgrade() == none
	assert view.editor_edit_bytes[0] == 0
}
fn test_tabs_render_footer_and_poll_lifetime() {
	mut host := TestHost{}
	mut owner := handle(2)
	mut view := new_view(handle(1),&owner,mut host)
	view.select_tab(.watch_roots,2,mut host)
	assert host.focused == view.editors[1].get().id + 1000
	rendered := view.render()
	assert rendered.tabs.len == 3 && rendered.tabs[1].selected
	assert rendered.footer_flex_none && rendered.content_min_height_zero
	assert rendered.footer_selector == 'watcher-footer'
	assert !rendered.save_disabled
	owner.drop()
	poll := host.polls.pop()
	poll.run(mut host)
	assert host.logs == ['wait:250']
}
fn test_export_success_cancellation_and_errors() {
	mut host := TestHost{}
	owner := handle(2)
	mut view := new_view(handle(1),&owner,mut host)
	view.save(&owner,mut host)
	assert view.saving && view.render().save_disabled
	job := host.saves.pop()
	job.run(mut host)
	assert host.saved.contains('"zed_version": "1.2.3"')
	assert host.saved.contains('"worktree_scan_exclusions": []')
	assert host.finished[0] == ''
	view.finish_save(2,none,mut host)
	assert !view.saving
	host.path = none
	view.save(&owner,mut host)
	cancelled := host.saves.pop()
	cancelled.run(mut host)
	assert host.finished[1] == ''
	host.path = '/tmp/watcher.json'
	host.save_failure = true
	view.save(&owner,mut host)
	failed := host.saves.pop()
	failed.run(mut host)
	assert host.finished[2] == 'Save failed: disk failed'
	view.finish_save(2,'Save failed: disk failed',mut host)
	rendered_error := view.render()
	assert rendered_error.error_text or { '' } == 'Save failed: disk failed'
}
fn test_export_preserves_u128_and_json_string_escaping() {
	export := Export{zed_version:'quote"\n',watcher:WatchSnapshot{started_at_unix_millis:unsigned.Uint128{lo:0,hi:1},events:[event('modify','/café')]},exclusion_scope:exclusion_scope}
	text := export.to_json()
	assert text.contains('18446744073709551616')
	assert text.contains('"zed_version": "quote\\"\\n"')
	assert text.contains('/café')
}
fn test_without_recording_disables_export() {
	mut host := TestHost{recording:false}
	owner := handle(2)
	mut view := new_view(handle(1),&owner,mut host)
	assert view.render().save_disabled
	view.save(&owner,mut host)
	assert host.saves.len == 0
}
