// SPDX-License-Identifier: GPL-3.0-or-later
module splitcommit

pub fn edit_starts_on_service_file(engine &Engine, patch &Patch, split u64) !bool {
	location := engine.locate(patch, i64(split))!
	return location.present && is_service_file(&location.value.filename)
}

pub fn sample_split_point(engine &Engine, patch &Patch, mut rng RandomSource) !u64 {
	count := edit_count(patch)
	if count == 0 { return 0 }
	mut split := rng.range(1, count)!
	for _ in 1 .. max_split_point_sampling_attempts {
		if !edit_starts_on_service_file(engine, patch, split)! { break }
		split = rng.range(1, count)!
	}
	return split
}

pub fn split_ordered_patch(engine &Engine, patch &Patch, split u64) !SplitCommit {
	mut selected := []u64{}
	for index := u64(0); index < split; index++ { selected << index }
	pair := engine.api.extract_edits(engine.state.get(), patch, &selected)!
	mut target := pair.target.clone()
	if target.hunks.len > 0 {
		header := header_for_edit(engine, patch, split)!
		if header.present { target.header = header.text.clone() }
	}
	mut source_text := engine.render(&pair.source)!
	target_text := engine.render(&target)!
	lines := rust_lines(&source_text)
	mut end := lines.len
	for index := lines.len - 1; index >= 0; index-- {
		if lines[index].starts_with('//') { end = index } else { break }
	}
	if end < lines.len {
		source_text = lines[..end].join('\n')
		if source_text.len > 0 { source_text += '\n' }
	}
	return SplitCommit{ source_patch: source_text, target_patch: target_text }
}

pub fn header_for_edit(engine &Engine, patch &Patch, edit u64) !Excerpt {
	if edit > u64(0x7fffffffffffffff) { return Excerpt{} }
	location := engine.locate(patch, i64(edit))!
	if !location.present { return Excerpt{} }
	if text := header_for_hunk(patch, location.value.hunk_index) {
		return Excerpt{ present: true, text: text.clone() }
	}
	return Excerpt{}
}

pub fn header_for_hunk(patch &Patch, hunk_index int) ?string {
	if hunk_index < 0 || hunk_index > patch.hunks.len { return none }
	for index := hunk_index - 1; index >= 0; index-- {
		hunk := &patch.hunks[index]
		mut headers := []string{}
		for line_index := hunk.lines.len - 1; line_index >= 0; line_index-- {
			line := &hunk.lines[line_index]
			if line.kind != .garbage { break }
			if trim_unicode(&line.text).len == 0 && headers.len == 0 { continue }
			if !line.text.starts_with('//') { break }
			headers << line.text.clone()
		}
		if headers.len > 0 { return render_reversed_header_lines(headers) }
	}
	lines := rust_lines(&patch.header)
	mut headers := []string{}
	for index := lines.len - 1; index >= 0; index-- {
		if headers.len == 0 && trim_unicode(&lines[index]).len == 0 { continue }
		if !lines[index].starts_with('//') { break }
		headers << lines[index].clone()
	}
	if headers.len == 0 { return none }
	return render_reversed_header_lines(headers)
}

pub fn render_reversed_header_lines(lines []string) string {
	mut ordered := lines.clone()
	ordered.reverse_in_place()
	return ordered.join('\n') + '\n'
}

pub fn generate_split_commit_at_split(engine &Engine, patch &Patch, split u64,
	mut rng RandomSource) !GeneratedSplitCommit {
	pair := split_ordered_patch(engine, patch, split)!
	seed := rng.range(1, 10000)!
	human := imitate_human_edits(engine, &pair.source_patch, &pair.target_patch, seed)!
	commit := SplitCommit{ source_patch: human.source_patch.clone(), target_patch: human.target_patch.clone() }
	cursor := if human.cursor.present {
		human.cursor.clone()
	} else {
		sample_cursor_position(engine, &commit, mut rng)!
	}
	if !cursor.present { return error('failed to sample cursor position') }
	return GeneratedSplitCommit{ split: split, split_commit: commit, cursor: cursor.value.clone(), cursor_from_human_edit: human.cursor.present }
}

pub fn classify_generated_split_commit(engine &Engine, generated &GeneratedSplitCommit) !OptionalKind {
	target := engine.parse(&generated.split_commit.target_patch)!
	location := engine.locate(&target, 0)!
	if !location.present { return OptionalKind{} }
	next := &location.value
	if next.filename != generated.cursor.file {
		return OptionalKind{ present: true, value: .cross_file }
	}
	if generated.cursor_from_human_edit && next.target_line_number == generated.cursor.line {
		return OptionalKind{ present: true, value: .fim }
	}
	return OptionalKind{ present: true, value: if distance(next.target_line_number, generated.cursor.line) <= same_file_near_line_threshold {
		.same_file_near
	} else {
		.same_file_far
	} }
}

pub fn split_can_match_kind(locations &[]EditLocation, split u64, kind SplitPointKind) bool {
	if split == 0 || split >= u64(locations.len) { return false }
	previous := locations[int(split - 1)].clone()
	next := locations[int(split)].clone()
	return match kind {
		.fim { next.patch_line.kind == .addition }
		.same_file_near { true }
		.same_file_far {
			previous.filename == next.filename && distance(previous.target_line_number, next.target_line_number) > same_file_near_line_threshold
		}
		.cross_file { previous.filename != next.filename }
	}
}

