// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module editorapp

import os
import strconv
import modules.text.textbuffer as tb
import time

fn document_test_directory() string {
	path := os.join_path(os.temp_dir(), 'zed-v-document-${os.getpid()}-${time.sys_mono_now()}')
	os.mkdir(path) or { panic(err) }
	return path
}

fn test_project_refresh_tracks_root_and_expanded_folders() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	root := os.join_path(directory, 'project')
	source := os.join_path(root, 'src')
	examples := os.join_path(source, 'examples')
	os.mkdir_all(examples) or { panic(err) }
	original := os.join_path(examples, 'old.v')
	os.write_file(original, 'old') or { panic(err) }
	mut tree := open_project_tree(root.clone()) or { panic(err) }
	tree.toggle(0) or { panic(err) }
	tree.toggle(1) or { panic(err) }
	assert tree.entries.map(it.name) == ['src', 'examples', 'old.v']
	assert !tree.check_disk()

	assets := os.join_path(root, 'assets')
	os.mkdir(assets) or { panic(err) }
	updated := os.join_path(examples, 'updated.v')
	os.rename(original, updated) or { panic(err) }
	os.write_file(os.join_path(source, 'main.v'), 'example') or { panic(err) }
	assert tree.check_disk()
	assert tree.entries.map(it.name) == ['assets', 'src', 'examples', 'updated.v', 'main.v']
	assert tree.entries.map(it.depth) == [0, 0, 1, 2, 1]
	assert tree.entries[1].expanded && tree.entries[2].expanded
	assert !tree.check_disk()

	os.write_file(os.join_path(assets, 'notes.txt'), 'notes') or { panic(err) }
	assert !tree.check_disk()
	tree.toggle(0) or { panic(err) }
	assert tree.entries[1].name == 'notes.txt'
	os.rm(updated) or { panic(err) }
	os.rmdir(examples) or { panic(err) }
	os.symlink(assets, examples) or { panic(err) }
	assert tree.check_disk()
	assert tree.entries.map(it.name) == ['assets', 'notes.txt', 'src', 'main.v']
	assert tree.entries[0].expanded && tree.entries[2].expanded

	moved := os.join_path(directory, 'moved')
	os.rename(root, moved) or { panic(err) }
	assert tree.check_disk() && !tree.available() && tree.entries.len == 0
	assert !tree.check_disk()
	os.rename(moved, root) or { panic(err) }
	assert tree.check_disk() && tree.available()
	assert tree.entries.map(it.name) == ['assets', 'src']
}

fn test_create_project_entries_with_missing_parents_and_exclusive_targets() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	root := os.join_path(directory, 'project')
	source := os.join_path(root, 'src')
	outside := os.join_path(directory, 'outside')
	os.mkdir_all(source) or { panic(err) }
	os.mkdir(outside) or { panic(err) }
	os.symlink(outside, os.join_path(root, 'linked')) or { panic(err) }
	os.symlink(os.join_path(outside, 'missing'), os.join_path(root, 'dangling')) or { panic(err) }
	blocked := os.join_path(source, 'blocked')
	os.write_file(blocked, 'existing file') or { panic(err) }
	mut tree := open_project_tree(root.clone()) or { panic(err) }
	for name in ['../escape', '/absolute', 'src//file', 'src/.', '.git/config', 'a\x00b'] {
		mut rejected := false
		tree.entry_target(&name) or { rejected = true }
		assert rejected
	}
	for name in ['linked/children/file', 'dangling/children/file', 'src/blocked/children/file'] {
		target := tree.entry_target(&name) or { panic(err) }
		assert !target.exists()
		mut rejected := false
		target.create(false) or { rejected = true }
		assert rejected
	}
	assert !os.exists(os.join_path(outside, 'children'))
	assert !os.exists(os.join_path(outside, 'missing'))
	assert os.read_file(blocked) or { panic(err) } == 'existing file'
	dangling := 'dangling'
	link := tree.entry_target(&dangling) or { panic(err) }
	assert link.exists()

	new_folder := 'src/new/children'
	folder := tree.entry_target(&new_folder) or { panic(err) }
	folder.create(true) or { panic(err) }
	assert os.is_dir(folder.path)
	row := tree.reveal_entry(&folder) or { panic('New folder missing from project tree') }
	assert tree.entries[row].name == 'children' && tree.entries[row].folder
	new_file := 'src/new/資料/é new.txt'
	file := tree.entry_target(&new_file) or { panic(err) }
	assert !file.exists()
	file.create(false) or { panic(err) }
	assert file.exists()
	assert os.read_file(file.path) or { panic(err) } == ''
	os.write_file(file.path, 'keep me') or { panic(err) }
	mut rejected := false
	file.create(false) or { rejected = true }
	assert rejected
	assert os.read_file(file.path) or { panic(err) } == 'keep me'
	file_row := tree.reveal_entry(&file) or { panic('New file missing from project tree') }
	assert tree.entries[file_row].name == 'é new.txt' && tree.entries[file_row].depth == 3
}

fn test_duplicate_project_entries_skips_collisions_and_preserves_tree_contents() {
	root := document_test_directory()
	defer { os.rmdir_all(root) or {} }
	folder := os.join_path(root, 'pack.v1')
	os.mkdir_all(os.join_path(folder, '資料')) or { panic(err) }
	bytes := 'data\x00\xff'
	os.write_file(os.join_path(folder, '資料', 'raw.bin'), bytes) or { panic(err) }
	os.chmod(os.join_path(folder, '資料', 'raw.bin'), 0o750) or { panic(err) }
	os.symlink('資料/raw.bin', os.join_path(folder, 'relative')) or { panic(err) }
	os.symlink('absent', os.join_path(folder, 'dangling')) or { panic(err) }
	os.write_file(os.join_path(root, 'archive.tar.gz'), 'original') or { panic(err) }
	first_copy := os.join_path(root, 'archive.tar copy.gz')
	os.write_file(first_copy, 'existing') or { panic(err) }
	reserved := [os.join_path(root, 'archive.tar copy 1.gz')]
	mut tree := open_project_tree(root.clone()) or { panic(err) }
	source_index := tree.entries.map(it.name).index('archive.tar.gz')
	copy := tree.duplicate_entry(source_index, &reserved) or { panic(err) }
	defer { drop_owned(copy) }
	assert copy.path == os.join_path(root, 'archive.tar copy 2.gz')
	assert os.read_file(copy.path) or { panic(err) } == 'original'
	assert os.read_file(first_copy) or { panic(err) } == 'existing'
	assert !os.exists(reserved[0])
	folder_copy := tree.duplicate_entry(0, &reserved) or { panic(err) }
	defer { drop_owned(folder_copy) }
	assert folder_copy.path == os.join_path(root, 'pack.v1 copy')
	file_copy := os.join_path(folder_copy.path, '資料', 'raw.bin')
	assert os.read_file(file_copy) or { panic(err) } == bytes
	metadata := os.stat(file_copy) or { panic(err) }
	assert metadata.mode & 0o777 == 0o750
	assert os.readlink(os.join_path(folder_copy.path, 'relative')) or { panic(err) } == '資料/raw.bin'
	assert os.readlink(os.join_path(folder_copy.path, 'dangling')) or { panic(err) } == 'absent'
	row := tree.reveal_entry(&folder_copy) or { panic('Copied folder missing from project tree') }
	assert tree.entries[row].folder && tree.entries[row].name == 'pack.v1 copy'
	assert !(os.ls(root) or { panic(err) }).any(it.starts_with('.zed-v-copy-'))
}

fn test_duplicate_project_entry_resolves_moved_parent() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	root := os.join_path(directory, 'project')
	original := os.join_path(root, 'before')
	os.mkdir_all(original) or { panic(err) }
	os.write_file(os.join_path(original, 'source.txt'), 'original') or { panic(err) }
	mut tree := open_project_tree(root.clone()) or { panic(err) }
	tree.toggle(0) or { panic(err) }
	reserved := []string{}
	job := tree.begin_duplicate_entry(1, &reserved) or { panic(err) }
	defer { drop_owned(job) }
	deadline := time.sys_mono_now() + 5 * time.second
	for !job.ready() && time.sys_mono_now() < deadline { time.sleep(time.millisecond) }
	assert job.ready()

	moved := os.join_path(root, 'after')
	os.rename(original, moved) or { panic(err) }
	os.mkdir(original) or { panic(err) }
	replacement := os.join_path(original, 'source copy.txt')
	os.write_file(replacement, 'replacement') or { panic(err) }
	copy := job.result() or { panic(err) }
	defer { drop_owned(copy) }
	assert copy.path == os.join_path(moved, 'source copy.txt')
	assert os.read_file(copy.path) or { panic(err) } == 'original'
	assert os.read_file(replacement) or { panic(err) } == 'replacement'
	row := tree.reveal_entry(&copy) or { panic('Copied file missing from renamed folder') }
	assert tree.entries[row].path == copy.path

	outside := os.join_path(directory, 'outside')
	os.rename(moved, outside) or { panic(err) }
	external := job.result() or { panic(err) }
	defer { drop_owned(external) }
	assert external.path == os.real_path(os.join_path(outside, 'source copy.txt'))
	assert os.read_file(external.path) or { panic(err) } == 'original'
	assert tree.relative_path(&external.path) == none
}

fn test_paste_project_folder_keeps_existing_destinations_and_rejects_stale_sources() {
	root := document_test_directory()
	defer { os.rmdir_all(root) or {} }
	source := os.join_path(root, 'assets')
	child := os.join_path(source, '資料')
	destination := os.join_path(root, 'target')
	os.mkdir_all(child) or { panic(err) }
	os.write_file(os.join_path(child, 'notes.txt'), 'nested original') or { panic(err) }
	stage := os.join_path(child, '.zed-v-copy-12-34')
	os.mkdir(stage) or { panic(err) }
	os.write_file(os.join_path(stage, 'unpublished.txt'), 'pending copy') or { panic(err) }
	os.mkdir_all(os.join_path(destination, 'assets')) or { panic(err) }
	os.write_file(os.join_path(destination, 'assets', 'keep.txt'), 'keep') or { panic(err) }
	mut tree := open_project_tree(root.clone()) or { panic(err) }
	clipboard := tree.copy_entry_source(0) or { panic(err) }
	defer { drop_owned(clipboard) }
	reserved := []string{}
	tree.toggle(0) or { panic(err) }
	if recursive := tree.begin_paste_entry(&clipboard, 1, &reserved) {
		drop_owned(recursive)
		panic('Expected a paste into the source subtree to fail')
	}
	job := tree.begin_paste_entry(&clipboard, 2, &reserved) or { panic(err) }
	defer { drop_owned(job) }
	C.zed_v_wait_project_duplicate(job.worker.handle)
	result := job.result() or { panic(err) }
	defer { drop_owned(result) }
	assert result.path == os.join_path(destination, 'assets copy')
	assert os.read_file(os.join_path(result.path, '資料', 'notes.txt')) or { panic(err) } == 'nested original'
	assert !os.exists(os.join_path(result.path, '資料', '.zed-v-copy-12-34'))
	assert os.read_file(os.join_path(destination, 'assets', 'keep.txt')) or { panic(err) } == 'keep'

	os.rename(source, os.join_path(root, 'previous-assets')) or { panic(err) }
	os.mkdir(source) or { panic(err) }
	stale := tree.begin_paste_entry(&clipboard, 2, &reserved) or { panic(err) }
	defer { drop_owned(stale) }
	C.zed_v_wait_project_duplicate(stale.worker.handle)
	if unexpected := stale.result() {
		drop_owned(unexpected)
		panic('Expected a paste from a replaced source to fail')
	}
	assert !os.exists(os.join_path(destination, 'assets copy 1'))
}

fn test_cut_paste_moves_a_folder_across_project_roots_and_checks_identity() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	source_root := os.join_path(directory, 'source')
	target_root := os.join_path(directory, 'target')
	source := os.join_path(source_root, 'assets')
	child := os.join_path(source, '資料')
	os.mkdir_all(child) or { panic(err) }
	os.write_file(os.join_path(child, 'notes.txt'), 'nested notes') or { panic(err) }
	os.mkdir_all(os.join_path(target_root, 'assets')) or { panic(err) }
	mut source_tree := open_project_tree(source_root) or { panic(err) }
	target_tree := open_project_tree(target_root.clone()) or { panic(err) }
	clipboard := source_tree.copy_entry_source(0) or { panic(err) }
	defer { drop_owned(clipboard) }
	source_tree.toggle(0) or { panic(err) }
	reserved := [os.join_path(target_root, 'assets copy', 'unsaved.txt')]
	if recursive := source_tree.paste_entry_move(&clipboard, 1, &reserved) {
		drop_owned(recursive)
		panic('Expected a move into the source subtree to fail')
	}
	move := target_tree.paste_entry_move(&clipboard, -1, &reserved) or { panic(err) }
	defer { drop_owned(move) }
	assert move.destination.path == os.join_path(target_root, 'assets copy 1')
	parked := os.join_path(directory, 'parked')
	os.rename(source, parked) or { panic(err) }
	os.mkdir(source) or { panic(err) }
	mut rejected := false
	move.apply() or { rejected = true }
	assert rejected && os.is_dir(source) && !os.exists(move.destination.path)
	os.rmdir(source) or { panic(err) }
	os.rename(parked, source) or { panic(err) }
	move.apply() or { panic(err) }
	assert !os.exists(source)
	assert os.is_dir(os.join_path(target_root, 'assets'))
	assert os.read_file(os.join_path(move.destination.path, '資料', 'notes.txt')) or { panic(err) } == 'nested notes'
}

fn test_project_rename_checks_names_and_preserves_expanded_branches() {
	root := document_test_directory()
	defer { os.rmdir_all(root) or {} }
	source := os.join_path(root, 'old')
	os.mkdir_all(os.join_path(source, 'nested')) or { panic(err) }
	os.mkdir(os.join_path(root, 'peer')) or { panic(err) }
	original := os.join_path(source, 'nested', 'file.txt')
	os.write_file(original, 'contents') or { panic(err) }
	mut tree := open_project_tree(root.clone()) or { panic(err) }
	tree.toggle(0) or { panic(err) }
	tree.toggle(1) or { panic(err) }
	for name in ['', 'nested/file', '..', '.git'] {
		mut rejected := false
		tree.entry_rename(0, &name) or { rejected = true }
		assert rejected
	}
	peer := 'peer'
	collision := tree.entry_rename(0, &peer) or { panic(err) }
	mut rejected := false
	collision.apply() or { rejected = true }
	assert rejected && os.exists(original)

	updated := 'renamed'
	rename := tree.entry_rename(0, &updated) or { panic(err) }
	rename.apply() or { panic(err) }
	row := tree.reveal_moved_entry(0, &rename) or { panic('Renamed folder missing from tree') }
	assert row == 1 && tree.entries.map(it.name) == ['peer', 'renamed', 'nested', 'file.txt']
	assert tree.entries[1].expanded && tree.entries[2].expanded
	assert !os.exists(original)
	assert os.read_file(tree.entries[3].path) or { panic(err) } == 'contents'
	assert !tree.check_disk()

	// If the directory moved while the prompt was open, its symlink must not
	// redirect a rename into the replacement path.
	updated_file := 'renamed.txt'
	file_rename := tree.entry_rename(3, &updated_file) or { panic(err) }
	os.rename(rename.destination.path, source) or { panic(err) }
	os.symlink(source, rename.destination.path) or { panic(err) }
	rejected = false
	file_rename.apply() or { rejected = true }
	assert rejected && os.exists(original)
	other := 'other'
	stale_folder := tree.entry_rename(1, &other) or { panic(err) }
	rejected = false
	stale_folder.apply() or { rejected = true }
	assert rejected && os.is_link(rename.destination.path)
}

