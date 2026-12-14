// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module pathkey

import sync.arc

fn offset_excerpt(start int, end int) ExcerptRange[int] {
	return ExcerptRange[int]{ context: Range[int]{ start: start, end: end }, primary: Range[int]{ start: start, end: end } }
}

fn rendered(model &MultiBuffer) string {
	mut text := ''.to_owned()
	for excerpt in &model.excerpts {
		state := model.buffers[excerpt.buffer_id] or { panic('missing buffer') }
		snapshot := state.snapshot.get()
		context := offset_range(snapshot, excerpt.range.context)
		text += snapshot.text[context.start..context.end]
		if excerpt.has_trailing_newline { text += '\n' }
		drop_owned(state)
	}
	return text
}

fn verify_patch(old &string, new &string, edits &[]Edit) {
	mut output := ''.to_owned()
	mut last := 0
	for edit in edits {
		assert edit.old.start >= last && edit.old.end >= edit.old.start && edit.old.end <= old.len
		assert edit.new.start >= 0 && edit.new.end >= edit.new.start && edit.new.end <= new.len
		output += (*old)[last..edit.old.start]
		output += (*new)[edit.new.start..edit.new.end]
		last = edit.old.end
	}
	output += (*old)[last..]
	assert output == *new
}

fn add_offsets(mut model MultiBuffer, path &PathKey, buffer &arc.Arc[BufferSnapshot], ranges []ExcerptRange[int]) bool {
	added, _ := model.set_merged_excerpt_ranges_for_path(path.clone(), buffer.clone(), buffer.get(), ranges)
	return added
}

fn test_path_ordering_sharing_and_stable_indexes() {
	min := min_path_key()
	unprefixed := new_path_key(none, 'z')
	one := new_path_key(u64(1), 'a')
	two := sorted(2)
	assert min.compare(&unprefixed) < 0 && unprefixed.compare(&one) < 0 && one.compare(&two) < 0
	component := new_path_key(none, 'a/b')
	punctuated := new_path_key(none, 'a.b')
	assert component.compare(&punctuated) < 0
	assert punctuated.compare(&component) > 0
	copy := one.clone()
	assert one.equals(&copy) && arc.ptr_eq(&one.path, &copy.path)
	mut model := new_multibuffer()
	assert model.get_or_create_path_key_index(&two) == 0
	assert model.get_or_create_path_key_index(&one) == 1
	assert model.get_or_create_path_key_index(&two) == 0
	file := new_buffer(3, 'abc', [one.clone()])
	assert for_buffer(&file).equals(&one)
	untitled := new_buffer(47, '', []PathKey{})
	inferred := for_buffer(&untitled)
	assert inferred.sort_prefix == none && inferred.path.get().value == '47'
}

fn test_insert_reuse_primary_changes_and_patch_reconstruction() {
	mut model := new_multibuffer()
	path := new_path_key(u64(1), 'a')
	buffer := new_buffer(1, 'abcdefghij', [path.clone()])
	assert add_offsets(mut model, &path, &buffer, [offset_excerpt(0, 2), offset_excerpt(4, 6)])
	assert rendered(&model) == 'ab\nef'
	assert model.excerpts[0].has_trailing_newline && !model.excerpts[1].has_trailing_newline
	before := rendered(&model)
	count := model.published.len
	assert !add_offsets(mut model, &path, &buffer, [offset_excerpt(0, 2), offset_excerpt(4, 6)])
	assert model.published.len == count
	mut primary := offset_excerpt(0, 2)
	primary.primary = Range[int]{ start: 1, end: 2 }
	events := model.events.len
	assert !add_offsets(mut model, &path, &buffer, [primary, offset_excerpt(4, 6)])
	assert model.published.len == count && model.events.len == events + 1
	assert model.events.last().kind == .buffer_ranges_updated
	assert add_offsets(mut model, &path, &buffer, [offset_excerpt(1, 3), offset_excerpt(6, 9)])
	after := rendered(&model)
	assert after == 'bc\nghi'
	verify_patch(&before, &after, &model.published[model.published.len - 1])
	location := model.location_for_path(&path) or { panic('missing location') }
	assert location.text.offset == 1
	assert model.changed_buffers[1] && model.observed_buffers[1] && model.subscribed_buffers[1]
}

