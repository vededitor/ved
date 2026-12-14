// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/text/src/patch.rs.
module textpatch

pub struct Range[T] {
pub mut:
	start T
	end   T
}

pub struct Edit[T] {
pub mut:
	old Range[T]
	new Range[T]
}

// The Rust Copy/Ord and Add/Sub associated-output traits are explicit typed
// operations. T and D are copyable coordinate/delta values, not heap owners.
pub struct Arithmetic[T, D] {
pub:
	zero          T
	add           fn (T, D) T   @[required]
	sub           fn (T, T) D   @[required]
	compare_delta fn (D, D) int @[required]
}

pub struct Patch[T] implements Owned, Drop {
mut:
	values  []Edit[T]
	compare fn (T, T) int @[required]
}

pub fn empty[T](compare fn (T, T) int) Patch[T] {
	return Patch[T]{ compare: compare }
}

pub fn new[T](edits []Edit[T], compare fn (T, T) int) Patch[T] {
	$if debug {
		for i in 1 .. edits.len {
			assert compare(edits[i].old.start, edits[i - 1].old.end) > 0
			assert compare(edits[i].new.start, edits[i - 1].new.end) > 0
		}
	}
	return Patch[T]{ values: edits, compare: compare }
}

pub fn (patch &Patch[T]) clone[T]() Patch[T] {
	return Patch[T]{ values: patch.values.clone(), compare: patch.compare }
}

// An independently owned snapshot replaces the returned Rust slice.
pub fn (patch &Patch[T]) edits[T]() []Edit[T] { return patch.values.clone() }

pub fn into_inner[T](patch Patch[T]) []Edit[T] { return patch.values }

pub fn (mut patch Patch[T]) invert[T]() {
	for mut edit in patch.values {
		old := edit.old
		edit.old = edit.new
		edit.new = old
	}
}

pub fn (mut patch Patch[T]) clear[T]() { patch.values.clear() }

pub fn (patch &Patch[T]) is_empty[T]() bool { return patch.values.len == 0 }

pub fn (mut patch Patch[T]) push[T](edit Edit[T]) {
	if patch.compare(edit.old.start, edit.old.end) == 0 && patch.compare(edit.new.start, edit.new.end) == 0 {
		return
	}
	patch.push_maybe_empty(edit)
}

pub fn (mut patch Patch[T]) push_maybe_empty[T](edit Edit[T]) {
	last := patch.values.len - 1
	if last >= 0 && patch.compare(patch.values[last].old.end, edit.old.start) >= 0 {
		patch.values[last].old.end = edit.old.end
		patch.values[last].new.end = edit.new.end
	} else {
		patch.values << edit
	}
}

fn min_coordinate[T](left T, right T, compare fn (T, T) int) T {
	return if compare(left, right) <= 0 { left } else { right }
}

fn min_delta[D](left D, right D, compare fn (D, D) int) D {
	return if compare(left, right) <= 0 { left } else { right }
}