fn test_project_trash_checks_that_the_entry_is_still_selected() {
	$if macos {
		directory := document_test_directory()
		defer { os.rmdir_all(directory) or {} }
		file := os.join_path(directory, 'notes.txt')
		original := os.join_path(directory, 'original.txt')
		os.write_file(file, 'original') or { panic(err) }
		tree := open_project_tree(directory.clone()) or { panic(err) }
		source := tree.copy_entry_source(0) or { panic(err) }
		valid := tree.copy_entry_source(0) or { panic(err) }
		plan_project_trash(valid) or { panic(err) }
		os.rename(file, original) or { panic(err) }
		os.write_file(file, 'replacement') or { panic(err) }
		mut rejected := false
		plan_project_trash(source) or { rejected = true }
		assert rejected
		assert os.read_file(file) or { panic(err) } == 'replacement'
	}
}

fn test_project_trash_restore_checks_the_original_parent_and_redo_checks_the_entry() {
	$if macos {
		directory := document_test_directory()
		defer { os.rmdir_all(directory) or {} }
		root := os.join_path(directory, 'project')
		parent := os.join_path(root, 'folder')
		parked := os.join_path(root, 'parked')
		file := os.join_path(parent, 'notes.txt')
		trashed := os.join_path(directory, 'archived notes 2.txt')
		os.mkdir_all(parent) or { panic(err) }
		os.write_file(file, 'draft on disk') or { panic(err) }
		mut tree := open_project_tree(root.clone()) or { panic(err) }
		tree.toggle(0) or { panic(err) }
		source := tree.copy_entry_source(1) or { panic(err) }
		mut entry := plan_project_trash(source) or { panic(err) }
		entry.trash_path = trashed.clone()
		os.rename(file, trashed) or { panic(err) }

		os.write_file(file, 'different file') or { panic(err) }
		mut rejected := false
		entry.restore() or { rejected = true }
		assert rejected && os.exists(trashed)
		assert os.read_file(file) or { panic(err) } == 'different file'
		os.rm(file) or { panic(err) }

		os.rename(parent, parked) or { panic(err) }
		os.mkdir(parent) or { panic(err) }
		rejected = false
		entry.restore() or { rejected = true }
		assert rejected && os.exists(trashed) && !os.exists(file)
		os.rmdir(parent) or { panic(err) }
		os.rename(parked, parent) or { panic(err) }
		entry.restore() or { panic(err) }
		assert os.read_file(file) or { panic(err) } == 'draft on disk'
		assert !os.exists(trashed)

		entry.validate_trash() or { panic(err) }
		os.rename(file, trashed) or { panic(err) }
		os.write_file(file, 'replacement') or { panic(err) }
		rejected = false
		entry.validate_trash() or { rejected = true }
		assert rejected
	}
}

fn test_project_move_stays_inside_project_and_never_replaces_entries() {
	root := document_test_directory()
	defer { os.rmdir_all(root) or {} }
	os.mkdir_all(os.join_path(root, 'source', 'child')) or { panic(err) }
	os.mkdir(os.join_path(root, 'target')) or { panic(err) }
	os.symlink(os.join_path(root, 'target'), os.join_path(root, 'link')) or { panic(err) }
	original := os.join_path(root, 'source', 'child', 'item')
	other := os.join_path(root, 'target', 'item')
	os.write_file(original, 'original') or { panic(err) }
	os.write_file(other, 'existing') or { panic(err) }
	mut tree := open_project_tree(root.clone()) or { panic(err) }
	for relative in ['source/child/new', '../outside', '/absolute'] {
		mut rejected := false
		tree.entry_move(0, &relative) or { rejected = true }
		assert rejected
	}
	tree.toggle(0) or { panic(err) }
	tree.toggle(1) or { panic(err) }
	for relative in ['target/item', 'link/new', 'missing/new'] {
		move := tree.entry_move(2, &relative) or { panic(err) }
		mut rejected := false
		move.apply() or { rejected = true }
		assert rejected
		assert os.read_file(original) or { panic(err) } == 'original'
		assert os.read_file(other) or { panic(err) } == 'existing'
	}
	assert !os.exists(os.join_path(root, 'target', 'new'))
	assert !os.exists(os.join_path(root, 'missing'))
	updated := 'target/moved'
	move := tree.entry_move(0, &updated) or { panic(err) }
	defer { drop_owned(move) }
	move.apply() or { panic(err) }
	row := tree.reveal_moved_entry(0, &move) or { panic('Moved branch missing from tree') }
	assert row == 1 && tree.entries.map(it.name) == ['target', 'moved', 'child', 'item', 'item']
	assert tree.entries[1].expanded && tree.entries[2].expanded
	assert !os.exists(original)
	assert os.read_file(tree.entries[3].path) or { panic(err) } == 'original'
	assert os.read_file(other) or { panic(err) } == 'existing'
}

fn test_project_text_skips_binary_invalid_and_oversized_files() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'search.txt')
	label := 'search.txt'
	query := 'needle'
	mut matches := []ProjectTextMatch{}
	for text in ['needle\x00', 'needle\xff'] {
		os.write_file(path, text) or { panic(err) }
		search_project_file(&path, &label, &query, 10, mut matches)
		assert matches.len == 0
	}
	mut oversized := os.create(path) or { panic(err) }
	oversized.seek(project_text_max_bytes, .start) or { panic(err) }
	oversized.write_string('needle') or { panic(err) }
	oversized.flush()
	assert os.file_size(path) > project_text_max_bytes
	assert project_text_length(&oversized, &path) == none
	oversized.close()
	os.write_file(path, 'first\r\n🙂 needle') or { panic(err) }
	search_project_file(&path, &label, &query, 10, mut matches)
	assert matches.len == 1
	assert matches[0].location == FileLocation{ line: 2, column: 3 }
	assert matches[0].excerpt == '🙂 needle'
}

fn test_project_search_folds_case_and_rechecks_whole_words_at_original_offsets() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'search.txt')
	label := 'search.txt'
	query := 'strasse'
	options := SearchOptions{ ignore_case: true, whole_word: true }
	os.write_file(path, '\xef\xbb\xbfbefore\r\nπ Straße Straßen STRASSE\r\n') or { panic(err) }
	mut matches := []ProjectTextMatch{}
	search_project_file(&path, &label, &query, 1, mut matches, options)
	assert matches.len == 1
	assert matches[0].location == FileLocation{ line: 2, column: 3 }
	assert matches[0].range == SelectionRange{ start: 'before\nπ '.len, end: 'before\nπ Straße'.len }
	assert matches[0].excerpt == 'π Straße Straßen STRASSE'
	result := matches[0].clone()
	mut document := open_document(path.clone()) or { panic(err) }
	assert document.project_match_is_current(&result, &query, options)
	end := result.range.end
	document.replace_range(end, end, 'n') or { panic(err) }
	assert !document.project_match_is_current(&result, &query, options)
	assert document.project_match_is_current(&result, &query, ignore_case: true)
	matches = []ProjectTextMatch{}
	document.search_project_buffer(&label, &query, 10, mut matches, options)
	assert matches.len == 1
	assert matches[0].range.start == 'before\nπ Straßen Straßen '.len
}

fn test_resolve_positioned_paths_prefers_existing_colon_names() {
	$if windows {
		return
	}
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, '文.txt')
	literal := path + ':5'
	positioned := path + ':007:3'
	os.write_file(path, 'first\nsecond') or { panic(err) }
	os.write_file(literal, 'file with a colon') or { panic(err) }

	exact := resolve_open_target(&literal) or { panic(err) }
	assert exact.location == none && exact.path == os.real_path(literal)
	target := resolve_open_target(&positioned) or { panic(err) }
	assert target.path == os.real_path(path)
	assert (target.location or { panic('Expected a position') }) == FileLocation{ line: 7, column: 3 }

	missing := os.join_path(directory, 'new.txt:3')
	pending := resolve_open_target(&missing) or { panic(err) }
	assert pending.location == none && os.file_name(pending.path) == 'new.txt:3'
	malformed := path + ':5:bad'
	unparsed := resolve_open_target(&malformed) or { panic(err) }
	assert unparsed.location == none && os.file_name(unparsed.path) == '文.txt:5:bad'
}

fn test_move_selected_text_preserves_direction_history_and_intervening_anchors() {
	word := 'cafe\u0301 👩‍💻'
	text := 'éfirst\r\n${word}\r\nmiddle\r\nlast\r\n'
	mut document := new_document(text) or { panic(err) }
	original := document.text()
	start := document.line_start(1)
	end := document.line_end(1)
	document.select_range(end, start)
	anchor := document.navigation_anchor(document.line_start(2) + 2)
	revision := document.revision()
	assert !(document.move_selected_text(start) or { panic(err) })
	assert !(document.move_selected_text(end) or { panic(err) })
	if _ := document.move_selected_text(1) { assert false }
	assert document.revision() == revision && document.selected_text() == word

	assert document.move_selected_text(document.line_start(3)) or { panic(err) }
	assert document.text() == 'éfirst\n\nmiddle\n${word}last\n'
	assert document.selected_text() == word && document.cursor == document.line_start(3)
	assert document.offset_for_anchor(&anchor) == document.line_start(2) + 2
	assert document.line_ending_label() == 'CRLF'
	assert document.undo() && document.text() == original && document.anchor == end && document.cursor == start
	assert document.redo() && document.selected_text() == word && document.cursor < document.anchor
	assert document.move_selected_text(0) or { panic(err) }
	assert document.text() == '${word}éfirst\n\nmiddle\nlast\n'
	assert document.cursor == 0 && document.anchor == word.len
	document.read_only = true
	if _ := document.move_selected_text(document.len()) { assert false }
	assert document.cursor == 0 && document.anchor == word.len
}

fn test_copy_selected_text_inserts_at_original_offset_and_restores_backward_selection() {
	selected := 'cafe\u0301 👩‍💻\n'
	mut document := new_document('é\r\n${selected}last') or { panic(err) }
	original := document.text()
	start := document.line_start(1)
	end := document.line_start(2)
	document.select_range(end, start)
	if _ := document.copy_selected_text(1) { assert false }
	assert document.text() == original && document.cursor == start && document.anchor == end
	assert document.copy_selected_text(0) or { panic(err) }
	assert document.text() == selected + original && document.line_ending_label() == 'CRLF'
	assert document.cursor == 0 && document.anchor == selected.len
	assert document.undo() && document.text() == original && document.cursor == start && document.anchor == end
	assert document.redo() && document.text() == selected + original && document.selected_text() == selected
	document.read_only = true
	if _ := document.copy_selected_text(document.len()) { assert false }
	assert document.text() == selected + original
}

fn test_local_file_urls_decode_exact_filenames_and_accept_localhost() {
	$if windows {
		return
	}
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	file := os.join_path(directory, 'notes + 文 #?.txt')
	os.write_file(file, 'local notes') or { panic(err) }
	for prefix in ['file://', 'FILE://LOCALHOST'] {
		url := '${prefix}${directory}/notes%20+%20%E6%96%87%20%23%3F.txt?ignored=1#note'
		target := resolve_open_target(&url) or { panic(err) }
		assert target.path == os.real_path(file) && target.location == none && !target.allows_new_file()
	}
	folder_url := 'file://${directory}'
	folder := resolve_open_target(&folder_url) or { panic(err) }
	assert folder.directory && folder.path == os.real_path(directory)
	plain := os.join_path(directory, 'report.txt')
	os.write_file(plain, 'ordinary file') or { panic(err) }
	colon_url := 'file://${directory}/report.txt%3A2-3'
	if _ := resolve_open_target(&colon_url) { assert false }
	literal := plain + ':2-3'
	os.write_file(literal, 'literal colon') or { panic(err) }
	target := resolve_open_target(&colon_url) or { panic(err) }
	assert target.path == os.real_path(literal) && target.location == none
	for invalid in ['file://example.invalid${directory}/report.txt', 'file://localhost:1234${directory}/report.txt',
		'file://${directory}/report.txt%00', 'file://${directory}/invalid%GG', 'file://${directory}/invalid%FF'] {
		if _ := resolve_open_target(&invalid) { assert false }
	}
}

fn test_local_file_location_links_round_trip_positions_and_escaped_paths() {
	$if windows {
		return
	}
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'notes (文),=%#+.txt')
	os.write_file(path, 'first\r\nsecond\r\nthird\r\nlast\r\n') or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	document.select_range(document.line_start(3), document.line_start(1))
	link := document.file_location_url() or { panic(err) }
	assert link.ends_with('/notes%20%28%E6%96%87%29%2C%3D%25%23%2B.txt#L2-L3')
	target := resolve_open_target(&link) or { panic(err) }
	assert target.path == document.path && !target.allows_new_file()
	assert (target.location or { panic('Expected a line range.') }) == FileLocation{ line: 2, end_line: 3 }

	document.select_range(document.line_start(3) + 1, document.line_start(3) + 1)
	line_link := document.file_location_url() or { panic(err) }
	assert line_link.ends_with('#L4')
	line_target := resolve_open_target(&line_link) or { panic(err) }
	assert (line_target.location or { panic('Expected a line.') }) == FileLocation{ line: 4 }

	base := link.all_before('#')
	for fragment in ['L', 'L0', 'L3-L2', 'L2-L', 'L2-3', 'L2-L4294967296', 'L2 extra'] {
		reference := '${base}#${fragment}'
		unpositioned := resolve_open_target(&reference) or { panic(err) }
		assert unpositioned.path == document.path && unpositioned.location == none
	}
	if _ := new_untitled().file_location_url() { assert false }
	pending := open_or_new_document(os.join_path(directory, 'unsaved.txt')) or { panic(err) }
	if _ := pending.file_location_url() { assert false }
}

fn test_copied_file_line_ranges_resolve_and_keep_literal_names_working() {
	$if windows {
		return
	}
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'chapter:notes.txt')
	os.write_file(path, 'first\nsecond\nthird\nlast\n') or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	document.select_range(document.line_start(3), document.line_start(1))
	label := document.file_location_label(&path)
	assert label == path + ':2-3'
	target := resolve_open_target(&label) or { panic(err) }
	assert target.path == os.real_path(path)
	assert (target.location or { panic('Expected a line range.') }) == FileLocation{ line: 2, end_line: 3 }

	for invalid in ['3-2', '0-2', '1-2-3', '1-4294967296', '1- 2'] {
		reference := path + ':' + invalid
		target_without_range := resolve_open_target(&reference) or { panic(err) }
		assert target_without_range.location == none && os.file_name(target_without_range.path) == os.file_name(reference)
	}
	os.write_file(label.clone(), 'literal filename') or { panic(err) }
	literal := resolve_open_target(&label) or { panic(err) }
	assert literal.path == os.real_path(label) && literal.location == none
}

fn test_resolve_selected_file_prefers_the_document_folder_and_falls_back_to_project() {
	root := document_test_directory()
	defer { os.rmdir_all(root) or {} }
	folder := os.join_path(root, 'notes')
	os.mkdir(folder) or { panic(err) }
	source := os.join_path(folder, 'source.md')
	file := os.join_path(folder, 'a guide.txt')
	project_copy := os.join_path(root, 'a guide.txt')
	project_only := os.join_path(root, 'root-only.txt')
	for path in [file.clone(), project_copy.clone(), project_only.clone()] {
		os.write_file(path, 'one\ntwo\n') or { panic(err) }
	}
	quoted := '  `a guide.txt:2:3`\n'
	target := resolve_selected_file(&quoted, &source, &root) or { panic(err) }
	assert target.path == os.real_path(file)
	assert (target.location or { panic('Expected a location.') }) == FileLocation{ line: 2, column: 3 }
	project_reference := 'root-only.txt:2'
	target_at_root := resolve_selected_file(&project_reference, &source, &root) or { panic(err) }
	assert target_at_root.path == os.real_path(project_only)
	assert (target_at_root.location or { panic('Expected a location.') }) == FileLocation{ line: 2 }
	absolute := resolve_selected_file(&project_copy, &source, &root) or { panic(err) }
	assert absolute.path == os.real_path(project_copy) && absolute.location == none
}

