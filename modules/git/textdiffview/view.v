// SPDX-License-Identifier: GPL-3.0-or-later
//! TextDiffView currently provides a UI for displaying differences between the clipboard and selected text.
module textdiffview

import sync.arc

pub struct TextDiffView implements Drop {
	identity u64
mut:
	diff_editor      arc.Arc[NativeHandle]
	title            arc.Arc[string]
	paths            []arc.Arc[string]
	senders          []arc.Arc[NativeHandle]
	background_tasks []arc.Arc[NativeHandle]
	dropped          bool
}

pub fn open(diff_data &DiffClipboardData, workspace &arc.Arc[NativeHandle], mut host Host) ?OpenTask {
	source_editor := diff_data.editor.clone()
	selection := host.newest_buffer_selection(source_editor.get().id) or {
		host.log(.warn, 'There should always be at least one selection in Zed. This is a bug.')
		return none
	}
	source_buffer := selection.buffer.clone()
	expanded := expand_selection(selection.range, selection.max_point)
	if range := host.buffer_range_in_multibuffer(source_editor.get().id, source_buffer.get().id, expanded) {
		host.select_source_range(source_editor.get().id, range)
	}
	snapshot := host.snapshot(source_buffer.get().id)
	mut clipboard_text := diff_data.clipboard_text.clone()
	if !clipboard_text.ends_with('\n') { clipboard_text += '\n' }
	clipboard := build_clipboard_buffer(clipboard_text, &source_buffer, expanded, mut host)
	diff := host.new_diff(snapshot.get(), clipboard.clone())
	host.set_restore_operations(diff.get().id)
	anchors := host.snapshot_anchor_range_outside(snapshot.get().id, expanded)
	return OpenTask{ captures: [OpenCapture{ source_editor: source_editor, source_buffer: source_buffer, clipboard_buffer: clipboard, diff: diff, workspace: workspace.downgrade(), selection: anchors }] }
}

fn expand_selection(range PointRange, max_point Point) PointRange {
	if range.start == range.end { return PointRange{ start: Point{}, end: max_point } }
	mut end := range.end
	if end.column > 0 {
		next := Point{ row: end.row + 1 }
		end = if point_less(max_point, next) { max_point } else { next }
	}
	return PointRange{ start: Point{ row: range.start.row }, end: end }
}

fn point_less(left Point, right Point) bool {
	return left.row < right.row || (left.row == right.row && left.column < right.column)
}

pub fn build_clipboard_buffer(text string, source_buffer &arc.Arc[NativeHandle], replacement_range PointRange, mut host Host) arc.Arc[NativeHandle] {
	snapshot := host.snapshot(source_buffer.get().id)
	buffer := host.new_local_buffer(host.snapshot_text(snapshot.get().id))
	language := host.buffer_language(source_buffer.get().id)
	if registry := host.buffer_language_registry(source_buffer.get().id) {
		host.set_language_registry(buffer.get().id, registry)
	}
	host.set_language(buffer.get().id, language)
	start := host.snapshot_point_to_offset(snapshot.get().id, replacement_range.start)
	end := host.snapshot_point_to_offset(snapshot.get().id, replacement_range.end)
	host.edit_buffer(buffer.get().id, OffsetRange{ start: start, end: end }, text)
	host.set_capability(buffer.get().id, .read_only)
	return buffer
}

pub fn new_text_diff_view(clipboard_buffer arc.Arc[NativeHandle], source_editor arc.Arc[NativeHandle], source_buffer arc.Arc[NativeHandle], source_range PointRange, diff arc.Arc[NativeHandle], project arc.Arc[NativeHandle], workspace arc.Arc[NativeHandle], identity &arc.Arc[NativeHandle], mut host Host) TextDiffView {
	multibuffer := host.new_multibuffer(.read_write)
	host.set_excerpts(multibuffer.get().id, source_buffer.clone(), [source_range], 0)
	host.add_diff(multibuffer.get().id, diff.clone())
	editor := host.new_splittable_editor(host.diff_view_style(), multibuffer, project, workspace)
	host.set_hidden_unstaged_renderer(editor.get().id)
	mut channel := host.new_watch_channel()
	sender := channel.take_sender()
	receiver := channel.take_receiver()
	if !host.diff_version_matches_source(diff.get().id, source_buffer.get().id) {
		host.send_buffer_changes(sender.get().id)
	}
	host.subscribe_source_buffer(source_buffer.get().id, SourceSubscription{ view: identity.downgrade() })
	title := host.source_editor_title(source_editor.get().id)
	location := selection_location_text(source_editor.get().id, mut host)
	title_location := if text := location { '${title} @ ${text}' } else { title.clone() }
	path := host.singleton_compact_file_path(source_editor.get().id) or { host.default_multibuffer_title() }
	path_location := if text := location { '${path} @ ${text}' } else { path.clone() }
	job := RecalculateTask{ captures: [RecalculateCapture{ diff: diff, source: source_buffer, clipboard: clipboard_buffer, receiver: receiver }] }
	background := host.spawn_recalculate(job)
	return TextDiffView{ identity: identity.get().id, diff_editor: editor, title: arc.new('Clipboard ↔ ${title_location}'), paths: [arc.new('Clipboard ↔ ${path_location}')], senders: [sender], background_tasks: [background] }
}

