// vtest vflags: -ownership -gc none -enable-globals
module editorgitblame

import sync.arc

__global (
	dropped_workers int
)

fn release_native(id u64) { if id >= 100000 { dropped_workers++ } }

fn no_release(_ u64) {}

struct TestHost {
mut:
	native_buffers       []arc.Arc[NativeEntity]
	snapshots            map[u64]BufferSnapshot
	edit_batches         map[u64][]Edit
	consumed             map[u64]int
	started              []u64
	responses            map[u64]BlameResponse
	waiting              map[u64]bool
	no_repository        map[u64]bool
	next                 u64 = 100000
	generation_scheduled int
	timer_scheduled      int
	last_timer           u64
	notify_count         int
	reports              []string
	report_user          []bool
	registry_count       int
	dirty                bool
	entry_id             ?u64 = u64(42)
}

fn init_host(mut h TestHost, count int) {
	for n in 0 .. count {
		id := u64(10 + n)
		h.native_buffers << entity(id, no_release)
		h.snapshots[id] = BufferSnapshot{ remote_id: id, text: 'a\nb\n'.to_owned() }
		h.responses[1000 + id] = BlameResponse{ kind: .blame, blame: Blame{ entries: [BlameEntry{ sha: 'c${id}', range: RowRange{ end: 3 }, author: 'Author' }], messages: {
			'c${id}': 'message'
		}, tag_names: {
			'c${id}': ['v1']
		} } }
	}
}

fn (mut h TestHost) new_owner() arc.Arc[NativeEntity] { return entity(500, no_release) }

fn (mut h TestHost) subscribe(_ SubscriptionKind, source u64, _ arc.Weak[NativeEntity]) arc.Arc[NativeEntity] {
	return entity(500 + source, no_release)
}

fn (mut h TestHost) git_store(_ u64) arc.Arc[NativeEntity] { return entity(5, no_release) }

fn (mut h TestHost) multibuffer_dirty(_ u64) bool { return h.dirty }

fn (mut h TestHost) singleton_entry_id(_ u64) ?u64 { return h.entry_id }

fn (mut h TestHost) all_buffer_ids(_ u64) []u64 {
	mut ids := []u64{}
	for index in 0 .. h.native_buffers.len { ids << h.native_buffers[index].get().id }
	return ids
}

fn (mut h TestHost) buffer(_ u64, id u64) ?arc.Arc[NativeEntity] {
	for index in 0 .. h.native_buffers.len {
		if h.native_buffers[index].get().id == id { return h.native_buffers[index].clone() }
	}
	return none
}

fn (mut h TestHost) snapshot(id u64) BufferSnapshot { return h.snapshots[id].clone() }

fn (mut h TestHost) subscribe_buffer(id u64) arc.Arc[NativeEntity] {
	return entity(100 + id, no_release)
}

fn (mut h TestHost) consume_edits(subscription u64) []Edit {
	h.consumed[subscription]++
	edits := h.edit_batches[subscription].clone()
	h.edit_batches[subscription] = []Edit{}
	return edits
}

fn (mut h TestHost) repository(_ u64, id u64) ?arc.Arc[NativeEntity] {
	if h.no_repository[id] { return none }
	return entity(3, no_release)
}

fn (mut h TestHost) default_remote_url(_ u64) ?string {
	return 'https://example.test/repo'.to_owned()
}

fn (mut h TestHost) provider_registry() arc.Arc[NativeEntity] {
	h.registry_count++
	return entity(4, no_release)
}

fn (mut h TestHost) parse_commit_message(sha string, message string, remote ?string, registry arc.Arc[NativeEntity]) ParsedCommitMessage {
	assert registry.get().id == 4
	assert remote != none
	return ParsedCommitMessage{ sha: sha, message: message }
}

fn (mut h TestHost) schedule_generation(_ arc.Weak[NativeEntity]) arc.Arc[NativeEntity] {
	h.next++
	h.generation_scheduled++
	return entity(h.next, release_native)
}

fn (mut h TestHost) begin_blame(_ u64, buffer u64) arc.Arc[NativeEntity] {
	h.started << buffer
	return entity(1000 + buffer, no_release)
}

fn (mut h TestHost) poll_blame(request u64) ?BlameResponse {
	if h.waiting[request] { return none }
	if value := h.responses[request] { return value.clone() }
	return BlameResponse{ kind: .empty }
}

fn (mut h TestHost) schedule_timer(ms u64, _ arc.Weak[NativeEntity]) arc.Arc[NativeEntity] {
	assert ms == 2000
	h.next++
	h.timer_scheduled++
	h.last_timer = h.next
	return entity(h.next, release_native)
}

fn (mut h TestHost) notify() { h.notify_count++ }

fn (mut h TestHost) debug(_ &string) {}

