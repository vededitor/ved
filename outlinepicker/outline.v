// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/outline/src/outline.rs.
module outlinepicker

import math
import sync.arc

fn first_handle['a](owners &'a []arc.Arc[NativeHandle]) &'a arc.Arc[NativeHandle] {
	return &(*owners)[0]
}

fn same_handles(owners &[]arc.Arc[NativeHandle]) bool {
	return arc.ptr_eq(&(*owners)[0], &(*owners)[1])
}

pub fn init(mut host Host) {
	host.observe_outline_editors(EditorObserver{})
	_ = host.install_outline_toggle(GlobalToggleAction{})
}

pub fn (_ &EditorObserver) on_new(editor &arc.Arc[NativeHandle], mut host Host) {
	register_editor(editor, mut host)
}

pub fn (_ &GlobalToggleAction) invoke(view arc.Arc[NativeHandle], mut host Host) {
	dispatch_global_toggle(view, mut host)
}

pub fn dispatch_global_toggle(view arc.Arc[NativeHandle], mut host Host) {
	mut views := [view]
	defer { views = []arc.Arc[NativeHandle]{} }
	editor := host.downcast_editor(first_handle(&views)) or { return }
	toggle(editor, mut host)
}

pub fn register_editor(editor &arc.Arc[NativeHandle], mut host Host) {
	if host.editor_is_full(editor.get().id) {
		host.register_outline_action(editor.get().id, RegisteredToggle{ editor: editor.downgrade() })
	}
}

pub fn (action &RegisteredToggle) invoke(mut host Host) {
	if editor := action.editor.upgrade() {
		toggle(editor, mut host)
	}
}

pub fn toggle(editor arc.Arc[NativeHandle], mut host Host) {
	mut editors := [editor]
	defer { editors = []arc.Arc[NativeHandle]{} }
	mut workspaces := []arc.Arc[NativeHandle]{}
	defer { workspaces = []arc.Arc[NativeHandle]{} }
	workspaces << host.editor_workspace(editors[0].get().id) or { return }
	if host.has_outline_modal(workspaces[0].get().id) {
		host.toggle_outline_modal(workspaces[0].get().id, ModalRequest{ outline: Outline{}, editor: editors.pop() })
		return
	}
	task := outline_for_editor(first_handle(&editors), mut host) or { return }
	host.spawn_outline_toggle(ToggleTask{ workspace: workspaces.pop(), editors: [editors.pop()], outline_task: task })
}

fn (mut task ToggleTask) drop() {
	task.workspace.drop()
	task.editors = []arc.Arc[NativeHandle]{}
	task.outline_task.drop()
}

pub fn complete_toggle(mut task ToggleTask, mut host Host) {
	defer { task.drop() }
	items := complete_outline(mut task.outline_task, mut host)
	if items.len == 0 || !host.window_available() {
		return
	}
	host.toggle_outline_modal(task.workspace.get().id, ModalRequest{
		outline: Outline{ items: items }
		editor:  task.editors.pop()
	})
}

pub fn outline_for_editor(editor &arc.Arc[NativeHandle], mut host Host) ?OutlineTask {
	mut snapshots := [host.editor_snapshot(editor.get().id)]
	defer { snapshots = []Snapshot{} }
	if !snapshots[0].singleton {
		return none
	}
	pending := host.begin_outline(editor.get().id, snapshots[0].buffer_id)
	return OutlineTask{ snapshots: [snapshots.pop()], pending: [pending] }
}

fn (mut task OutlineTask) drop() {
	task.pending = []OutlineSourceTask{}
	task.snapshots = []Snapshot{}
}

fn anchor_range(snapshot &Snapshot, range OffsetRange, mut host Host) ?AnchorRange {
	start := host.anchor_in_buffer(snapshot.handle.get().id, range.start) or { return none }
	end := host.anchor_in_buffer(snapshot.handle.get().id, range.end) or { return none }
	return AnchorRange{ start: start, end: end }
}

