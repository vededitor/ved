// SPDX-License-Identifier: GPL-3.0-or-later
module pathkey

import sync.arc

pub struct AnchorRanges implements Owned {
pub:
	ranges []Range[Anchor]
}

enum TaskStage {
	background
	foreground
	done
}

// GPUI future adapter: a scheduler runs background and foreground continuations.
// Captures are owned; the target is guarded by an actual Weak owner.
pub struct AnchoredExcerptTask implements Owned {
	owner arc.Weak[EntityLifetime]
mut:
	paths              []PathKey
	buffers            []arc.Arc[BufferSnapshot]
	snapshots          []arc.Arc[BufferSnapshot]
	ranges             []Range[TextAnchor]
	context_line_count u32
	merged             []ExcerptRange[Point]
	stage              TaskStage
}

pub fn (model &MultiBuffer) set_anchored_excerpts_for_path(path PathKey, buffer arc.Arc[BufferSnapshot], ranges []Range[TextAnchor], context_line_count u32) AnchoredExcerptTask {
	snapshot := model.read_buffer(&buffer)
	return AnchoredExcerptTask{ owner: model.identity.downgrade(), paths: [path], buffers: [buffer], snapshots: [snapshot], ranges: ranges, context_line_count: context_line_count }
}

// poll preserves pending/ready order. Dropping a pending task releases captures
// without altering the target. prepare_background can run on a worker thread.
pub fn (mut task AnchoredExcerptTask) poll(mut target MultiBuffer) ?AnchorRanges {
	assert task.stage != .done, 'a completed future cannot be polled again'
	if task.stage == .background {
		task.prepare_background()
		return none
	}
	return task.finish(mut target)
}

pub fn (mut task AnchoredExcerptTask) prepare_background() {
	assert task.stage == .background
	snapshot := task.snapshots[0].get()
	mut points := []Range[Point]{cap: task.ranges.len}
	for range in task.ranges {
		points << Range[Point]{ start: snapshot.offset_point(snapshot.anchor_offset(range.start)), end: snapshot.offset_point(snapshot.anchor_offset(range.end)) }
	}
	expanded := build_excerpt_ranges(&points, task.context_line_count, snapshot)
	task.merged = merge_excerpt_ranges(&expanded)
	task.stage = .foreground
	drop_owned(points)
	drop_owned(expanded)
}

pub fn (mut task AnchoredExcerptTask) finish(mut target MultiBuffer) AnchorRanges {
	assert task.stage == .foreground
	task.stage = .done
	if live := task.owner.upgrade() {
		if arc.ptr_eq(&live, &target.identity) {
			path := task.paths.pop()
			buffer := task.buffers.pop()
			snapshot_owner := task.snapshots.pop()
			snapshot := snapshot_owner.get()
			merged := task.merged.clone()
			task.merged.clear()
			_, index := target.set_merged_excerpt_ranges_for_path(path, buffer, snapshot, merged)
			mut converted := []Range[Anchor]{cap: task.ranges.len}
			for range in task.ranges {
				converted << Range[Anchor]{ start: Anchor{ path: index, text: range.start }, end: Anchor{ path: index, text: range.end } }
			}
			task.ranges.clear()
			drop_owned(snapshot_owner)
			drop_owned(live)
			return AnchorRanges{ ranges: converted }
		}
		drop_owned(live)
	}
	task.paths.clear()
	task.buffers.clear()
	task.snapshots.clear()
	task.ranges.clear()
	task.merged.clear()
	// Failed weak-entity update corresponds to ok().unwrap_or_default().
	return AnchorRanges{}
}
