// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepicker

import sync.arc

struct MockRelease {}

fn (mut release MockRelease) release(_ u64) {}

fn mock_handle(id u64) arc.Arc[NativeHandle] {
	return new_native_handle(id, MockRelease{})
}

struct ReadySource {
mut:
	items  []RawOutlineItem
	owners []arc.Arc[NativeHandle]
}

fn (mut source ReadySource) await_items() []RawOutlineItem {
	mut result := []RawOutlineItem{}
	for source.items.len > 0 { result << source.items.pop() }
	result.reverse_in_place()
	return result
}

struct TrackedHandle {
	id   u64
	weak arc.Weak[NativeHandle]
}

struct MockHost {
mut:
	singleton           bool = true
	workspace_exists    bool = true
	modal_open          bool
	full_editor         bool = true
	split_preview       bool
	missing_preview_end bool
	window_live         bool = true
	cursor              u64  = 15
	anchor_limit        u64  = 100
	observed            int
	installed           int
	restored            int
	cleared             int
	centered            int
	focused             int
	dismissed           int
	custom_count        int
	syntax_count        int
	last_cursor         ?Anchor
	highlight           ?AnchorRange
	last_picker         PickerConfig
	raw_items           []RawOutlineItem
	search_results      []OutlineSearchEntry
	observers           []EditorObserver
	global_actions      []GlobalToggleAction
	actions             []RegisteredToggle
	tasks               []ToggleTask
	modals              []ModalRequest
	handles             []TrackedHandle
	converted_offsets   []u64
}

fn (mut host MockHost) handle(id u64) arc.Arc[NativeHandle] {
	handle := mock_handle(id)
	host.handles << TrackedHandle{ id: id, weak: handle.downgrade() }
	return handle
}

fn (host &MockHost) handle_released(id u64) bool {
	mut found := false
	for i in 0 .. host.handles.len {
		if host.handles[i].id != id { continue }
		found = true
		if retained := host.handles[i].weak.upgrade() {
			mut owner := retained
			owner.drop()
			return false
		}
	}
	return found
}

fn (mut host MockHost) observe_outline_editors(observer EditorObserver) {
	host.observed++
	host.observers << observer
}

fn (mut host MockHost) install_outline_toggle(action GlobalToggleAction) bool {
	host.global_actions << action
	host.installed++
	return true
}

fn (mut host MockHost) editor_is_full(_ u64) bool { return host.full_editor }

fn (mut host MockHost) register_outline_action(_ u64, action RegisteredToggle) {
	host.actions << action
}

fn (mut host MockHost) editor_workspace(_ u64) ?arc.Arc[NativeHandle] {
	if !host.workspace_exists { return none }
	return host.handle(4)
}

fn (mut host MockHost) has_outline_modal(_ u64) bool { return host.modal_open }

fn (mut host MockHost) toggle_outline_modal(_ u64, request ModalRequest) { host.modals << request }

fn (mut host MockHost) spawn_outline_toggle(task ToggleTask) { host.tasks << task }

fn (mut host MockHost) window_available() bool { return host.window_live }

fn (mut host MockHost) editor_snapshot(_ u64) Snapshot {
	return Snapshot{ handle: host.handle(20), singleton: host.singleton, buffer_id: 1 }
}

fn (mut host MockHost) begin_outline(_ u64, _ u64) OutlineSourceTask {
	mut items := []RawOutlineItem{}
	for host.raw_items.len > 0 { items << host.raw_items.pop() }
	items.reverse_in_place()
	return ReadySource{ items: items, owners: [host.handle(21)] }
}

fn (mut host MockHost) anchor_in_buffer(_ u64, offset u64) ?Anchor {
	host.converted_offsets << offset
	if offset > host.anchor_limit { return none }
	return Anchor{ buffer_id: 1, offset: offset }
}

fn (mut host MockHost) project_for_editor(_ u64) ?arc.Arc[NativeHandle] { return host.handle(9) }

fn (mut host MockHost) create_outline_view() arc.Arc[NativeHandle] { return host.handle(10) }