fn test_file_at_caret_opens_quoted_paths_and_bare_diagnostic_ranges() {
	root := document_test_directory()
	defer { os.rmdir_all(root) or {} }
	quoted_path := os.join_path(root, 'trace log.txt')
	bare_path := os.join_path(root, 'trace.txt')
	os.write_file(quoted_path, 'first\nsecond\n') or { panic(err) }
	os.write_file(bare_path, 'first\nsecond\nthird\n') or { panic(err) }
	text := '// See `trace log.txt:2:3` and (trace.txt:2-3:).'
	mut document := new_document(text.clone()) or { panic(err) }
	document.path = os.join_path(root, 'source.v')
	empty := ''
	document.set_cursor('// See `trace '.len, false)
	quoted := document.file_at_caret(&empty) or { panic(err) }
	assert quoted.path == os.real_path(quoted_path)
	assert (quoted.location or { panic('Expected a location.') }) == FileLocation{ line: 2, column: 3 }
	document.set_cursor(text.len - 2, false)
	bare := document.file_at_caret(&empty) or { panic(err) }
	assert bare.path == os.real_path(bare_path)
	assert (bare.location or { panic('Expected a line range.') }) == FileLocation{ line: 2, end_line: 3 }
	$if !windows {
		literal_path := bare_path + ':2-3:'
		os.write_file(literal_path, 'literal filename') or { panic(err) }
		literal := document.file_at_caret(&empty) or { panic(err) }
		assert literal.path == os.real_path(literal_path) && literal.location == none
	}
}

fn test_file_location_label_covers_only_selected_lines() {
	mut document := new_document('first\r\ncafé\r\n🙂\r\nlast\r\n') or { panic(err) }
	path := 'src/文.txt'
	document.set_cursor(document.line_end(1), false)
	assert document.file_location_label(&path) == 'src/文.txt:2'
	start := document.line_start(1) + 1
	document.select_range(document.line_start(3), start)
	assert document.file_location_label(&path) == 'src/文.txt:2-3'
	document.select_range(start, document.line_end(3))
	assert document.file_location_label(&path) == 'src/文.txt:2-4'
}

fn test_bookmarks_follow_insertions_and_wrap_in_document_order() {
	mut document := new_document('first\r\ncafé\r\nthird\r\nlast\r\n') or { panic(err) }
	assert document.adjacent_bookmark(false) == none
	document.set_cursor(document.line_start(3), false)
	assert document.toggle_bookmark()
	document.set_cursor(document.offset_at(1, 2), false)
	revision := document.revision()
	assert document.toggle_bookmark()
	assert document.revision() == revision && document.bookmark_rows() == [1, 3]
	assert (document.adjacent_bookmark(false) or { panic('Expected next bookmark') }) == 3
	assert (document.adjacent_bookmark(true) or { panic('Expected previous bookmark') }) == 3
	document.set_cursor(document.line_start(1), false)
	document.insert('inserted\n') or { panic(err) }
	assert document.bookmark_rows() == [2, 4]
	assert document.undo() && document.bookmark_rows() == [1, 3]
	assert document.redo() && document.bookmark_rows() == [2, 4]
}

fn test_toggle_bookmark_clears_marks_merged_onto_the_same_line() {
	mut document := new_document('first\nsecond\n') or { panic(err) }
	assert document.toggle_bookmark()
	document.set_cursor(document.line_start(1), false)
	assert document.toggle_bookmark()
	document.replace_range(document.line_end(0), document.line_start(1), ''.to_owned()) or { panic(err) }
	assert document.bookmark_rows() == [0, 0]
	assert !document.toggle_bookmark() && document.bookmark_rows().len == 0
}

fn test_bookmark_labels_follow_anchors_and_can_be_cleared_without_editing() {
	mut document := new_document('first\ncafé\nlast\n') or { panic(err) }
	document.set_cursor(document.line_start(1), false)
	assert document.bookmark_label_at_caret() == none
	revision := document.revision()
	assert document.set_bookmark_label('Résumé')
	assert document.revision() == revision
	document.insert('inserted\n') or { panic(err) }
	assert document.bookmark_labels()[2] == 'Résumé'
	assert document.undo() && document.bookmark_labels()[1] == 'Résumé'
	revision_after_undo := document.revision()
	assert !document.set_bookmark_label('')
	assert document.revision() == revision_after_undo
	assert (document.bookmark_label_at_caret() or { panic('Expected a bookmark') }) == ''
	assert document.redo() && document.bookmark_rows() == [2]
}

fn test_go_to_line_requires_positive_numeric_coordinates() {
	for input in ['', '0', '1:0', '1:', '2:3:4', '4294967296', '-2', '2-', '0-2', '3-2',
		'2-4294967296', '2-3:1', '2 - 3'] {
		assert parse_line_location(&input) == none
	}
	line := '2'
	with_column := ' 2: 3 '
	assert (parse_line_location(&line) or { panic('Expected a line') }) == FileLocation{ line: 2 }
	assert (parse_line_location(&with_column) or { panic('Expected a line and column') }) == FileLocation{
		line: 2
		column: 3
	}
	line_range := ' 2-4294967295 '
	assert (parse_line_location(&line_range) or { panic('Expected a line range') }) == FileLocation{
		line: 2
		end_line: 4294967295
	}
	single_line := '3-3'
	assert (parse_line_location(&single_line) or { panic('Expected a single-line range') }) == FileLocation{
		line: 3
		end_line: 3
	}
}

fn test_unicode_coordinates_and_vertical_selection() {
	mut document := new_document('a\r\né🙂\r\nz') or { panic(err) }
	assert document.text() == 'a\né🙂\nz'
	assert document.line_count() == 3
	assert document.line(1) == 'é🙂'
	assert document.line_start(1) == 2
	assert document.line_end(1) == 8
	assert document.offset_at(1, 2) == 8
	assert document.position(8) == Position{ row: 1, column: 2 }
	assert document.clip_offset(5) == 4
	document.set_cursor(8, false)
	document.move_up(true)
	assert document.cursor == 1
	assert document.anchor == 8
	document.move_down(true)
	assert document.cursor == 8
	document.move_down(false)
	assert document.position(document.cursor) == Position{ row: 2, column: 1 }
	document.move_home(false)
	assert document.cursor == 9
	document.move_left(false)
	assert document.cursor == 8
	document.move_left(false)
	assert document.cursor == 4
	document.delete_forward() or { panic(err) }
	assert document.text() == 'a\né\nz'
	assert document.undo()
	assert document.text() == 'a\né🙂\nz'
}

fn test_selection_history_restores_backward_ranges_after_text_changes() {
	text := 'before café after'
	prefix := 'λ '
	start := 'before '.len
	end := start + 'café'.len
	mut document := new_document(text.clone()) or { panic(err) }
	assert !document.undo_selection() && !document.redo_selection()
	document.select_range(end, start)
	document.set_cursor(0, false)
	document.replace_range(0, 0, prefix.clone()) or { panic(err) }
	revision := document.revision()
	assert document.undo_selection()
	assert document.anchor == end + prefix.len && document.cursor == start + prefix.len
	assert document.selected_text() == 'café'
	assert document.redo_selection()
	assert document.cursor == prefix.len && !document.has_selection()
	assert document.undo_selection()
	document.set_cursor(document.len(), false)
	assert !document.redo_selection()
	assert document.text() == prefix + text && document.revision() == revision
	assert document.undo() && document.text() == text
}

fn test_change_navigation_tracks_applied_transactions_and_groups_typing() {
	mut document := new_document('first\nsecond\nthird\n') or { panic(err) }
	document.buffer.set_group_interval(60_000_000_000)
	assert document.adjacent_change(true) == none
	document.insert('é') or { panic(err) }
	document.insert('!') or { panic(err) }
	last := document.line_start(2)
	document.set_cursor(last, false)
	document.insert('🐾 ') or { panic(err) }
	document.set_cursor(document.line_start(1), false)
	assert (document.adjacent_change(true) or { panic('Missing latest edit.') }) == last
	document.set_cursor(last, false)
	assert (document.adjacent_change(true) or { panic('Missing grouped typing.') }) == 0
	document.set_cursor(0, false)
	assert document.adjacent_change(true) == none
	assert (document.adjacent_change(false) or { panic('Missing later edit.') }) == last
	document.set_cursor(last, false)
	assert document.adjacent_change(false) == none

	assert document.undo()
	assert (document.adjacent_change(true) or { panic('Missing applied change after Undo.') }) == 0
	assert document.redo()
	assert (document.adjacent_change(false) or { panic('Missing restored change after Redo.') }) == last
}

fn test_change_navigation_anchors_survive_reload_and_skip_format_changes() {
	mut document := new_document('first\nsecond\n') or { panic(err) }
	second := document.line_start(1)
	document.set_cursor(second, false)
	document.insert('edited ') or { panic(err) }
	document.apply_disk_snapshot('prefix\nfirst\nedited second\n', DiskStamp{}) or { panic(err) }
	document.change_line_ending(.windows) or { panic(err) }
	document.set_cursor(0, false)
	assert (document.adjacent_change(true) or { panic('Missing relocated edit.') }) == document.line_start(2)
	document.set_cursor(document.line_start(2), false)
	assert document.adjacent_change(true) == none
}

fn test_history_checkpoint_distinguishes_redo_from_retyping() {
	mut document := new_document('cat') or { panic(err) }
	document.select_range(0, document.len())
	document.insert('dog') or { panic(err) }
	checkpoint := document.history_checkpoint() or { panic('missing replacement transaction') }
	assert document.undo()
	assert !document.at_checkpoint_since_save(&checkpoint)
	assert document.redo()
	assert document.at_checkpoint_since_save(&checkpoint)
	assert document.undo()
	document.insert('dog') or { panic(err) }
	assert document.text() == 'dog'
	assert !document.at_checkpoint_since_save(&checkpoint)
}

fn test_project_replacement_skips_format_changes_but_stops_at_manual_text() {
	mut document := new_document('cat') or { panic(err) }
	ranges := [SelectionRange{ start: 0, end: 3 }]
	texts := ['dog']
	document.replace_project_ranges(&ranges, &texts, 7) or { panic(err) }
	document.change_line_ending(.windows) or { panic(err) }
	assert document.at_project_replacement(7)
	assert !document.at_project_replacement(8)
	checkpoint := document.project_history_checkpoint(7) or { panic('missing formatted replacement') }
	assert document.at_checkpoint_since_save(&checkpoint)
	assert document.project_history_checkpoint(8) == none
	assert document.undo()
	assert !document.at_checkpoint_since_save(&checkpoint)
	assert document.redo()
	assert document.at_checkpoint_since_save(&checkpoint)
	document.insert('later') or { panic(err) }
	document.change_line_ending(.unix) or { panic(err) }
	assert document.project_history_checkpoint(7) == none
	assert !document.at_project_replacement(7)
	assert document.undo() && document.undo()
	assert document.at_project_replacement(7)
	assert document.redo() && document.redo()
	assert !document.at_project_replacement(7)
}

fn test_project_checkpoint_before_first_replacement_excludes_unrelated_redo() {
	mut document := new_document('cat') or { panic(err) }
	document.set_cursor(3, false)
	document.insert('!') or { panic(err) }
	ranges := [SelectionRange{ start: 0, end: 3 }]
	texts := ['dog']
	document.replace_project_ranges(&ranges, &texts, 7) or { panic(err) }
	document.insert('later') or { panic(err) }
	assert !document.at_project_replacement(7)
	assert document.has_pending_project_replacement(7)
	assert !document.has_pending_project_replacement(8)
	assert document.undo() && document.undo()
	assert !document.has_pending_project_replacement(7)
	assert document.text() == 'cat!'
	assert document.project_history_checkpoint(8) == none
	checkpoint := document.project_history_checkpoint(7) or { panic('missing search checkpoint') }
	assert document.at_checkpoint_since_save(&checkpoint)
	assert checkpoint.saved_redo.len == 1
}

fn test_edit_history_restores_selections_and_groups_typing() {
	mut document := new_document('alpha βeta') or { panic(err) }
	document.select_range(6, document.len())
	document.insert('🙂') or { panic(err) }
	assert document.text() == 'alpha 🙂'
	assert document.cursor == 10 && document.anchor == 10
	assert document.undo()
	assert document.text() == 'alpha βeta'
	assert document.selected_text() == 'βeta'
	assert document.redo()
	assert document.text() == 'alpha 🙂'
	assert !document.has_selection()
	document.break_undo_group()
	document.buffer.set_group_interval(60_000_000_000)
	document.insert('x') or { panic(err) }
	document.insert('y') or { panic(err) }
	assert document.undo()
	assert document.text() == 'alpha 🙂'
	assert document.cursor == 10
	assert document.redo()
	assert document.text() == 'alpha 🙂xy'
	assert document.cursor == 12
}

fn test_enter_keeps_indentation_and_line_endings() {
	mut document := new_document(' \t  café\r\nnext') or { panic(err) }
	document.set_cursor(document.line_end(0), false)
	document.insert_newline() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == ' \t  café\r\n \t  \r\nnext'
	assert document.cursor == document.line_end(1)
	assert document.undo()
	assert document.text() == ' \t  café\nnext'
	assert document.cursor == document.line_end(0)

	document.set_cursor(2, false)
	document.insert_newline() or { panic(err) }
	assert document.text() == ' \t\n \t  café\nnext'
	assert document.cursor == document.line_start(1) + 2
}

fn test_newline_above_keeps_indentation_and_restores_a_backwards_selection_on_undo() {
	original := 'first\r\n \t  café\r\nlast\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.line_end(2)
	cursor := document.line_start(1) + 1
	document.select_range(anchor, cursor)
	document.insert_adjacent_line(false) or { panic(err) }
	expected := 'first\r\n \t  \r\n \t  café\r\nlast\r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.position(document.cursor) == Position{ row: 1, column: 4 }
	assert !document.has_selection()
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.position(document.cursor) == Position{ row: 1, column: 4 }
	assert !document.has_selection()
}

fn test_insert_uuid_v7_records_timestamp_and_keeps_adjacent_typing_separate() {
	mut document := new_untitled()
	document.insert('before ') or { panic(err) }
	start := document.cursor
	before := u64(time.now().unix_milli())
	document.insert_uuid(true) or { panic(err) }
	after := u64(time.now().unix_milli())
	assert document.cursor == start + 36 && !document.has_selection()
	id := document.text_range(start, document.cursor)
	timestamp := strconv.parse_uint('${id[..8]}${id[9..13]}', 16, 48) or { panic(err) }
	assert timestamp >= before && timestamp <= after
	document.insert(' after') or { panic(err) }
	assert document.undo() && document.text() == 'before ' + id
	assert document.undo() && document.text() == 'before '
	assert document.redo() && document.text() == 'before ' + id
	assert document.toggle_read_only()
	revision := document.revision()
	mut rejected := false
	document.insert_uuid(false) or { rejected = true }
	assert rejected && document.revision() == revision && document.text() == 'before ' + id
}