fn test_equal_offsets_changed_anchors_emit_utf8_boundary_edits() {
	mut model := new_multibuffer()
	path := new_path_key(none, 'unicode')
	buffer := new_buffer(1, 'éx😀', []PathKey{})
	assert add_offsets(mut model, &path, &buffer, [offset_excerpt(0, 7)])
	old := rendered(&model)
	range := ExcerptRange[TextAnchor]{
		context: Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1, generation: 9 }, end: TextAnchor{ buffer_id: 1, offset: 7, generation: 9, bias: .right } }
		primary: Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1, generation: 9 }, end: TextAnchor{ buffer_id: 1, offset: 7, generation: 9, bias: .right } }
	}
	assert !model.update_path_excerpts(path.clone(), buffer.clone(), buffer.get(), &[range])
	assert model.published.last() == [
		Edit{ old: Range[int]{ end: 2 }, new: Range[int]{ end: 2 } },
		Edit{ old: Range[int]{ start: 3, end: 7 }, new: Range[int]{ start: 3, end: 7 } },
	]
	new := rendered(&model)
	verify_patch(&old, &new, &model.published[model.published.len - 1])
}

fn test_reassociation_and_removal_clear_all_states_and_separators() {
	mut model := new_multibuffer()
	a := new_path_key(u64(1), 'a')
	b := new_path_key(u64(1), 'b')
	c := new_path_key(u64(1), 'c')
	one := new_buffer(1, 'abc', []PathKey{})
	two := new_buffer(2, 'def', []PathKey{})
	three := new_buffer(3, 'ghi', []PathKey{})
	add_offsets(mut model, &a, &one, [offset_excerpt(0, 3)])
	add_offsets(mut model, &b, &two, [offset_excerpt(0, 3)])
	add_offsets(mut model, &c, &three, [offset_excerpt(0, 3)])
	assert rendered(&model) == 'abc\ndef\nghi'
	model.diffs[2] = true
	model.snapshot_diffs[2] = true
	old := rendered(&model)
	model.remove_excerpts_for_paths([b.clone(), c.clone()])
	new := rendered(&model)
	assert new == 'abc' && !model.excerpts.last().has_trailing_newline
	verify_patch(&old, &new, &model.published[model.published.len - 1])
	assert 2 !in model.buffers && 2 !in model.diffs && 2 !in model.snapshot_diffs
	assert 3 !in model.observed_buffers && 3 !in model.subscribed_buffers
	// Reusing the same path for a different buffer removes its old buffer.
	add_offsets(mut model, &a, &two, [offset_excerpt(0, 3)])
	assert 1 !in model.buffers && model.excerpts[0].buffer_id == 2
	// Moving a buffer to another path replaces its former excerpts.
	add_offsets(mut model, &c, &two, [offset_excerpt(1, 3)])
	assert model.excerpts.len == 1 && model.excerpts[0].path_key.equals(&c)
	model.remove_excerpts_for_buffer(2)
	assert model.excerpts.len == 0 && model.buffers.len == 0
}

fn test_context_merging_expansion_and_grouping() {
	mut model := new_multibuffer()
	path := new_path_key(u64(1), 'a')
	buffer := new_buffer(1, 'zero\none\ntwo\nthree\nfour\nfive\nsix\nseven', [path.clone()])
	assert model.set_excerpts_for_buffer(buffer.clone(), [
		Range[Point]{ start: Point{ row: 2 }, end: Point{ row: 2, column: 2 } },
		Range[Point]{ start: Point{ row: 6 }, end: Point{ row: 6, column: 2 } },
	], 0)
	assert model.excerpts.len == 2
	assert model.update_excerpts_for_path(path.clone(), buffer.clone(), [Range[Point]{ start: Point{ row: 3 }, end: Point{ row: 3, column: 2 } }], 1)
	assert model.excerpts.len == 1 && rendered(&model) == 'two\nthree\nfour'
	anchor := Anchor{ path: model.excerpts[0].path_key_index, text: TextAnchor{ buffer_id: 1, offset: buffer.get().point_offset(Point{ row: 3 }) } }
	model.expand_excerpts([anchor], 2, .up_and_down)
	assert rendered(&model) == 'zero\none\ntwo\nthree\nfour\nfive\nsix'
	expanded := model.excerpts[0].range
	model.expand_excerpts([Anchor{ kind: .min }], 3, .up)
	assert model.excerpts[0].range == expanded
	grouped := model.ranges_grouped_by_excerpt_path(&[Range[Anchor]{ start: anchor, end: anchor }])
	assert grouped.groups.len == 1 && grouped.groups[0].span == Range[int]{ end: 1 }
	empty := model.ranges_grouped_by_excerpt_path(&[]Range[Anchor]{})
	assert empty.groups.len == 1 && empty.groups[0].span == Range[int]{}
	model.set_excerpts_for_path(path.clone(), buffer.clone(), []Range[Point]{}, 0)
	assert model.excerpts.len == 0
}