fn (mut host MockHost) create_picker(config PickerConfig) arc.Arc[NativeHandle] {
	host.last_picker = config
	return host.handle(11)
}

fn (mut host MockHost) viewport_height() f32 { return 800 }

fn (mut host MockHost) rem_size() f32 { return 16 }

fn (mut host MockHost) picker_focus(id u64) arc.Arc[NativeHandle] {
	return host.handle(id + 100)
}

fn (mut host MockHost) scroll_position(_ u64) ScrollPosition { return ScrollPosition{ x: 2, y: 3 } }

fn (mut host MockHost) clear_row_highlights(_ u64) {
	host.cleared++
	host.highlight = none
}

fn (mut host MockHost) set_scroll_position(_ u64, _ ScrollPosition) { host.restored++ }

fn (mut host MockHost) highlight_rows(_ u64, range AnchorRange, color Color, options RowHighlightOptions) {
	assert color.a == f32(0.6)
	assert options.autoscroll
	host.highlight = range
}

fn (mut host MockHost) editor_highlighted_line_background() Color { return Color{ a: 0.6 } }

fn (mut host MockHost) request_center_autoscroll(_ u64) { host.centered++ }

fn (mut host MockHost) cursor_offset(_ u64) u64 { return host.cursor }

fn (mut host MockHost) range_offsets(_ u64, range AnchorRange) OffsetRange {
	return OffsetRange{ start: range.start.offset, end: range.end.offset }
}

fn (mut host MockHost) resolve_anchor(_ u64, anchor Anchor) ?ResolvedAnchor {
	if host.missing_preview_end && anchor.offset > 11 { return none }
	id := if host.split_preview && anchor.offset > 11 { u64(2) } else { u64(1) }
	return ResolvedAnchor{ buffer: host.handle(id), anchor: anchor, offset: anchor.offset }
}

fn (mut host MockHost) begin_outline_search(outline arc.Arc[Outline], query string) OutlineSearchTask {
	mut result := []OutlineSearchEntry{}
	for host.search_results.len > 0 { result << host.search_results.pop() }
	result.reverse_in_place()
	return ReadySearch{ outline: outline, query: query, items: result, owners: [host.handle(22)] }
}

fn (mut host MockHost) first_highlight(_ u64) ?AnchorRange { return host.highlight }

fn (mut host MockHost) select_cursor_center_unfold(_ u64, anchor Anchor) {
	host.last_cursor = anchor
}

fn (mut host MockHost) focus_editor(_ u64) { host.focused++ }

fn (mut host MockHost) emit_outline_dismiss(_ u64) { host.dismissed++ }

fn (mut host MockHost) buffer_text_style() TextStyle {
	return TextStyle{ font_size: 14, native_style: 'buffer-font' }
}

fn (mut host MockHost) text_accent() Color { return Color{ r: 1, g: 0.5, b: 0.2, a: 1 } }

fn (mut host MockHost) combine_highlights(custom []Highlight, syntax []Highlight) []Highlight {
	host.custom_count = custom.len
	host.syntax_count = syntax.len
	return custom
}

fn mock_item(text string, depth int) OutlineItem {
	return OutlineItem{
		text:                  text
		depth:                 depth
		range:                 AnchorRange{ start: Anchor{ buffer_id: 1, offset: 1 }, end: Anchor{ buffer_id: 1, offset: 30 } }
		selection_range:       AnchorRange{ start: Anchor{ buffer_id: 1, offset: 10 }, end: Anchor{ buffer_id: 1, offset: 12 } }
		source_range_for_text: AnchorRange{ start: Anchor{ buffer_id: 1, offset: 10 }, end: Anchor{ buffer_id: 1, offset: 12 } }
		highlight_ranges:      [Highlight{ range: OffsetRange{ start: 0, end: 1 }, style: HighlightStyle{ native_style: 'syntax' } }]
	}
}

fn mock_raw(text string, end u64) RawOutlineItem {
	return RawOutlineItem{
		text:                  text
		range:                 OffsetRange{ start: 0, end: end }
		selection_range:       OffsetRange{ start: 1, end: 2 }
		source_range_for_text: OffsetRange{ start: 1, end: 2 }
		body_range:            OffsetRange{ start: 0, end: 200 }
	}
}

