// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import os

const picker_batch = 256
const picker_limit = 50
const picker_row_height = 24
const picker_rows_top = 96

enum FilePickerOpenMode {
	regular
	preview
	open_and_continue
	marked
}

struct FileMark implements Owned {
	path     string
	location ?editorapp.FileLocation
mut:
	last_error string
}

struct FilePicker implements Owned {
mut:
	files           editorapp.ProjectFiles
	row_labels      map[string]string
	folder_label    string
	default_root    string
	folder_history  []string
	folder_index    int
	search          editorapp.FileSearch
	matches         []editorapp.FileMatch
	marked          []FileMark
	matched         int
	selected        int
	moved           bool
	restore_path    string
	restore_create  bool
	direct_query    bool
	direct_target   editorapp.OpenTarget
	reviewing_marks bool
	review_selected int
	// The active file when the picker opened, and Zed's Create File row's
	// path and label when the query names no file.
	open_path       string
	create_path     string
	create_label    string
}

fn (editor &Editor) local_search_root() string {
	return if editor.project.tree.root.len > 0 {
		editor.project.tree.root.clone()
	} else if editor.tabs[editor.active_tab].document.path.len > 0 {
		os.dir(editor.tabs[editor.active_tab].document.path)
	} else {
		''.to_owned()
	}
}

fn (mut editor Editor) begin_file_picker() {
	root := editor.local_search_root()
	if root.len == 0 || !os.is_dir(root) {
		editor.begin_prompt(.open, ''.to_owned())
		return
	}
	editor.begin_file_picker_at(root, ''.to_owned()) or { editor.report(err.msg()) }
}

fn (mut editor Editor) begin_folder_file_picker() {
	folder := editor.selected_project_folder() or {
		editor.report('Select a file or folder in the project sidebar first.')
		return
	}
	label := editor.project.tree.relative_path(&folder) or { editor.project.tree.title.clone() }
	editor.begin_file_picker_at(folder, label) or { editor.report(err.msg()) }
}

fn (editor &Editor) file_picker_files(root string) !(editorapp.ProjectFiles, map[string]string) {
	mut files := editorapp.project_files(root)!
	files.seed_recent_paths(&editor.recent_files)
	// Include tabs outside this folder for explicit paths and marks from other folders.
	mut labels := map[string]string{}
	for index in 0 .. editor.tabs.len {
		document := &editor.tabs[index].document
		if document.path.len == 0 { continue }
		if info := os.stat(document.path) {
			if info.get_filetype() != .directory && editorapp.is_canonical_path(&document.path) { continue }
			labels[document.path.clone()] = 'Tab only'
		} else {
			labels[document.path.clone()] = if document.has_saved_file() { 'Missing' } else { 'New' }
		}
		files.seed_buffer_path(&document.path)
	}
	return files, labels
}

fn (mut editor Editor) refresh_file_picker() ! {
	// Read first so a failed refresh leaves the current results usable.
	files, labels := editor.file_picker_files(editor.file_picker.files.root.clone())!
	// Candidate IDs change between scans. A second refresh can arrive before
	// the first one reaches the old selection.
	restore, create := editor.file_picker.refresh_selection()
	editor.file_picker.files = files
	editor.file_picker.row_labels = labels
	for mut mark in editor.file_picker.marked { mark.last_error = '' }
	reviewing := editor.file_picker.reviewing_marks
	editor.reset_file_matches(restore, create)
	editor.file_picker.reviewing_marks = reviewing
	if reviewing { editor.refresh_mark_labels() }
	editor.needs_redraw = true
}

fn (picker &FilePicker) refresh_selection() (string, bool) {
	if picker.restore_path.len > 0 { return picker.restore_path.clone(), false }
	if picker.restore_create || picker.creating() { return picker.create_label.clone(), true }
	if picker.selected >= picker.matches.len { return ''.to_owned(), false }
	return picker.files.relative_path(picker.matches[picker.selected].id), false
}

fn (mut editor Editor) begin_file_picker_at(root string, folder_label string) ! {
	files, labels := editor.file_picker_files(root)!
	if editor.prompt != .file_picker {
		editor.file_picker = FilePicker{
			open_path: editor.tabs[editor.active_tab].document.path.clone()
			default_root: editor.local_search_root()
			folder_history: [files.root.clone()]
		}
	}
	editor.file_picker.files = files
	editor.file_picker.row_labels = labels
	editor.file_picker.folder_label = folder_label
	editor.begin_prompt(.file_picker, ''.to_owned())
	editor.reset_file_matches(''.to_owned(), false)
}