fn test_newline_below_at_end_of_file_leaves_the_caret_after_indent() {
	mut document := new_document('\tlast') or { panic(err) }
	document.set_cursor(2, false)
	document.insert_adjacent_line(true) or { panic(err) }
	assert document.text() == '\tlast\n\t'
	assert document.cursor == document.len() && !document.has_selection()
	assert document.undo()
	assert document.text() == '\tlast' && document.cursor == 2

	mut empty := new_untitled()
	empty.insert_adjacent_line(true) or { panic(err) }
	assert empty.text() == '\n' && empty.cursor == 1
}

fn test_convert_indentation_preserves_selected_rows_and_crlf() {
	original := 'head\r\n \tβ\tbody\r\n\t  last\r\n  \ttail'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.line_start(3)
	cursor := document.line_start(1)
	document.select_range(anchor, cursor)
	document.convert_indentation(false) or { panic(err) }
	spaces := 'head\r\n    β\tbody\r\n      last\r\n  \ttail'
	assert document.buffer.snapshot_value.text_with_line_endings() == spaces
	assert document.selected_text() == '    β\tbody\n      last\n'
	assert document.anchor == document.line_start(3) && document.cursor == cursor
	revision := document.revision()
	document.convert_indentation(false) or { panic(err) }
	assert document.revision() == revision

	document.convert_indentation(true) or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == 'head\r\n\tβ\tbody\r\n\t  last\r\n  \ttail'
	assert document.selected_text() == '\tβ\tbody\n\t  last\n'
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == spaces
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
}

fn test_convert_indentation_keeps_the_caret_at_a_valid_tab_boundary() {
	original := '  \tx\n      🙂'
	mut document := new_document(original.clone()) or { panic(err) }
	cursor := document.line_start(1) + 5
	document.set_cursor(cursor, false)
	document.convert_indentation(true) or { panic(err) }
	assert document.text() == '\tx\n\t  🙂'
	assert document.cursor == document.line_start(1) + 2 && !document.has_selection()
	assert document.undo()
	assert document.text() == original && document.cursor == cursor

	document.set_cursor(document.line_start(1) + 2, false)
	document.convert_indentation(true) or { panic(err) }
	assert document.cursor == document.line_start(1) && !document.has_selection()
}

fn test_convert_case_preserves_line_endings_and_records_one_edit() {
	mut document := new_document('préfixe ŉß\r\nsuite\r\n') or { panic(err) }
	start := 'préfixe '.len
	end := document.line_end(0)
	document.set_cursor(start, false)
	document.convert_case(SelectionRange{ start: start, end: end }, true) or { panic(err) }
	assert document.text() == 'préfixe ʼNSS\nsuite\n'
	assert document.line_ending_label() == 'CRLF'
	assert document.anchor == start && document.cursor == start + 'ʼNSS'.len
	assert document.undo()
	assert document.text() == 'préfixe ŉß\nsuite\n'
	assert document.cursor == start && !document.has_selection()
	assert document.redo()
	assert document.selected_text() == 'ʼNSS'
	revision := document.revision()
	document.convert_case(document.selection_range(), true) or { panic(err) }
	assert document.revision() == revision && document.selected_text() == 'ʼNSS'
	mut rejected := false
	document.convert_case(SelectionRange{ start: 3, end: start }, true) or { rejected = true }
	assert rejected
	document.read_only = true
	rejected = false
	document.convert_case(document.selection_range(), false) or { rejected = true }
	assert rejected && document.revision() == revision
}

fn test_convert_case_across_lines_handles_mappings_that_change_utf8_width() {
	mut document := new_document('Kelvin\r\n𐐀') or { panic(err) }
	document.select_all()
	document.convert_case(document.selection_range(), false) or { panic(err) }
	assert document.text() == 'kelvin\n𐐨'
	assert document.selected_text() == document.text() && document.line_ending_label() == 'CRLF'
	assert document.undo() && document.selected_text() == 'Kelvin\n𐐀'
}

fn test_opposite_and_toggle_case_use_unicode_mappings_and_preserve_selection() {
	original := 'aB e\u0301 ŉß!\nİ ΟΣ 🙂'
	mut document := new_document(original.replace('\n', '\r\n')) or { panic(err) }
	document.select_range(document.len(), 0)
	document.convert_text_case(document.selection_range(), .opposite) or { panic(err) }
	opposite := 'Ab E\u0301 ʼNSS!\ni\u0307 οσ 🙂'
	assert document.text() == opposite && document.selected_text() == opposite
	assert document.cursor == 0 && document.anchor == opposite.len
	assert document.line_ending_label() == 'CRLF'
	assert document.undo() && document.selected_text() == original
	assert document.cursor == 0 && document.anchor == original.len
	assert document.redo() && document.selected_text() == opposite
	assert document.undo()
	document.convert_text_case(document.selection_range(), .toggle) or { panic(err) }
	assert document.text() == 'ab e\u0301 ŉß!\ni\u0307 ος 🙂'
	assert document.undo() && document.selected_text() == original
}

fn test_base64_conversion_normalizes_decoded_line_breaks_and_keeps_selection_direction() {
	encoded := 'Y2Fmw6kNCuWApA0K'
	mut document := new_document('prefix ${encoded}suffix\r\n') or { panic(err) }
	start := 'prefix '.len
	anchor := start + encoded.len
	document.select_range(anchor, start)
	document.convert_base64(document.selection_range(), true) or { panic(err) }
	assert document.text() == 'prefix café\n値\nsuffix\n'
	assert document.line_ending_label() == 'CRLF'
	assert document.selected_text() == 'café\n値\n' && document.cursor == start
	document.convert_base64(document.selection_range(), false) or { panic(err) }
	assert document.selected_text() == 'Y2Fmw6kK5YCkCg==' && document.cursor == start
	assert document.undo() && document.selected_text() == 'café\n値\n'
	assert document.undo() && document.selected_text() == encoded
	assert document.anchor == anchor && document.cursor == start
}

fn test_base64_decode_rejects_invalid_input_without_editing() {
	for invalid in ['!!!!', 'aGVs bG8=', 'YR==', '/w==', 'AA=='] {
		mut document := new_document(invalid.clone()) or { panic(err) }
		document.select_range(invalid.len, 0)
		revision := document.revision()
		mut rejected := false
		document.convert_base64(document.selection_range(), true) or { rejected = true }
		assert rejected && document.revision() == revision && !document.undo()
		assert document.selected_text() == invalid && document.cursor == 0
	}
}

fn test_title_and_sentence_case_capitalize_after_punctuation_and_digits() {
	original := ' \t«école» HTTPServer2Name  \r\n\t2026\t“CAFÉ” NEWS\r\n \t\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.len()
	document.select_range(anchor, 0)
	document.convert_text_case(document.selection_range(), .title) or { panic(err) }
	title := ' \t«École» Http Server 2 Name  \r\n\t2026 “Café” News\r\n \t\r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == title
	assert document.cursor == 0 && document.anchor == document.len()
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == 0 && document.anchor == anchor

	document.convert_text_case(document.selection_range(), .sentence) or { panic(err) }
	sentence := ' \t«École» http server 2 name  \r\n\t2026 “Café” news\r\n \t\r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == sentence
	assert document.cursor == 0 && document.anchor == document.len()
	assert document.undo() && document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == sentence
}

fn test_identifier_case_preserves_line_margins_combining_marks_and_backward_selection() {
	original := ' \tHTTPServer2Name  \n\tcafe\u0301Value\t\n \t\n  ΣΧ-ΟΣ \n'
	mut document := new_document(original.replace('\n', '\r\n')) or { panic(err) }
	document.select_range(document.len(), 0)
	document.convert_text_case(document.selection_range(), .snake) or { panic(err) }
	expected := ' \thttp_server_2_name  \n\tcafe\u0301_value\t\n \t\n  σχ_ος \n'
	assert document.text() == expected && document.selected_text() == expected
	assert document.cursor == 0 && document.anchor == expected.len
	assert document.line_ending_label() == 'CRLF'
	assert document.undo() && document.selected_text() == original
	assert document.cursor == 0 && document.anchor == original.len
	assert document.redo() && document.selected_text() == expected
}

fn test_file_symbols_find_v_methods_and_skip_non_declarations() {
	text := 'module demo\n// fn hidden() {}\nconst code = r"fn fake() {}"\nfn C.println()\nfn (mut box Box)\n  café[T]() {}\nfn driver(cb fn (int)) {}\nstruct Box {}\ntype Callback = fn (int)\n'
	mut document := new_document(text.clone()) or { panic(err) }
	document.path = 'symbols.vsh'
	mut highlights := SyntaxHighlights{}
	symbols := highlights.file_symbols(&document)
	assert symbols.map(document.text_range(it.name.start, it.name.end)) == ['C.println', 'café', 'driver', 'Box', 'Callback']
	assert symbols[1].row == 5 && document.position(symbols[1].name.start).column == 2
}

fn test_file_symbols_find_rust_declarations_outside_raw_strings_and_comments() {
	text := 'mod inner;\n/* fn hidden() {} */\nconst CODE: &str = r##"fake\nfn hidden_again() {}\n"##;\npub async fn /* comment */ r#type<T>() {}\ntrait Read { fn next(&self); }\ntype Callback = fn(i32);\n'
	mut document := new_document(text.clone()) or { panic(err) }
	document.path = 'symbols.rs'
	mut highlights := SyntaxHighlights{}
	symbols := highlights.file_symbols(&document)
	assert symbols.map(document.text_range(it.name.start, it.name.end)) == ['inner', 'r#type', 'Read', 'next', 'Callback']
	assert symbols[1].row == 5
}

fn test_file_symbol_lookup_prefers_a_matching_v_qualifier() {
	text := 'fn C.read()\nfn read() {}\nfn run() { C.read(); reader.read(); }\n'
	mut document := new_document(text.clone()) or { panic(err) }
	document.path = 'lookup.v'
	mut highlights := SyntaxHighlights{}
	for prefix, expected in {
		'C.read();': 'C.read'
		'reader.read();': 'read'
	} {
		start := (text.index(prefix) or { panic('Missing symbol usage.') }) + prefix.len - 'read();'.len
		matches := highlights.file_symbols_matching_word(&document, SelectionRange{ start: start, end: start + 'read'.len })
		assert matches.len == 1
		assert document.text_range(matches[0].name.start, matches[0].name.end) == expected
	}
}

fn test_adjacent_file_symbols_skip_current_names_and_refresh_after_changes() {
	text := 'fn first() {}\n// fn hidden() {}\nfn café() {}\n'
	mut document := new_document(text.clone()) or { panic(err) }
	document.path = 'symbols.v'
	mut highlights := SyntaxHighlights{}
	first := 'fn '.len
	last := text.index('café') or { panic('Missing test declaration.') }
	assert (highlights.adjacent_file_symbol(&document, true) or { panic('Missing first symbol.') }) == first
	assert highlights.adjacent_file_symbol(&document, false) == none
	document.set_cursor(last + 1, false)
	assert (highlights.adjacent_file_symbol(&document, false) or { panic('Missing previous symbol.') }) == first
	assert highlights.adjacent_file_symbol(&document, true) == none
	document.set_cursor(last + 'café'.len, false)
	assert (highlights.adjacent_file_symbol(&document, false) or { panic('Missing last symbol.') }) == last

	document.replace_range(0, 0, 'struct Inserted {}\n') or { panic(err) }
	document.set_cursor(0, false)
	assert (highlights.adjacent_file_symbol(&document, true) or { panic('Missing inserted symbol.') }) == 'struct '.len
	assert highlights.file_symbols(&document).len == 3
	assert document.undo()
	document.set_cursor(0, false)
	assert (highlights.adjacent_file_symbol(&document, true) or { panic('Missing restored symbol.') }) == first
	document.path = 'symbols.txt'
	assert highlights.adjacent_file_symbol(&document, true) == none
	assert highlights.file_symbols(&document).len == 0
}

fn test_matching_brackets_skips_multiline_comments_and_strings() {
	mut document := new_document('fn f() {\n  // } [\n  /* ([\n     } ] */\n  print("}")\n  items := ([foo])\n}\n') or { panic(err) }
	document.path = 'code.v'
	mut highlights := SyntaxHighlights{}
	open := 'fn f() '.len
	close := document.line_start(6)
	document.set_cursor(open, false)
	pair := highlights.matching_brackets(&document) or { panic('Missing outer bracket pair.') }
	assert pair == BracketMatch{ source: open, target: close }
	document.set_cursor(close + 1, false)
	backwards := highlights.matching_brackets(&document) or { panic('Missing backward bracket pair.') }
	assert backwards == BracketMatch{ source: close, target: open }

	document.set_cursor(document.line_start(4) + '  print("'.len, false)
	assert highlights.matching_brackets(&document) == none
	inner := document.line_start(5) + '  items := ('.len
	document.set_cursor(inner, false)
	nested := highlights.matching_brackets(&document) or { panic('Missing nested bracket pair.') }
	assert nested == BracketMatch{ source: inner, target: inner + '[foo'.len }
}

fn test_matching_brackets_rechecks_edits_and_prefers_bracket_at_caret() {
	mut document := new_document('([x]){}') or { panic(err) }
	mut highlights := SyntaxHighlights{}
	pair := highlights.matching_brackets(&document) or { panic('Missing initial bracket pair.') }
	assert pair == BracketMatch{ source: 0, target: 4 }
	document.replace_range(3, 4, ')') or { panic(err) }
	document.set_cursor(0, false)
	assert highlights.matching_brackets(&document) == none
	assert document.undo()
	document.set_cursor(5, false)
	adjacent := highlights.matching_brackets(&document) or { panic('Missing adjacent bracket pair.') }
	assert adjacent == BracketMatch{ source: 5, target: 6 }
	document.select_range(5, 6)
	assert highlights.matching_brackets(&document) == none
}

fn test_enclosing_brackets_expand_past_nested_pairs_and_skip_comments_and_strings() {
	mut document := new_document('fn f() {\r\n  /* [ ) */\r\n  values := ([ "])", café ])\r\n}\r\n') or { panic(err) }
	document.path = 'code.v'
	mut highlights := SyntaxHighlights{}
	document.set_cursor(document.line_start(2) + '  values := ([ "])", ca'.len, false)
	inner := highlights.enclosing_brackets(&document) or { panic('Missing inner pair.') }
	assert document.text_range(inner.start, inner.end) == '[ "])", café ]'
	document.select_range(inner.end, inner.start)
	parent := highlights.enclosing_brackets(&document) or { panic('Missing parent pair.') }
	assert document.text_range(parent.start, parent.end) == '([ "])", café ])'
	document.select_range(parent.end, parent.start)
	outer := highlights.enclosing_brackets(&document) or { panic('Missing outer pair.') }
	assert outer == SelectionRange{ start: 'fn f() '.len, end: document.line_start(3) + 1 }
	document.select_range(outer.start, outer.end)
	assert highlights.enclosing_brackets(&document) == none
}

fn test_enclosing_brackets_reject_mismatches_and_exclude_the_caret_after_the_pair() {
	mut document := new_document('[é)') or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.set_cursor(1, false)
	assert highlights.enclosing_brackets(&document) == none
	document.replace_range(document.len() - 1, document.len(), ']') or { panic(err) }
	assert highlights.enclosing_brackets(&document) == none
	document.set_cursor(0, false)
	pair := highlights.enclosing_brackets(&document) or { panic('Missing repaired pair.') }
	assert pair == SelectionRange{ start: 0, end: document.len() }
}