fn test_source_task_maps_all_ranges_discards_invalid_items_and_preserves_order() {
	mut host := MockHost{
		raw_items: [mock_raw('first', 20), mock_raw('invalid', 200), mock_raw('last', 30)]
	}
	editor := mock_handle(2)
	mut task := outline_for_editor(&editor, mut host) or { panic('no task') }
	items := complete_outline(mut task, mut host)
	assert items.len == 2
	assert items[0].text == 'first'
	assert items[1].text == 'last'
	assert items[0].body_range == none
	assert items[0].selection_range.start.offset == 1
	host.singleton = false
	assert outline_for_editor(&editor, mut host) == none
}

fn test_init_weak_action_and_async_toggle() {
	mut host := MockHost{ raw_items: [mock_raw('loaded', 20)] }
	init(mut host)
	assert host.observed == 1 && host.installed == 1
	editor := mock_handle(2)
	register_editor(&editor, mut host)
	assert host.actions.len == 1
	action := host.actions.pop()
	action.invoke(mut host)
	assert host.tasks.len == 1 && host.modals.len == 0
	mut task := host.tasks.pop()
	complete_toggle(mut task, mut host)
	assert host.modals.len == 1
	assert host.modals[0].outline.items[0].text == 'loaded'
	host.modal_open = true
	toggle(editor.clone(), mut host)
	assert host.modals.len == 2
	assert host.modals[1].outline.items.len == 0
	host.workspace_exists = false
	toggle(editor.clone(), mut host)
	assert host.modals.len == 2
}

fn test_empty_query_selects_deepest_earliest_symbol_without_navigation() {
	mut host := MockHost{}
	mut view := new_view(Outline{
		items: [mock_item('outer', 1), mock_item('first inner', 2), mock_item('second inner', 2)]
	}, mock_handle(2), mut host)
	assert host.last_picker.max_height_rems == f32(37.5)
	assert host.last_picker.show_scrollbar
	assert host.last_picker.project != none
	if host.last_picker.project != none {
		assert host.last_picker.project.get().id == 9
		assert host.last_picker.project.strong_count() == 1
	}
	focus := view.focus_handle(mut host)
	assert focus.get().id == 111
	mut task := view.delegate.update_matches(''.to_owned(), mut host)
	completion := complete_match_task(mut task)
	view.delegate.finish_update(completion, mut host)
	assert view.delegate.match_count() == 3
	assert view.delegate.selected_index() == 1
	assert host.centered == 0 && host.restored == 1
	assert view.delegate.can_select(2)
	assert !view.delegate.can_select(3)
	view.delegate.set_selected_index(50, true, mut host)
	assert view.delegate.selected_index() == 3
	assert view.delegate.try_get_preview_data_for_match(mut host) == none
}

fn test_search_score_ties_ignore_nonmatches_and_keep_earliest() {
	mut host := MockHost{
		search_results: [
			OutlineSearchEntry{ candidate_id: 0, score: 100, is_match: false },
			OutlineSearchEntry{ candidate_id: 1, score: 9, positions: [0], ranges: [OffsetRange{ start: 0, end: 1 }] },
			OutlineSearchEntry{ candidate_id: 2, score: 9, positions: [1] },
		]
	}
	mut view := new_view(Outline{
		items: [mock_item('parent', 0), mock_item('first', 2), mock_item('second', 2)]
	}, mock_handle(2), mut host)
	mut task := view.delegate.update_matches('query'.to_owned(), mut host)
	completion := complete_match_task(mut task)
	view.delegate.finish_update(completion, mut host)
	assert view.delegate.selected_index() == 1
	assert host.centered == 1
	assert total_score_compare(-0.0, 0.0) < 0
	item := view.delegate.render_match(1, true, mut host) or { panic('no row') }
	assert item.inset && item.sparse && item.selected && item.text_ui
	assert item.indent_rems == 2
	assert item.text.text == 'first' && item.text.style.font_size == 14
	assert host.custom_count == 1 && host.syntax_count == 1
	bg := item.text.highlights[0].style.background or { panic('no accent') }
	assert bg.a == f32(0.3)
	preview := view.delegate.try_get_preview_data_for_match(mut host) or { panic('no preview') }
	assert preview.range.start == 10 && preview.range.end == 12
	host.split_preview = true
	assert view.delegate.try_get_preview_data_for_match(mut host) == none
}