fn (editor &Editor) can_ascend_file_picker() bool {
	return editor.prompt_text.len == 0 && !editor.file_picker.reviewing_marks
		&& editor.file_picker.files.root != editor.file_picker.default_root
		&& editor.file_picker.files.root != os.path_separator
}

fn (mut editor Editor) switch_file_picker_folder(folder string) ! {
	changed := folder != editor.file_picker.files.root
	editor.show_file_picker_folder(folder)!
	if !changed { return }
	// Only discard the forward branch once the new folder has opened.
	next := editor.file_picker.folder_index + 1
	if next < editor.file_picker.folder_history.len {
		editor.file_picker.folder_history.delete_many(next, editor.file_picker.folder_history.len - next)
	}
	editor.file_picker.folder_history << editor.file_picker.files.root.clone()
	editor.file_picker.folder_index = next
}

fn (mut editor Editor) navigate_file_picker_folder(delta int) ! {
	// Keep unavailable folders in history so a later visit can retry them.
	mut first_error := ''
	for next := editor.file_picker.folder_index + delta; next >= 0 && next < editor.file_picker.folder_history.len; next += delta {
		if editor.file_picker.folder_history[next] == editor.file_picker.files.root { continue }
		editor.show_file_picker_folder(editor.file_picker.folder_history[next].clone()) or {
			if first_error.len == 0 { first_error = err.msg() }
			continue
		}
		editor.file_picker.folder_index = next
		return
	}
	if first_error.len > 0 { return error(first_error) }
}

fn (mut editor Editor) show_file_picker_folder(folder string) ! {
	label := if folder == editor.file_picker.default_root {
		''.to_owned()
	} else {
		editor.project.tree.relative_path(&folder) or { folder.clone() }
	}
	editor.begin_file_picker_at(folder, label)!
}

fn (mut editor Editor) reset_file_matches(restore_path string, restore_create bool) {
	editor.file_picker.reviewing_marks = false
	editor.file_picker.matches = []editorapp.FileMatch{}
	editor.file_picker.matched = 0
	editor.file_picker.selected = 0
	editor.file_picker.restore_path = ''
	editor.file_picker.restore_create = false
	editor.file_picker.moved = false
	query := editor.prompt_text.trim_space()
	defer { unsafe { query.free() } }
	editor.status = ''
	if target := editor.direct_file_target(&query) {
		editor.file_picker.direct_query = true
		editor.file_picker.direct_target = target
		return
	}
	editor.file_picker.direct_query = false
	editor.file_picker.direct_target = editorapp.OpenTarget{}
	editor.file_picker.search = editorapp.file_search(&query)
	editor.file_picker.set_create_row(&query)
	// Only restore Create File if the user had that row selected. If the
	// file now exists, look for its exact path among the regular matches.
	if restore_create && editor.file_picker.create_label == restore_path {
		editor.file_picker.restore_create = editor.file_picker.scanning()
	} else {
		editor.file_picker.restore_path = restore_path
	}
	editor.advance_file_picker()
}

// set_create_row offers Zed's Create File row for a query, without its
// line and column, that names no file or folder in the project and doesn't
// end with a separator.
fn (mut picker FilePicker) set_create_row(query &string) {
	picker.create_path = ''
	picker.create_label = ''
	$if macos {
		if query.len == 0 || query.ends_with('/') || os.is_abs_path(*query) { return }
		path_query := editorapp.file_query_path(query)
		defer { drop_owned(path_query) }
		relative := path_query.trim_string_left('./')
		if relative.len == 0 || relative.ends_with('/') || relative.split('/').any(it == '..') { return }
		path := os.join_path(picker.files.root, relative)
		if picker.files.is_buffer_only(&relative) || os.exists(path) { return }
		picker.create_path = path
		picker.create_label = relative
	}
}

// create_row is whether the results end with the Create File row: Zed adds
// it to a finished search, so it waits for the scan, and it has no
// checkbox, so marked files leave it out.
fn (picker &FilePicker) create_row() bool {
	return !picker.reviewing_marks && !picker.direct_query && picker.create_path.len > 0 && picker.marked.len == 0
		&& !picker.files.scanning() && picker.matched == picker.files.len()
}

// creating is whether the selection is the Create File row.
fn (picker &FilePicker) creating() bool {
	return picker.create_row() && picker.selected == picker.matches.len
}