pub fn (patch &Patch[T]) compose[T, D](edits []Edit[T], ops &Arithmetic[T, D]) Patch[T] {
	mut old_edits := patch.values.clone()
	mut new_edits := edits
	mut composed := empty[T](patch.compare)
	mut old_index := 0
	mut new_index := 0
	mut old_start := ops.zero
	mut new_start := ops.zero
	for {
		if old_index < old_edits.len && (new_index >= new_edits.len
			|| patch.compare(old_edits[old_index].new.end, new_edits[new_index].old.start) < 0) {
			old_edit := old_edits[old_index]
			catchup := ops.sub(old_edit.old.start, old_start)
			old_start = ops.add(old_start, catchup)
			new_start = ops.add(new_start, catchup)
			old_end := ops.add(old_start, ops.sub(old_edit.old.end, old_edit.old.start))
			new_end := ops.add(new_start, ops.sub(old_edit.new.end, old_edit.new.start))
			composed.push(Edit[T]{Range[T]{old_start, old_end}, Range[T]{new_start, new_end}})
			old_start = old_end
			new_start = new_end
			old_index++
			continue
		}
		if new_index < new_edits.len && (old_index >= old_edits.len
			|| patch.compare(new_edits[new_index].old.end, old_edits[old_index].new.start) < 0) {
			new_edit := new_edits[new_index]
			catchup := ops.sub(new_edit.new.start, new_start)
			old_start = ops.add(old_start, catchup)
			new_start = ops.add(new_start, catchup)
			old_end := ops.add(old_start, ops.sub(new_edit.old.end, new_edit.old.start))
			new_end := ops.add(new_start, ops.sub(new_edit.new.end, new_edit.new.start))
			composed.push(Edit[T]{Range[T]{old_start, old_end}, Range[T]{new_start, new_end}})
			old_start = old_end
			new_start = new_end
			new_index++
			continue
		}
		if old_index >= old_edits.len || new_index >= new_edits.len { break }
		if patch.compare(old_edits[old_index].new.start, new_edits[new_index].old.start) < 0 {
			catchup := ops.sub(old_edits[old_index].old.start, old_start)
			old_start = ops.add(old_start, catchup)
			new_start = ops.add(new_start, catchup)
			overshoot := ops.sub(new_edits[new_index].old.start, old_edits[old_index].new.start)
			old_end := min_coordinate[T](ops.add(old_start, overshoot), old_edits[old_index].old.end, patch.compare)
			new_end := ops.add(new_start, overshoot)
			composed.push(Edit[T]{Range[T]{old_start, old_end}, Range[T]{new_start, new_end}})
			old_edits[old_index].old.start = old_end
			old_edits[old_index].new.start = ops.add(old_edits[old_index].new.start, overshoot)
			old_start = old_end
			new_start = new_end
		} else {
			catchup := ops.sub(new_edits[new_index].new.start, new_start)
			old_start = ops.add(old_start, catchup)
			new_start = ops.add(new_start, catchup)
			overshoot := ops.sub(old_edits[old_index].new.start, new_edits[new_index].old.start)
			old_end := ops.add(old_start, overshoot)
			new_end := min_coordinate[T](ops.add(new_start, overshoot), new_edits[new_index].new.end, patch.compare)
			composed.push(Edit[T]{Range[T]{old_start, old_end}, Range[T]{new_start, new_end}})
			new_edits[new_index].old.start = ops.add(new_edits[new_index].old.start, overshoot)
			new_edits[new_index].new.start = new_end
			old_start = old_end
			new_start = new_end
		}
		old_edit := old_edits[old_index]
		new_edit := new_edits[new_index]
		if patch.compare(old_edit.new.end, new_edit.old.end) > 0 {
			old_end := ops.add(old_start, min_delta[D](ops.sub(old_edit.old.end, old_edit.old.start), ops.sub(new_edit.old.end, new_edit.old.start), ops.compare_delta))
			new_end := ops.add(new_start, ops.sub(new_edit.new.end, new_edit.new.start))
			composed.push(Edit[T]{Range[T]{old_start, old_end}, Range[T]{new_start, new_end}})
			old_edits[old_index].old.start = old_end
			old_edits[old_index].new.start = new_edit.old.end
			old_start = old_end
			new_start = new_end
			new_index++
		} else {
			old_end := ops.add(old_start, ops.sub(old_edit.old.end, old_edit.old.start))
			new_end := ops.add(new_start, min_delta[D](ops.sub(old_edit.new.end, old_edit.new.start), ops.sub(new_edit.new.end, new_edit.new.start), ops.compare_delta))
			composed.push(Edit[T]{Range[T]{old_start, old_end}, Range[T]{new_start, new_end}})
			new_edits[new_index].old.start = old_edit.new.end
			new_edits[new_index].new.start = new_end
			old_start = old_end
			new_start = new_end
			old_index++
		}
	}
	return composed
}

fn (patch &Patch[T]) preceding_index[T](position T) int {
	mut low := 0
	mut high := patch.values.len
	for low < high {
		middle := low + (high - low) / 2
		ordering := patch.compare(patch.values[middle].old.start, position)
		if ordering == 0 { return middle }
		if ordering < 0 { low = middle + 1 } else { high = middle }
	}
	return low - 1
}

pub fn (patch &Patch[T]) old_to_new[T, D](old T, ops &Arithmetic[T, D]) T {
	index := patch.preceding_index(old)
	if index < 0 { return old }
	edit := patch.values[index]
	if patch.compare(old, edit.old.end) >= 0 {
		return ops.add(edit.new.end, ops.sub(old, edit.old.end))
	}
	return edit.new.start
}

pub fn (patch &Patch[T]) edit_for_old_position[T, D](old T, ops &Arithmetic[T, D]) Edit[T] {
	index := patch.preceding_index(old)
	if index < 0 { return Edit[T]{Range[T]{old, old}, Range[T]{old, old}} }
	edit := patch.values[index]
	if patch.compare(old, edit.old.end) > 0 {
		translated := ops.add(edit.new.end, ops.sub(old, edit.old.end))
		return Edit[T]{Range[T]{old, old}, Range[T]{translated, translated}}
	}
	return edit
}

pub fn (mut patch Patch[T]) retain_mut[T](predicate fn (mut Edit[T]) bool) {
	mut write_index := 0
	for i in 0 .. patch.values.len {
		if predicate(mut patch.values[i]) {
			patch.values[write_index] = patch.values[i]
			write_index++
		}
	}
	patch.values.trim(write_index)
}

pub fn into_iter[T](patch Patch[T]) []Edit[T] { return patch.values }

pub fn (patch &Patch[T]) iter[T]() []Edit[T] { return patch.values.clone() }

pub fn (mut patch Patch[T]) iter_mut[T]() []Edit[T] { return patch.values.clone() }

pub fn compare_int(a int, b int) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

fn add_int(a int, b int) int { return a + b }

fn sub_int(a int, b int) int { return a - b }

pub fn integer_arithmetic() Arithmetic[int, int] {
	return Arithmetic[int, int]{ zero: 0, add: add_int, sub: sub_int, compare_delta: compare_int }
}

fn (mut patch Patch[T]) drop[T]() {
	unsafe { patch.values.free() }
}