fn (mut h TestHost) report_errors(_ u64, message &string, user_triggered bool, id &string) {
	assert *id == 'git-blame'
	h.reports << message.clone()
	h.report_user << user_triggered
}

fn make_project() arc.Arc[NativeEntity] { return entity(1, no_release) }

fn multi_buffer() arc.Arc[NativeEntity] { return entity(2, no_release) }

fn fixture_blame(author string) Blame {
	return Blame{ entries: [BlameEntry{ sha: 'commit', range: RowRange{ end: 3 }, author: author }], messages: {
		'commit': 'message'
	}, tag_names: {
		'commit': ['v1', 'v2']
	} }
}

fn labels(entries &[]GitBlameEntry, count int) []string {
	mut labels := []string{}
	for row in 0 .. count {
		if entry := entry_at(entries, u32(row)) {
			labels << entry.sha.clone()
		} else {
			labels << '_'
		}
	}
	return labels
}

fn test_tree_gaps_and_summaries() {
	entries := build_blame_entry_sum_tree([BlameEntry{ sha: 'a', range: RowRange{ start: 1, end: 3 } }], 4)
	assert labels(&entries, 5) == ['_', 'a', 'a', '_', '_']
	mut summary := zero_summary()
	for index in 0 .. entries.len {
		s := entries[index].summary()
		summary.add_summary(&s)
	}
	assert summary.rows == 5 && add_dimension(zero_dimension(), &summary) == 5
}

fn test_rebase_whole_line_and_partial_line_edits() {
	entries := build_blame_entry_sum_tree([BlameEntry{ sha: 'a', range: RowRange{ end: 3 } }], 2)
	old := BufferSnapshot{ text: 'a\nb\nc' }
	inserted := BufferSnapshot{ text: 'a\nx\nb\nc' }
	line_edit := [Edit{ old: OffsetRange{ start: 2, end: 2 }, new: OffsetRange{ start: 2, end: 4 } }]
	rebased := sync_entries(&entries, &old, &inserted, &line_edit)
	assert labels(&rebased, 4) == ['a', '_', 'a', 'a']
	changed := BufferSnapshot{ text: 'a\nB\nc' }
	char_edit := [Edit{ old: OffsetRange{ start: 2, end: 3 }, new: OffsetRange{ start: 2, end: 3 } }]
	replaced := sync_entries(&entries, &old, &changed, &char_edit)
	assert labels(&replaced, 3) == ['a', '_', 'a']
	deleted := BufferSnapshot{ text: 'a\nc' }
	delete_edit := [Edit{ old: OffsetRange{ start: 2, end: 4 }, new: OffsetRange{ start: 2, end: 2 } }]
	removed := sync_entries(&entries, &old, &deleted, &delete_edit)
	assert labels(&removed, 2) == ['a', 'a']
}

fn test_rebase_newline_at_end_and_overlapping_row_edits() {
	old := BufferSnapshot{ text: 'abc\ndef' }
	entries := build_blame_entry_sum_tree([BlameEntry{ sha: 'a', range: RowRange{ end: 2 } }], 1)
	current := BufferSnapshot{ text: 'abc\n\ndef' }
	edits := [Edit{ old: OffsetRange{ start: 3, end: 3 }, new: OffsetRange{ start: 3, end: 4 } }]
	actual := sync_entries(&entries, &old, &current, &edits)
	assert labels(&actual, 3) == ['a', '_', 'a']
	merged_snapshot := BufferSnapshot{ text: 'aXc\ndYf' }
	two := [Edit{ old: OffsetRange{ start: 1, end: 2 }, new: OffsetRange{ start: 1, end: 2 } },
		Edit{ old: OffsetRange{ start: 5, end: 6 }, new: OffsetRange{ start: 5, end: 6 } }]
	merged := sync_entries(&entries, &old, &merged_snapshot, &two)
	assert labels(&merged, 2) == ['_', '_']
}

fn test_static_repository_details_and_lazy_rows() {
	mut h := TestHost{}
	init_host(mut h, 1)
	p := make_project()
	multi := multi_buffer()
	repo := entity(3, no_release)
	buffer := h.native_buffers[0].clone()
	mut blame := new_static(multi.clone(), p.clone(), repo.clone(), [StaticBufferBlame{ buffer: buffer, blame: fixture_blame('é') }], 'commit', mut h)
	assert blame.is_static() && blame.has_generated_entries()
	assert blame.highlighted_sha() or { panic('sha') } == 'commit'
	repository := blame.repository(999, mut h) or { panic('repo') }
	assert arc.ptr_eq(&repo, &repository)
	entry := BlameEntry{ sha: 'commit' }
	details := blame.details_for_entry(10, &entry) or { panic('details') }
	assert details.message == 'message'
	assert blame.tag_names_for_entry(10, &entry) == ['v1', 'v2']
	assert blame.max_author_length(mut h) == 2
	rows := [RowInfo{ buffer_id: 10, buffer_row: 0 }, RowInfo{ buffer_id: 10, buffer_row: 1 },
		RowInfo{}, RowInfo{ buffer_id: 10, buffer_row: 2 }]
	before := h.consumed[110]
	mut iterator := blame.blame_for_rows(&rows)
	mut count := 0
	for {
		result := iterator.next(mut h) or { break }
		if row := result.value {
			assert row.buffer_id == 10
			count++
		}
	}
	assert count == 3 && h.consumed[110] == before + 1
}

