// SPDX-License-Identifier: GPL-3.0-or-later
module editorfold

pub fn clip_offset(text &string, offset u64, bias Bias) u64 {
	mut clipped := min_u64(offset, u64(text.len))
	for clipped > 0 && clipped < u64(text.len) && (*text)[int(clipped)] & 0xc0 == 0x80 {
		if bias == .left { clipped-- } else { clipped++ }
	}
	return clipped
}

fn contains_at(text &string, offset u64, fingerprint &string) bool {
	if offset > u64(text.len) || u64(fingerprint.len) > u64(text.len) - offset { return false }
	for i, byte in fingerprint { if (*text)[int(offset) + i] != byte { return false } }
	return true
}

// Helper: search for fingerprint in buffer, return offset if found
fn find_fingerprint(text &string, fingerprint &string, search_start u64) ?u64 {
	mut byte_offset := clip_offset(text, search_start, .left)
	search_end := if fingerprint.len > text.len { u64(0) } else { u64(text.len - fingerprint.len) }
	for byte_offset < u64(text.len) {
		if byte_offset > search_end { break }
		if contains_at(text, byte_offset, fingerprint) { return byte_offset }
		byte_offset++
		for byte_offset < u64(text.len) && (*text)[int(byte_offset)] & 0xc0 == 0x80 {
			byte_offset++
		}
	}
	return none
}

pub fn fingerprint_fold(text &string, range OffsetRange) StoredFold {
	assert range.start <= range.end && range.end <= u64(text.len)
	// Extract fingerprints - content at fold boundaries for validation on restore
	// Both fingerprints must be INSIDE the fold to avoid capturing surrounding
	// content that might change independently.
	// start_fp: first min(32, fold_len) bytes of fold content
	// end_fp: last min(32, fold_len) bytes of fold content
	// Clip to character boundaries to handle multibyte UTF-8 characters.
	fold_len := range.end - range.start
	start_fp_end := clip_offset(text, range.start + min_u64(u64(32), fold_len), .left)
	end_minus := if range.end >= 32 { range.end - 32 } else { u64(0) }
	end_fp_start := clip_offset(text, max_u64(end_minus, range.start), .right)
	return StoredFold{
		start:             range.start
		end:               range.end
		start_fingerprint: (*text)[int(range.start)..int(start_fp_end)]
		end_fingerprint:   (*text)[int(end_fp_start)..int(range.end)]
	}
}

pub fn (mut editor Editor) folds_did_change(mut host Host) {
	if editor.mode == .minimap || host.settings().restore_empty_tab { return }
	snapshot := host.snapshot(&editor, .display)
	if !snapshot.singleton { return }
	folds := host.folds_in_range(&snapshot, OffsetRange{ end: u64(snapshot.text.len) })
	mut in_memory := []PointRange{}
	for fold in folds { in_memory << host.range_to_points(&snapshot, fold.range) }
	host.update_restoration(&editor, in_memory)
	workspace_id := host.workspace_id(&editor) or { return }
	// Get file path for path-based fold storage (survives tab close)
	file_path := host.file_path(&editor.buffer) or { return }
	mut db_folds := []StoredFold{}
	for fold in folds {
		range := host.range_to_offsets(&snapshot, fold.range)
		db_folds << fingerprint_fold(&snapshot.text, range)
	}
	db := host.database()
	work := Work{ kind: .persist, editor: editor.identity.clone(), database: [db], workspace_id: workspace_id, file_path: file_path, folds: db_folds }
	editor.serialize_tasks = [host.spawn(work)]
}

pub fn (scan NewlineScan) run(mut host Host) NewlineChanges {
	mut new_ranges := []AnchorRange{}
	for i, byte in scan.snapshot.text {
		if byte == `\n` {
			new_ranges << AnchorRange{ start: host.anchor(&scan.snapshot, u64(i), .right), end: host.anchor(&scan.snapshot, u64(i + 1), .left) }
		}
	}
	mut existing_ranges := []AnchorRange{}
	for fold in scan.existing {
		if tag := fold.placeholder.type_tag {
			if tag == newline_type_tag { existing_ranges << fold.range }
		}
	}
	return NewlineChanges{ new_ranges: new_ranges, existing_ranges: existing_ranges }
}

pub fn (mut editor Editor) refresh_single_line_folds(mut host Host) {
	if editor.mode != .single_line { return }
	snapshot := host.snapshot(&editor, .editor)
	if snapshot.max_point.row == 0 { return }
	existing := host.folds_in_range(&snapshot, OffsetRange{ end: u64(snapshot.text.len) })
	request := host.start_newline_scan(NewlineScan{ snapshot: snapshot, existing: existing })
	editor.folding_newlines = [host.spawn(Work{ kind: .newlines, editor: editor.identity.clone(), requests: [request] })]
}

fn newline_placeholder() Placeholder {
	return Placeholder{
		constrain_width: false
		merge_adjacent:  false
		type_tag:        newline_type_tag
		collapsed_text:  none
		render_spec:     [RenderPlan{ kind: 'div', background: 'status.hint_background', border_bottom: 1, size_full: true, font: 'buffer_font', border_color: 'status.hint', text: '\\n' }]
	}
}

