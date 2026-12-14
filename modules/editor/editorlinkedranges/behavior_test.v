module editorlinkedranges

import sync.arc

#include "@VMODROOT/modules/editor/editorlinkedranges/fixture.h"
fn C.zed_linked_reset()
fn C.zed_linked_release(u64)
fn C.zed_linked_count(int) int
fn release_native(id u64) { C.zed_linked_release(id) }

fn range(start u64, end u64) AnchorRange { return AnchorRange{Anchor{start}, Anchor{end}} }

fn html_snapshot() BufferSnapshot {
	return BufferSnapshot{
		text: '<div></div>'.to_owned()
		anchor_offsets: {u64(1): 1, 2: 4, 3: 7, 4: 10, 5: 2, 6: 3, 7: 0, 8: 11}
	}
}

struct StartedRequest {
	id u64
	buffer_id u64
	start Anchor
}

struct AppliedEdit {
	buffer_id u64
	range PointRange
	text string
}

struct Host {
mut:
	next_task u64 = 100
	buffers []arc.Arc[NativeLease]
	selections []AnchorRange
	mappings map[u64]BufferSelection
	snapshots map[u64]BufferSnapshot
	responses map[u64][]AnchorRange
	failed_buffers []u64
	started []StartedRequest
	awaited int
	expected_started int
	debounces []int
	errors []string
	installed LinkedEditingRanges
	installs int
	notifications int
	rename_pending bool
	update_available bool = true
	selection_error bool
	lookup []BufferRanges
	applied []AppliedEdit
	held_editor []arc.Arc[NativeLease]
	drop_editor_on_wait bool
}

fn (mut host Host) new_refresh_task() NativeLease {
	host.next_task++
	return NativeLease{host.next_task, release_native}
}
fn (mut host Host) wait_for_debounce(milliseconds int) { host.debounces << milliseconds }
fn (host &Host) selection_ranges(editor_id u64) ![]AnchorRange {
	if host.selection_error { return error('editor closed') }
	return host.selections.clone()
}
fn (host &Host) range_to_buffer(selection AnchorRange) ?BufferSelection {
	return host.mappings[selection.start.id] or { return none }
}
fn (host &Host) buffer_handle(buffer_id u64) ?arc.Arc[NativeLease] {
	for index in 0 .. host.buffers.len {
		if host.buffers[index].get().id == buffer_id { return host.buffers[index].clone() }
	}
	return none
}
fn (mut host Host) new_linked_request(project_id u64, buffer_id u64, start Anchor) NativeLease {
	assert project_id == 1
	host.next_task++
	host.started << StartedRequest{host.next_task, buffer_id, start}
	return NativeLease{host.next_task, release_native}
}
fn (mut host Host) await_linked_edits(id u64) ![]AnchorRange {
	assert host.started.len == host.expected_started
	host.awaited++
	if host.drop_editor_on_wait { host.held_editor.clear() }
	for request in host.started {
		if request.id == id {
			if request.buffer_id in host.failed_buffers { return error('language server failed') }
			if request.buffer_id in host.responses {
				return host.responses[request.buffer_id].clone()
			}
			return []AnchorRange{}
		}
	}
	return error('unknown request')
}
fn (host &Host) buffer_snapshot(buffer_id u64) ?BufferSnapshot {
	if value := host.snapshots[buffer_id] { return value.clone() }
	return none
}
fn (mut host Host) log_error(message string) { host.errors << message }
fn (host &Host) begin_editor_update(editor_id u64) bool { return host.update_available }
fn (host &Host) pending_rename(editor_id u64) bool { return host.rename_pending }
fn (mut host Host) install_linked_ranges(editor_id u64, ranges LinkedEditingRanges) {
	host.installed = ranges
	host.installs++
}
fn (mut host Host) notify(editor_id u64) { host.notifications++ }
fn (host &Host) linked_editing_ranges_for(editor_id u64, selection AnchorRange) ?[]BufferRanges {
	if host.lookup.len == 0 { return none }
	mut result := []BufferRanges{}
	for index in 0 .. host.lookup.len {
		result << BufferRanges{host.lookup[index].buffer.clone(), host.lookup[index].ranges.clone()}
	}
	return result
}
fn (mut host Host) edit_buffer(buffer_id u64, edits []PointEdit) {
	mut owned := edits
	defer { drop_owned(owned) }
	for owned.len > 0 {
		edit := owned.pop_left()
		host.applied << AppliedEdit{buffer_id, edit.range, edit.text.get().value.clone()}
		drop_owned(edit)
	}
}