// default_selection is the row a query selects: as Zed's
// skip_focus_for_active_in_search does, the second row when the first is
// the open file from history and the query names no position.
fn (picker &FilePicker) default_selection() int {
	$if macos {
		if !picker.search.has_query() || picker.matches.len == 0 || picker.result_count() < 2
			|| picker.search.location != none
			|| picker.open_path.len == 0 || !picker.files.is_recent(picker.matches[0].id) {
			return 0
		}
		relative := picker.files.path_relative_to_root(&picker.open_path) or { return 0 }
		defer { drop_owned(relative) }
		return if picker.files.has_path(picker.matches[0].id, &relative) { 1 } else { 0 }
	} $else {
		return 0
	}
}

fn (editor &Editor) picker_path_target(reference &string) ?editorapp.OpenTarget {
	if target := editorapp.resolve_existing_target(reference) { return target }
	if editorapp.is_file_url_reference(reference) {
		link := editorapp.local_file_url_document(reference) or { return none }
		if editor.tab_for_path(&link.path) != none { return link }
		drop_owned(link)
		return none
	}
	if reference.ends_with('/') { return none }
	// A named tab can exist before its first save. Try the literal name first.
	literal := editorapp.document_path(reference) or { return none }
	if editor.tab_for_path(&literal) != none { return editorapp.OpenTarget{ path: literal } }
	drop_owned(literal)
	target := editorapp.located_document(reference) or { return none }
	if editor.tab_for_path(&target.path) != none { return target }
	drop_owned(target)
	return none
}

fn (editor &Editor) direct_file_target(query &string) ?editorapp.OpenTarget {
	picker := &editor.file_picker
	if reference := picker.direct_file_reference(query) {
		defer { unsafe { reference.free() } }
		return editor.picker_path_target(&reference) or { editorapp.OpenTarget{} }
	}
	// Only an exact directory takes precedence over a fuzzy path such as "sr/".
	if query.ends_with('/') {
		path := '${picker.files.root}${os.path_separator}${*query}'
		defer { drop_owned(path) }
		target := editorapp.resolve_existing_target(&path) or { return none }
		if target.directory { return target }
		drop_owned(target)
		return none
	}
	unquoted := editorapp.unquote_file_reference(query) or { return none }
	defer { unsafe { unquoted.free() } }
	// As with an unquoted query, the existing spelling takes precedence.
	literal := '${picker.files.root}${os.path_separator}${*query}'
	defer { unsafe { literal.free() } }
	if target := editor.picker_path_target(&literal) { return target }
	reference := picker.direct_file_reference(&unquoted) or {
		'${picker.files.root}${os.path_separator}${unquoted}'
	}
	defer { unsafe { reference.free() } }
	return editor.picker_path_target(&reference) or { editorapp.OpenTarget{} }
}

fn (picker &FilePicker) direct_file_reference(query &string) ?string {
	if os.is_abs_path(*query) || editorapp.is_file_url_reference(query) { return query.clone() }
	if *query == '..' || query.starts_with('./') || query.starts_with('../') {
		return '${picker.files.root}${os.path_separator}${*query}'
	}
	if query.starts_with('~/') {
		home := os.home_dir()
		defer { unsafe { home.free() } }
		if !os.is_abs_path(home) { return ''.to_owned() }
		relative := (*query)[2..]
		defer { unsafe { relative.free() } }
		return '${home}${os.path_separator}${relative}'
	}
	return none
}

fn (picker &FilePicker) scanning() bool {
	return !picker.direct_query && (picker.files.scanning() || picker.matched < picker.files.len())
}

fn (mut editor Editor) advance_file_picker() {
	if !editor.file_picker.scanning() { return }
	editor.file_picker.files.scan(picker_batch)
	first := editor.file_picker.matched
	end := imin(first + picker_batch, editor.file_picker.files.len())
	if end > first {
		editor.file_picker.search.match_batch(&editor.file_picker.files, first, end)
		// Zed lists only the recently opened files until a query narrows the
		// project's files.
		recent_only := $if macos { editor.prompt_text.trim_space().len == 0 } $else { false }
		editor.file_picker.add_matches(recent_only)
		editor.file_picker.matched = end
	}
	// The finished scan can add the Create File row after the open file.
	if !editor.file_picker.scanning() && !editor.file_picker.moved {
		editor.file_picker.selected = if editor.file_picker.restore_create {
			editor.file_picker.matches.len
		} else {
			editor.file_picker.default_selection()
		}
		editor.file_picker.restore_create = false
	}
	editor.needs_redraw = true
}