fn orphaned_task(path PathKey, buffer arc.Arc[BufferSnapshot], range Range[TextAnchor]) AnchoredExcerptTask {
	model := new_multibuffer()
	return model.set_anchored_excerpts_for_path(path, buffer, [range], 0)
}

fn cancelled_capture() arc.Weak[BufferSnapshot] {
	model := new_multibuffer()
	buffer := new_buffer(99, 'temporary', []PathKey{})
	weak := buffer.downgrade()
	task := model.set_anchored_excerpts_for_path(min_path_key(), buffer, []Range[TextAnchor]{}, 0)
	assert task.stage == .background
	return weak
}

fn test_async_owned_captures_weak_target_and_cancelled_lifetimes() {
	mut model := new_multibuffer()
	path := new_path_key(none, 'task')
	buffer := new_buffer(1, 'abc\ndef', []PathKey{})
	range := Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1, offset: 1 }, end: TextAnchor{ buffer_id: 1, offset: 2, bias: .right } }
	mut task := model.set_anchored_excerpts_for_path(path.clone(), buffer.clone(), [range], 0)
	assert task.poll(mut model) == none && model.excerpts.len == 0
	result := task.poll(mut model) or { panic('not ready') }
	assert result.ranges.len == 1 && result.ranges[0].start.text == range.start
	assert rendered(&model) == 'abc'
	assert task.paths.len == 0 && task.buffers.len == 0 && task.snapshots.len == 0
	mut orphan := orphaned_task(path.clone(), buffer.clone(), range)
	assert orphan.poll(mut model) == none
	failed := orphan.poll(mut model) or { panic('not ready') }
	assert failed.ranges.len == 0
	weak := cancelled_capture()
	assert weak.upgrade() == none
}

fn test_foreground_rereads_current_buffer_after_background_capture() {
	mut model := new_multibuffer()
	original := new_buffer(1, 'abc', []PathKey{})
	path := new_path_key(none, 'async')
	original_range := Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1, offset: 1 }, end: TextAnchor{ buffer_id: 1, offset: 2, bias: .right } }
	mut task := model.set_anchored_excerpts_for_path(path, original.clone(), [original_range], 0)
	task.prepare_background()
	current := arc.new(BufferSnapshot{
		id:             1
		text:           'aZZbc'
		line_offsets:   [0]
		revision:       2
		anchor_offsets: {
			'0:1:0': 3
			'0:2:1': 4
			'0:3:1': 5
		}
	})
	model.read_buffer = fn [current] (buffer &arc.Arc[BufferSnapshot]) arc.Arc[BufferSnapshot] {
		if buffer.get().id == current.get().id { return current.clone() }
		return buffer.clone()
	}
	ready := task.finish(mut model)
	assert rendered(&model) == 'aZZbc'
	assert ready.ranges[0].start.text == original_range.start
	assert model.buffers[1].snapshot.get().anchor_offset(ready.ranges[0].start.text) == 3
}

fn test_mixed_path_updates_and_removals_reconstruct_every_patch() {
	mut model := new_multibuffer()
	paths := [new_path_key(u64(1), 'a'), new_path_key(u64(1), 'b'), new_path_key(u64(1), 'c')]
	buffers := [new_buffer(1, '0123456789abcdefghij', []PathKey{}),
		new_buffer(2, 'ABCDEFGHIJklmnopqrst', []PathKey{}),
		new_buffer(3, 'KLMNOPQRSTuvwxyzABCD', []PathKey{})]
	for i in 0 .. 120 {
		index := (i * 7 + i / 3) % 3
		old := rendered(&model)
		count := model.published.len
		if i % 7 == 0 {
			model.remove_excerpts(paths[index].clone())
		} else {
			start := i % 4
			end_start := 6 + (i % 3)
			add_offsets(mut model, &paths[index], &buffers[index], [
				offset_excerpt(start, start + 2),
				offset_excerpt(end_start, end_start + 3),
			])
		}
		new := rendered(&model)
		if model.published.len > count {
			assert model.published.len == count + 1
			verify_patch(&old, &new, &model.published[model.published.len - 1])
		} else {
			assert old == new
		}
		for j, excerpt in model.excerpts {
			assert excerpt.has_trailing_newline == (j + 1 < model.excerpts.len)
		}
	}
}