fn test_enclosing_brackets_use_both_selection_endpoints() {
	mut document := new_document('([foo][bar])') or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.select_range(9, 2)
	outer := highlights.enclosing_brackets(&document) or { panic('Missing pair covering both endpoints.') }
	assert outer == SelectionRange{ start: 0, end: document.len() }
}

fn test_delimiter_selection_uses_complete_multiline_rust_raw_string_ranges() {
	content := 'one "#\ncafé [two]'
	literal := 'r##"' + content + '"##'
	text := 'let message = (' + literal + ');'
	mut document := new_document(text.clone()) or { panic(err) }
	document.path = 'delimiters.rs'
	mut highlights := SyntaxHighlights{}
	document.set_cursor(text.index('one') or { panic('Missing string content.') }, false)
	inner := highlights.inside_delimiters(&document) or { panic('Missing raw-string contents.') }
	document.select_range(inner.start, inner.end)
	assert document.selected_text() == content
	outer := highlights.inside_delimiters(&document) or { panic('Missing containing parentheses.') }
	document.select_range(outer.start, outer.end)
	assert document.selected_text() == literal
	assert highlights.inside_delimiters(&document) == none

	document.select_range(inner.start, inner.end)
	quoted := highlights.around_delimiters(&document) or { panic('Missing complete raw string.') }
	document.select_range(quoted.start, quoted.end)
	assert document.selected_text() == literal
	parenthesized := highlights.around_delimiters(&document) or { panic('Missing outer pair.') }
	document.select_range(parenthesized.start, parenthesized.end)
	assert document.selected_text() == '(' + literal + ')'
	assert highlights.around_delimiters(&document) == none
}

fn test_inside_delimiters_ignores_apostrophes_and_quoted_brackets_in_plain_text() {
	content := "it's [okay]"
	text := "Don't (say '${content}')"
	mut document := new_document(text.clone()) or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.set_cursor(text.index('okay') or { panic('Missing quoted word.') }, false)
	inner := highlights.inside_delimiters(&document) or { panic('Missing quoted contents.') }
	document.select_range(inner.start, inner.end)
	assert document.selected_text() == content
	outer := highlights.inside_delimiters(&document) or { panic('Missing containing parentheses.') }
	document.select_range(outer.start, outer.end)
	assert document.selected_text() == "say '${content}'"
}

fn test_remove_enclosing_brackets_unwraps_the_exact_backward_selection() {
	original := 'fn f() {\r\n  outer([\r\n    café /* ] } */\r\n    ")]"\r\n  ])\r\n}\r\n'
	expected := 'fn f() {\r\n  outer(\r\n    café /* ] } */\r\n    ")]"\r\n  )\r\n}\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	document.path = 'example.v'
	mut highlights := SyntaxHighlights{}
	start := document.line_start(1) + '  outer('.len
	end := document.line_start(4) + '  ]'.len
	document.select_range(end, start)
	document.remove_enclosing_brackets(mut highlights) or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.selected_text() == '\n    café /* ] } */\n    ")]"\n  '
	assert document.cursor == start && document.anchor == end - 2
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == start && document.anchor == end
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.cursor == start && document.anchor == end - 2
}

fn test_remove_enclosing_brackets_handles_nested_and_empty_pairs() {
	mut document := new_document('([])') or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.set_cursor(2, false)
	document.remove_enclosing_brackets(mut highlights) or { panic(err) }
	assert document.text() == '()' && document.cursor == 1 && !document.has_selection()
	document.remove_enclosing_brackets(mut highlights) or { panic(err) }
	assert document.text() == '' && document.cursor == 0 && !document.has_selection()
	assert document.undo() && document.text() == '()' && document.cursor == 1
	assert document.undo() && document.text() == '([])' && document.cursor == 2
}

fn test_remove_enclosing_brackets_rejects_mismatches_and_read_only_documents() {
	mut document := new_document('[é)') or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.set_cursor(1, false)
	revision := document.revision()
	mut rejected := false
	document.remove_enclosing_brackets(mut highlights) or { rejected = true }
	assert rejected && document.revision() == revision && document.cursor == 1
	assert document.text() == '[é)' && !document.undo()

	document.replace_range(document.len() - 1, document.len(), ']') or { panic(err) }
	document.set_cursor(1, false)
	document.read_only = true
	rejected = false
	document.remove_enclosing_brackets(mut highlights) or { rejected = true }
	assert rejected && document.text() == '[é]' && document.cursor == 1
}

fn test_remove_enclosing_delimiters_unwraps_a_multiline_rust_raw_literal() {
	content := 'one "#\r\ncafé [two]'
	prefix := 'let message = ('
	original := prefix + 'br##"' + content + '"##);'
	expected := prefix + content + ');'
	mut document := new_document(original.clone()) or { panic(err) }
	document.path = 'delimiters.rs'
	mut highlights := SyntaxHighlights{}
	start := prefix.len
	end := document.len() - ');'.len
	document.select_range(end, start)
	document.remove_enclosing_delimiters(mut highlights) or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.selected_text() == 'one "#\ncafé [two]'
	assert document.cursor == start && document.anchor == end - 'br##""##'.len
	assert document.undo() && document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == start && document.anchor == end
	assert document.redo() && document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.selected_text() == 'one "#\ncafé [two]'
}

fn test_remove_enclosing_delimiters_handles_empty_quotes_and_rejects_missing_pairs() {
	mut document := new_document('("") [é)') or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.set_cursor(2, false)
	document.remove_enclosing_delimiters(mut highlights) or { panic(err) }
	assert document.text() == '() [é)' && document.cursor == 1 && !document.has_selection()
	document.set_cursor(document.len() - 1, false)
	revision := document.revision()
	mut message := ''
	document.remove_enclosing_delimiters(mut highlights) or { message = err.msg() }
	assert message == 'No enclosing delimiter pair.' && document.revision() == revision
	document.set_cursor(1, false)
	document.read_only = true
	document.remove_enclosing_delimiters(mut highlights) or { message = err.msg() }
	assert message == 'The document is read-only.' && document.revision() == revision
}

fn test_enter_splits_a_pair_in_one_transaction_with_crlf() {
	original := '    f({ \t })\r\nnext'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := '    f({ \t '.len
	cursor := '    f({ '.len
	document.select_range(anchor, cursor)
	document.insert_newline() or { panic(err) }
	expanded := '    f({\r\n        \r\n    })\r\nnext'
	assert document.buffer.snapshot_value.text_with_line_endings() == expanded
	assert document.position(document.cursor) == Position{ row: 1, column: 8 }
	assert !document.has_selection()
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expanded
	assert document.position(document.cursor) == Position{ row: 1, column: 8 }
}

fn test_enter_inside_brackets_uses_the_line_or_document_indent() {
	mut tabbed := new_document('head\n\tpush([])') or { panic(err) }
	tabbed.set_cursor('head\n\tpush(['.len, false)
	tabbed.insert_newline() or { panic(err) }
	assert tabbed.text() == 'head\n\tpush([\n\t\t\n\t])'
	assert tabbed.position(tabbed.cursor) == Position{ row: 2, column: 2 }

	mut spaced := new_document('[]\n    child') or { panic(err) }
	spaced.set_cursor(1, false)
	spaced.insert_newline() or { panic(err) }
	assert spaced.text() == '[\n    \n]\n    child'
	assert spaced.position(spaced.cursor) == Position{ row: 1, column: 4 }
}

fn test_enter_leaves_brackets_in_strings_and_multiline_comments_on_the_regular_path() {
	mut document := new_document('/*\n    {}\n*/\n    name := "[]"') or { panic(err) }
	document.path = 'example.v'
	document.set_cursor(document.offset_at(1, 5), false)
	document.insert_newline() or { panic(err) }
	assert document.text() == '/*\n    {\n    }\n*/\n    name := "[]"'
	assert document.undo()
	document.set_cursor(document.line_end(3) - 2, false)
	document.insert_newline() or { panic(err) }
	assert document.text() == '/*\n    {}\n*/\n    name := "[\n    ]"'
}

fn test_enter_in_nonempty_or_mismatched_brackets_copies_indent() {
	mut document := new_document('  {text}\n  [}') or { panic(err) }
	document.set_cursor(3, false)
	document.insert_newline() or { panic(err) }
	assert document.text() == '  {\n  text}\n  [}'
	assert document.undo()
	document.set_cursor(document.len() - 1, false)
	document.insert_newline() or { panic(err) }
	assert document.text() == '  {text}\n  [\n  }'
}

fn test_block_indentation_preserves_a_reversed_selection_and_undo_history() {
	original := '  café\n\t🙂\nlast\n'
	indented := '      café\n\t\t🙂\nlast\n'
	mut document := new_document(original.clone()) or { panic(err) }
	document.select_range(document.line_start(2), 2)
	document.insert_tab() or { panic(err) }
	assert document.text() == indented
	assert document.cursor == 6
	assert document.anchor == document.line_start(2)
	document.outdent() or { panic(err) }
	assert document.text() == original
	assert document.cursor == 2
	assert document.anchor == document.line_start(2)

	assert document.undo()
	assert document.text() == indented
	assert document.cursor == 6
	assert document.anchor == document.line_start(2)
	assert document.undo()
	assert document.text() == original
	assert document.cursor == 2
	assert document.anchor == document.line_start(2)
	assert document.redo()
	assert document.redo()
	assert document.text() == original
	assert document.cursor == 2 && document.anchor == document.line_start(2)
}

fn test_toggle_line_comment_aligns_markers_and_preserves_selection() {
	original := '  café\r\n    // prior\r\n\r\n  🙂\r\nkeep\r\n'
	commented := '  // café\r\n  //   // prior\r\n\r\n  // 🙂\r\nkeep\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	document.path = 'example.V'
	document.select_range(document.line_start(4), 2)
	document.toggle_line_comment() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == commented
	assert document.cursor == 5 && document.anchor == document.line_start(4)
	assert document.selected_text() == 'café\n  //   // prior\n\n  // 🙂\n'
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == 2 && document.anchor == document.line_start(4)
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == commented
	document.toggle_line_comment() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == 2 && document.anchor == document.line_start(4)
}

fn test_toggle_line_comment_preserves_script_and_doc_markers() {
	mut script := new_document('#!/bin/sh\n  #already\n  # comment\n') or { panic(err) }
	script.path = 'example.sh'
	script.select_all()
	script.toggle_line_comment() or { panic(err) }
	assert script.text() == '#!/bin/sh\n  already\n  comment\n'

	mut rust := new_document('//! module\n    /// café\n') or { panic(err) }
	rust.path = 'lib.rs'
	rust.select_all()
	rust.toggle_line_comment() or { panic(err) }
	assert rust.text() == '// //! module\n//     /// café\n'
	rust.toggle_line_comment() or { panic(err) }
	assert rust.text() == '//! module\n    /// café\n'

	mut sql := new_document('    ') or { panic(err) }
	sql.path = 'example.sql'
	sql.set_cursor(sql.len(), false)
	sql.toggle_line_comment() or { panic(err) }
	assert sql.text() == '    -- ' && sql.cursor == sql.len()
	sql.toggle_line_comment() or { panic(err) }
	assert sql.text() == '    '
}

fn test_toggle_line_comment_rejects_unknown_or_read_only_text() {
	mut document := new_document('{"example": true}') or { panic(err) }
	document.path = 'example.json'
	document.select_all()
	mut rejected := false
	document.toggle_line_comment() or { rejected = true }
	assert rejected
	assert document.selected_text() == '{"example": true}'
	assert !document.undo()

	document.path = 'example.jsonc'
	document.read_only = true
	rejected = false
	document.toggle_line_comment() or { rejected = true }
	assert rejected && document.selected_text() == '{"example": true}'
}

fn test_toggle_block_comment_preserves_backward_unicode_selection_and_crlf() {
	original := 'fn main() {\r\n  café()\r\n  🙂\r\n}\r\n'
	commented := 'fn main() {\r\n  /* café()\r\n  🙂 */\r\n}\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.path = 'example.v'
	start := document.line_start(1) + 2
	end := document.line_end(2)
	document.select_range(end, start)
	document.toggle_block_comment(mut highlights) or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == commented
	assert document.selected_text() == 'café()\n  🙂'
	assert document.cursor == start + 3 && document.anchor == end + 3
	assert document.undo()
	assert document.cursor == start && document.anchor == end
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.redo()
	document.toggle_block_comment(mut highlights) or { panic(err) }
	assert document.cursor == start && document.anchor == end
	assert document.buffer.snapshot_value.text_with_line_endings() == original
}

fn test_toggle_block_comment_tracks_real_multiline_and_nested_comments() {
	original := 'let s = "/* string */";\n// /* line */\n/* outer\n  /* inner */\n  tail */\n'
	mut document := new_document(original.clone()) or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.path = 'main.rs'
	document.set_cursor(document.line_start(3) + 7, false)
	document.toggle_block_comment(mut highlights) or { panic(err) }
	assert document.text() == 'let s = "/* string */";\n// /* line */\nouter\n  /* inner */\n  tail\n'
	assert document.undo() && document.text() == original

	document.set_cursor('let s = "/* '.len, false)
	document.toggle_block_comment(mut highlights) or { panic(err) }
	assert document.line(0) == 'let s = "/* /*  */string */";'
	assert document.undo() && document.text() == original

	document.set_cursor(document.line_end(0), false)
	document.toggle_block_comment(mut highlights) or { panic(err) }
	assert document.line(0) == 'let s = "/* string */";/*  */'
	assert document.cursor == document.line_end(0) - 3 && !document.has_selection()
	document.toggle_block_comment(mut highlights) or { panic(err) }
	assert document.text() == original
}

fn test_toggle_v_block_comment_supports_overlapping_closer() {
	mut document := new_document('/* disabled\n//*/\nkept') or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.path = 'example.v'
	document.set_cursor(4, false)
	document.toggle_block_comment(mut highlights) or { panic(err) }
	assert document.text() == 'disabled\n//\nkept'
	assert document.cursor == 1
}

fn test_toggle_block_comment_rejects_unmatched_delimiters_and_removes_shared_padding() {
	mut document := new_document('  /* */  \nlet s = "*/";') or { panic(err) }
	mut highlights := SyntaxHighlights{}
	document.path = 'main.rs'
	document.select_range(0, document.line_end(0))
	document.toggle_block_comment(mut highlights) or { panic(err) }
	assert document.line(0) == '    '
	document.select_range(document.line_start(1), document.line_end(1))
	revision := document.revision()
	mut rejected := false
	document.toggle_block_comment(mut highlights) or { rejected = true }
	assert rejected && document.revision() == revision
	assert document.selected_text() == 'let s = "*/";'
	document.path = 'main.json'
	rejected = false
	document.toggle_block_comment(mut highlights) or { rejected = true }
	assert rejected && document.revision() == revision
	document.path = 'main.rs'
	document.read_only = true
	rejected = false
	document.toggle_block_comment(mut highlights) or { rejected = true }
	assert rejected && document.revision() == revision
}

fn test_move_lines_preserves_reversed_selection_and_crlf() {
	original := 'top\r\nπ café\r\n🙂\r\nbottom\r\n'
	moved := 'π café\r\n🙂\r\ntop\r\nbottom\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	document.select_range(document.line_start(3), document.line_start(1) + 2)
	document.move_lines(false) or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == moved
	assert document.selected_text() == ' café\n🙂\n'
	assert document.cursor == 2 && document.anchor == document.line_start(2)

	document.move_lines(true) or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == document.line_start(1) + 2
	assert document.anchor == document.line_start(3)
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == moved
	assert document.cursor == 2 && document.anchor == document.line_start(2)
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == moved
}