fn (mut picker FilePicker) add_matches(recent_only bool) {
	if picker.search.matches.len == 0 { return }
	selected_id := if picker.moved && picker.selected < picker.matches.len {
		picker.matches[picker.selected].id
	} else {
		-1
	}
	for found in picker.search.matches {
		if recent_only && !picker.files.is_recent(found.id) { continue }
		picker.matches << found
	}
	picker.matches.sort_with_compare(fn (a &editorapp.FileMatch, b &editorapp.FileMatch) int {
		if a.literal != b.literal { return if a.literal { -1 } else { 1 } }
		if a.score != b.score { return if a.score > b.score { -1 } else { 1 } }
		return a.id - b.id
	})
	if picker.matches.len > picker_limit {
		picker.matches.delete_many(picker_limit, picker.matches.len - picker_limit)
	}
	picker.selected = picker.default_selection()
	if picker.restore_path.len > 0 {
		for index, found in picker.matches {
			if found.id >= picker.matched && picker.files.has_path(found.id, &picker.restore_path) {
				picker.selected = index
				picker.moved = true
				picker.restore_path = ''
				return
			}
		}
	}
	if selected_id >= 0 {
		for index, found in picker.matches {
			if found.id == selected_id {
				picker.selected = index
				return
			}
		}
		// A later batch displaced the chosen file from the top results.
		// Keep its path for F5 instead of activating the new first row.
		picker.restore_path = picker.files.relative_path(selected_id)
		picker.moved = false
	}
}

fn (mut editor Editor) reorder_file_mark(target int) {
	source := editor.file_picker.review_selected
	if target == source || target < 0 || target >= editor.file_picker.marked.len { return }
	moved := FileMark{
		path: editor.file_picker.marked[source].path.clone()
		location: editor.file_picker.marked[source].location
		last_error: editor.file_picker.marked[source].last_error.clone()
	}
	editor.file_picker.marked.delete(source)
	editor.file_picker.marked.insert(target, moved)
	editor.select_file_match(target)
}

fn (mut editor Editor) move_file_match(rows int) {
	count := editor.file_picker.result_count()
	if count == 0 { return }
	selected := editor.file_picker.visible_selection()
	target := imax(0, imin(count - 1, selected + rows))
	if target != selected { editor.select_file_match(target) }
}

fn (picker &FilePicker) visible_selection() int {
	if picker.reviewing_marks { return picker.review_selected }
	// Keep a missing selection pending for another F5. Never substitute a
	// different file or the Create File row when the scan finishes.
	if picker.restore_create || picker.restore_path.len > 0 { return -1 }
	return picker.selected
}

fn (mut editor Editor) select_file_match(index int) {
	if editor.file_picker.reviewing_marks {
		editor.file_picker.review_selected = index
		editor.show_mark_error()
	} else {
		editor.file_picker.restore_path = ''
		editor.file_picker.restore_create = false
		editor.file_picker.selected = index
		editor.file_picker.moved = true
	}
	editor.needs_redraw = true
}

// Marks can outlive their files and the folder where they were selected.
// Check their original paths on review and refresh, never during drawing.
fn (mut editor Editor) refresh_mark_labels() {
	for index in 0 .. editor.file_picker.marked.len {
		path := &editor.file_picker.marked[index].path
		if info := os.stat(*path) {
			folder := info.get_filetype() == .directory
			if folder || !editorapp.is_canonical_path(path) {
				editor.file_picker.row_labels[path.clone()] = if editor.tab_for_exact_path(path) != none {
					'Tab only'
				} else if folder {
					'Folder'
				} else {
					'Redirected'
				}
			} else {
				editor.file_picker.row_labels.delete(*path)
			}
			continue
		}
		new_tab := if tab := editor.tab_for_path(path) {
			!editor.tabs[tab].document.has_saved_file()
		} else {
			false
		}
		editor.file_picker.row_labels[path.clone()] = if new_tab { 'New' } else { 'Missing' }
	}
}

fn (mut editor Editor) show_mark_error() {
	picker := &editor.file_picker
	editor.status = if picker.reviewing_marks {
		picker.marked[picker.review_selected].last_error.clone()
	} else {
		''.to_owned()
	}
}

fn (mut editor Editor) toggle_file_mark_review() {
	if editor.file_picker.marked.len == 0 { return }
	editor.file_picker.reviewing_marks = !editor.file_picker.reviewing_marks
	if editor.file_picker.reviewing_marks { editor.refresh_mark_labels() }
	editor.show_mark_error()
	editor.needs_redraw = true
}

fn (picker &FilePicker) marked_index(path &string) ?int {
	for index in 0 .. picker.marked.len {
		if picker.marked[index].path == *path { return index }
	}
	return none
}