fn make_editor() Editor {
	return Editor{identity: entity(4, release_native), project: [entity(1, release_native)]}
}

fn make_host() Host {
	return Host{
		buffers: [entity(2, release_native)]
		selections: [range(5, 6)]
		mappings: {u64(5): BufferSelection{2, range(5, 6)}}
		snapshots: {u64(2): html_snapshot()}
		responses: {u64(2): [range(3, 4), range(1, 2)]}
		expected_started: 1
	}
}

fn test_partition_lookup_and_owned_result_survives_clear() {
	snapshot := html_snapshot()
	mut ranges := LinkedEditingRanges{by_buffer: {u64(2): [RangeGroup{range(1, 2), [range(3, 4)]}, RangeGroup{range(3, 4), [range(1, 2)]}]}}
	assert !ranges.is_empty()
	assert ranges.get(99, range(5, 6), &snapshot) == none
	assert ranges.get(2, range(7, 7), &snapshot) == none
	assert ranges.get(2, range(5, 8), &snapshot) == none
	value := ranges.get(2, range(5, 6), &snapshot) or { panic('expected matching range') }
	assert value.range == range(1, 2)
	ranges.clear()
	assert ranges.is_empty()
	assert value.siblings == [range(3, 4)]
}

fn test_sibling_pairs_containment_and_order() {
	snapshot := html_snapshot()
	edits := [range(3, 4), range(1, 2)]
	groups := sibling_groups(&edits, range(5, 6), &snapshot) or { panic('expected groups') }
	assert groups.len == 2
	assert groups[0].range == range(1, 2) && groups[0].siblings == [range(3, 4)]
	assert groups[1].range == range(3, 4) && groups[1].siblings == [range(1, 2)]
	assert sibling_groups(&edits, range(1, 4), &snapshot) == none
	single := [range(1, 2)]
	empty := sibling_groups(&single, range(5, 6), &snapshot) or { panic('single range still contains selection') }
	assert empty.len == 0
}

fn test_refresh_gates_and_replacement_cancel_pending_owner() {
	C.zed_linked_reset()
	mut editor := make_editor()
	mut host := make_host()
	editor.lsp_data_enabled = false
	assert refresh_linked_ranges(mut editor, mut host) == none
	assert editor.pending_refresh.len == 0
	editor.lsp_data_enabled = true
	editor.pending_rename = true
	refresh_linked_ranges(mut editor, mut host)
	assert editor.pending_refresh.len == 0
	editor.pending_rename = false
	refresh_linked_ranges(mut editor, mut host)
	assert editor.pending_refresh.len == 1
	refresh_linked_ranges(mut editor, mut host)
	assert C.zed_linked_count(101) == 1
	assert C.zed_linked_count(102) == 0
	drop_owned(editor)
	assert C.zed_linked_count(102) == 1
}

fn test_refresh_starts_all_requests_then_merges_and_notifies() {
	C.zed_linked_reset()
	mut editor := make_editor()
	mut host := make_host()
	host.selections << range(6, 6)
	host.selections << range(7, 7)
	host.mappings[6] = BufferSelection{2, range(6, 6)}
	host.expected_started = 2
	refresh_linked_ranges(mut editor, mut host)
	task := editor.take_refresh_task() or { panic('missing task') }
	completed := task.run(mut host) or { false }
	assert completed
	assert host.debounces == [50]
	assert host.started.len == 2 && host.awaited == 2
	assert host.installed.by_buffer[2].len == 4
	assert host.installed.by_buffer[2][0].range == range(1, 2)
	assert host.installed.by_buffer[2][3].range == range(3, 4)
	assert host.notifications == 1 && host.installs == 1
	assert C.zed_linked_count(101) == 1 && C.zed_linked_count(102) == 1 && C.zed_linked_count(103) == 1
}