pub fn sample_split_commit_of_kind(engine &Engine, patch &Patch, kind SplitPointKind,
	mut rng RandomSource) !GeneratedSplitCommit {
	locations := engine.locations(patch)!
	mut candidates := []u64{}
	for split in 1 .. locations.len {
		if !is_service_file(&locations[split].filename) && split_can_match_kind(&locations, u64(split), kind) {
			candidates << u64(split)
		}
	}
	shuffled := rng.shuffle(&candidates)!
	for split in shuffled {
		for _ in 0 .. max_split_point_sampling_attempts {
			generated := generate_split_commit_at_split(engine, patch, split, mut rng) or { continue }
			actual := classify_generated_split_commit(engine, &generated)!
			if actual.present && actual.value == kind { return generated }
		}
	}
	return NoMatchingSplitPointError{ kind: kind }
}

pub fn locate_end_of_last_edit(engine &Engine, patch &Patch) !OptionalCursor {
	location := engine.locate(patch, -1)!
	if !location.present { return OptionalCursor{} }
	loc := &location.value
	if loc.patch_line.kind !in [.addition, .deletion] { return OptionalCursor{} }
	length := if loc.patch_line.kind == .addition { u64(loc.patch_line.text.len) } else { u64(1) }
	return OptionalCursor{ present: true, value: CursorPosition{ file: loc.filename.clone(), line: loc.target_line_number, column: length, line_length: length } }
}

pub fn locate_beginning_of_first_edit(engine &Engine, patch &Patch) !OptionalCursor {
	location := engine.locate(patch, 0)!
	if !location.present { return OptionalCursor{} }
	loc := &location.value
	if loc.hunk_index < 0 || loc.hunk_index >= patch.hunks.len { return OptionalCursor{} }
	hunk := &patch.hunks[loc.hunk_index]
	mut length := u64(0)
	if loc.line_index_within_hunk > 0 && loc.line_index_within_hunk - 1 < hunk.lines.len {
		previous := &hunk.lines[loc.line_index_within_hunk - 1]
		if previous.kind == .garbage { return OptionalCursor{} }
		length = max_u64(u64(previous.text.len), 1) - 1
	}
	return OptionalCursor{ present: true, value: CursorPosition{ file: loc.filename.clone(), line: max_u64(saturating_sub(loc.target_line_number, 1), 1), column: saturating_sub(length, 1), line_length: length } }
}

pub fn sample_cursor_position(engine &Engine, split &SplitCommit, mut rng RandomSource) !OptionalCursor {
	source := engine.parse(&split.source_patch)!
	source_cursor := locate_end_of_last_edit(engine, &source)!
	target := engine.parse(&split.target_patch)!
	target_cursor := locate_beginning_of_first_edit(engine, &target)!
	prefer_source := rng.boolean(0.8)!
	mut chosen := if prefer_source {
		if source_cursor.present { source_cursor.clone() } else { target_cursor.clone() }
	} else {
		if target_cursor.present { target_cursor.clone() } else { source_cursor.clone() }
	}
	should_jitter := rng.boolean(0.2)!
	if should_jitter && chosen.present {
		offset := rng.range(1, 5)!
		mut cursor := chosen.value.clone()
		if rng.boolean(0.5)! {
			cursor.column = min_u64(saturating_add(cursor.column, offset), cursor.line_length)
		} else {
			cursor.column = saturating_sub(cursor.column, offset)
		}
		chosen = OptionalCursor{ present: true, value: cursor }
	}
	return chosen
}

pub fn get_cursor_excerpt(engine &Engine, cursor &CursorPosition, source_text &string,
	target_text &string) !Excerpt {
	mut lines := []string{}
	mut first_line := u64(0)
	source := engine.parse(source_text)!
	location := engine.locate(&source, -1)!
	if location.present {
		loc := &location.value
		if loc.filename == cursor.file && loc.target_line_number == cursor.line
			&& loc.hunk_index >= 0 && loc.hunk_index < source.hunks.len {
			hunk := &source.hunks[loc.hunk_index]
			first_line = u64(hunk.new_start)
			for line in hunk.lines {
				if line.kind in [.addition, .context] { lines << line.text.clone() }
			}
			if lines.len == 0 {
				first_line = u64(hunk.old_start)
				for line in hunk.lines { if line.kind == .deletion { lines << line.text.clone() } }
			}
		}
	}
	if lines.len == 0 {
		target := engine.parse(target_text)!
		for hunk in target.hunks {
			if hunk.filename != cursor.file { continue }
			first_line = u64(hunk.new_start)
			for line in hunk.lines {
				if line.kind in [.deletion, .context] { lines << line.text.clone() }
			}
			if lines.len == 0 {
				for line in hunk.lines { if line.kind != .garbage { lines << line.text.clone() } }
			}
			if lines.len > 0 { break }
		}
	}
	if lines.len == 0 {
		for hunk in source.hunks {
			if hunk.filename != cursor.file { continue }
			first_line = u64(hunk.new_start)
			for line in hunk.lines {
				if line.kind in [.addition, .context] { lines << line.text.clone() }
			}
			if lines.len == 0 {
				first_line = u64(hunk.old_start)
				for line in hunk.lines { if line.kind == .deletion { lines << line.text.clone() } }
			}
			if lines.len > 0 { break }
		}
	}
	if lines.len == 0 { return Excerpt{} }
	for index in 0 .. lines.len {
		if first_line + u64(index) != cursor.line { continue }
		line := lines[index].clone()
		column := int(floor_char_boundary(&line, min_u64(cursor.column, u64(line.len))))
		lines[index] = line[..column] + '<|user_cursor|>' + line[column..]
		break
	}
	return Excerpt{ present: true, text: lines.join('\n') }
}