pub fn (mut view TextDiffView) on_source_event(event BufferEvent, mut host Host) {
	if event in [.edited, .language_changed, .reparsed] && view.senders.len > 0 {
		host.send_buffer_changes(view.senders[0].get().id)
	}
}

pub fn (view &TextDiffView) focus_handle(mut host Host) arc.Arc[NativeHandle] {
	return host.focus_handle(view.diff_editor.get().id)
}

pub fn (_ &TextDiffView) tab_icon() ?TabIcon { return TabIcon{} }

pub fn (view &TextDiffView) tab_content_text(_ uint) arc.Arc[string] { return view.title.clone() }

pub fn (view &TextDiffView) tab_tooltip_text() ?arc.Arc[string] {
	if view.paths.len == 0 { return none }
	return view.paths[0].clone()
}

pub fn to_item_events(event &NativeHandle, mut sink ItemEventSink, mut host Host) {
	host.editor_item_events(event, mut sink)
}

pub fn (_ &TextDiffView) telemetry_event_text() ?string { return 'Selection Diff View Opened' }

pub fn (mut view TextDiffView) deactivated(mut host Host) {
	host.deactivate_editor(view.diff_editor.get().id)
}

pub fn (view &TextDiffView) act_as_type(kind ItemType, self_handle &arc.Arc[NativeHandle], mut host Host) ?arc.Arc[NativeHandle] {
	return match kind {
		.text_diff_view { self_handle.clone() }
		.splittable_editor { view.diff_editor.clone() }
		.editor { host.rhs_editor(view.diff_editor.get().id) }
		.other { return none }
	}
}

pub fn (view &TextDiffView) as_searchable() ?SearchableHandle {
	return SearchableHandle{ editor: view.diff_editor.clone() }
}

pub fn (view &TextDiffView) for_each_project_item(mut visitor ProjectItemVisitor, mut host Host) {
	host.for_each_project_item(view.diff_editor.get().id, mut visitor)
}

pub fn (view &TextDiffView) active_project_path(mut host Host) ?ProjectPath {
	return host.active_project_path(view.diff_editor.get().id)
}

pub fn (mut view TextDiffView) set_nav_history(history arc.Arc[NativeHandle], mut host Host) {
	mut rhs := host.rhs_editor(view.diff_editor.get().id)
	defer { rhs.drop() }
	host.set_editor_nav_history(rhs.get().id, history)
}

pub fn (mut view TextDiffView) navigate(data arc.Arc[NativeHandle], mut host Host) bool {
	return host.navigate_editor(view.diff_editor.get().id, data)
}

pub fn (mut view TextDiffView) added_to_workspace(workspace_id u64, mut host Host) {
	host.editor_added_to_workspace(view.diff_editor.get().id, workspace_id)
}

pub fn (view &TextDiffView) can_save(mut host Host) bool {
	// The editor handles the new buffer, so delegate to it
	return host.editor_can_save(view.diff_editor.get().id)
}

pub fn (mut view TextDiffView) save(options SaveOptions, project arc.Arc[NativeHandle], mut host Host) arc.Arc[NativeHandle] {
	// Delegate saving to the editor, which manages the new buffer
	return host.save_editor(view.diff_editor.get().id, options, project)
}

pub fn selection_location_text(editor_id u64, mut host Host) ?string {
	selection := host.first_disjoint_selection(editor_id) or { return none }
	start := selection.start
	end := selection.end
	if start.row == end.row { return 'L${start.row + 1}:${start.column + 1}-${end.column + 1}' }
	return 'L${start.row + 1}:${start.column + 1}-L${end.row + 1}:${end.column + 1}'
}

pub fn (mut view TextDiffView) render() arc.Arc[NativeHandle] { return view.diff_editor.clone() }

@[markused]
fn (mut view TextDiffView) drop() {
	if view.dropped { return }
	view.dropped = true
	view.diff_editor.drop()
	view.title.drop()
	for view.paths.len > 0 {
		mut path := view.paths.pop()
		path.drop()
	}
	release_handles(mut view.senders)
	release_handles(mut view.background_tasks)
	unsafe {
		view.paths.free()
		view.senders.free()
		view.background_tasks.free()
	}
}