// Executor hosts poll this continuation without a live editor; persistence
// captures the database, path, and fingerprints independently of the UI.
pub fn (mut work Work) poll_background(mut host Host) PollState {
	assert work.kind == .persist
	if work.done { return .ready }
	if work.stage == 0 {
		work.requests = [host.start_timer(serialization_throttle_ms)]
		work.stage = 1
		return .pending
	}
	if work.stage == 1 {
		if host.poll_native(&work.requests[0]).state == .pending { return .pending }
		assert work.database.len == 1
		if work.folds.len == 0 {
			// No folds - delete any persisted folds for this file
			work.requests = [host.delete_file_folds(&work.database[0], work.workspace_id, work.file_path.clone())]
		} else {
			work.requests = [host.save_file_folds(&work.database[0], work.workspace_id, work.file_path.clone(), work.folds.clone())]
		}
		work.stage = 2
		return .pending
	}
	result := host.poll_native(&work.requests[0])
	if result.state == .pending { return .pending }
	if result.error_message.len > 0 {
		operation := if work.folds.len == 0 { 'deleting' } else { 'persisting' }
		host.log_error('${operation} file folds for workspace WorkspaceId(${work.workspace_id}): ${result.error_message}')
	}
	work.requests.clear()
	work.done = true
	return .ready
}

pub fn (mut work Work) poll(mut editor Editor, mut host Host) PollState {
	if work.kind == .persist { return work.poll_background(mut host) }
	if work.done { return .ready }
	if work.kind == .newlines {
		assert work.requests.len == 1
		mut result := host.poll_newline_scan(&work.requests[0])
		if result.state == .pending { return .pending }
		assert result.values.len == 1
		changes := result.values.pop()
		work.requests.clear()
		work.done = true
		if changes.new_ranges == changes.existing_ranges { return .ready }
		mut owner := work.editor.upgrade() or { return .ready }
		defer { owner.release() }
		if owner.id() != editor.identity.id { return .ready }
		placeholder := newline_placeholder()
		mut creases := []Crease{}
		for range in changes.new_ranges {
			creases << Crease{ range: range, placeholder: placeholder.clone() }
		}
		mut existing := []TextRange{}
		for range in changes.existing_ranges { existing << range }
		host.map_remove_type(&editor.display_map, existing, newline_type_tag)
		host.map_fold(&editor.display_map, creases)
		return .ready
	}
	work.done = true
	mut owner := work.editor.upgrade() or { return .ready }
	defer { owner.release() }
	if owner.id() != editor.identity.id { return .ready }
	snapshot := host.snapshot(&editor, .buffer)
	for id in snapshot.all_buffer_ids {
		if work.kind == .fold_all {
			editor.fold_buffer(id, mut host)
		} else {
			editor.unfold_buffer(id, mut host)
		}
	}
	return .ready
}

/// Load folds from the file_folds database table by file path.
/// Used when manually opening a file that was previously closed.
pub fn (mut editor Editor) load_folds_from_db(workspace_id i64, file_path string, mut host Host) {
	if editor.mode == .minimap || host.settings().restore_empty_tab { return }
	folds := host.get_file_folds(workspace_id, &file_path) or {
		host.log_error(err.msg())
		return
	}
	if folds.len == 0 { return }
	snapshot := host.snapshot(&editor, .buffer)
	ranges := restore_fold_ranges(&snapshot.text, &folds)
	if ranges.len > 0 { editor.fold_ranges(ranges, false, mut host) }
}

pub fn restore_fold_ranges(text &string, folds &[]StoredFold) []TextRange {
	mut search_start := u64(0)
	mut valid := []TextRange{}
	for fold in folds {
		sfp := fold.start_fingerprint or { continue }
		efp := fold.end_fingerprint or { continue }
		start_matches := fold.start < u64(text.len) && contains_at(text, fold.start, &sfp)
		efp_check_pos := if fold.end >= u64(efp.len) { fold.end - u64(efp.len) } else { u64(0) }
		end_matches := efp_check_pos >= fold.start && fold.end <= u64(text.len) && contains_at(text, efp_check_pos, &efp)
		mut new_start := u64(0)
		mut new_end := u64(0)
		if start_matches && end_matches {
			new_start = fold.start
			new_end = fold.end
		} else if sfp == efp {
			new_start = find_fingerprint(text, &sfp, search_start) or { continue }
			assert fold.end >= fold.start
			new_end = new_start + fold.end - fold.start
		} else {
			new_start = find_fingerprint(text, &sfp, search_start) or { continue }
			efp_pos := find_fingerprint(text, &efp, new_start + u64(sfp.len)) or { continue }
			new_end = efp_pos + u64(efp.len)
		}
		search_start = new_end
		if new_end <= new_start { continue }
		valid << OffsetRange{ start: clip_offset(text, new_start, .left), end: clip_offset(text, new_end, .right) }
	}
	return valid
}