// The continuation borrows its uniquely owned task and snapshot. Mandatory
// anchor failures discard the item; optional body/annotation failures stay None.
pub fn complete_outline(mut task OutlineTask, mut host Host) []OutlineItem {
	assert !task.completed, 'outline task is already completed'
	task.completed = true
	defer { task.drop() }
	mut raw := task.pending[0].await_items()
	mut result := []OutlineItem{}
	for raw.len > 0 {
		item := raw.pop_left()
		range := anchor_range(&task.snapshots[0], item.range, mut host) or { continue }
		selection := anchor_range(&task.snapshots[0], item.selection_range, mut host) or { continue }
		source := anchor_range(&task.snapshots[0], item.source_range_for_text, mut host) or { continue }
		mut body := ?AnchorRange(none)
		if body_range := item.body_range {
			body = anchor_range(&task.snapshots[0], body_range, mut host)
		}
		mut annotation := ?AnchorRange(none)
		if annotation_range := item.annotation_range {
			annotation = anchor_range(&task.snapshots[0], annotation_range, mut host)
		}
		result << OutlineItem{
			depth:                 item.depth
			range:                 range
			selection_range:       selection
			source_range_for_text: source
			text:                  item.text
			highlight_ranges:      item.highlight_ranges
			name_ranges:           item.name_ranges
			body_range:            body
			annotation_range:      annotation
		}
	}
	return result
}

pub struct OutlineView {
	view   arc.Arc[NativeHandle]
	picker arc.Arc[NativeHandle]
pub mut:
	delegate OutlineViewDelegate
}

pub struct OutlineViewDelegate {
	outline_view  arc.Weak[NativeHandle]
	active_editor arc.Arc[NativeHandle]
	outline       arc.Arc[Outline]
mut:
	picker               ?arc.Weak[NativeHandle]
	selected_match_index int
	prev_scroll_position ?ScrollPosition
	matches              []OutlineSearchEntry
}

pub fn new_view(outline Outline, editor arc.Arc[NativeHandle], mut host Host) OutlineView {
	project := host.project_for_editor(editor.get().id)
	view := host.create_outline_view()
	mut delegate := new_delegate(view.downgrade(), outline, editor, mut host)
	rem_size := host.rem_size()
	assert rem_size > 0
	picker := host.create_picker(PickerConfig{
		project:         project
		max_height_rems: host.viewport_height() * f32(0.75) / rem_size
		show_scrollbar:  true
	})
	delegate.picker = picker.downgrade()
	return OutlineView{ view: view, picker: picker, delegate: delegate }
}

pub fn new_delegate(view arc.Weak[NativeHandle], outline Outline, editor arc.Arc[NativeHandle], mut host Host) OutlineViewDelegate {
	position := host.scroll_position(editor.get().id)
	return OutlineViewDelegate{
		outline_view:         view
		active_editor:        editor
		outline:              arc.new(outline)
		prev_scroll_position: position
	}
}

pub fn (view &OutlineView) focus_handle(mut host Host) arc.Arc[NativeHandle] {
	return host.picker_focus(view.picker.get().id)
}

pub fn (mut view OutlineView) on_before_dismiss(mut host Host) bool {
	view.delegate.restore_active_editor(mut host)
	return true
}

pub fn (view &OutlineView) render() RenderedOutline {
	return RenderedOutline{ vertical: true, dismiss_on_toggle: true, picker: view.picker.clone() }
}

pub fn (view &OutlineView) on_toggle(mut host Host) {
	// When outline::Toggle is triggered while the outline is open, dismiss it
	host.emit_outline_dismiss(view.view.get().id)
}

pub fn (mut delegate OutlineViewDelegate) restore_active_editor(mut host Host) {
	editor := delegate.active_editor.get().id
	host.clear_row_highlights(editor)
	if position := delegate.prev_scroll_position {
		host.set_scroll_position(editor, position)
	}
}

pub fn (mut delegate OutlineViewDelegate) set_selected_index(ix int, navigate bool, mut host Host) {
	if ix < 0 || ix >= delegate.matches.len {
		delegate.selected_match_index = delegate.matches.len
		return
	}
	delegate.selected_match_index = ix
	if navigate {
		candidate := delegate.matches[ix].candidate_id
		item := &delegate.outline.get().items[candidate]
		editor := delegate.active_editor.get().id
		host.clear_row_highlights(editor)
		host.highlight_rows(editor, item.range, host.editor_highlighted_line_background(), RowHighlightOptions{ autoscroll: true })
		host.request_center_autoscroll(editor)
	}
}