fn clone_event(event &Event) Event {
	return event.clone()
}

fn detached_ranges_event() Event {
	mut model := new_multibuffer()
	path := new_path_key(none, 'event')
	buffer := new_buffer(1, 'retained', []PathKey{})
	anchor := ExcerptRange[TextAnchor]{
		context: Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1 }, end: TextAnchor{ buffer_id: 1, offset: 8, bias: .right } }
		primary: Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1 }, end: TextAnchor{ buffer_id: 1, offset: 8, bias: .right } }
	}
	model.set_merged_excerpt_ranges_for_path(path.clone(), buffer.clone(), buffer.get(), [anchor])
	event := clone_event(&model.events[model.events.len - 1])
	model.remove_excerpts(path)
	return event
}

fn test_event_owns_shared_buffer_after_model_and_buffer_are_dropped() {
	event := detached_ranges_event()
	assert event.kind == .buffer_ranges_updated
	assert event.buffer_handles.len == 1 && event.buffer_handles[0].get().text == 'retained'
	assert event.buffer_handles[0].strong_count() == 1
	assert event.path[0].path.strong_count() == 1
}

fn test_expansion_ignores_removed_or_reassociated_anchor_buffers() {
	mut model := new_multibuffer()
	path := new_path_key(none, 'old')
	buffer := new_buffer(1, 'a\nb\nc', []PathKey{})
	assert add_offsets(mut model, &path, &buffer, [offset_excerpt(2, 3)])
	anchor := model.location_for_path(&path) or { panic('missing anchor') }
	model.remove_excerpts(path.clone())
	model.expand_excerpts([anchor, anchor], 1, .up)
	assert model.excerpts.len == 0
	other := new_path_key(none, 'other')
	assert add_offsets(mut model, &other, &buffer, [offset_excerpt(2, 3)])
	model.expand_excerpts([anchor, anchor], 1, .down)
	assert model.excerpts.len == 1 && rendered(&model) == 'b'
	replacement := new_buffer(2, 'x\ny\nz', []PathKey{})
	assert add_offsets(mut model, &path, &replacement, [offset_excerpt(2, 3)])
	fresh := model.location_for_path(&path) or { panic('missing fresh anchor') }
	// Different buffer IDs are ordered before anchor comparison, including stale IDs.
	model.expand_excerpts([fresh, anchor], 1, .up)
	assert model.excerpts.len == 2
}

fn released_public_api_resources() (arc.Weak[RelPath], arc.Weak[BufferSnapshot]) {
	mut model := new_multibuffer()
	path := new_path_key(none, 'lifecycle')
	buffer := new_buffer(1, 'zero\none\ntwo\nthree', [path.clone()])
	path_weak := path.path.downgrade()
	buffer_weak := buffer.downgrade()
	primary := Range[Point]{ start: Point{ row: 1 }, end: Point{ row: 1, column: 3 } }
	assert model.set_excerpts_for_buffer(buffer.clone(), [primary], 0)
	model.remove_excerpts_for_paths([new_path_key(none, 'absent')])
	assert model.update_excerpts_for_path(path.clone(), buffer.clone(), [Range[Point]{ start: Point{ row: 2 }, end: Point{ row: 2, column: 3 } }], 0)
	anchor := model.location_for_path(&path) or { panic('missing anchor') }
	model.expand_excerpts([anchor, anchor], 1, .up_and_down)
	mut task := model.set_anchored_excerpts_for_path(path.clone(), buffer.clone(), [Range[TextAnchor]{ start: TextAnchor{ buffer_id: 1, offset: 5 }, end: TextAnchor{ buffer_id: 1, offset: 8, bias: .right } }], 0)
	task.prepare_background()
	ready := task.finish(mut model)
	assert ready.ranges.len == 1
	model.remove_excerpts_for_buffer(1)
	assert model.set_excerpts_for_path(path.clone(), buffer.clone(), [primary], 0)
	model.remove_excerpts_for_paths([path.clone()])
	assert model.excerpts.len == 0
	return path_weak, buffer_weak
}

fn test_public_api_releases_all_path_and_buffer_owners() {
	path, buffer := released_public_api_resources()
	assert buffer.upgrade() == none
	assert path.upgrade() == none
}