fn (mut editor Editor) unmark_picker_file(index int) {
	// Direct queries cache their resolved target. Once its mark is gone,
	// resolve the original spelling again in case a link has changed.
	refresh := editor.file_picker.direct_query
		&& editor.file_picker.direct_target.path == editor.file_picker.marked[index].path
	editor.file_picker.remove_mark(index)
	if refresh {
		query := editor.prompt_text.trim_space()
		defer { unsafe { query.free() } }
		editor.file_picker.direct_target = editor.direct_file_target(&query) or { editorapp.OpenTarget{} }
	}
}

fn (mut editor Editor) clear_file_marks() {
	for editor.file_picker.marked.len > 0 {
		editor.unmark_picker_file(editor.file_picker.marked.len - 1)
	}
	editor.show_mark_error()
	editor.needs_redraw = true
}

fn (mut editor Editor) toggle_file_mark() {
	if editor.file_picker.result_count() == 0 { return }
	if editor.file_picker.reviewing_marks {
		editor.unmark_picker_file(editor.file_picker.review_selected)
		editor.show_mark_error()
		editor.needs_redraw = true
		return
	}
	// Zed's Create File row has no checkbox.
	if editor.file_picker.creating() { return }
	target := editor.selected_picker_file() or { return }
	if target.directory {
		drop_owned(target)
		editor.report('Press Shift+Enter to search this folder.')
		return
	}
	if index := editor.file_picker.marked_index(&target.path) {
		editor.unmark_picker_file(index)
		editor.show_mark_error()
		drop_owned(target)
	} else {
		editor.file_picker.marked << FileMark{ path: target.path, location: target.location }
	}
	editor.move_file_match(1)
	editor.needs_redraw = true
}

// Keep the review selection on the same file even while searching. If that
// mark goes away, select its successor or the last remaining mark.
fn (mut picker FilePicker) remove_mark(index int) {
	// Drop warnings for removed marks and files restored since the last scan.
	path := &picker.marked[index].path
	if *path in picker.row_labels && (picker.row_labels[*path] == 'Redirected'
		|| (os.is_file(*path) && editorapp.is_canonical_path(path))) {
		picker.row_labels.delete(*path)
	}
	picker.marked.delete(index)
	if picker.review_selected > index { picker.review_selected-- }
	picker.review_selected = imax(0, imin(picker.review_selected, picker.marked.len - 1))
	if picker.marked.len == 0 { picker.reviewing_marks = false }
}

fn (picker &FilePicker) result_count() int {
	if picker.reviewing_marks { return picker.marked.len }
	if !picker.direct_query { return picker.matches.len + if picker.create_row() { 1 } else { 0 } }
	return if picker.direct_target.path.len > 0 { 1 } else { 0 }
}

fn (editor &Editor) selected_picker_file() ?editorapp.OpenTarget {
	picker := &editor.file_picker
	if picker.visible_selection() < 0 || picker.result_count() == 0 { return none }
	if picker.reviewing_marks {
		mark := &picker.marked[picker.review_selected]
		return editorapp.OpenTarget{ path: mark.path.clone(), location: mark.location }
	}
	if picker.direct_query {
		return editorapp.OpenTarget{
			path: picker.direct_target.path.clone()
			location: picker.direct_target.location
			directory: picker.direct_target.directory
		}
	}
	if picker.creating() {
		return editorapp.OpenTarget{
			path: picker.create_path.clone()
			location: picker.search.location
		}
	}
	result := &picker.matches[picker.selected]
	relative := picker.files.relative_path(result.id)
	defer { unsafe { relative.free() } }
	location := if result.literal { none } else { picker.search.location }
	return editorapp.OpenTarget{ path: editor.resolve_picker_path(&relative), location: location }
}

fn (editor &Editor) resolve_picker_path(relative &string) string {
	path := os.join_path(editor.file_picker.files.root, *relative)
	// Preserve an existing mark or open tab if a link replaces the file
	// after the scan. Unmarking lets the row resolve the new link again.
	if editor.file_picker.marked_index(&path) != none || editor.tab_for_exact_path(&path) != none {
		return path
	}
	resolved := os.real_path(path)
	drop_owned(path)
	return resolved
}