pub fn name() string {
	return 'outline view'
}

pub fn (_ &OutlineViewDelegate) placeholder_text() arc.Arc[string] {
	return arc.new('Search buffer symbols...'.to_owned())
}

pub fn (delegate &OutlineViewDelegate) match_count() int {
	return delegate.matches.len
}

pub fn (delegate &OutlineViewDelegate) selected_index() int {
	return delegate.selected_match_index
}

pub fn (delegate &OutlineViewDelegate) can_select(ix int) bool {
	return ix >= 0 && ix < delegate.matches.len
}

pub fn (mut delegate OutlineViewDelegate) select_match(ix int, mut host Host) {
	delegate.set_selected_index(ix, true, mut host)
}

pub fn (delegate &OutlineViewDelegate) try_get_preview_data_for_match(mut host Host) ?PreviewUpdate {
	if delegate.selected_match_index < 0 || delegate.selected_match_index >= delegate.matches.len {
		return none
	}
	candidate := delegate.matches[delegate.selected_match_index].candidate_id
	outline := delegate.outline.get()
	if candidate < 0 || candidate >= outline.items.len {
		return none
	}
	item := &outline.items[candidate]
	editor := delegate.active_editor.get().id
	mut positions := []ResolvedAnchor{}
	defer { positions = []ResolvedAnchor{} }
	positions << host.resolve_anchor(editor, item.selection_range.start) or { return none }
	positions << host.resolve_anchor(editor, item.selection_range.end) or { return none }
	if positions[0].buffer.get().id != positions[1].buffer.get().id {
		return none
	}
	return PreviewUpdate{
		buffer:       positions[0].buffer.clone()
		anchor_range: AnchorRange{ start: positions[0].anchor, end: positions[1].anchor }
		range:        OffsetRange{ start: positions[0].offset, end: positions[1].offset }
	}
}

// Owned asynchronous capture. Awaiting search never borrows the delegate; the
// resulting completion acquires that borrow only after upgrading the picker.
pub struct MatchTask implements Owned, Drop {
	is_query_empty bool
mut:
	picker    arc.Weak[NativeHandle] @[required]
	completed bool
	pending   []OutlineSearchTask
}

pub struct MatchCompletion {
	picker         arc.Weak[NativeHandle]
	is_query_empty bool
	matches        []OutlineSearchEntry
}

struct EmptyOutlineSearchTask implements Owned, Drop {
mut:
	outline arc.Arc[Outline]
}

fn (mut task EmptyOutlineSearchTask) drop() {
	task.outline.drop()
}

fn (mut task EmptyOutlineSearchTask) await_matches() []OutlineSearchEntry {
	mut matches := []OutlineSearchEntry{cap: task.outline.get().items.len}
	for i in 0 .. task.outline.get().items.len {
		matches << OutlineSearchEntry{ candidate_id: i }
	}
	return matches
}

pub fn (mut delegate OutlineViewDelegate) update_matches(query string, mut host Host) MatchTask {
	empty := query.len == 0
	if empty {
		delegate.restore_active_editor(mut host)
	}
	picker := if delegate.picker != none {
		delegate.picker.clone()
	} else {
		panic('outline delegate has not been bound to a picker')
	}
	pending := if empty {
		OutlineSearchTask(EmptyOutlineSearchTask{ outline: delegate.outline.clone() })
	} else {
		host.begin_outline_search(delegate.outline.clone(), query)
	}
	return MatchTask{
		picker:         picker
		pending:        [pending]
		is_query_empty: empty
	}
}

// A native scheduler invokes this on the worker that owns the task. Dropping
// a pending MatchTask drops its native task and therefore cancels that search.
pub fn complete_match_task(mut task MatchTask) MatchCompletion {
	assert !task.completed, 'outline match task is already completed'
	task.completed = true
	defer { task.pending = []OutlineSearchTask{} }
	matches := task.pending[0].await_matches()
	return MatchCompletion{ picker: task.picker.clone(), is_query_empty: task.is_query_empty, matches: matches }
}

