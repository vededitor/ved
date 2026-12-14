module commitview

import sync.arc

pub fn worktree_id_for_repo_path(repository &Repository, project &Project, path &string) ?u64 {
	if *path in repository.path_mappings { return repository.path_mappings[*path].worktree_id }
	if repository.work_directory_abs_path in project.directory_worktrees {
		return project.directory_worktrees[repository.work_directory_abs_path]
	}
	if project.worktrees.len > 0 { return project.worktrees[0].id }
	return none
}

pub fn (blob &GitBlob) as_local() ?string { return none }

pub fn (blob &GitBlob) disk_state() DiskState {
	return DiskState{ historic: true, was_deleted: blob.is_deleted }
}

pub fn (blob &GitBlob) path_style() string {
	$if windows {
		return 'windows'
	} $else {
		return 'posix'
	}
}

pub fn (blob &'a GitBlob) path['a]() &'a string { return blob.path_owner.get() }

pub fn (blob &GitBlob) full_path() string { return blob.path_owner.get().clone() }

pub fn (blob &'a GitBlob) file_name['a]() &'a string { return blob.display_name_owner.get() }

pub fn (blob &GitBlob) worktree_id() u64 { return blob.worktree }

pub fn (blob &GitBlob) to_proto() !ProtoFile {
	return error('GitBlob.to_proto is unimplemented in the upstream source')
}

pub fn (blob &GitBlob) is_private() bool { return false }

pub fn (blob &GitBlob) can_open() bool { return !blob.is_binary }

pub fn detect_line_ending(text &string) LineEnding {
	mut maximum := if text.len < 1000 { text.len } else { 1000 }
	for maximum > 0 && maximum < text.len && ((*text)[maximum] & 0xc0) == 0x80 { maximum-- }
	for index in 0 .. maximum {
		if (*text)[index] == `\n` {
			return if index > 0 && (*text)[index - 1] == `\r` { .windows } else { .unix }
		}
	}
	$if windows {
		return .windows
	} $else {
		return .unix
	}
}

pub fn normalize_line_endings(text &string) string {
	return text.replace('\r\n', '\n').replace('\r', '\n')
}