fn (mut editor Editor) paste_file_marks(text &string) ! {
	// Resolve the entire list before changing the current batch or selection.
	mut added := []FileMark{}
	mut seen := map[string]bool{}
	for mark in editor.file_picker.marked { seen[mark.path.clone()] = true }
	for index, line in text.split_into_lines() {
		query := line.trim_space()
		defer { unsafe { query.free() } }
		if query.len == 0 { continue }
		target := editor.direct_file_target(&query) or {
			path := '${editor.file_picker.files.root}${os.path_separator}${query}'
			defer { drop_owned(path) }
			editor.picker_path_target(&path) or { editorapp.OpenTarget{} }
		}
		if target.directory || target.path.len == 0 {
			return error('Expected a file on line ${index + 1}: ${query}')
		}
		if target.path in seen { continue }
		seen[target.path.clone()] = true
		added << FileMark{ path: target.path, location: target.location }
	}
	if added.len == 0 { return error('No new files to mark.') }
	editor.file_picker.review_selected = editor.file_picker.marked.len
	editor.file_picker.marked << added
	editor.file_picker.reviewing_marks = true
	editor.refresh_mark_labels()
	editor.show_mark_error()
	editor.needs_redraw = true
}

enum MarkCopyFormat {
	absolute
	relative
	locations
	links
}

fn (mut editor Editor) copy_marked_file_paths(format MarkCopyFormat) ! {
	// Copy saved paths in opening order, even if a file has since moved.
	count := editor.file_picker.marked.len
	mut paths := []string{cap: count}
	for index, mark in editor.file_picker.marked {
		match format {
			.links { paths << editorapp.local_file_url(&mark.path, mark.location)! }
			.locations { paths << editor.marked_file_label(index) }
			.absolute { paths << mark.path.clone() }
			.relative {
				path := editor.file_picker.files.path_relative_to_root(&mark.path) or {
					return error('Marked path is outside the Find File search folder. ${mark.path}')
				}
				paths << path
			}
		}
	}
	text := paths.join('\n')
	defer { drop_owned(text) }
	editor.window.set_clipboard(&text)!
	if format == .links {
		editor.report(if count == 1 { 'Copied file link.' } else { 'Copied ${count} file links.' })
	} else if format == .locations {
		editor.report(if count == 1 { 'Copied location.' } else { 'Copied ${count} locations.' })
	} else {
		editor.report(if count == 1 { 'Copied path.' } else { 'Copied ${count} paths.' })
	}
}

fn (mut editor Editor) copy_file_match_path(relative bool) ! {
	target := editor.selected_picker_file() or { return error('Select a result to copy its path.') }
	defer { drop_owned(target) }
	if relative {
		path := if target.directory && target.path == editor.file_picker.files.root {
			'.'.to_owned()
		} else {
			editor.file_picker.files.path_relative_to_root(&target.path) or {
				return error('This path is outside the Find File search folder.')
			}
		}
		defer { drop_owned(path) }
		editor.copy_path_text(&path, true)!
	} else {
		editor.copy_path_text(&target.path, false)!
	}
}

fn (mut editor Editor) open_picker_target(path string, location ?editorapp.FileLocation, mode FilePickerOpenMode, marked bool) ! {
	// Marks already store resolved paths. A new link at that path or in a
	// parent folder must not silently redirect the saved location.
	if marked && editor.tab_for_exact_path(&path) == none && os.is_file(path)
		&& !editorapp.is_canonical_path(&path) {
		return error('Marked path now points elsewhere. Select the new target to open it. ${path}')
	}
	if mode == .preview {
		editor.open_file_preview(path, location)!
		editor.focus_document()
	} else {
		editor.open_file(path, false, location)!
	}
}

fn (mut editor Editor) open_marked_files() ! {
	mut index := 0
	for index < editor.file_picker.marked.len {
		path := editor.file_picker.marked[index].path.clone()
		location := editor.file_picker.marked[index].location
		editor.open_picker_target(path, location, .marked, true) or {
			editor.file_picker.marked[index].last_error = err.msg()
			index++
			continue
		}
		editor.unmark_picker_file(index)
	}
	// Successful entries have been removed. Show the remaining marks even
	// when the current search no longer matches any of them.
	failed := editor.file_picker.marked.len
	if failed == 0 { return }
	editor.file_picker.reviewing_marks = true
	editor.refresh_mark_labels()
	message := &editor.file_picker.marked[editor.file_picker.review_selected].last_error
	if failed == 1 { return error('1 file failed to open. ${*message}') }
	return error('${failed} files failed to open. ${*message}')
}