fn test_refresh_error_and_rename_clear_without_notify() {
	mut editor := make_editor()
	mut host := make_host()
	host.failed_buffers = [u64(2)]
	refresh_linked_ranges(mut editor, mut host)
	task := editor.take_refresh_task() or { panic('missing task') }
	completed := task.run(mut host) or { false }
	assert completed
	assert host.errors == ['language server failed']
	assert host.installed.is_empty() && host.notifications == 1
	host.failed_buffers.clear()
	host.rename_pending = true
	host.expected_started = 2
	refresh_linked_ranges(mut editor, mut host)
	rename_task := editor.take_refresh_task() or { panic('missing task') }
	rename_completed := rename_task.run(mut host) or { false }
	assert rename_completed
	assert host.installed.is_empty() && host.notifications == 1 && host.installs == 2
}

fn test_editor_expires_during_await_and_empty_selections_preserve_cache() {
	mut editor := make_editor()
	mut host := make_host()
	host.held_editor = [editor.identity.clone()]
	project := editor.project[0].clone()
	host.drop_editor_on_wait = true
	refresh_linked_ranges(mut editor, mut host)
	task := editor.take_refresh_task() or { panic('missing task') }
	drop_owned(editor)
	completed := task.run(mut host)
	assert completed == none
	assert host.installs == 0 && host.notifications == 0
	drop_owned(project)
	mut second_editor := make_editor()
	host.selections.clear()
	refresh_linked_ranges(mut second_editor, mut host)
	empty_task := second_editor.take_refresh_task() or { panic('missing task') }
	empty_completed := empty_task.run(mut host)
	assert empty_completed == none
	assert host.installs == 0
}

fn test_linked_edits_resolve_current_anchors_sort_and_retain_text() {
	mut host := make_host()
	host.lookup = [BufferRanges{host.buffers[0].clone(), [range(3, 4), range(1, 2)]}]
	mut edits := new_linked_edits()
	text := shared_text('span'.to_owned())
	weak := text.downgrade()
	edits.push(4, range(1, 2), text, mut host)
	// The source stores anchors, so mutations between push and apply are
	// resolved against this newer snapshot, not the old numeric offsets.
	host.snapshots[2] = BufferSnapshot{text: '  <div></div>', anchor_offsets: {u64(1): 3, 2: 6, 3: 9, 4: 12}}
	edits.apply(mut host)
	assert weak.upgrade() == none
	assert host.applied.len == 2
	assert host.applied[0].range == PointRange{Point{0, 3}, Point{0, 6}}
	assert host.applied[1].range == PointRange{Point{0, 9}, Point{0, 12}}
	assert host.applied[0].text == 'span' && host.applied[1].text == 'span'
}

fn test_empty_edits_expand_left_to_utf8_boundary_and_saturate_zero() {
	mut host := make_host()
	host.snapshots[2] = BufferSnapshot{text: 'aé\nb', anchor_offsets: {u64(1): 3, 2: 0, 3: 5}}
	host.lookup = [BufferRanges{host.buffers[0].clone(), [range(1, 1), range(2, 2), range(3, 3)]}]
	mut edits := new_linked_edits()
	edits.push(4, range(1, 1), shared_text(''), mut host)
	edits.apply_with_left_expansion(mut host)
	assert host.applied.len == 3
	assert host.applied[0].range == PointRange{Point{0, 0}, Point{0, 0}}
	assert host.applied[1].range == PointRange{Point{0, 1}, Point{0, 3}}
	assert host.applied[2].range == PointRange{Point{1, 0}, Point{1, 1}}
}

fn test_exact_anchor_order_distinguishes_equal_visible_offsets() {
	snapshot := BufferSnapshot{
		text: 'abc'
		anchor_offsets: {u64(1): 1, 2: 2, 3: 1, 4: 2}
		anchor_order: {u64(1): 2, 2: 4, 3: 1, 4: 3}
	}
	cache := LinkedEditingRanges{by_buffer: {u64(2): [RangeGroup{range(1, 2), []AnchorRange{}}]}}
	// Equal visible offsets do not override the text adapter's CRDT/bias order.
	assert cache.get(2, range(3, 4), &snapshot) == none
	assert snapshot.point(Anchor{1}) == snapshot.point(Anchor{3})
	assert snapshot.compare(Anchor{1}, Anchor{3}) > 0
}