fn test_confirm_commits_navigation_without_restoring_previous_scroll() {
	mut host := MockHost{}
	mut view := new_view(Outline{ items: [mock_item('item', 1)] }, mock_handle(2), mut host)
	mut task := view.delegate.update_matches('', mut host)
	completion := complete_match_task(mut task)
	view.delegate.finish_update(completion, mut host)
	view.delegate.confirm(mut host)
	assert host.restored == 1
	assert host.dismissed == 1 && host.focused == 1
	cursor := host.last_cursor or { panic('no cursor') }
	assert cursor.offset == 1
	assert view.on_before_dismiss(mut host)
	assert host.restored == 1
}

fn test_dismiss_restores_scroll_and_render_toggle_emits_dismiss() {
	mut host := MockHost{}
	mut view := new_view(Outline{ items: [mock_item('item', 1)] }, mock_handle(2), mut host)
	rendered := view.render()
	assert rendered.vertical && rendered.dismiss_on_toggle
	assert rendered.picker.get().id == 11
	view.on_toggle(mut host)
	view.delegate.dismissed(mut host)
	assert host.dismissed == 2 && host.restored == 1
	assert name() == 'outline view'
	placeholder := view.delegate.placeholder_text()
	assert *placeholder.get() == 'Search buffer symbols...'
}

fn make_expired_task(mut host MockHost) MatchTask {
	mut view := new_view(Outline{ items: [mock_item('gone', 1)] }, mock_handle(2), mut host)
	return view.delegate.update_matches('', mut host)
}

fn test_late_completion_cannot_revive_destroyed_view() {
	mut host := MockHost{}
	mut stale := make_expired_task(mut host)
	completion := complete_match_task(mut stale)
	mut current := new_view(Outline{ items: [mock_item('current', 1)] }, mock_handle(2), mut host)
	current.delegate.finish_update(completion, mut host)
	assert current.delegate.match_count() == 0
	assert host.dismissed == 0
}

fn test_shared_native_lease_releases_once_and_weak_reference_expires() {
	count := arc.new_atomic(0)
	captured := count.clone()
	weak, context := make_lease_weak(captured)
	assert weak.upgrade() == none
	assert context.upgrade() == none
	assert count.load() == 1
}

fn make_lease_weak(counter arc.Atomic[int]) (arc.Weak[NativeHandle], arc.Weak[string]) {
	context := arc.new('release context'.to_owned())
	weak_context := context.downgrade()
	handle := new_native_handle(3, CounterRelease{ counter: counter, context: context })
	shared_handle := handle.clone()
	assert shared_handle.get().id == 3
	return handle.downgrade(), weak_context
}

struct CounterRelease {
	counter arc.Atomic[int]
	context arc.Arc[string]
}

fn (mut release CounterRelease) release(_ u64) {
	assert *release.context.get() == 'release context'
	release.counter.add(1)
}

struct ReadySearch {
	outline arc.Arc[Outline]
	query   string
mut:
	items  []OutlineSearchEntry
	owners []arc.Arc[NativeHandle]
}

fn (mut task ReadySearch) await_matches() []OutlineSearchEntry {
	mut result := []OutlineSearchEntry{}
	for task.items.len > 0 { result << task.items.pop() }
	result.reverse_in_place()
	return result
}

fn (mut host MockHost) downcast_editor(view &arc.Arc[NativeHandle]) ?arc.Arc[NativeHandle] {
	if view.get().id != 2 { return none }
	return view.clone()
}