fn (mut editor Editor) open_file_match(mode FilePickerOpenMode) ! {
	reviewing := editor.file_picker.reviewing_marks
	if mode == .marked {
		editor.open_marked_files()!
	} else {
		creating := editor.file_picker.creating()
		target := editor.selected_picker_file() or { return }
		if target.directory {
			if mode == .preview {
				drop_owned(target)
				return error('Press Shift+Enter to search this folder.')
			}
			return editor.switch_file_picker_folder(target.path)
		}
		location := target.location
		mark := editor.file_picker.marked_index(&target.path)
		if creating {
			editor.open_file(target.path, true, location)!
		} else {
			editor.open_picker_target(target.path, location, mode, mark != none) or {
				if index := mark {
					editor.file_picker.marked[index].last_error = err.msg().clone()
					editor.refresh_mark_labels()
				}
				return err
			}
		}
		if mode == .open_and_continue {
			if index := mark { editor.unmark_picker_file(index) }
		}
	}
	if mode == .open_and_continue {
		if !reviewing { editor.move_file_match(1) }
	} else {
		editor.dismiss_prompt()
	}
	editor.show_mark_error()
	editor.needs_redraw = true
}

struct PickerLayout implements Copy {
	left      f64
	top       f64
	width     f64
	height    f64
	rows      int
	first     int
	row_height int
}

fn (editor &Editor) picker_layout(selected int, row_height int) PickerLayout {
	width := fmin(680, fmax(64, editor.width - 32))
	footer := if editor.prompt == .project_search { 62 } else { 30 }
	rows := imin(9, imax(1, (editor.height - 136 - footer) / row_height))
	height := picker_rows_top + rows * row_height + footer
	return PickerLayout{
		left: (editor.width - width) / 2
		top: fmax(8, fmin(editor.height * 0.16, editor.height - height - 30))
		width: width
		height: height
		rows: rows
		first: imax(0, selected - rows + 1)
		row_height: row_height
	}
}

fn (layout PickerLayout) row_at(x f64, y f64) ?int {
	local_y := y - layout.top - picker_rows_top
	if x < layout.left || x >= layout.left + layout.width || local_y < 0 { return none }
	row := int(local_y) / layout.row_height
	if row >= layout.rows { return none }
	return layout.first + row
}

fn (mut editor Editor) click_file_picker(x f64, y f64) {
	$if macos {
		editor.click_zed_file_picker(x, y)
		return
	}
	layout := editor.picker_layout(editor.file_picker.visible_selection(), picker_row_height)
	index := layout.row_at(x, y) or { return }
	if index < editor.file_picker.result_count() {
		editor.select_file_match(index)
		if !editor.file_picker.reviewing_marks {
			editor.open_file_match(.regular) or { editor.report(err.msg()) }
		}
	}
}

fn (mut editor Editor) draw_picker_header(layout PickerLayout, title &string) ! {
	left := layout.left
	top := layout.top
	width := layout.width
	editor.window.fill_rect(editorplatform.Rect{ x: left - 1, y: top - 1, width: width + 2, height: layout.height + 2 }, editor.theme.accent)!
	editor.window.fill_rect(editorplatform.Rect{ x: left, y: top, width: width, height: layout.height }, editor.theme.panel)!
	editor.window.push_clip(editorplatform.Rect{ x: left + 20, y: top + 12, width: width - 40, height: 26 })!
	editor.window.draw_ui_text(title, left + 20, top + 16, 17, editor.theme.foreground)!
	editor.window.pop_clip()!
	editor.draw_prompt_field(left, top, width)!
	editor.window.push_clip(editorplatform.Rect{ x: left + 12, y: top + picker_rows_top, width: width - 24, height: layout.rows * layout.row_height })!
}

fn (editor &Editor) picker_row_marked(path &string) bool {
	picker := &editor.file_picker
	if picker.reviewing_marks { return true }
	if picker.direct_query { return !picker.direct_target.directory && picker.marked_index(path) != none }
	resolved := editor.resolve_picker_path(path)
	defer { unsafe { resolved.free() } }
	return picker.marked_index(&resolved) != none
}

fn (mut editor Editor) draw_file_row_label(index int, path &string, x f64, y f64, height f64) !f64 {
	picker := &editor.file_picker
	if picker.row_labels.len == 0 && !picker.reviewing_marks { return x }
	// Marked row text can include a location. Look up the original path instead.
	key := if picker.reviewing_marks {
		picker.marked[index].path.clone()
	} else if picker.direct_query {
		if picker.direct_target.directory { return x }
		picker.direct_target.path.clone()
	} else {
		if !picker.files.is_buffer_only(path) && picker.marked.len == 0 { return x }
		os.join_path(picker.files.root, *path)
	}
	defer { drop_owned(key) }
	label := picker.row_labels[key] or {
		if !picker.reviewing_marks || picker.marked[index].last_error.len == 0 { return x }
		'Failed'
	}
	metrics := editor.window.measure_ui_text(&label, 12)!
	editor.window.draw_ui_text(&label, x, y + (height - metrics.height) / 2, 12, editor.theme.accent)!
	return x + metrics.width + 6
}

