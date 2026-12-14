// SPDX-License-Identifier: GPL-3.0-or-later
module foldmap

import modules.text.textrope

fn (mut state FoldMap) sync(inlay_snapshot InlaySnapshot, inlay_edits []InlayEdit) []FoldEdit {
	if inlay_edits.len == 0 {
		if state.snapshot.inlay_snapshot.version != inlay_snapshot.version {
			state.snapshot.version++
		}
		state.snapshot.inlay_snapshot.drop()
		state.snapshot.inlay_snapshot = inlay_snapshot
		return []FoldEdit{}
	}
	mut new_transforms := []Transform{}
	mut cursor_index := seek_offset(&state.snapshot.transforms, 0, true, .right).index
	mut edit_index := 0
	for edit_index < inlay_edits.len {
		mut edit := inlay_edits[edit_index]
		edit_index++
		if cursor_index < state.snapshot.transforms.len && !state.snapshot.transforms[cursor_index].is_fold() {
			if new_transforms.len != 0 && !new_transforms[new_transforms.len - 1].is_fold() {
				new_transforms[new_transforms.len - 1].value.add_summary(&state.snapshot.transforms[cursor_index].value)
				cursor_index++
			}
		}
		left := seek_offset(&state.snapshot.transforms, edit.old.start, true, .left)
		if left.index > cursor_index {
			append_transforms(mut new_transforms, &state.snapshot.transforms, cursor_index, left.index)
			cursor_index = left.index
		}
		cursor_start := prefix(&state.snapshot.transforms, cursor_index).input.len
		edit.new.start -= edit.old.start - cursor_start
		edit.old.start = cursor_start
		cursor_index = min_int(seek_offset(&state.snapshot.transforms, edit.old.end, true, .right).index + 1, state.snapshot.transforms.len)
		mut delta := (edit.new.end - edit.new.start) - (edit.old.end - edit.old.start)
		for {
			edit.old.end = prefix(&state.snapshot.transforms, cursor_index).input.len
			if edit_index >= inlay_edits.len || inlay_edits[edit_index].old.start > edit.old.end {
				break
			}
			next := inlay_edits[edit_index]
			edit_index++
			delta += (next.new.end - next.new.start) - (next.old.end - next.old.start)
			if next.old.end >= edit.old.end {
				edit.old.end = next.old.end
				cursor_index = min_int(seek_offset(&state.snapshot.transforms, edit.old.end, true, .right).index + 1, state.snapshot.transforms.len)
			}
		}
		edit.new.end = edit.new.start + (edit.old.end - edit.old.start) + delta
		buffer_start := inlay_snapshot.to_buffer_offset(edit.new.start)
		mut fold_index := 0
		for fold_index < state.snapshot.folds.len && inlay_snapshot.resolve(state.snapshot.folds[fold_index].range.range.start) < buffer_start {
			fold_index++
		}
		for fold_index < state.snapshot.folds.len {
			fold := &state.snapshot.folds[fold_index]
			mut fold_range := OffsetRange{inlay_snapshot.to_inlay_offset(inlay_snapshot.resolve(fold.range.range.start)), inlay_snapshot.to_inlay_offset(inlay_snapshot.resolve(fold.range.range.end))}
			if fold_range.start >= edit.new.end { break }
			fold_index++
			sum := prefix(&new_transforms, new_transforms.len)
			assert fold_range.start >= sum.input.len
			for fold_index < state.snapshot.folds.len {
				next_fold := &state.snapshot.folds[fold_index]
				next_start := inlay_snapshot.to_inlay_offset(inlay_snapshot.resolve(next_fold.range.range.start))
				if !(next_start < fold_range.end || (next_start == fold_range.end && fold.placeholder.merge_adjacent && next_fold.placeholder.merge_adjacent)) {
					break
				}
				next_end := inlay_snapshot.to_inlay_offset(inlay_snapshot.resolve(next_fold.range.range.end))
				fold_index++
				if next_end > fold_range.end { fold_range.end = next_end }
			}
			if fold_range.start > sum.input.len {
				push_isomorphic(mut new_transforms, inlay_snapshot.text_summary_for_range(OffsetRange{sum.input.len, fold_range.start}))
			}
			if fold_range.end > fold_range.start {
				placeholder_text := if fold.placeholder.collapsed_texts.len == 0 {
					'⋯'.to_owned()
				} else {
					fold.placeholder.collapsed_texts[0].clone()
				}
				mut bitmap := Bitmap{}
				for index, byte in placeholder_text.bytes() {
					if byte & 0xc0 != 0x80 && index < 128 {
						if index < 64 {
							bitmap.low |= u64(1) << index
						} else {
							bitmap.high |= u64(1) << (index - 64)
						}
					}
				}
				output := textrope.summary_from_text(&placeholder_text)
				input := inlay_snapshot.text_summary_for_range(fold_range)
				renderer := fold_chunk_renderer(fold, state.snapshot.fold_width(fold.id))
				new_transforms << Transform{ value: TransformSummary{ input: input, output: output }, placeholders: [TransformPlaceholder{ text: placeholder_text, chars: bitmap, renderer: renderer }] }
			}
		}
		sum := prefix(&new_transforms, new_transforms.len)
		if sum.input.len < edit.new.end {
			push_isomorphic(mut new_transforms, inlay_snapshot.text_summary_for_range(OffsetRange{sum.input.len, edit.new.end}))
		}
	}
	append_transforms(mut new_transforms, &state.snapshot.transforms, cursor_index, state.snapshot.transforms.len)
	if new_transforms.len == 0 {
		push_isomorphic(mut new_transforms, inlay_snapshot.text_summary())
	}

	old_len := state.snapshot.inlay_snapshot.length
	new_len := inlay_snapshot.length
	mut widened := []InlayEdit{cap: inlay_edits.len}
	for index, original in inlay_edits {
		mut edit := original
		previous := if widened.len == 0 { InlayEdit{} } else { widened[widened.len - 1] }
		mut merge_previous := widened.len != 0 && previous.old.end >= edit.old.start
		if !merge_previous {
			mut limit := if widened.len != 0 {
				min_int(edit.old.start - previous.old.end, edit.new.start - previous.new.end)
			} else {
				min_int(edit.old.start, edit.new.start)
			}
			for {
				old := seek_offset(&state.snapshot.transforms, edit.old.start, true, .left)
				new := seek_offset(&new_transforms, edit.new.start, true, .left)
				old_pull := if old.index < state.snapshot.transforms.len && state.snapshot.transforms[old.index].is_fold() {
					edit.old.start - old.start.input.len
				} else {
					0
				}
				new_pull := if new.index < new_transforms.len && new_transforms[new.index].is_fold() {
					edit.new.start - new.start.input.len
				} else {
					0
				}
				pull := min_int(max_int(old_pull, new_pull), limit)
				if pull == 0 { break }
				edit.old.start -= pull
				edit.new.start -= pull
				limit -= pull
			}
			merge_previous = widened.len != 0 && limit == 0
		}
		mut limit := if index + 1 < inlay_edits.len {
			min_int(inlay_edits[index + 1].old.start - edit.old.end, inlay_edits[index + 1].new.start - edit.new.end)
		} else {
			min_int(old_len - edit.old.end, new_len - edit.new.end)
		}
		for {
			old := seek_offset(&state.snapshot.transforms, edit.old.end, true, .right)
			new := seek_offset(&new_transforms, edit.new.end, true, .right)
			old_extension := if old.index < state.snapshot.transforms.len && state.snapshot.transforms[old.index].is_fold() {
				old.end.input.len - edit.old.end
			} else {
				0
			}
			new_extension := if new.index < new_transforms.len && new_transforms[new.index].is_fold() {
				new.end.input.len - edit.new.end
			} else {
				0
			}
			extension := min_int(max_int(old_extension, new_extension), limit)
			if extension == 0 { break }
			edit.old.end += extension
			edit.new.end += extension
			limit -= extension
		}
		if merge_previous {
			widened[widened.len - 1].old.end = edit.old.end
			widened[widened.len - 1].new.end = edit.new.end
		} else {
			widened << edit
		}
	}
	mut fold_edits := []FoldEdit{cap: widened.len}
	for edit in widened {
		old_start := seek_offset(&state.snapshot.transforms, edit.old.start, true, .left)
		old_end := seek_offset(&state.snapshot.transforms, edit.old.end, true, .right)
		new_start := seek_offset(&new_transforms, edit.new.start, true, .left)
		new_end := seek_offset(&new_transforms, edit.new.end, true, .right)
		fold_edits << FoldEdit{ old: OffsetRange{old_start.start.output.len + edit.old.start - old_start.start.input.len, old_end.start.output.len + edit.old.end - old_end.start.input.len}, new: OffsetRange{new_start.start.output.len + edit.new.start - new_start.start.input.len, new_end.start.output.len + edit.new.end - new_end.start.input.len} }
	}
	state.snapshot.transforms.clear()
	state.snapshot.transforms = new_transforms
	state.snapshot.inlay_snapshot.drop()
	state.snapshot.inlay_snapshot = inlay_snapshot
	state.snapshot.version++
	return consolidate_fold_edits(fold_edits)
}