fn test_duplicate_lines_keeps_selection_on_the_copy() {
	mut document := new_document('one\ntwo\nthree') or { panic(err) }
	document.select_range(document.line_start(2), 2)
	document.duplicate_lines(true) or { panic(err) }
	assert document.text() == 'one\ntwo\none\ntwo\nthree'
	assert document.cursor == document.line_start(2) + 2
	assert document.anchor == document.line_start(4)
	assert document.selected_text() == 'e\ntwo\n'
	assert document.undo()
	assert document.text() == 'one\ntwo\nthree'
	assert document.anchor == document.line_start(2) && document.cursor == 2
	document.duplicate_lines(false) or { panic(err) }
	assert document.text() == 'one\ntwo\none\ntwo\nthree'
	assert document.anchor == document.line_start(2) && document.cursor == 2
}

fn test_duplicate_selection_copies_a_backwards_unicode_selection_with_crlf() {
	original := 'head αé\r\n👩‍💻 tail\r\nlast'
	mut document := new_document(original.clone()) or { panic(err) }
	start := 'head '.len
	end := document.line_start(1) + '👩‍💻'.len
	document.select_range(end, start)
	document.duplicate_selection() or { panic(err) }
	expected := 'head αé\r\n👩‍💻αé\r\n👩‍💻 tail\r\nlast'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.selected_text() == 'αé\n👩‍💻'
	assert document.cursor == end && document.anchor == end + (end - start)
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == start && document.anchor == end
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.cursor == end && document.anchor == end + (end - start)
}

fn test_duplicate_selection_with_a_caret_copies_an_unterminated_line() {
	original := 'first\n\té end'
	mut document := new_document(original.clone()) or { panic(err) }
	cursor := document.line_start(1) + '\té'.len
	document.set_cursor(cursor, false)
	document.duplicate_selection() or { panic(err) }
	assert document.text() == 'first\n\té end\n\té end'
	assert document.cursor == document.line_start(2) + '\té'.len && !document.has_selection()
	assert document.undo()
	assert document.text() == original && document.cursor == cursor
}

fn test_line_edits_handle_end_of_file_and_read_only_documents() {
	mut document := new_document('é\n🙂') or { panic(err) }
	document.select_range(0, document.line_start(1))
	document.move_lines(true) or { panic(err) }
	assert document.text() == '🙂\né'
	assert document.anchor == document.line_start(1) && document.cursor == document.len()
	document.duplicate_lines(true) or { panic(err) }
	assert document.text() == '🙂\né\né'
	assert document.anchor == document.line_start(2) && document.cursor == document.len()

	mut terminated := new_document('a\n') or { panic(err) }
	terminated.move_lines(true) or { panic(err) }
	assert terminated.text() == 'a\n'
	assert !terminated.undo()
	terminated.set_cursor(terminated.len(), false)
	terminated.move_lines(false) or { panic(err) }
	assert terminated.text() == 'a\n'
	terminated.read_only = true
	mut rejected := false
	terminated.duplicate_lines(true) or { rejected = true }
	assert rejected && terminated.text() == 'a\n'
	rejected = false
	terminated.delete_lines() or { rejected = true }
	assert rejected && terminated.text() == 'a\n'
	rejected = false
	terminated.join_lines() or { rejected = true }
	assert rejected && terminated.text() == 'a\n'
	terminated.select_range(1, 0)
	rejected = false
	terminated.duplicate_selection() or { rejected = true }
	assert rejected && terminated.text() == 'a\n' && terminated.selected_text() == 'a'

	mut identical := new_document('same\nsame') or { panic(err) }
	identical.move_lines(true) or { panic(err) }
	assert identical.cursor == identical.line_start(1)
	assert identical.text() == 'same\nsame' && !identical.undo()
}

fn test_delete_lines_keeps_the_caret_column_and_restores_selection() {
	original := 'hdr\r\nπ café\r\n🙂\r\none\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.line_start(3)
	cursor := document.offset_at(1, 2)
	document.select_range(anchor, cursor)
	document.delete_lines() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == 'hdr\r\none\r\n'
	assert !document.has_selection()
	assert document.position(document.cursor) == Position{ row: 1, column: 2 }
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
	assert document.redo()
	assert document.text() == 'hdr\none\n'
	assert document.position(document.cursor) == Position{ row: 1, column: 2 }
}

fn test_delete_lines_handles_empty_and_unterminated_documents() {
	mut document := new_document('a🙂\n終x') or { panic(err) }
	document.set_cursor(document.len(), false)
	document.delete_lines() or { panic(err) }
	assert document.text() == 'a🙂' && document.cursor == 'a🙂'.len
	document.delete_lines() or { panic(err) }
	assert document.text() == '' && document.cursor == 0
	document.delete_lines() or { panic(err) }
	assert document.undo() && document.text() == 'a🙂'
	assert document.undo() && document.text() == 'a🙂\n終x'
	assert !document.undo()
}

fn test_join_lines_trims_following_indents_and_undoes_as_one_edit() {
	original := 'say\r\n \t\r\n\tcafé\r\n  🙂\r\nlast\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.line_start(4)
	document.select_range(anchor, 2)
	document.join_lines() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == 'say café 🙂\r\nlast\r\n'
	assert !document.has_selection() && document.cursor == 'say café'.len
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == 2
	assert document.redo()
	assert document.text() == 'say café 🙂\nlast\n' && document.cursor == 'say café'.len
}

fn test_join_lines_keeps_existing_spacing_and_final_newline() {
	mut document := new_document('\n  first \t\n second\n') or { panic(err) }
	document.join_lines() or { panic(err) }
	assert document.text() == 'first \t\n second\n' && document.cursor == 0
	document.join_lines() or { panic(err) }
	assert document.text() == 'first \tsecond\n'
	document.join_lines() or { panic(err) }
	assert document.text() == 'first \tsecond\n'
	assert document.undo() && document.text() == 'first \t\n second\n'
}

fn test_join_lines_combines_matching_doc_comments_and_preserves_crlf() {
	original := '  /// café\r\n \t\r\n   ///\r\n\t///🙂\r\n  // note\r\nkept\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	document.path = 'example.rs'
	anchor := document.line_start(5)
	document.select_range(anchor, 2)
	document.join_lines() or { panic(err) }
	expected := '  /// café 🙂 // note\r\nkept\r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert !document.has_selection() && document.cursor == '  /// café 🙂'.len
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == 2
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
}

fn test_join_lines_without_spaces_preserves_existing_spacing_and_crlf() {
	original := '  /// café\r\n \t\r\n\t/// 🙂 \t\r\n    /// fin\r\nuntouched\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	document.path = 'example.rs'
	mut highlights := SyntaxHighlights{}
	defer { drop_owned(highlights) }
	anchor := document.line_start(4)
	document.select_range(anchor, 2)
	document.join_lines_without_spaces(mut highlights) or { panic(err) }
	expected := '  /// café🙂 \tfin\r\nuntouched\r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.cursor == '  /// café🙂 \t'.len && !document.has_selection()
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == 2
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	document.set_cursor(document.len(), false)
	revision := document.revision()
	document.join_lines_without_spaces(mut highlights) or { panic(err) }
	assert document.revision() == revision
}

fn test_join_lines_preserves_slashes_inside_strings_and_block_comments() {
	mut literal := new_document('let text = r#"first\n// second\n// third"#;\n') or { panic(err) }
	literal.path = 'example.rs'
	literal.select_all()
	literal.join_lines() or { panic(err) }
	assert literal.text() == 'let text = r#"first // second // third"#;\n'

	mut comment := new_document('/* block\n// first\n// second\n*/\n') or { panic(err) }
	comment.path = 'example.v'
	comment.select_all()
	comment.join_lines() or { panic(err) }
	assert comment.text() == '/* block // first // second */\n'
}

fn test_paste_matching_indentation_aligns_clipboard_and_undoes_reversed_selection() {
	original := 'before\r\n    old\r\nafter\r\n'
	clipboard := '\t\tdeep\r\n  \twide\r\n \t \r\n\tbase'
	expected := 'before\r\n        deep\r\n    wide\r\n\r\n    base\r\nafter\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	start := document.line_start(1) + 2
	end := document.line_end(1)
	document.select_range(end, start)
	document.paste_with_matching_indentation(&clipboard) or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.cursor == document.line_end(4) && !document.has_selection()
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == start && document.anchor == end
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
}

fn test_paste_matching_indentation_inlines_the_first_line_and_uses_visual_tab_stops() {
	mut document := new_document('\t call=tail\n') or { panic(err) }
	caret := '\t call='.len
	document.set_cursor(caret, false)
	clipboard := '  head\n     next\n'
	document.paste_with_matching_indentation(&clipboard) or { panic(err) }
	assert document.text() == '\t call=head\n\t \tnext\ntail\n'
	assert document.cursor == document.line_start(2)
	assert document.undo() && document.text() == '\t call=tail\n'
	assert document.cursor == caret
}

fn test_paste_matching_indentation_keeps_single_line_text_and_rejects_binary_data() {
	mut document := new_document('    before café') or { panic(err) }
	start := '    before '.len
	end := document.len()
	document.select_range(end, start)
	empty := ''
	document.paste_with_matching_indentation(&empty) or { panic(err) }
	binary := 'binary\x00'
	mut rejected := false
	document.paste_with_matching_indentation(&binary) or { rejected = true }
	assert rejected && !document.undo()
	assert document.selected_text() == 'café' && document.cursor == start && document.anchor == end
	single_line := '  pasted'
	document.paste_with_matching_indentation(&single_line) or { panic(err) }
	assert document.text() == '    before   pasted'
	assert document.undo() && document.selected_text() == 'café'
}

fn test_paste_above_line_preserves_selection_and_line_endings() {
	original := 'top\r\nβeta\r\nlast'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.offset_at(2, 2)
	cursor := document.offset_at(1, 1)
	document.select_range(anchor, cursor)
	selected := document.selected_text()
	text := 'one\r\ntwo'
	document.paste_above_line(&text) or { panic(err) }
	expected := 'top\r\none\r\ntwo\r\nβeta\r\nlast'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.anchor == anchor + 'one\ntwo\n'.len
	assert document.cursor == cursor + 'one\ntwo\n'.len
	assert document.selected_text() == selected
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
	assert document.redo() && document.selected_text() == selected
	assert document.buffer.snapshot_value.text_with_line_endings() == expected

	terminated := 'done\r\n'
	document.paste_above_line(&terminated) or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == 'top\r\none\r\ntwo\r\ndone\r\nβeta\r\nlast'
	assert document.selected_text() == selected
	empty := ''
	revision := document.revision()
	document.paste_above_line(&empty) or { panic(err) }
	assert document.revision() == revision
}

fn test_sort_lines_preserves_the_selected_block_and_crlf() {
	original := 'head\r\nβeta\r\nzulu\r\n\r\nAlpha\r\nAlpha\r\ntail\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.line_start(6)
	cursor := document.offset_at(1, 1)
	document.select_range(anchor, cursor)
	document.sort_lines() or { panic(err) }
	sorted := 'head\r\n\r\nAlpha\r\nAlpha\r\nzulu\r\nβeta\r\ntail\r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == sorted
	assert document.selected_text() == '\nAlpha\nAlpha\nzulu\nβeta\n'
	assert document.anchor == anchor && document.cursor == document.line_start(1)

	revision := document.revision()
	document.sort_lines() or { panic(err) }
	assert document.revision() == revision
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == sorted
	assert document.anchor == anchor && document.cursor == document.line_start(1)
}

fn test_sort_whole_file_clamps_the_caret_without_adding_a_final_newline() {
	mut document := new_document('zebra\nβeta\nA') or { panic(err) }
	document.set_cursor(document.offset_at(0, 4), false)
	document.sort_lines() or { panic(err) }
	assert document.text() == 'A\nzebra\nβeta'
	assert document.position(document.cursor) == Position{ row: 0, column: 1 }
	assert !document.has_selection()
	assert document.undo() && document.text() == 'zebra\nβeta\nA'
	assert document.position(document.cursor) == Position{ row: 0, column: 4 }

	mut terminated := new_document('zebra\nA\n') or { panic(err) }
	terminated.set_cursor(terminated.len(), false)
	terminated.sort_lines() or { panic(err) }
	assert terminated.text() == 'A\nzebra\n' && terminated.cursor == terminated.len()
}

fn test_sort_lines_case_insensitive_preserves_unicode_ties_and_crlf() {
	original := 'head\r\nZulu\r\nstraße\r\nAlpha\r\nSTRASSE\r\nalpha\r\nς\r\nΣ\r\ntail\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.line_start(8)
	cursor := document.offset_at(1, 1)
	document.select_range(anchor, cursor)
	document.sort_lines_case_insensitive() or { panic(err) }
	expected := 'head\r\nAlpha\r\nalpha\r\nstraße\r\nSTRASSE\r\nZulu\r\nς\r\nΣ\r\ntail\r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.anchor == anchor && document.cursor == document.line_start(1)
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
}

fn test_sort_lines_by_length_counts_unicode_scalars_and_keeps_ties_in_order() {
	original := '😀\nβeta\néA\nbB\nZ'
	mut document := new_document(original.clone()) or { panic(err) }
	document.set_cursor(document.offset_at(1, 3), false)
	document.sort_lines_by_length() or { panic(err) }
	assert document.text() == '😀\nZ\néA\nbB\nβeta'
	assert document.position(document.cursor) == Position{ row: 1, column: 1 }
	assert !document.has_selection()
	revision := document.revision()
	document.sort_lines_by_length() or { panic(err) }
	assert document.revision() == revision
	assert document.undo() && document.text() == original
	assert document.position(document.cursor) == Position{ row: 1, column: 3 }
}

fn test_reverse_lines_preserves_the_selected_block_and_crlf() {
	original := 'head\r\nalpha\r\nβ\r\n\r\nomega\r\ntail\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.line_start(5)
	cursor := document.offset_at(1, 1)
	document.select_range(anchor, cursor)
	document.reverse_lines() or { panic(err) }
	expected := 'head\r\nomega\r\n\r\nβ\r\nalpha\r\ntail\r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.selected_text() == 'omega\n\nβ\nalpha\n'
	assert document.anchor == anchor && document.cursor == document.line_start(1)
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.anchor == anchor && document.cursor == document.line_start(1)
}

fn test_remove_duplicate_lines_preserves_selection_order_and_crlf() {
	original := 'head\r\néclair\r\n\r\néclair\r\nAlpha\r\nalpha\r\n\r\nAlpha\r\néclair\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.line_start(8)
	cursor := document.offset_at(1, 1)
	document.select_range(anchor, cursor)
	document.remove_duplicate_lines() or { panic(err) }
	expected := 'head\r\néclair\r\n\r\nAlpha\r\nalpha\r\néclair\r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.selected_text() == 'éclair\n\nAlpha\nalpha\n'
	assert document.anchor == document.line_start(5) && document.cursor == document.line_start(1)

	revision := document.revision()
	document.remove_duplicate_lines() or { panic(err) }
	assert document.revision() == revision
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.anchor == document.line_start(5) && document.cursor == document.line_start(1)
}

fn test_remove_duplicate_lines_preserves_the_caret_and_final_line() {
	mut document := new_document('βeta\nA\nβeta') or { panic(err) }
	document.set_cursor(document.offset_at(2, 2), false)
	document.remove_duplicate_lines() or { panic(err) }
	assert document.text() == 'βeta\nA' && !document.has_selection()
	assert document.position(document.cursor) == Position{ row: 0, column: 2 }
	assert document.undo()
	assert document.position(document.cursor) == Position{ row: 2, column: 2 }

	mut terminated := new_document('a\nb\na\n') or { panic(err) }
	terminated.set_cursor(terminated.len(), false)
	terminated.remove_duplicate_lines() or { panic(err) }
	assert terminated.text() == 'a\nb\n' && terminated.cursor == terminated.len()
}