fn test_generation_four_at_a_time_and_pending_retains_requests() {
	mut h := TestHost{}
	init_host(mut h, 5)
	p := make_project()
	multi := multi_buffer()
	h.waiting[1010] = true
	mut blame := new_blame(multi.clone(), p.clone(), true, true, mut h)
	assert !blame.poll_generation(mut h) or { panic(err) }
	assert h.started == [u64(10), 11, 12, 13] && h.registry_count == 1
	assert !blame.has_generated_entries()
	assert !blame.poll_generation(mut h) or { panic(err) }
	h.waiting[1010] = false
	assert blame.poll_generation(mut h) or { panic(err) }
	assert h.started == [u64(10), 11, 12, 13, 14] && h.registry_count == 2
	assert blame.buffers.len == 5 && h.notify_count == 1
	for index in 0 .. h.native_buffers.len {
		assert h.native_buffers[index].strong_count() == 1
	}
	assert blame.max_author_length(mut h) == 6
}

fn test_errors_adjacent_dedup_and_missing_repository() {
	mut h := TestHost{}
	init_host(mut h, 4)
	p := make_project()
	multi := multi_buffer()
	h.responses[1010] = BlameResponse{ kind: .failure, error_message: 'same' }
	h.responses[1011] = BlameResponse{ kind: .failure, error_message: 'same' }
	h.responses[1012] = BlameResponse{ kind: .failure, error_message: 'other' }
	h.no_repository[13] = true
	mut blame := new_blame(multi.clone(), p.clone(), false, true, mut h)
	assert blame.poll_generation(mut h) or { panic(err) }
	assert !blame.has_generated_entries() && h.started.len == 3
	assert h.reports == ['same, other'] && !h.report_user[0]
}

fn test_focus_events_debounce_and_task_cancellation() {
	dropped_workers = 0
	mut h := TestHost{}
	init_host(mut h, 1)
	p := make_project()
	multi := multi_buffer()
	mut blame := new_blame(multi.clone(), p.clone(), false, false, mut h)
	assert blame.changed_while_blurred && h.generation_scheduled == 0
	blame.focus(mut h)
	assert h.generation_scheduled == 1 && !blame.changed_while_blurred
	blame.generate(mut h)
	assert h.generation_scheduled == 2 && dropped_workers == 1
	blame.on_multibuffer_event(.buffers_edited, mut h)
	first := h.last_timer
	blame.on_multibuffer_event(.ranges_updated, mut h)
	second := h.last_timer
	assert first != second && h.timer_scheduled == 2 && dropped_workers == 2
	blame.edit_timer_fired(first, mut h)
	assert h.generation_scheduled == 2
	blame.edit_timer_fired(second, mut h)
	assert h.generation_scheduled == 3
	h.dirty = true
	blame.on_multibuffer_event(.dirty_changed, mut h)
	assert h.generation_scheduled == 3
	h.dirty = false
	blame.on_multibuffer_event(.dirty_changed, mut h)
	assert h.generation_scheduled == 4
	ids := [u64(41), 42]
	blame.on_project_entries_updated(&ids, mut h)
	assert h.generation_scheduled == 5
	blame.on_git_store_event(.repository_removed, mut h)
	assert h.generation_scheduled == 6
	blame.blur()
	blame.generate(mut h)
	assert blame.changed_while_blurred && h.generation_scheduled == 6
}

fn test_dropped_buffer_aborts_generation_and_static_never_regenerates() {
	mut h := TestHost{}
	init_host(mut h, 1)
	p := make_project()
	multi := multi_buffer()
	mut blame := new_blame(multi.clone(), p.clone(), true, true, mut h)
	assert h.native_buffers[0].strong_count() == 1
	h.native_buffers.clear()
	if _ := blame.poll_generation(mut h) {
		assert false
	} else {
		assert err.msg() == 'buffer was dropped'
	}
	assert h.notify_count == 0
	repo := entity(3, no_release)
	mut fixed := new_static(multi.clone(), p.clone(), repo, []StaticBufferBlame{}, none, mut h)
	scheduled := h.generation_scheduled
	fixed.generate(mut h)
	fixed.blur()
	fixed.focus(mut h)
	assert h.generation_scheduled == scheduled
	renderer := NullBlameRenderer{}
	assert renderer.max_author_length() == 0 && renderer.max_timestamp_width() == 22 && renderer.blame_entry_non_text_width() == 0
}