pub fn buffer_point(text &string, offset int) Point {
	end := if offset < 0 {
		0
	} else if offset > text.len {
		text.len
	} else {
		offset
	}
	mut row := 0
	mut column := 0
	for index in 0 .. end {
		if (*text)[index] == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

pub fn build_buffer(text string, blob arc.Arc[GitBlob], registry string, owner &arc.Arc[Backend], mut runtime Runtime) !arc.Arc[Buffer] {
	line_ending := detect_line_ending(&text)
	normalized := normalize_line_endings(&text)
	find_language := owner.get().find_language
	languages := find_language(LanguageRequest{ registry: registry.clone(), path: blob.get().path().clone(), text: normalized.clone() })!
	mut language := ?string(none)
	if languages.len > 0 {
		load_language := owner.get().load_language
		loaded := load_language(LoadLanguageRequest{ registry: registry.clone(), language: languages[0].clone() }) or {
			runtime.errors << err.msg()
			[]string{}
		}
		if loaded.len > 0 { language = loaded[0].clone() }
	}
	return arc.new(Buffer{ id: runtime.allocate_id(), text: normalized, blob: blob, line_ending: line_ending, language: language, registry: registry })
}

pub fn build_buffer_diff(old_text ?string, buffer &arc.Arc[Buffer], registry &string, owner &arc.Arc[Backend]) !DiffData {
	base_text := if text := old_text { ?string(normalize_line_endings(&text)) } else { none }
	calculate := owner.get().calculate_diff
	return calculate(DiffRequest{ base_text: base_text, buffer: buffer.clone(), registry: registry.clone() })
}

fn short_sha(sha &string, length int) string {
	if sha.len < length || (length < sha.len && ((*sha)[length] & 0xc0) == 0x80) {
		return sha.clone()
	}
	return sha[..length].clone()
}

pub fn (mut view CommitView) append_commit_file(file CommitFile, fold bool, mut runtime Runtime) !(u64, FileStatus) {
	is_created := file.old_text == none
	is_deleted := file.new_text == none
	borrowed_file := &file
	new_text := if file.is_binary {
		'(binary file not shown)'.to_owned()
	} else {
		if text := borrowed_file.new_text { text.clone() } else { ''.to_owned() }
	}
	old_text := if file.is_binary {
		?string(none)
	} else {
		if text := borrowed_file.old_text { ?string(text.clone()) } else { none }
	}
	repository := view.core.get().repository.snapshot()
	worktree := worktree_id_for_repo_path(&repository, view.core.get().project.get(), &file.path) or { return error('project has no worktrees') }
	sha := short_sha(&view.core.get().commit.get().sha, 7)
	parts := file.path.split('/')
	file_name := if parts.len > 0 && parts.last().len > 0 {
		parts.last().clone()
	} else {
		file.path.clone()
	}
	blob := arc.new(git_blob(file.path.clone(), worktree, is_deleted, file.is_binary, '${sha} - ${file_name}'))
	registry := &view.core.get().project.get().language_registry
	buffer := build_buffer(new_text, blob, registry.clone(), &view.owner, mut runtime)!
	status := FileStatus{
		index_status: if is_created {
			.added
		} else if is_deleted {
			.deleted
		} else {
			.modified
		}
	}
	diff := if file.is_binary {
		DiffData{ unchanged: true }
	} else {
		build_buffer_diff(old_text, &buffer, registry, &view.owner)!
	}
	mut ranges := []PointRange{}
	if file.is_binary || diff.hunks.len == 0 {
		ranges << PointRange{ end: buffer_point(&buffer.get().text, buffer.get().text.len) }
	} else {
		for hunk in diff.hunks {
			ranges << PointRange{ start: buffer_point(&buffer.get().text, hunk.start), end: buffer_point(&buffer.get().text, hunk.end) }
		}
	}
	// Batch the insertion of excerpts and yield between batches, to avoid
	// blocking the main thread when a single file has many hunks.
	mut batch_end := 0
	for batch_end < ranges.len {
		first := batch_end == 0
		batch_end = if batch_end + 10 < ranges.len { batch_end + 10 } else { ranges.len }
		if !runtime.workspace_alive {
			return error('commit view context closed during file loading')
		}
		mut snapshot := view.core.get().multibuffer.snapshot()
		entry := ExcerptFile{ path: file.path.clone(), buffer: buffer.clone(), diff: diff.clone(), ranges: ranges[..batch_end].clone(), context_lines: runtime.context_lines }
		mut existing := -1
		for index, current in snapshot.files {
			if current.path == file.path {
				existing = index
				break
			}
		}
		if existing < 0 {
			snapshot.files << entry
		} else {
			snapshot.files[existing] = entry
		}
		snapshot.files.sort_with_compare(fn (a &ExcerptFile, b &ExcerptFile) int {
			return if a.path < b.path {
				-1
			} else if a.path > b.path {
				1
			} else {
				0
			}
		})
		view.core.get().multibuffer.replace(snapshot)
		if first && view.editor.active_buffer_id == 0 {
			view.editor.active_buffer_id = buffer.get().id
		}
		if first && view.editor.style == .split { view.editor.split_count++ }
		if first && fold && buffer.get().id !in view.editor.folded {
			view.editor.folded << buffer.get().id
		}
		runtime.batches << BatchRecord{ buffer_id: buffer.get().id, path: file.path.clone(), count: batch_end, first: first, fold: first && fold, split: first && view.editor.style == .split }
		if batch_end < ranges.len {
			yield_now := view.owner.get().yield_now
			yield_now()!
			runtime.yields++
		}
	}
	return buffer.get().id, status
}

pub fn (mut view CommitView) reveal_first_file(buffer_id u64, mut runtime Runtime) ! {
	display_snapshot := view.owner.get().display
	snapshot := display_snapshot(DisplayRequest{ view_id: view.core.get().id, snapshot: view.core.get().multibuffer.snapshot(), buffer_id: buffer_id })!
	// Since we're guaranteed that the file we're
	// dealing with is the first one for which excerpts
	// are added, we can constrain our search range to
	// simply
	// `DisplayRow(0)..DisplayRow(header_height)`, as
	// the block should always be found within that.
	for block in snapshot.blocks {
		if block.row < 0 || block.row >= snapshot.header_height || block.buffer_id != buffer_id || block.kind !in [
			'buffer_header',
			'folded_buffer',
		] {
			continue
		}
		view.editor.selection = block.anchor
		view.editor.active_buffer_id = buffer_id
		view.editor.selection_autoscroll = false
		view.editor.navigation_history_enabled = false
		// The excerpt's anchor points to its first text line, below the file header.
		// Scrolling to that anchor alone would leave the header above the viewport.
		//
		// As such, we use the difference between the header and text display rows as an
		// offset so the viewport starts at the header while following the text anchor
		// as other files might be inserted before it.
		view.editor.scroll = ScrollAnchor{ anchor: block.anchor, offset_y: f64(block.row - block.anchor_row) }
		break
	}
}