fn test_remove_duplicate_lines_case_insensitive_keeps_the_first_unicode_spelling() {
	original := 'top\r\nß\r\nSS\r\nStraße\r\nSTRASSE\r\nΣ\r\nς\r\nTail'
	mut document := new_document(original.clone()) or { panic(err) }
	document.set_cursor(document.line_end(2), false)
	document.remove_duplicate_lines_case_insensitive() or { panic(err) }
	expected := 'top\r\nß\r\nStraße\r\nΣ\r\nTail'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.position(document.cursor) == Position{ row: 1, column: 1 }
	assert !document.has_selection()
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.position(document.cursor) == Position{ row: 2, column: 2 }
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.position(document.cursor) == Position{ row: 1, column: 1 }
}

fn test_remove_blank_lines_uses_unicode_whitespace_and_keeps_crlf() {
	original := ' \t\r\n first \t\r\n\u2003\r\n\r\ncafé\r\n\u00a0\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	document.set_cursor(document.offset_at(4, 2), false)
	document.remove_blank_lines() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == ' first \t\r\ncafé\r\n'
	assert document.position(document.cursor) == Position{ row: 1, column: 2 }
	revision := document.revision()
	document.remove_blank_lines() or { panic(err) }
	assert document.revision() == revision
	assert document.undo() && document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.position(document.cursor) == Position{ row: 4, column: 2 }
}

fn test_remove_blank_lines_handles_unterminated_and_all_blank_files() {
	mut document := new_document('head\n\n \t\n\u2003') or { panic(err) }
	document.set_cursor(document.len(), false)
	document.remove_blank_lines() or { panic(err) }
	assert document.text() == 'head' && document.cursor == 'head'.len
	assert document.undo() && document.text() == 'head\n\n \t\n\u2003'
	assert document.toggle_read_only()
	revision := document.revision()
	mut rejected := false
	document.remove_blank_lines() or { rejected = true }
	assert rejected && document.revision() == revision

	mut blank := new_document(' \t\n\u2003\n') or { panic(err) }
	blank.remove_blank_lines() or { panic(err) }
	assert blank.text() == '' && blank.cursor == 0
	assert blank.undo() && blank.text() == ' \t\n\u2003\n'
}

fn test_trim_trailing_whitespace_preserves_selection_and_crlf() {
	original := 'keep  \r\n  café \t\r\n\t  \r\nβ\u00a0 \t\r\ntail  \r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.line_start(4)
	cursor := document.offset_at(1, 3)
	document.select_range(anchor, cursor)
	document.trim_trailing_whitespace() or { panic(err) }
	expected := 'keep  \r\n  café\r\n\r\nβ\u00a0\r\ntail  \r\n'
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.selected_text() == 'afé\n\nβ\u00a0\n'
	assert document.anchor == document.line_start(4) && document.cursor == cursor

	revision := document.revision()
	document.trim_trailing_whitespace() or { panic(err) }
	assert document.revision() == revision
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
	assert document.redo()
	assert document.buffer.snapshot_value.text_with_line_endings() == expected
	assert document.anchor == document.line_start(4) && document.cursor == cursor
}

fn test_trim_whole_file_clamps_caret_at_unterminated_end() {
	original := '  first\t \nsecond \t'
	mut document := new_document(original.clone()) or { panic(err) }
	document.set_cursor(document.len(), false)
	document.trim_trailing_whitespace() or { panic(err) }
	assert document.text() == '  first\nsecond'
	assert document.cursor == document.len() && !document.has_selection()
	assert document.undo() && document.text() == original
	assert document.cursor == original.len
}

fn test_ensure_final_newline_covers_empty_terminated_and_unterminated_documents() {
	for original, expected in {
		'': ''
		'café': 'café\n'
		'café\n': 'café\n'
		'café \t': 'café\n'
		' \t\n\n': '\n'
	} {
		mut document := new_document(original.clone()) or { panic(err) }
		document.set_cursor(document.len(), false)
		document.ensure_final_newline() or { panic(err) }
		assert document.text() == expected && document.cursor == expected.len
		revision := document.revision()
		document.ensure_final_newline() or { panic(err) }
		assert document.revision() == revision
		assert document.undo() == (original != expected)
		assert document.text() == original && document.cursor == original.len
	}
}

fn test_ensure_final_newline_preserves_crlf_and_backward_selection() {
	original := 'keep \t\r\ncafé\r\n \t\r\n\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	anchor := document.len()
	cursor := document.line_start(1)
	document.select_range(anchor, cursor)
	document.ensure_final_newline() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == 'keep \t\r\ncafé\r\n'
	assert document.anchor == document.len() && document.cursor == cursor
	assert document.undo() && document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.anchor == anchor && document.cursor == cursor
	assert document.toggle_read_only()
	revision := document.revision()
	mut rejected := false
	document.ensure_final_newline() or { rejected = true }
	assert rejected && document.revision() == revision && document.anchor == anchor
}

fn test_backspace_steps_through_space_indentation_and_joins_at_column_zero() {
	original := 'head\r\n      café\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	line_start := document.line_start(1)
	document.set_cursor(line_start + 6, false)
	document.backspace() or { panic(err) }
	assert document.text() == 'head\n    café\n' && document.cursor == line_start + 4
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == line_start + 6
	assert document.redo()
	document.backspace() or { panic(err) }
	assert document.text() == 'head\ncafé\n' && document.cursor == line_start
	document.backspace() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == 'headcafé\r\n'
	assert document.cursor == 'head'.len
}

fn test_backspace_uses_visual_stops_for_mixed_indentation_and_deletes_exact_selections() {
	original := ' \t  café'
	mut document := new_document(original.clone()) or { panic(err) }
	document.set_cursor(4, false)
	document.backspace() or { panic(err) }
	assert document.text() == ' \tcafé' && document.cursor == 2
	document.backspace() or { panic(err) }
	assert document.text() == 'café' && document.cursor == 0

	mut selected := new_document(original.clone()) or { panic(err) }
	selected.select_range(4, 3)
	selected.backspace() or { panic(err) }
	assert selected.text() == ' \t café' && selected.cursor == 3 && !selected.has_selection()
	assert selected.undo() && selected.text() == original
	assert selected.cursor == 3 && selected.anchor == 4
}

fn test_indent_current_line_follows_document_style_and_preserves_caret() {
	original := '    first\r\ncafé\r\n'
	mut document := new_document(original.clone()) or { panic(err) }
	caret := document.line_start(1) + 'ca'.len
	document.set_cursor(caret, false)
	document.indent() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == '    first\r\n    café\r\n'
	assert document.cursor == caret + 4 && !document.has_selection()
	assert document.undo()
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == caret && !document.has_selection()
	assert document.redo() && document.cursor == caret + 4
	document.outdent() or { panic(err) }
	assert document.buffer.snapshot_value.text_with_line_endings() == original
	assert document.cursor == caret && !document.has_selection()
}

fn test_indentation_level_follows_existing_prefixes() {
	mut document := new_document('head\n  child\n \t  mixed\nlast') or { panic(err) }
	document.select_range(0, document.line_start(2))
	document.insert_tab() or { panic(err) }
	assert document.text() == '    head\n      child\n \t  mixed\nlast'
	document.outdent() or { panic(err) }
	assert document.text() == 'head\n  child\n \t  mixed\nlast'
	document.set_cursor(document.line_start(2) + 1, false)
	document.outdent() or { panic(err) }
	assert document.text() == 'head\n  child\n  mixed\nlast'
	assert document.cursor == document.line_start(2)

	document.set_cursor(document.line_start(3), false)
	document.outdent() or { panic(err) }
	assert document.undo()
	assert document.text() == 'head\n  child\n \t  mixed\nlast'
	document.read_only = true
	document.select_all()
	mut rejected := false
	document.insert_tab() or { rejected = true }
	assert rejected
	assert document.text() == 'head\n  child\n \t  mixed\nlast'
}

fn test_invalid_input_and_noop_edits_leave_history_unchanged() {
	mut document := new_document('é') or { panic(err) }
	document.replace_range(1, 2, 'x') or {
		assert err.msg().contains('UTF-8')
		assert document.text() == 'é'
	}
	document.insert('\x00') or { assert err.msg().contains('NUL') }
	assert document.text() == 'é'
	assert !document.undo()
	document.set_cursor(0, false)
	document.backspace() or { panic(err) }
	assert !document.undo()
	document.set_cursor(document.len(), false)
	document.delete_forward() or { panic(err) }
	assert !document.undo()
	invalid := [u8(0xff)].bytestr()
	if _ := new_document(invalid) {
		assert false, 'Malformed UTF-8 must be rejected.'
	}
	document.read_only = true
	mut readonly_rejected := false
	document.insert('x') or { readonly_rejected = true }
	assert readonly_rejected, 'Read-only edit unexpectedly succeeded.'
	assert document.text() == 'é'
}

fn test_literal_find_replace_wraps_and_is_one_undo_transaction() {
	mut document := new_document('🙂 café café\ncafé') or { panic(err) }
	query := 'café'.to_owned()
	replacement := '茶'.to_owned()
	assert document.find_next(&query, false)
	assert document.selection_range() == SelectionRange{ start: 5, end: 10 }
	assert document.find_next(&query, true)
	assert document.position(document.anchor).row == 1
	assert document.find_next(&query, false)
	assert document.anchor == 5
	empty := ''.to_owned()
	assert !document.find_next(&empty, false)
	assert document.replace_all(&query, &replacement) or { panic(err) } == 3
	assert document.text() == '🙂 茶 茶\n茶'
	assert document.undo()
	assert document.text() == '🙂 café café\ncafé'
	assert document.selected_text() == 'café'
	assert document.redo()
	assert document.text() == '🙂 茶 茶\n茶'
	assert document.replace_all(&empty, &replacement) or { panic(err) } == 0
	assert document.replace_next(&replacement, &query) or { panic(err) }
	assert document.text().contains('café')
}

fn test_read_only_replace_next_keeps_the_current_selection() {
	mut document := new_document('before target after') or { panic(err) }
	document.select_range('before'.len, 0)
	assert document.toggle_read_only()
	revision := document.revision()
	query := 'target'
	replacement := 'changed'
	mut rejected := false
	document.replace_next(&query, &replacement, SearchOptions{}) or { rejected = true }
	assert rejected && document.revision() == revision
	assert document.selected_text() == 'before' && document.cursor == 0
}

fn test_whole_word_matches_use_unicode_boundaries_and_update_the_preview() {
	mut document := new_document('cafe cafe2 _cafe cafe\u0301 猫cafe cafe猫 ·cafe!\nСлово Слово_4') or { panic(err) }
	query := 'cafe'
	options := SearchOptions{ whole_word: true }
	assert document.matches(&query).len == 7
	assert document.matches(&query, options).len == 2
	assert document.find_next(&query, true, options)
	assert document.selection_range().start == 'cafe cafe2 _cafe cafe\u0301 猫cafe cafe猫 ·'.len
	cyrillic := 'Слово'
	assert document.matches(&cyrillic, options).len == 1
	mut preview := SearchHighlights{}
	preview.prepare(&document, &query, options)
	assert preview.count() == 2
	assert preview.visible_ranges(document.line_start(1), document.len()).len == 0
	document.set_cursor(document.len(), false)
	document.insert(' cafe') or { panic(err) }
	preview.prepare(&document, &query, options)
	assert preview.count() == 3
	assert preview.visible_ranges(document.line_start(1), document.len()).len == 1
	assert document.undo()
	preview.prepare(&document, &query, options)
	assert preview.count() == 2
	preview.prepare(&document, &query, SearchOptions{})
	assert preview.count() == 7
}

fn test_whole_word_find_can_follow_an_overlapping_rejected_match() {
	document := new_document('x+ + +') or { panic(err) }
	query := '+ +'
	assert document.matches(&query, whole_word: true) == [SelectionRange{ start: 3, end: 6 }]
}

fn test_whole_word_replace_skips_a_selected_substring() {
	mut document := new_document('cat scat cat_cat cat!') or { panic(err) }
	query := 'cat'
	replacement := 'dog'
	options := SearchOptions{ whole_word: true }
	document.select_range(5, 8)
	assert document.selected_text() == query
	assert document.replace_next(&query, &replacement, options) or { panic(err) }
	assert document.text() == 'cat scat cat_cat dog!'
	assert document.selected_text() == query && document.selection_range().start == 0
	assert document.undo()
	assert document.replace_all(&query, &replacement, options) or { panic(err) } == 2
	assert document.text() == 'dog scat cat_cat dog!'
	assert document.undo() && document.text() == 'cat scat cat_cat cat!'
}

fn test_case_insensitive_find_maps_full_unicode_folds_to_original_bytes() {
	document := new_document('K Straße STRASSE Straßen ﬃ σςΣ') or { panic(err) }
	options := SearchOptions{ ignore_case: true, whole_word: true }
	query := 'strasse'
	assert document.matches(&query).len == 0
	assert document.matches(&query, options) == [
		SelectionRange{ start: 'K '.len, end: 'K Straße'.len },
		SelectionRange{ start: 'K Straße '.len, end: 'K Straße STRASSE'.len },
	]
	kelvin := 'k'
	assert document.matches(&kelvin, options) == [SelectionRange{ end: 'K'.len }]
	ligature := 'ffi'
	assert document.matches(&ligature, options) == [
		SelectionRange{ start: 'K Straße STRASSE Straßen '.len, end: 'K Straße STRASSE Straßen ﬃ'.len },
	]
	sigma := 'σσς'
	assert document.matches(&sigma, options) == [
		SelectionRange{ start: 'K Straße STRASSE Straßen ﬃ '.len, end: document.len() },
	]
}

fn test_case_insensitive_find_rejects_partial_matches_of_a_folded_character() {
	document := new_document('ßs İ') or { panic(err) }
	s := 's'
	assert document.matches(&s, ignore_case: true) == [SelectionRange{ start: 2, end: 3 }]
	i := 'i'
	assert document.matches(&i, ignore_case: true).len == 0
	dotted_i := 'i\u0307'
	assert document.matches(&dotted_i, ignore_case: true) == [SelectionRange{ start: 4, end: 6 }]
}

fn test_case_insensitive_replace_uses_the_current_selection_and_undo() {
	mut document := new_document('Straße STRASSE Straßen') or { panic(err) }
	query := 'strasse'
	replacement := 'road'
	options := SearchOptions{ ignore_case: true, whole_word: true }
	assert document.find_next(&query, false, options)
	assert document.selected_text() == 'Straße'
	assert document.replace_next(&query, &replacement, options) or { panic(err) }
	assert document.text() == 'road STRASSE Straßen'
	assert document.selected_text() == 'STRASSE'
	assert document.undo() && document.text() == 'Straße STRASSE Straßen'
	assert document.selected_text() == 'Straße'

	assert document.replace_all(&query, &query, options) or { panic(err) } == 2
	assert document.text() == 'strasse strasse Straßen'
	assert document.replace_all(&query, &query, options) or { panic(err) } == 2
	assert document.undo() && document.text() == 'Straße STRASSE Straßen'
}