fn test_global_toggle_owns_callback_and_downcasts_views() {
	mut host := MockHost{ raw_items: [mock_raw('global', 20)] }
	init(mut host)
	observer := host.observers[0]
	global_action := host.global_actions[0]
	editor := mock_handle(2)
	host.full_editor = false
	observer.on_new(&editor, mut host)
	assert host.actions.len == 0
	host.full_editor = true
	observer.on_new(&editor, mut host)
	assert host.actions.len == 1
	global_action.invoke(mock_handle(900), mut host)
	assert host.tasks.len == 0
	global_action.invoke(editor.clone(), mut host)
	assert host.tasks.len == 1
	mut task := host.tasks.pop()
	assert task.workspace.get().id == 4
	complete_toggle(mut task, mut host)
	assert host.modals.len == 1
	assert host.modals[0].outline.items[0].text == 'global'
}

fn canceled_workspace(task ToggleTask) arc.Weak[NativeHandle] {
	assert task.workspace.strong_count() == 1
	return task.workspace.downgrade()
}

fn test_canceling_toggle_releases_its_workspace_capture() {
	mut host := MockHost{ raw_items: [mock_raw('canceled', 20)] }
	toggle(mock_handle(2), mut host)
	assert host.tasks.len == 1
	weak := canceled_workspace(host.tasks.pop())
	assert weak.upgrade() == none
	assert host.modals.len == 0
}

fn cancel_match(task MatchTask) {
	assert !task.completed
}

fn release_completed_match(task MatchTask) {
	assert task.completed
}

fn test_owned_search_tasks_allow_later_queries_and_release_captures_on_cancel() {
	mut host := MockHost{}
	mut view := new_view(Outline{ items: [mock_item('search', 1)] }, mock_handle(2), mut host)
	assert view.delegate.outline.strong_count() == 1
	first := view.delegate.update_matches('first'.to_owned(), mut host)
	assert view.delegate.outline.strong_count() == 2
	mut second := view.delegate.update_matches('second'.to_owned(), mut host)
	assert view.delegate.outline.strong_count() == 3
	cancel_match(first)
	assert view.delegate.outline.strong_count() == 2
	completion := complete_match_task(mut second)
	assert view.delegate.outline.strong_count() == 1
	view.delegate.finish_update(completion, mut host)
	release_completed_match(second)
	assert view.delegate.outline.strong_count() == 1
}

fn test_empty_search_cancellation_and_completion_release_outline_capture() {
	mut host := MockHost{}
	mut view := new_view(Outline{ items: [mock_item('empty search', 1)] }, mock_handle(2), mut host)
	assert view.delegate.outline.strong_count() == 1
	cancelled := view.delegate.update_matches(''.to_owned(), mut host)
	assert view.delegate.outline.strong_count() == 2
	cancel_match(cancelled)
	assert view.delegate.outline.strong_count() == 1
	mut completed := view.delegate.update_matches(''.to_owned(), mut host)
	assert view.delegate.outline.strong_count() == 2
	completion := complete_match_task(mut completed)
	assert view.delegate.outline.strong_count() == 1
	view.delegate.finish_update(completion, mut host)
	release_completed_match(completed)
	assert view.delegate.outline.strong_count() == 1
}

fn delegate_with_expired_view(picker &arc.Arc[NativeHandle], mut host MockHost) OutlineViewDelegate {
	view := mock_handle(40)
	mut delegate := new_delegate(view.downgrade(), Outline{ items: [mock_item('retained picker', 1)] }, mock_handle(2), mut host)
	delegate.picker = picker.downgrade()
	return delegate
}

fn test_search_completion_targets_the_picker_weak_lease() {
	mut host := MockHost{}
	picker := mock_handle(41)
	mut delegate := delegate_with_expired_view(&picker, mut host)
	assert delegate.outline_view.upgrade() == none
	mut task := delegate.update_matches(''.to_owned(), mut host)
	completion := complete_match_task(mut task)
	delegate.finish_update(completion, mut host)
	assert delegate.match_count() == 1
}

fn cancel_outline_task(task OutlineTask) {
	assert !task.completed
}

