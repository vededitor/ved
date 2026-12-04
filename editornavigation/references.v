// SPDX-License-Identifier: GPL-3.0-or-later
module editornavigation

fn (mut task NavigationTask) poll_references() !bool {
	if task.tasks.len == 0 { return error('references task missing') }
	mut reply := task.host.get().poll(task.host.get().resource.resource(), &task.tasks[0])!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	if reply.status == .failed { return error(reply.error_message.clone()) }
	if !reply.present { return true }
	if task.kind == .reference_cycle { return task.navigate_reference_cycle(&reply.locations)! }
	mut owner := task.owner()!
	defer { owner.drop() }
	excluded := if task.always_open_multibuffer { ?u64(none) } else { task.buffer[0].resource().id }
	mut groups := group_locations(&reply.locations, task.host.get(), excluded, task.selection)!
	defer { groups.drop() }
	if groups.values.len == 0 { return true }
	mut total := 0
	for i in 0 .. groups.values.len {
		sort_dedup_ranges(mut groups.values[i].ranges)
		sort_dedup_ranges(mut groups.values[i].ranges)
		total += groups.values[i].ranges.len
	}
	if total == 1 && !task.always_open_multibuffer {
		point := groups.values[0].ranges[0].start
		range := PointRange{ start: point, end: point }
		mut snapshot := owner.get().snapshot()!
		defer { snapshot.drop() }
		if snapshot.singleton.len > 0 && snapshot.singleton[0].resource().id == groups.values[0].buffer.resource().id {
			owner.get().go_to_singleton_buffer_range(range)!
		} else {
			mut pane := task.host.get().one_native(Call{ kind: .active_pane, objects: [task.workspace[0].clone()] })!
			defer { pane.drop() }
			DeferredNavigation{ kind: .reference, host: task.host.clone(), workspace: task.workspace[0].clone(), source_pane: pane.clone(), buffer: groups.values[0].buffer.clone(), ranges: [range], window_id: task.window_id }.schedule()!
		}
		// The source deliberately returns No even after scheduling the single-location jump.
		return true
	}
	title := locations_title(&groups.values, task.host.get(), 'References', 'References to ')!
	settings := task.host.get().get_settings()!
	mut opened := open_locations_in_multibuffer(&task.workspace[0], groups.values.clone(), title, false, settings.preview.allow_multibuffer_preview, .first, &task.host, task.window_id)!
	defer { opened.drop() }
	task.navigated = true
	return true
}

fn (mut task NavigationTask) navigate_reference_cycle(locations &[]Location) !bool {
	if locations.len == 0 {
		task.host.get().perform(Call{ kind: .log_info, text: 'no references found under cursor' })!
		return true
	}
	mut owner := task.owner()!
	defer { owner.drop() }
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	mut ranges := []AnchorRange{}
	for i in 0 .. locations.len {
		mut start := task.host.get().invoke(Call{ kind: .anchor_in_excerpt, objects: [snapshot.native.clone()], anchors: [locations[i].range.start] })!
		defer { start.drop() }
		if !start.present { continue }
		mut end := task.host.get().invoke(Call{ kind: .anchor_in_excerpt, objects: [snapshot.native.clone()], anchors: [locations[i].range.end] })!
		defer { end.drop() }
		if end.present { ranges << AnchorRange{ start: start.anchor, end: end.anchor } }
	}
	for i in 1 .. ranges.len {
		mut j := i
		for j > 0 && task.host.get().compare(&snapshot.native, ranges[j].start, ranges[j - 1].start)! < 0 {
			ranges[j], ranges[j - 1] = ranges[j - 1], ranges[j]
			j--
		}
	}
	head := task.host.get().scalar(Call{ kind: .offset_for_anchor, objects: [snapshot.native.clone()], anchors: [task.head] })!
	mut current := []u64{}
	for i, range in ranges {
		start := task.host.get().scalar(Call{ kind: .offset_for_anchor, objects: [snapshot.native.clone()], anchors: [range.start] })!
		end := task.host.get().scalar(Call{ kind: .offset_for_anchor, objects: [snapshot.native.clone()], anchors: [range.end] })!
		if start <= head && end >= head {
			current = [u64(i)]
			break
		}
	}
	if current.len == 0 {
		task.host.get().perform(Call{ kind: .log_error, text: 'failed to find current reference under cursor. Total references: ${ranges.len}' })!
		return true
	}
	total := u64(ranges.len)
	target := if task.direction == .next {
		(current[0] + task.count) % total
	} else {
		(current[0] + total - task.count % total) % total
	}
	if target == current[0] { return true }
	range := ranges[int(target)]
	task.host.get().perform(Call{ kind: .unfold_ranges, objects: [owner.get().native.clone()], anchor_ranges: [range] })!
	task.host.get().perform(Call{ kind: .change_selections, objects: [owner.get().native.clone()], window_id: task.window_id, space: .anchor, anchor_ranges: [AnchorRange{ start: range.start, end: range.start }], effects: SelectionEffects{ scroll: .go_to_definition, offset: snapshot.cursor_top_offset } })!
	return true
}

fn group_locations(locations &[]Location, host &Backend, excluded ?u64, selection PointRange) !GroupBatch {
	mut groups := GroupBatch{}
	defer { groups.drop() }
	for i in 0 .. locations.len {
		mut reply := host.invoke(Call{ kind: .point_range_for_location, objects: [locations[i].buffer.clone()], anchor_ranges: [locations[i].range] })!
		defer { reply.drop() }
		range := reply.point_range
		if id := excluded {
			if id == locations[i].buffer.resource().id && range.start.less_equal(selection.start) && selection.end.less_equal(range.end) {
				continue
			}
		}
		mut index := -1
		for j in 0 .. groups.values.len {
			if groups.values[j].buffer.resource().id == locations[i].buffer.resource().id {
				index = j
				break
			}
		}
		if index < 0 {
			groups.values << LocationGroup{ buffer: locations[i].buffer.clone() }
			index = groups.values.len - 1
		}
		groups.values[index].ranges << range
	}
	return groups.clone()
}

fn sort_dedup_ranges(mut ranges []PointRange) {
	ranges.sort_with_compare(fn (a &PointRange, b &PointRange) int {
		if a.start.less(b.start) { return -1 }
		if b.start.less(a.start) { return 1 }
		if b.end.less(a.end) { return -1 }
		if a.end.less(b.end) { return 1 }
		return 0
	})
	mut i := 1
	for i < ranges.len { if ranges[i] == ranges[i - 1] { ranges.delete(i) } else { i++ } }
}

fn merge_ranges(mut ranges []PointRange) {
	sort_dedup_ranges(mut ranges)
	mut i := 0
	for i + 1 < ranges.len {
		if ranges[i + 1].start.less_equal(ranges[i].end) {
			if ranges[i].end.less(ranges[i + 1].end) {
				ranges[i] = PointRange{ start: ranges[i].start, end: ranges[i + 1].end }
			}
			ranges.delete(i + 1)
		} else {
			i++
		}
	}
}

fn locations_title(groups &[]LocationGroup, host &Backend, empty_title string, prefix string) !string {
	mut names := []string{}
	for i in 0 .. groups.len {
		for range in groups[i].ranges {
			text := host.text(Call{ kind: .buffer_text, objects: [groups[i].buffer.clone()], point_ranges: [range] })!
			if text.contains('\n') || text in names { continue }
			names << text
			if names.len == 3 { break }
		}
		if names.len == 3 { break }
	}
	target := names.join(', ')
	return if target.len == 0 { empty_title } else { '${prefix}${target}' }
}