fn (editor &Editor) marked_file_label(index int) string {
	mark := &editor.file_picker.marked[index]
	path := editor.file_picker.files.path_relative_to_root(&mark.path) or { mark.path.clone() }
	if location := mark.location {
		defer { unsafe { path.free() } }
		if last := location.end_line { return '${path}:${location.line}-${last}' }
		return '${path}:${location.line}:${location.column}'
	}
	return path
}

fn (mut editor Editor) draw_file_picker() ! {
	$if macos {
		editor.draw_zed_file_picker()!
		return
	}
	selected := editor.file_picker.visible_selection()
	layout := editor.picker_layout(selected, picker_row_height)
	left := layout.left
	top := layout.top
	width := layout.width
	reviewing := editor.file_picker.reviewing_marks
	heading := if reviewing { 'Find File · Marked Files' } else { 'Find File' }
	title := if editor.file_picker.folder_label.len > 0 {
		'${heading} · ${editor.file_picker.folder_label}'
	} else {
		heading
	}
	defer { unsafe { title.free() } }
	editor.draw_picker_header(layout, &title)!
	count := editor.file_picker.result_count()
	marked_count := editor.file_picker.marked.len
	end := imin(count, layout.first + layout.rows)
	for index in layout.first .. end {
		y := top + picker_rows_top + (index - layout.first) * picker_row_height
		if index == selected {
			editor.window.fill_rect(editorplatform.Rect{ x: left + 12, y: y, width: width - 24, height: picker_row_height }, editor.theme.selection)!
		}
		path := if reviewing {
			editor.marked_file_label(index)
		} else if editor.file_picker.direct_query {
			editor.file_picker.direct_target.path.clone()
		} else {
			editor.file_picker.files.relative_path(editor.file_picker.matches[index].id)
		}
		defer { unsafe { path.free() } }
		if marked_count > 0 && editor.picker_row_marked(&path) {
			mark := '✓'
			editor.window.draw_ui_text(&mark, left + 15, y + 3, 13, editor.theme.accent)!
		}
		start := left + if marked_count > 0 { 32 } else { 20 }
		x := editor.draw_file_row_label(index, &path, start, y, picker_row_height)!
		editor.window.draw_ui_text(&path, x, y + 3, 13, editor.theme.foreground)!
	}
	editor.window.pop_clip()!
	scanning := editor.file_picker.scanning()
	hint := if reviewing {
		'${marked_count} marked   Alt+Up/Down  Move   Tab  Unmark   Shift+Esc  Clear All   Enter  Open'
	} else if selected < 0 && !scanning {
		if count == 0 { 'No matching files   F5  Retry' } else { 'Selection unavailable   Down  Select first result   F5  Retry' }
	} else if selected < 0 {
		'Restoring selection…   Down  Select first result'
	} else if editor.file_picker.direct_target.directory && marked_count > 0 {
		'${marked_count} marked   Enter  Open Marked   Shift+Enter  Search Folder   Shift+Tab  Review'
	} else if editor.file_picker.direct_target.directory {
		'Enter  Search Folder   Esc  Close'
	} else if editor.can_ascend_file_picker() && marked_count > 0 {
		'${marked_count} marked   Enter  Open Marked   Backspace  Parent Folder   Shift+Tab  Review'
	} else if editor.can_ascend_file_picker() {
		'Backspace  Parent Folder   Tab  Mark   Enter  Open   Esc  Close'
	} else if marked_count > 0 {
		'${marked_count} marked   Enter  Open Marked   Shift+Tab  Review'
	} else if scanning {
		'Searching…'
	} else if count == 0 {
		'No matching files'
	} else {
		full_hint := $if macos {
			'Tab  Mark     Enter  Open     Shift+Enter  Open and Continue     Option+Enter  Preview     Esc  Close'
		} $else {
			'Tab  Mark     Enter  Open     Shift+Enter  Open and Continue     Esc  Close'
		}
		if editor.window.measure_ui_text(&full_hint, 12)!.width <= width - 40 {
			full_hint
		} else {
			'Tab  Mark     Shift+Enter  Open & Stay'
		}
	}
	defer { unsafe { hint.free() } }
	editor.window.draw_ui_text(&hint, left + 20, top + layout.height - 23, 12, editor.theme.muted)!
}