fn (mut task MatchTask) drop() {
	task.pending = []OutlineSearchTask{}
	task.picker.drop()
}

fn total_score_compare(a f64, b f64) int {
	mut left := i64(math.f64_bits(a))
	mut right := i64(math.f64_bits(b))
	left ^= i64(u64(left >> 63) >> 1)
	right ^= i64(u64(right >> 63) >> 1)
	return if left < right {
		-1
	} else if left > right {
		1
	} else {
		0
	}
}

pub fn (mut delegate OutlineViewDelegate) finish_update(task MatchCompletion, mut host Host) {
	mut completions := [task]
	defer { completions = []MatchCompletion{} }
	mut owners := []arc.Arc[NativeHandle]{}
	defer { owners = []arc.Arc[NativeHandle]{} }
	owners << completions[0].picker.upgrade() or { return }
	if delegate.picker == none { return }
	owners << delegate.picker.upgrade() or { return }
	if !same_handles(&owners) {
		return
	}
	delegate.matches = completions[0].matches.clone()
	mut selected := 0
	mut found := false
	if completions[0].is_query_empty {
		editor := delegate.active_editor.get().id
		cursor := host.cursor_offset(editor)
		mut deepest := 0
		for i in 0 .. delegate.matches.len {
			item := &delegate.outline.get().items[delegate.matches[i].candidate_id]
			range := host.range_offsets(editor, item.range)
			if range.start <= cursor && cursor < range.end && (!found || item.depth > deepest) {
				selected = i
				deepest = item.depth
				found = true
			}
		}
	} else {
		mut score := f64(0)
		for i in 0 .. delegate.matches.len {
			entry := &delegate.matches[i]
			if entry.is_match && entry.positions.len > 0 && (!found || total_score_compare(entry.score, score) > 0) {
				selected = i
				score = entry.score
				found = true
			}
		}
	}
	delegate.set_selected_index(selected, !completions[0].is_query_empty, mut host)
}

pub fn (mut delegate OutlineViewDelegate) confirm(mut host Host) {
	delegate.prev_scroll_position = none
	delegate.set_selected_index(delegate.selected_match_index, true, mut host)
	editor := delegate.active_editor.get().id
	if rows := host.first_highlight(editor) {
		host.select_cursor_center_unfold(editor, rows.start)
		host.clear_row_highlights(editor)
		host.focus_editor(editor)
	}
	delegate.dismissed(mut host)
}

pub fn (mut delegate OutlineViewDelegate) dismissed(mut host Host) {
	mut owners := []arc.Arc[NativeHandle]{}
	defer { owners = []arc.Arc[NativeHandle]{} }
	if view := delegate.outline_view.upgrade() {
		owners << view
		host.emit_outline_dismiss(owners[0].get().id)
	}
	delegate.restore_active_editor(mut host)
}

pub fn render_item(item &OutlineItem, ranges &[]OffsetRange, mut host Host) StyledText {
	accent := host.text_accent()
	style := HighlightStyle{ background: Color{ r: accent.r, g: accent.g, b: accent.b, a: 0.3 } }
	mut custom := []Highlight{cap: ranges.len}
	for range in ranges {
		custom << Highlight{ range: *range, style: HighlightStyle{ background: style.background } }
	}
	text_style := host.buffer_text_style()
	highlights := host.combine_highlights(custom, clone_highlights(&item.highlight_ranges))
	return StyledText{ text: item.text.clone(), style: text_style, highlights: highlights }
}

pub fn (delegate &OutlineViewDelegate) render_match(ix int, selected bool, mut host Host) ?ListItem {
	if ix < 0 || ix >= delegate.matches.len {
		return none
	}
	entry := &delegate.matches[ix]
	outline := delegate.outline.get()
	if entry.candidate_id < 0 || entry.candidate_id >= outline.items.len {
		return none
	}
	item := &outline.items[entry.candidate_id]
	ranges := if entry.is_match { entry.ranges.clone() } else { []OffsetRange{} }
	return ListItem{
		id:          ix
		inset:       true
		sparse:      true
		selected:    selected
		text_ui:     true
		indent_rems: f32(item.depth)
		text:        render_item(item, &ranges, mut host)
	}
}