fn test_outline_completion_preserves_mapping_order_and_releases_native_tasks() {
	mut host := MockHost{ raw_items: [mock_raw('first', 20), mock_raw('second', 30)] }
	editor := mock_handle(2)
	mut task := outline_for_editor(&editor, mut host) or { panic('missing task') }
	assert !host.handle_released(20) && !host.handle_released(21)
	items := complete_outline(mut task, mut host)
	assert items.len == 2 && items[0].text == 'first' && items[1].text == 'second'
	assert host.converted_offsets[0..2] == [u64(0), 20]
	assert host.handle_released(20) && host.handle_released(21)
	cancel_outline_task(outline_for_editor(&editor, mut host) or { panic('missing task') })
	assert host.handle_released(20) && host.handle_released(21)
	host.singleton = false
	assert outline_for_editor(&editor, mut host) == none
	assert host.handle_released(20)
}

fn test_toggle_early_exit_and_closed_window_release_all_native_captures() {
	mut unavailable := MockHost{ workspace_exists: false }
	toggle(unavailable.handle(2), mut unavailable)
	assert unavailable.handle_released(2)
	mut excerpts := MockHost{ singleton: false }
	toggle(excerpts.handle(2), mut excerpts)
	assert excerpts.handle_released(2) && excerpts.handle_released(4) && excerpts.handle_released(20)
	for empty in [false, true] {
		mut host := MockHost{
			window_live: false
			raw_items:   if empty {
				[]RawOutlineItem{}
			} else {
				[mock_raw('item', 20)]
			}
		}
		toggle(host.handle(2), mut host)
		assert host.tasks.len == 1
		mut task := host.tasks.pop()
		complete_toggle(mut task, mut host)
		assert host.modals.len == 0
		assert host.handle_released(2) && host.handle_released(4)
		assert host.handle_released(20) && host.handle_released(21)
	}
}

fn successful_picker_scope(mut host MockHost) {
	mut view := new_view(Outline{ items: [mock_item('item', 1)] }, mock_handle(2), mut host)
	mut pending := view.delegate.update_matches('query'.to_owned(), mut host)
	assert !host.handle_released(22)
	completed := complete_match_task(mut pending)
	assert host.handle_released(22)
	view.delegate.finish_update(completed, mut host)
	assert view.picker.strong_count() == 1
	view.delegate.dismissed(mut host)
	assert view.view.strong_count() == 1
}

fn test_successful_picker_and_view_upgrades_do_not_extend_native_lifetime() {
	mut host := MockHost{}
	successful_picker_scope(mut host)
	assert host.handle_released(10) && host.handle_released(11) && host.handle_released(22)
	mut first := new_view(Outline{ items: [mock_item('first', 1)] }, mock_handle(2), mut host)
	mut second := new_view(Outline{ items: [mock_item('second', 1)] }, mock_handle(2), mut host)
	mut pending := first.delegate.update_matches('', mut host)
	second.delegate.finish_update(complete_match_task(mut pending), mut host)
	assert second.delegate.match_count() == 0
	assert first.picker.strong_count() == 1 && second.picker.strong_count() == 1
}

fn preview_scope(delegate &OutlineViewDelegate, mut host MockHost) arc.Weak[NativeHandle] {
	mut previews := [delegate.try_get_preview_data_for_match(mut host) or { panic('missing preview') }]
	defer { previews = []PreviewUpdate{} }
	return previews[0].buffer.downgrade()
}

fn test_preview_failures_and_success_release_temporary_native_buffers() {
	mut host := MockHost{ split_preview: true }
	mut view := new_view(Outline{ items: [mock_item('item', 1)] }, mock_handle(2), mut host)
	view.delegate.matches = [OutlineSearchEntry{}]
	assert view.delegate.try_get_preview_data_for_match(mut host) == none
	assert host.handle_released(1) && host.handle_released(2)
	host.split_preview = false
	host.missing_preview_end = true
	assert view.delegate.try_get_preview_data_for_match(mut host) == none
	assert host.handle_released(1)
	host.missing_preview_end = false
	weak := preview_scope(&view.delegate, mut host)
	assert weak.upgrade() == none && host.handle_released(1)
}
