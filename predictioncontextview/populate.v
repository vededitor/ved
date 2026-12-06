// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncontextview

import sync.arc

struct PathRecord implements Drop {
	path        PathKey
	buffer      arc.Arc[Buffer]
	ranges      []PointRange
	orders      []uint
	min_order   uint
	input_index uint
}

fn (mut record PathRecord) drop() {
	record.buffer.drop()
	unsafe {
		record.path.path.free()
		record.ranges.free()
		record.orders.free()
	}
}

fn compare_paths(a &PathRecord, b &PathRecord) int {
	if a.min_order < b.min_order { return -1 }
	if a.min_order > b.min_order { return 1 }
	if a.input_index < b.input_index { return -1 }
	if a.input_index > b.input_index { return 1 }
	return 0
}

struct PathBatch implements Drop {
mut:
	values   []PathRecord
	disposed bool
}

fn (mut batch PathBatch) drop() {
	if batch.disposed { return }
	batch.disposed = true
	for batch.values.len > 0 {
		mut record := batch.values.pop()
		record.drop()
	}
	unsafe { batch.values.free() }
}

struct AnchorOrder {
	anchor Anchor
	order  uint
}

pub struct PopulateTask implements Owned, Drop {
	view        arc.Weak[ViewState]
	editor      arc.Arc[Editor]
	multibuffer arc.Arc[MultiBuffer]
mut:
	files    []RelatedFile
	disposed bool
}

pub fn (mut task PopulateTask) drop() {
	if task.disposed { return }
	task.disposed = true
	task.view.drop()
	task.editor.drop()
	task.multibuffer.drop()
	for task.files.len > 0 { drop_owned(task.files.pop()) }
	unsafe { task.files.free() }
}

fn clone_ranges(ranges &[]PointRange) []PointRange {
	mut result := []PointRange{}
	for i in 0 .. (*ranges).len { result << (*ranges)[i].clone() }
	return result
}

pub fn (task PopulateTask) run(host &Host) ! {
	mut pending := task
	defer { pending.drop() }
	mut paths := PathBatch{}
	defer { paths.drop() }
	mut input_index := uint(0)
	for pending.files.len > 0 {
		file := pending.files.pop_left()
		mut orders := []uint{}
		mut ranges := []PointRange{}
		mut minimum := ~uint(0)
		for i in 0 .. file.excerpts.len {
			order := file.excerpts[i].order
			orders << order
			if order < minimum { minimum = order }
			ranges << file.excerpts[i].range.clone()
		}
		path := if file.buffer.get().file_paths.len > 0 {
			PathKey{ kind: .file, path: file.buffer.get().file_paths[0].get().clone(), sort_prefix: u64(minimum) }
		} else {
			host.buffer_path_key(&file.buffer)!
		}
		paths.values << PathRecord{ path: path, buffer: file.buffer.clone(), ranges: ranges, orders: orders, min_order: minimum, input_index: input_index }
		input_index++
		drop_owned(file)
	}
	paths.values.sort_with_compare(compare_paths)
	mut anchors := []AnchorOrder{}
	host.clear_multibuffer(&pending.multibuffer)!
	for path_index in 0 .. paths.values.len {
		path := unsafe { &paths.values[path_index] }
		host.set_excerpts(&pending.multibuffer, path.path.clone(), path.buffer.clone(), clone_ranges(&path.ranges), 0)!
		for i in 0 .. path.ranges.len {
			text_anchor := host.anchor_range_inside(&path.buffer, path.ranges[i].clone())!
			lookup := host.anchor_in_buffer(&pending.multibuffer, text_anchor.start.clone())!
			if lookup.values.len > 0 {
				anchors << AnchorOrder{ anchor: lookup.values[0].clone(), order: path.orders[i] }
			}
		}
	}
	mut blocks := []Block{}
	for anchors.len > 0 {
		entry := anchors.pop_left()
		blocks << Block{ anchor: entry.anchor.clone(), height: 1, style: .sticky, label: arc.new('order: ${entry.order}'), priority: 0 }
	}
	host.insert_blocks(&pending.editor, blocks)!
	host.move_to_beginning(&pending.editor)!
	mut view := pending.view.upgrade() or { return error('EditPredictionContextView was dropped') }
	defer { view.drop() }
	host.notify(&view)!
}
