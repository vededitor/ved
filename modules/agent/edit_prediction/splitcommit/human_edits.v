// SPDX-License-Identifier: GPL-3.0-or-later
module splitcommit

fn joined_tokens(tokens &[]string, start int, end int) string {
	assert start >= 0 && end >= start && end <= tokens.len
	mut text := ''.to_owned()
	for index in start .. end { text += tokens[index] }
	return text
}

pub fn fuzzy_ratio(engine &Engine, first &string, second &string) !u32 {
	if first.len == 0 && second.len == 0 { return 100 }
	if first.len == 0 || second.len == 0 { return 0 }
	operations := engine.api.diff_chars(engine.state.get(), first, second)!
	mut matching := u64(0)
	for operation in operations {
		if operation.tag == .equal { matching += u64(operation.new_end - operation.new_start) }
	}
	// Preserve the source's byte-length denominator even though ops count chars.
	return u32((2 * matching * 100) / (u64(first.len) + u64(second.len)))
}

pub fn imitate_human_edits(engine &Engine, source_text &string, target_text &string,
	seed u64) !HumanEditResult {
	no_change := HumanEditResult{ source_patch: source_text.clone(), target_patch: target_text.clone() }
	source_patch := engine.parse(source_text)!
	target_patch := engine.parse(target_text)!
	if target_patch.hunks.len == 0 { return no_change }
	target_location := engine.locate(&target_patch, 0)!
	if !target_location.present || target_location.value.patch_line.kind != .addition {
		return no_change
	}
	target := target_location.value.clone()
	target_line := target.patch_line.text.clone()
	source_locations := engine.locations(&source_patch)!
	mut same_line_edit := false
	for location in source_locations {
		if location.filename == target.filename && location.target_line_number == target.target_line_number {
			same_line_edit = true
			break
		}
	}
	source := if source_locations.len > 0 {
		source_locations[source_locations.len - 1].clone()
	} else {
		EditLocation{}
	}
	is_replacement := source_locations.len > 0 && source.patch_line.kind == .deletion
		&& source.filename == target.filename && source.target_line_number == target.target_line_number
	if !is_replacement && same_line_edit { return no_change }
	source_line := if is_replacement { source.patch_line.text.clone() } else { ''.to_owned() }
	if source_line == target_line { return no_change }
	source_tokens := engine.api.tokenize(engine.state.get(), &source_line)!
	target_tokens := engine.api.tokenize(engine.state.get(), &target_line)!
	operations := engine.api.diff_tokens(engine.state.get(), &source_tokens, &target_tokens)!
	mut candidates := []CandidateSplit{}
	mut edit_offset := u64(0)
	mut final_offset := u64(0)
	for operation in operations {
		match operation.tag {
			.equal {
				text := joined_tokens(&source_tokens, operation.old_start, operation.old_end)
				final_offset += u64(text.len)
			}
			.replace {
				inserted := joined_tokens(&target_tokens, operation.new_start, operation.new_end)
				deleted := joined_tokens(&source_tokens, operation.old_start, operation.old_end)
				push_typed_text_candidates(mut candidates, edit_offset, &target_line, final_offset, &inserted)
				push_deleted_text_candidates(mut candidates, edit_offset + u64(inserted.len), &deleted)
				edit_offset += u64(inserted.len) + u64(deleted.len)
				final_offset += u64(inserted.len)
			}
			.insert {
				inserted := joined_tokens(&target_tokens, operation.new_start, operation.new_end)
				push_typed_text_candidates(mut candidates, edit_offset, &target_line, final_offset, &inserted)
				edit_offset += u64(inserted.len)
				final_offset += u64(inserted.len)
			}
			.delete {
				deleted := joined_tokens(&source_tokens, operation.old_start, operation.old_end)
				push_deleted_text_candidates(mut candidates, edit_offset, &deleted)
				edit_offset += u64(deleted.len)
			}
		}
	}
	selected := weighted_select_candidate(&candidates, seed) or { return no_change }
	split_offset := selected.edit_byte_offset
	mut edit_index := u64(0)
	mut intermediate := ''.to_owned()
	mut found := false
	mut last_old_end := 0
	for operation in operations {
		match operation.tag {
			.equal {
				intermediate += joined_tokens(&source_tokens, operation.old_start, operation.old_end)
				last_old_end = operation.old_end
			}
			.replace {
				deleted := joined_tokens(&source_tokens, operation.old_start, operation.old_end)
				inserted := joined_tokens(&target_tokens, operation.new_start, operation.new_end)
				length := u64(deleted.len) + u64(inserted.len)
				if edit_index + length >= split_offset {
					offset := split_offset - edit_index
					if offset < u64(inserted.len) {
						boundary := floor_char_boundary(&inserted, offset)
						intermediate += inserted[..int(boundary)]
					} else {
						intermediate += inserted
						deleted_offset := offset - u64(inserted.len)
						boundary := floor_char_boundary(&deleted, min_u64(deleted_offset, u64(deleted.len)))
						intermediate += deleted[..int(boundary)]
					}
					found = true
					last_old_end = operation.old_end
					break
				} else {
					edit_index += length
					intermediate += inserted
					last_old_end = operation.old_end
				}
			}
			.insert {
				inserted := joined_tokens(&target_tokens, operation.new_start, operation.new_end)
				if edit_index + u64(inserted.len) >= split_offset {
					boundary := floor_char_boundary(&inserted, split_offset - edit_index)
					intermediate += inserted[..int(boundary)]
					found = true
					break
				} else {
					edit_index += u64(inserted.len)
					intermediate += inserted
				}
			}
			.delete {
				deleted := joined_tokens(&source_tokens, operation.old_start, operation.old_end)
				if edit_index + u64(deleted.len) >= split_offset {
					boundary := floor_char_boundary(&deleted, split_offset - edit_index)
					intermediate += deleted[..int(boundary)]
					found = true
					// Preserve the source's token/byte clamping at this boundary.
					last_old_end = operation.old_start + int(min_u64(boundary, u64(operation.old_end - operation.old_start)))
					break
				} else {
					edit_index += u64(deleted.len)
					intermediate += deleted
					last_old_end = operation.old_end
				}
			}
		}
	}
	if !found { return no_change }
	line := if is_replacement { source.source_line_number } else { target.target_line_number }
	column := u64(intermediate.len) + 1
	remainder_source := joined_tokens(&source_tokens, last_old_end, source_tokens.len)
	remainder_target := if last_old_end < target_tokens.len {
		joined_tokens(&target_tokens, last_old_end, target_tokens.len)
	} else {
		''.to_owned()
	}
	if fuzzy_ratio(engine, &remainder_source, &remainder_target)! > 35 {
		intermediate += remainder_source.clone()
	}
	if trim_unicode(&intermediate).len == 0 || intermediate == source_line { return no_change }
	cursor := CursorPosition{ file: target.filename.clone(), line: line, column: min_u64(column, u64(intermediate.len)), line_length: u64(intermediate.len) }
	mut new_source := source_patch
	if is_replacement {
		if source.hunk_index >= 0 && source.hunk_index < new_source.hunks.len {
			new_source.hunks[source.hunk_index].lines.insert(source.line_index_within_hunk + 1, PatchLine{ kind: .addition, text: intermediate.clone() })
			new_source.hunks[source.hunk_index].new_count++
		}
	} else {
		last_edit := engine.locate(&new_source, -1)!
		if last_edit.present {
			last := &last_edit.value
			if last.hunk_index >= 0 && last.hunk_index < new_source.hunks.len {
				new_source.hunks[last.hunk_index].lines.insert(last.line_index_within_hunk + 1, PatchLine{ kind: .addition, text: intermediate.clone() })
				new_source.hunks[last.hunk_index].new_count++
			}
		} else if target.hunk_index >= 0 && target.hunk_index < target_patch.hunks.len {
			original := &target_patch.hunks[target.hunk_index]
			mut hunk := original.clone()
			hunk.lines.clear()
			for index, patch_line in original.lines {
				if index == target.line_index_within_hunk {
					hunk.lines << PatchLine{ kind: .addition, text: intermediate.clone() }
				} else if patch_line.kind != .addition {
					hunk.lines << patch_line.clone()
				}
			}
			hunk.new_count = hunk.old_count + 1
			new_source.hunks << hunk
			if new_source.header.len == 0 { new_source.header = target_patch.header.clone() }
		}
	}
	mut new_target := target_patch
	if target.hunk_index >= 0 && target.hunk_index < new_target.hunks.len {
		new_target.hunks[target.hunk_index].lines.insert(target.line_index_within_hunk, PatchLine{ kind: .deletion, text: intermediate.clone() })
		new_target.hunks[target.hunk_index].old_count++
	}
	return HumanEditResult{ source_patch: engine.render(&new_source)!, target_patch: engine.render(&new_target)!, cursor: OptionalCursor{ present: true, value: cursor } }
}