fn test_open_save_roundtrip_preserves_bom_line_endings_and_mode() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'example.txt')
	os.write_file(path, '\xef\xbb\xbfПривет\r\n🙂\r\n') or { panic(err) }
	os.chmod(path, 0o640) or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	assert !document.is_dirty()
	assert document.line_ending_label() == 'CRLF'
	document.set_cursor(document.len(), false)
	document.insert('tail\n') or { panic(err) }
	assert document.is_dirty()
	document.save() or { panic(err) }
	assert !document.is_dirty()
	assert os.read_file(path) or { panic(err) } == '\xef\xbb\xbfПривет\r\n🙂\r\ntail\r\n'
	assert (os.stat(path) or { panic(err) }).mode & 0o777 == 0o640
	assert document.undo()
	assert document.is_dirty()
	assert document.redo()
	assert !document.is_dirty()
	reopened := open_document(path.clone()) or { panic(err) }
	assert reopened.text() == document.text()
	assert !reopened.is_dirty()
	assert (os.ls(directory) or { panic(err) }) == ['example.txt']
}

fn test_save_as_undo_and_failed_save_preserve_the_saved_baseline() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'created.txt')
	mut document := new_untitled()
	assert !document.is_dirty()
	document.insert('hello') or { panic(err) }
	document.save_as(path.clone()) or { panic(err) }
	assert !document.is_dirty()
	assert document.undo()
	assert document.text() == ''
	assert document.is_dirty()
	assert document.redo()
	assert !document.is_dirty()
	document.insert('!') or { panic(err) }
	bad_path := os.join_path(directory, 'missing', 'cannot-save.txt')
	mut missing_rejected := false
	document.save_as(bad_path) or { missing_rejected = true }
	assert missing_rejected, 'Saving into a missing directory unexpectedly succeeded.'
	assert document.path == path
	assert document.is_dirty()
	assert os.read_file(path) or { panic(err) } == 'hello'
	assert (os.ls(directory) or { panic(err) }) == ['created.txt']
}

fn test_line_ending_conversion_tracks_saved_format_and_text_history() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'unicode.txt')
	lf := '\xef\xbb\xbfcafé\n🙂\n'
	crlf := '\xef\xbb\xbfcafé\r\n🙂\r\n'
	os.write_file(path, lf) or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	document.select_range('café'.len, 0)
	document.change_line_ending(.windows) or { panic(err) }
	assert document.is_dirty() && document.line_ending_label() == 'CRLF'
	assert document.text() == 'café\n🙂\n' && document.selected_text() == 'café'
	assert document.cursor == 0 && document.anchor == 'café'.len
	assert os.read_file(path) or { panic(err) } == lf
	document.save() or { panic(err) }
	assert !document.is_dirty()
	assert os.read_file(path) or { panic(err) } == crlf
	assert document.undo() && document.is_dirty() && document.line_ending_label() == 'LF'
	document.change_line_ending(.unix) or { panic(err) }
	assert document.redo() && !document.is_dirty() // Choosing the current format retains redo.
	document.set_cursor(document.len(), false)
	document.insert('tail\n') or { panic(err) }
	document.change_line_ending(.unix) or { panic(err) }
	assert document.undo() && document.line_ending_label() == 'CRLF'
	assert document.text() == 'café\n🙂\ntail\n'
	assert document.undo() && !document.is_dirty()
	assert document.text() == 'café\n🙂\n'
	document.change_line_ending(.unix) or { panic(err) }
	assert !document.redo() && document.is_dirty()
	document.save() or { panic(err) }
	assert os.read_file(path) or { panic(err) } == lf
}

fn test_reload_undo_restores_unsaved_line_ending_and_text_together() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'reload.txt')
	os.write_file(path, 'original\n') or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	document.change_line_ending(.windows) or { panic(err) }
	os.write_file(path, 'updated\n') or { panic(err) }
	document.reload() or { panic(err) }
	assert !document.is_dirty() && document.line_ending_label() == 'LF'
	assert document.text() == 'updated\n'
	assert document.undo() && document.is_dirty()
	assert document.text() == 'original\n' && document.line_ending_label() == 'CRLF'
	assert document.redo() && !document.is_dirty()
	document.change_line_ending(.windows) or { panic(err) }
	document.reload() or { panic(err) }
	assert !document.is_dirty() && document.line_ending_label() == 'LF'
	assert document.undo() && document.is_dirty()
	assert document.text() == 'updated\n' && document.line_ending_label() == 'CRLF'
}

fn test_line_ending_preference_without_line_breaks_and_read_only_guard() {
	mut document := new_untitled()
	ending := document.line_ending()
	other := if ending == .unix { tb.LineEnding.windows } else { tb.LineEnding.unix }
	document.change_line_ending(other) or { panic(err) }
	assert document.line_ending() == other && !document.is_dirty()
	document.read_only = true
	mut rejected := false
	document.change_line_ending(ending) or { rejected = true }
	assert rejected && document.line_ending() == other
}

fn test_external_modification_and_readonly_errors_preserve_disk_bytes() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'external.txt')
	os.write_file(path, 'original') or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	document.insert('our ') or { panic(err) }
	os.write_file(path, 'external change') or { panic(err) }
	mut external_rejected := false
	document.save() or { external_rejected = true }
	assert external_rejected, 'External changes were overwritten.'
	assert document.is_dirty()
	assert os.read_file(path) or { panic(err) } == 'external change'
	os.write_file(path, 'original') or { panic(err) }
	os.chmod(path, 0o444) or { panic(err) }
	mut readonly_rejected := false
	document.save() or { readonly_rejected = true }
	assert readonly_rejected, 'Read-only file was overwritten.'
	assert os.read_file(path) or { panic(err) } == 'original'
	assert document.is_dirty()
}

fn test_disk_check_reloads_clean_files_without_losing_selection_or_undo() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'monitor.txt')
	before := 'first\ncafé\n'
	after := 'other\ncafé\n'
	os.write_file(path, before) or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	document.select_range(before.len - 1, 'first\n'.len)
	assert !document.check_disk()
	// The edit has the same size and normally the same whole-second mtime.
	os.write_file(path, after) or { panic(err) }
	assert document.check_disk()
	assert document.disk_status() == .current && !document.is_dirty()
	assert document.text() == after && document.selected_text() == 'café'
	assert document.cursor < document.anchor
	assert !document.check_disk()
	assert document.undo() && document.text() == before && document.is_dirty()
	assert !document.check_disk() && document.text() == before
	assert document.redo() && document.text() == after && !document.is_dirty()
	document.save() or { panic(err) }
	assert !document.check_disk() && document.disk_status() == .current
}

fn test_disk_check_retains_text_for_conflicts_missing_files_and_invalid_replacements() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'monitor.txt')
	os.write_file(path, 'initial') or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	document.insert('local ') or { panic(err) }
	os.write_file(path, 'external') or { panic(err) }
	assert !document.check_disk() && document.disk_status() == .changed
	assert document.is_dirty() && document.text() == 'local initial'
	mut rejected := false
	document.save() or { rejected = true }
	assert rejected
	assert os.read_file(path) or { panic(err) } == 'external'
	document.reload() or { panic(err) }
	assert document.disk_status() == .current && document.text() == 'external'
	os.rm(path) or { panic(err) }
	assert !document.check_disk() && document.disk_status() == .missing
	assert document.text() == 'external'
	other := os.join_path(directory, 'other.txt')
	os.write_file(other, 'other file') or { panic(err) }
	os.symlink(other, path) or { panic(err) }
	assert !document.check_disk() && document.disk_status() == .unavailable
	assert document.text() == 'external'
	os.rm(path) or { panic(err) }
	os.write_file(path, 'binary\x00file') or { panic(err) }
	assert !document.check_disk() && document.disk_status() == .unavailable
	assert document.text() == 'external' && !document.is_dirty()
	// An editor that saves using rename replaces the inode under our path.
	replacement := os.join_path(directory, 'replacement.txt')
	os.write_file(replacement, '\xef\xbb\xbfrestored\r\n') or { panic(err) }
	os.rename(replacement, path) or { panic(err) }
	assert document.check_disk() && document.disk_status() == .current
	assert document.text() == 'restored\n' && document.line_ending_label() == 'CRLF'
	assert !document.is_dirty()
	document.save() or { panic(err) }
	assert os.read_file(path) or { panic(err) } == '\xef\xbb\xbfrestored\r\n'
}

fn test_reload_updates_saved_bytes_and_keeps_undo_and_selection() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'reload.txt')
	os.write_file(path, 'first\ncafé\nspare🙂') or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	original_path := document.path.clone()
	document.set_cursor('first\n'.len, false)
	document.insert('local ') or { panic(err) }
	local_offset := 'first\nlocal '.len
	document.select_range(local_offset + 'café'.len, local_offset)
	updated := '\xef\xbb\xbfnew\r\nfirst\r\ncafé\r\nspare🙂'
	os.write_file(path, updated) or { panic(err) }
	document.reload() or { panic(err) }
	assert document.text() == 'new\nfirst\ncafé\nspare🙂'
	assert !document.is_dirty()
	assert document.path == original_path
	assert document.line_ending_label() == 'CRLF'
	assert document.selected_text() == 'café' && document.cursor == 'new\nfirst\n'.len
	assert document.undo()
	assert document.text() == 'first\nlocal café\nspare🙂' && document.is_dirty()
	assert document.selected_text() == 'café' && document.cursor == local_offset
	assert document.redo() && !document.is_dirty()
	assert document.selected_text() == 'café' && document.cursor == 'new\nfirst\n'.len
	document.set_cursor(document.len(), false)
	document.insert('\ntail') or { panic(err) }
	document.save() or { panic(err) }
	assert os.read_file(path) or { panic(err) } == updated + '\r\ntail'
}

fn test_reload_preserves_utf8_boundaries_and_refreshes_metadata_without_an_edit() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'reload.txt')
	os.write_file(path, 'á\né\n') or { panic(err) }
	mut document := open_document(path.clone()) or { panic(err) }
	os.write_file(path, 'é\né\n') or { panic(err) }
	document.reload() or { panic(err) }
	assert document.text() == 'é\né\n'
	os.write_file(path, 'é\n©\n') or { panic(err) }
	document.reload() or { panic(err) }
	assert document.text() == 'é\n©\n'
	os.write_file(path, '\xef\xbb\xbfé\r\n©\r\n') or { panic(err) }
	document.reload() or { panic(err) }
	assert document.line_ending_label() == 'CRLF' && !document.is_dirty()
	assert document.undo() && document.text() == 'é\né\n'
	assert document.redo() && !document.is_dirty()
	document.save() or { panic(err) }
	assert os.read_file(path) or { panic(err) } == '\xef\xbb\xbfé\r\n©\r\n'
}

fn test_first_save_rejects_an_appeared_file_until_explicit_save_as() {
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'new.txt')
	assert !os.exists(path)
	mut document := new_untitled()
	// Match the CLI's new-file flow: the path exists in the document before
	// there is a file or a saved baseline on disk.
	document.path = path.clone()
	document.insert('our unsaved text') or { panic(err) }
	assert !document.has_saved_file()
	os.write_file(path, 'created by another process') or { panic(err) }
	mut rejected := false
	document.save() or {
		rejected = true
		assert err.msg().contains('appeared on disk')
	}
	assert rejected, 'First Save overwrote a file that appeared after document creation.'
	assert os.read_file(path) or { panic(err) } == 'created by another process'
	assert document.text() == 'our unsaved text'
	assert document.path == path
	assert document.is_dirty()
	assert !document.has_saved_file()
	// The UI obtains overwrite confirmation before invoking explicit Save As.
	document.save_as(path.clone()) or { panic(err) }
	assert os.read_file(path) or { panic(err) } == 'our unsaved text'
	assert document.path == path
	assert !document.is_dirty()
	assert document.has_saved_file()
	assert (os.ls(directory) or { panic(err) }) == ['new.txt']
}

fn test_symlink_open_preserves_link_and_save_as_rejects_link_replacement() {
	// Keep owning locals at function scope. The latest upstream ownership
	// backend otherwise emits their cleanup inside a non-returning error
	// handler nested in a compile-time block (see the save failure assertions).
	$if windows {
		return
	}
	directory := document_test_directory()
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory, 'real.txt')
	link := os.join_path(directory, 'link.txt')
	os.write_file(path, 'before') or { panic(err) }
	os.symlink(path, link) or { panic(err) }
	mut document := open_document(link.clone()) or { panic(err) }
	document.select_all()
	document.insert('after') or { panic(err) }
	document.save() or { panic(err) }
	assert os.is_link(link)
	assert os.read_file(path) or { panic(err) } == 'after'
	document.insert('!') or { panic(err) }
	mut link_rejected := false
	document.save_as(link.clone()) or { link_rejected = true }
	assert link_rejected, 'A symlink was replaced.'
	assert os.is_link(link)
	assert document.is_dirty()
}

fn syntax_spellings(document &Document, highlights &SyntaxHighlights, row int) []string {
	text := document.line(row)
	mut words := []string{}
	for span in highlights.line(row) {
		words << text[span.start..span.end]
	}
	return words
}

fn test_v_syntax_survives_viewport_changes_and_undo() {
	mut document := new_document("fn café() {\n\t/* outer\n\t   /* nested */\n\t*/ mut value := 0x2a\n\ts := r'path\\file' // comment\n}") or { panic(err) }
	document.path = 'example.v'
	mut highlights := SyntaxHighlights{}
	highlights.prepare(&document, 2)
	assert highlights.line(0) == [SyntaxSpan{ start: 0, end: 2, kind: .keyword }]
	assert highlights.line(2).len == 0
	highlights.prepare(&document, document.line_count())
	assert syntax_spellings(&document, &highlights, 2) == ['\t   /* nested */']
	assert syntax_spellings(&document, &highlights, 3) == ['\t*/', 'mut', '0x2a']
	assert syntax_spellings(&document, &highlights, 4) == ["r'path\\file'", '// comment']

	opener := document.line_start(1) + 1
	document.replace_range(opener, opener + 2, '//') or { panic(err) }
	highlights.prepare(&document, document.line_count())
	assert syntax_spellings(&document, &highlights, 2) == ['/* nested */']
	assert document.undo()
	highlights.prepare(&document, document.line_count())
	assert syntax_spellings(&document, &highlights, 2) == ['\t   /* nested */']
	assert document.redo()
	highlights.prepare(&document, document.line_count())
	assert syntax_spellings(&document, &highlights, 2) == ['/* nested */']

	document.path = 'example.txt'
	highlights.prepare(&document, document.line_count())
	assert highlights.line(0).len == 0
	assert highlights.line(3).len == 0
}

fn test_rust_syntax_distinguishes_lifetimes_and_raw_strings() {
	text := [
		"let value: &'static str = r##\"// café",
		'/* still a string */"##; let n = 0..2;',
		"let r#match = b'x'; let size = 12usize;",
	].join('\n')
	mut document := new_document(text) or { panic(err) }
	document.path = 'example.rs'
	mut highlights := SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	assert syntax_spellings(&document, &highlights, 0) == ['let', 'r##"// café']
	assert syntax_spellings(&document, &highlights, 1) == ['/* still a string */"##', 'let', '0', '2']
	assert syntax_spellings(&document, &highlights, 2) == ['let', "b'x'", 'let', '12usize']
	assert highlights.line(1)[0].kind == .string_literal
}

fn test_json_syntax_handles_utf8_and_incomplete_strings() {
	mut document := new_document('{"café": -1.25e-2, "enabled": true, "unfinished\n"next": null, "escaped": "a\\\"b"}') or {
		panic(err)
	}
	document.path = 'example.json'
	mut highlights := SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	assert syntax_spellings(&document, &highlights, 0) == ['"café"', '-1.25e-2', '"enabled"', 'true', '"unfinished']
	assert syntax_spellings(&document, &highlights, 1) == ['"next"', 'null', '"escaped"', '"a\\\"b"']
	assert highlights.line(0)[1].kind == .number
}
