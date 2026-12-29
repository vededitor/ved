// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import os
import time

const project_match_changed_message = 'This match changed. Press F5 to refresh the results.'
const project_match_refresh_message = 'This match changed. Refreshing results.'
const project_search_limit = 100
// Probe one extra match to distinguish a complete page from truncated results.
const project_search_probe_limit = project_search_limit + 1
const project_search_row_height = 42

// Match order within a file stays stable when later batches reorder files.
struct SearchExpansion implements Owned {
	ordinal int
mut:
	path string
	above int
	below int
}

struct ProjectMatchOrder {
	count int
	index int
}

fn project_match_order(copies []int, selected int) ProjectMatchOrder {
	return ProjectMatchOrder{ count: copies.len, index: copies.index(selected) }
}

fn (order &ProjectMatchOrder) restored_index(copies &[]int) int {
	if order.index < 0 || order.count != copies.len || copies.len == 0 { return -1 }
	return (*copies)[order.index]
}

struct ProjectTextSearch implements Owned {
mut:
	files        editorapp.ProjectFiles
	folder_label string
	// The query searched for; the prompt edits it.
	query        string
	matches      []editorapp.ProjectTextMatch
	// The file containing the first match beyond the visible limit.
	overflow_path string
	seen         map[string]bool
	edited_links map[string]bool
	next_tab     int
	pending_paths []string
	edited_tabs []u64
	stale_paths []string
	// Save All checks every pending path during refresh. The value records
	// whether saving from the search tab also included that path.
	pending_save_paths map[string]bool
	next_file    int
	selected     int
	// F5 can change the order of files and the number of matches.
	refresh_path string
	refresh_start int
	refresh_ordinal int
	refresh_excerpt string
	refresh_excerpt_unique bool
	refresh_folded string
	refresh_folded_allow_spacing bool
	refresh_copy_count int
	refresh_copy_index int
	refresh_variant_count int
	refresh_variant_index int
	refresh_case_context editorapp.ProjectMatchCase
	refresh_case_order ProjectMatchOrder
	refresh_case_spacing_order ProjectMatchOrder
	refresh_spacing editorapp.ProjectMatchSpacing
	refresh_indent_hash u64
	refresh_line_hash u64
	refresh_trimmed_hash u64
	refresh_partial bool
	refresh_column u32
	refresh_indent ?editorapp.ProjectMatchIndent
	// macOS's search tab: its scroll offset in points, whether the results
	// have the keyboard, and the files it shows that no tab has open.
	scroll          f64
	results_focused bool
	// A shortcut from the search tab runs as an editor command.
	forwarding      bool
	// Zed's filters: the row's include and exclude globs, whether it shows,
	// whether the search keeps to open files, and which field the prompt
	// edits (0 the query, 1 include, 2 exclude, 3 the replacement).
	filters         bool
	include         string
	exclude         string
	open_only       bool
	field           int
	// The query of the results, which an invalid regex query leaves as is.
	searched        string
	// Zed's replace row and its text.
	replace         bool
	replacement     string
	// Where Up and Down are in the project's histories of the query and
	// the filters, and whether the search was confirmed into them.
	query_cursor    QueryHistoryCursor
	include_cursor  QueryHistoryCursor
	exclude_cursor  QueryHistoryCursor
	confirmed       bool
	// The files whose excerpts are folded under their headers.
	folded          []string
	expansions      []SearchExpansion
	fold_pending    bool
	// The file the project panel last revealed for the selected match.
	revealed        string
	// Whether the user chose the selected match; until then the first match
	// in path order is selected as results arrive.
	chosen          bool
	buffers         []SearchViewBuffer
}

struct SearchViewBuffer implements Owned {
mut:
	// A buffer can outlive the search root that first displayed it.
	absolute_path     string
	document          editorapp.Document
	highlights        editorapp.SyntaxHighlights
	saved_search      SavedSearchOrigin
}

// Remove hidden excerpts and their view state without dropping edits or
// undo history held by the search buffers.
fn (mut search ProjectTextSearch) remove_search_results(stale &map[string]bool) {
	if stale.len == 0 { return }
	for i := search.matches.len - 1; i >= 0; i-- {
		if search.matches[i].path !in stale { continue }
		search.matches.delete(i)
		if i < search.selected { search.selected-- }
	}
	if search.refresh_path in stale { search.refresh_path = '' }
	if search.revealed in stale { search.revealed = '' }
	search.selected = imax(0, imin(search.selected, search.matches.len - 1))
	for i := search.folded.len - 1; i >= 0; i-- {
		if search.folded[i] in stale { search.folded.delete(i) }
	}
	for i := search.expansions.len - 1; i >= 0; i-- {
		if search.expansions[i].path in stale { search.expansions.delete(i) }
	}
}

fn (mut search ProjectTextSearch) forget_scanned_path(relative &string, folder bool) {
	if !folder {
		search.seen.delete(relative.clone())
		return
	}
	prefix := *relative + '/'
	defer { drop_owned(prefix) }
	mut stale := []string{}
	for path, _ in search.seen {
		if path == *relative || path.starts_with(prefix) { stale << path.clone() }
	}
	for path in stale { search.seen.delete(path.clone()) }
}

// Revisit live documents before disk candidates, retaining existing excerpts.
fn (mut editor Editor) rescan_project_paths(root string) {
	editor.project_search.retry_overflow()
	// Rebuild hard-link exclusions from the edits that still exist.
	editor.project_search.edited_links = map[string]bool{}
	editor.project_search.next_tab = 0
	editor.queue_search_edits(false)
	if files := editorapp.project_files(root) {
		editor.project_search.files = files
		editor.project_search.next_file = 0
	}
}

fn (mut editor Editor) search_project_copy(destination &string, folder bool) {
	if editor.project_search.searched.len == 0 { return }
	if editor.invalidate_search_path(destination, folder) {
		editor.rescan_project_paths(editor.project_search.files.root.clone())
	}
}

fn (mut editor Editor) refresh_search_link_edit(path &string, dirty bool) {
	if editor.project_search.searched.len == 0 || path.len == 0 { return }
	key := project_hard_link_key(path) or { return }
	defer { drop_owned(key) }
	if !editorapp.is_canonical_path(path) { return }
	if dirty {
		// A rescan keeps existing rows. Drop disk aliases first, but leave
		// independent tab edits and search replacements under their own names.
		mut stale := map[string]bool{}
		defer { drop_owned(stale) }
		mut previous := ''
		for result in editor.project_search.matches {
			if result.path == previous { continue }
			previous = result.path.clone()
			target := os.join_path(editor.project_search.files.root, result.path)
			defer { drop_owned(target) }
			if editor.tab_for_exact_path(&target) != none || editor.unsaved_search_buffer(&target) != none { continue }
			alias := project_hard_link_key(&target) or { continue }
			defer { drop_owned(alias) }
			if alias == key {
				stale[result.path.clone()] = true
				editor.project_search.seen.delete(result.path.clone())
			}
		}
		editor.project_search.remove_search_results(&stale)
	}
	editor.refresh_search_link(path, none)
}

fn (search &ProjectTextSearch) only_open_files() bool {
	return search.filters && search.open_only
}

fn (mut editor Editor) recheck_closing_search_tab(index int) {
	tab := &editor.tabs[index]
	if tab.project_search || tab.document.path.len == 0 { return }
	// Queue changes before returning any saved undo history to Search.
	// The next batch runs after the tab has been removed or replaced.
	if editor.project_search.only_open_files() {
		// A closed file no longer qualifies, including its replacement rows.
		// The document keeps its saved undo history independently of those rows.
		path := &tab.document.path
		if editor.invalidate_search_path(path, false) && editor.project_search.truncated() {
			// Fill the released slots from the first omitted match.
			editor.project_search.retry_overflow()
			editor.project_search.next_tab = 0
		}
	} else if tab.document.is_dirty() {
		editor.refresh_discarded_search_tab(&tab.document.path)
	} else {
		editor.recheck_saved_search_tab(index)
	}
	editor.forget_pending_search_save(&tab.document.path)
}

// A tab closed before the next idle event can no longer supply its
// matches. Queue the saved file instead, even if the disk scan finished.
fn (mut editor Editor) recheck_saved_search_tab(index int) {
	tab := &editor.tabs[index]
	if tab.navigation_id in editor.project_search.edited_tabs && editor.search_matches_changed(index) {
		editor.invalidate_document_matches(&tab.document.path, &tab.document.path)
	} else if !editor.project_search_pending() || index < editor.project_search.next_tab {
		return
	}
	relative := editor.project_search_relative(&tab.document.path) or { return }
	defer { drop_owned(relative) }
	if relative !in editor.project_search.seen && tab.document.path !in editor.project_search.pending_paths {
		editor.project_search.pending_paths << tab.document.path.clone()
	}
}

// After the last batch, a retained draft can still hide a disk match.
// Revisit its path when undo, reload or discard restores the saved text.
fn (editor &Editor) retained_search_draft(path &string) bool {
	if editor.project_search.pending_save_paths.len == 0 { return false }
	relative := editor.project_search_relative(path) or { return false }
	defer { drop_owned(relative) }
	return relative in editor.project_search.pending_save_paths
}

fn (mut editor Editor) refresh_discarded_search_tab(path &string) {
	// A completed scan may have used the draft instead of the disk file,
	// even when the draft had no matches or supplied the overflow match.
	if relative := editor.project_search_relative(path) {
		defer { drop_owned(relative) }
		if editor.project_search_pending() || relative in editor.project_search.seen
			|| relative in editor.project_search.pending_save_paths {
			editor.refresh_search_link(path, none)
			return
		}
	}
	editor.refresh_discarded_search_link(path)
}

fn (mut editor Editor) refresh_discarded_search_link(path &string) {
	if editor.project_search.has_edited_link(path) { editor.refresh_search_link(path, none) }
}

fn (mut editor Editor) recheck_search_tab(index int) {
	// Open-file searches follow changes to their buffers after the last batch.
	// A project-wide scan may also have read the disk copy before the tab opened.
	// At the limit, even a tab with no visible rows can add or remove
	// the hidden match that controls whether Replace All is available.
	document := &editor.tabs[index].document
	if editor.project_search.only_open_files() || editor.project_search.matches.len == project_search_limit
		|| (editor.project_search_pending()
		&& (index < editor.project_search.next_tab || editor.project_search.has_pending_files()))
		|| (editor.retained_search_draft(&document.path) && !document.is_dirty()) {
		editor.refresh_search_link(&document.path, index)
	}
}

fn (mut editor Editor) recheck_search_history(index int) {
	if editor.project_search_pending() || editor.project_search.only_open_files() { return }
	if editor.search_matches_changed(index) {
		editor.refresh_search_link(&editor.tabs[index].document.path, index)
	}
}

fn (mut editor Editor) recheck_reloaded_search_tab(index int) {
	editor.recheck_search_tab(index)
	// A reload can add matches after the scan has finished. During a
	// search command, leave validation of individual ranges to the
	// command so an unrelated excerpt change does not block replacement.
	if !editor.project_search_pending() && editor.search_matches_changed(index,
		count_only: editor.prompt == .project_search) {
		editor.refresh_search_link(&editor.tabs[index].document.path, index)
	}
	editor.forget_pending_search_save(&editor.tabs[index].document.path)
}

@[params]
struct SearchMatchCheck {
	count_only bool
}

// An edit can add matches without invalidating any existing range.
// Probe one extra row and keep unchanged results immediately usable.
fn (editor &Editor) search_matches_changed(index int, check SearchMatchCheck) bool {
	search := &editor.project_search
	if search.searched.len == 0 { return false }
	return editor.document_matches_changed(&editor.tabs[index].document, check)
}

fn (editor &Editor) document_matches_changed(document &editorapp.Document, check SearchMatchCheck) bool {
	search := &editor.project_search
	relative := editor.project_search_relative(&document.path) or { return false }
	defer { drop_owned(relative) }
	if relative !in search.seen || !search.included(&relative) { return false }
	mut count := 0
	for result in search.matches {
		if result.path != relative { continue }
		// Replacement rows retain their own transaction history.
		if result.replacement != none { return false }
		count++
	}
	mut current := []editorapp.ProjectTextMatch{}
	defer { drop_owned(current) }
	// Replace All depends on the hidden match even when every visible
	// row is unchanged. Only the overflow file should have an extra row.
	document.search_project_buffer(&relative, &search.searched, count + 1, mut current, editor.project_search_options)
	expected := if relative == search.overflow_path { count + 1 } else { count }
	if current.len == expected {
		if check.count_only { return false }
		mut matched := 0
		for result in search.matches {
			if result.path != relative { continue }
			if current[matched] != result { break }
			matched++
		}
		if matched == count { return false }
	}
	return true
}

fn (mut editor Editor) refresh_search_link(path &string, changed_tab ?int) {
	// Open-file searches follow the current revision. The tab's transaction
	// history keeps undo and redo connected even after replacement rows expire.
	refresh_buffer := changed_tab != none && editor.project_search.only_open_files()
	if relative := editor.project_search_relative(path) {
		defer { drop_owned(relative) }
		if changed_tab != none && relative !in editor.project_search.seen { return }
		mut matched := false
		for result in editor.project_search.matches {
			if result.path != relative { continue }
			matched = true
			if result.replacement != none && !refresh_buffer {
				if changed_tab == none { editor.rescan_project_paths(editor.project_search.files.root.clone()) }
				return
			}
		}
		if matched {
			editor.project_search.pending_save_paths[relative.clone()] = true
		}
		if changed_tab != none && !editor.project_search.truncated() {
			// Aliases are already hidden. Revisit the changed buffer on the
			// next batch without restarting the project file scan.
			editor.invalidate_document_matches(path, path)
			editor.project_search.next_tab = imin(editor.project_search.next_tab, changed_tab)
		} else {
			editor.refresh_search_after_document_change(path, path)
		}
	} else if changed_tab == none {
		editor.rescan_project_paths(editor.project_search.files.root.clone())
	}
}

// An edit invalidates the old match for a search-only save. Keep the
// path while the draft is dirty so Save All still checks the whole group.
fn (mut editor Editor) exclude_pending_search_draft(path &string) {
	if editor.project_search.pending_save_paths.len == 0 { return }
	if relative := editor.project_search_relative(path) {
		defer { drop_owned(relative) }
		if relative in editor.project_search.pending_save_paths {
			editor.project_search.pending_save_paths[relative.clone()] = false
		}
	}
}

// After opening, reloading or saving a file during a refresh, Project Search
// needs a fresh match before it can save subsequent edits.
fn (mut editor Editor) forget_pending_search_save(path &string) {
	if editor.project_search.pending_save_paths.len == 0 { return }
	if relative := editor.project_search_relative(path) {
		editor.project_search.pending_save_paths.delete(relative)
	}
}

// Discard and reload revisit one path. Save As also revisits the new path.
fn (mut editor Editor) refresh_search_after_document_change(source &string, destination &string) {
	if editor.project_search.searched.len == 0 { return }
	// Even a tab outside the search can have a hard link inside it.
	if editor.invalidate_document_matches(source, destination) || editor.project_search.edited_links.len > 0 {
		editor.rescan_project_paths(editor.project_search.files.root.clone())
	}
}

fn (mut editor Editor) invalidate_document_matches(source &string, destination &string) bool {
	// Follow a chosen match or a pending F5 selection without moving an
	// unrelated selection during the rescan.
	old_path := editor.project_search_relative(source) or { ''.to_owned() }
	new_path := editor.project_search_relative(destination) or { ''.to_owned() }
	defer {
		drop_owned(old_path)
		drop_owned(new_path)
	}
	// Save As invalidates both sets of matches, including those waiting
	// for an F5 rescan. Later edits must qualify under the new contents.
	if *source != *destination {
		editor.project_search.pending_save_paths.delete(old_path.clone())
		editor.project_search.pending_save_paths.delete(new_path.clone())
	}
	selected := editor.project_search.selected
	if editor.project_search.chosen && selected >= 0 && selected < editor.project_search.matches.len {
		path := &editor.project_search.matches[selected].path
		if *path == old_path || *path == new_path {
			editor.remember_project_match(selected)
			editor.project_search.chosen = false
		}
	}
	restore := editor.project_search.refresh_path.len > 0
		&& (editor.project_search.refresh_path == old_path || editor.project_search.refresh_path == new_path)
	old_in_search := editor.invalidate_search_path(source, false)
	new_in_search := *source != *destination && editor.invalidate_search_path(destination, false)
	if restore {
		editor.project_search.refresh_path = if new_path.len > 0 && editor.project_search.included(&new_path)
			&& !editor.project_search_skips_ignored(destination) {
			new_path.clone()
		} else { old_path.clone() }
	}
	return old_in_search || new_in_search
}

fn (mut editor Editor) invalidate_search_path(destination &string, folder bool) bool {
	relative := editor.project_search_relative(destination) or { return false }
	defer { drop_owned(relative) }
	// Discard cached excerpts and clean previews for the previous contents.
	prefix := relative + '/'
	defer { drop_owned(prefix) }
	mut stale := map[string]bool{}
	defer { drop_owned(stale) }
	for result in editor.project_search.matches {
		if result.path == relative || (folder && result.path.starts_with(prefix)) {
			stale[result.path.clone()] = true
		}
	}
	editor.project_search.remove_search_results(&stale)
	editor.project_search.forget_scanned_path(&relative, folder)
	for i := editor.project_search.buffers.len - 1; i >= 0; i-- {
		buffer := &editor.project_search.buffers[i]
		if buffer.document.is_dirty() { continue }
		path := editor.project_search_relative(&buffer.absolute_path) or { continue }
		defer { drop_owned(path) }
		if path == relative || (folder && path.starts_with(prefix)) {
			editor.project_search.buffers.delete(i)
		}
	}
	return true
}

fn (mut editor Editor) move_search_paths(move &editorapp.ProjectEntryMove, destination &string) {
	// A replacement can live in the search tab even after a new query.
	for i := editor.project_search.buffers.len - 1; i >= 0; i-- {
		if path := move.retarget(&editor.project_search.buffers[i].absolute_path, destination) {
			editor.project_search.buffers[i].document.path = path.clone()
			if editor.project_search.buffers[i].saved_search.tab_id != 0 {
				editor.project_search.buffers[i].saved_search.path = path.clone()
			}
			editor.project_search.buffers[i].absolute_path = path
		} else if move.destination_contains(&editor.project_search.buffers[i].absolute_path, destination) {
			// The previous destination's clean cache belongs to a different file.
			editor.project_search.buffers.delete(i)
		}
	}
	if editor.project_search.files.root.len == 0 { return }
	folder := os.is_dir(*destination)
	// Even a file with no matches was marked seen. Let the incoming file
	// participate in the new scan unless we carry its excerpts over below.
	if move.destination_contains(&editor.project_search.files.root, destination) {
		editor.project_search.seen = map[string]bool{}
	} else if relative := editor.project_search_relative(destination) {
		defer { drop_owned(relative) }
		editor.project_search.forget_scanned_path(&relative, folder)
	}
	// Classify each file by its old path before any source takes the name
	// of a stale destination. Moving the search root keeps paths relative.
	mut renamed := map[string]string{}
	mut stale := map[string]bool{}
	moved_root := move.retarget(&editor.project_search.files.root, destination)
	// F5 retains pending saves, folds and selection before their files have been scanned.
	// Only paths with live matches can skip the scan at their new location.
	mut has_matches := map[string]bool{}
	defer { drop_owned(has_matches) }
	if editor.project_search.refresh_path.len > 0 {
		has_matches[editor.project_search.refresh_path.clone()] = false
	}
	for path, _ in editor.project_search.pending_save_paths { has_matches[path.clone()] = false }
	for path in editor.project_search.folded { has_matches[path.clone()] = false }
	for result in editor.project_search.matches { has_matches[result.path.clone()] = true }
	for old, matched in has_matches {
		absolute := os.join_path(editor.project_search.files.root, old)
		defer { drop_owned(absolute) }
		if move.destination_contains(&absolute, destination) {
			stale[old.clone()] = true
			continue
		}
		if root := moved_root {
			moved := os.join_path(root, old)
			defer { drop_owned(moved) }
			if editor.project_search_skips_ignored(&moved) { stale[old.clone()] = true }
			continue
		}
		path := move.retarget(&absolute, destination) or { continue }
		defer { drop_owned(path) }
		if relative := editor.project_search_relative(&path) {
			if editor.project_search.included(&relative) && !editor.project_search_skips_ignored(&path) {
				if matched && editor.project_search.file_scan_complete(&old) {
					editor.project_search.seen[relative.clone()] = true
				}
				renamed[old.clone()] = relative.clone()
				continue
			}
		}
		stale[old.clone()] = true
	}
	// Transfer completed scans first, then free the old names for new files.
	if relative := editor.project_search_relative(&move.source.path) {
		defer { drop_owned(relative) }
		editor.project_search.forget_scanned_path(&relative, folder)
	}
	editor.project_search.remove_search_results(&stale)
	// Rebuild from the old names so a stale destination cannot remove
	// the pending save that just moved into its place.
	if editor.project_search.pending_save_paths.len > 0 && (renamed.len > 0 || stale.len > 0) {
		mut pending := map[string]bool{}
		for old, included in editor.project_search.pending_save_paths {
			if old in stale { continue }
			if old in renamed {
				pending[renamed[old].clone()] = included
			} else {
				pending[old.clone()] = included
			}
		}
		editor.project_search.pending_save_paths = pending
	}
	if editor.project_search.refresh_path in renamed {
		editor.project_search.refresh_path = renamed[editor.project_search.refresh_path].clone()
	}
	if editor.project_search.overflow_path in renamed {
		editor.project_search.overflow_path = renamed[editor.project_search.overflow_path].clone()
	}
	// A folder search can move along with its root.
	root := moved_root or { editor.project_search.files.root.clone() }
	editor.rescan_project_paths(root)
	if renamed.len == 0 { return }
	for i in 0 .. editor.project_search.matches.len {
		if editor.project_search.matches[i].path in renamed {
			editor.project_search.matches[i].path = renamed[editor.project_search.matches[i].path].clone()
		}
	}
	for i in 0 .. editor.project_search.folded.len {
		if editor.project_search.folded[i] in renamed {
			editor.project_search.folded[i] = renamed[editor.project_search.folded[i]].clone()
		}
	}
	for i in 0 .. editor.project_search.expansions.len {
		if editor.project_search.expansions[i].path in renamed {
			editor.project_search.expansions[i].path = renamed[editor.project_search.expansions[i].path].clone()
		}
	}
	$if macos { editor.sort_project_matches() }
}

fn (mut editor Editor) begin_project_search(root string, folder_label string) {
	if root.len == 0 || !os.is_dir(root) {
		editor.report('Open a folder to search its files.')
		return
	}
	$if macos {
		editor.deploy_search_view(root, folder_label)
		return
	}
	files := editorapp.project_files(root) or {
		editor.report(err.msg())
		return
	}
	editor.project_search = ProjectTextSearch{ files: files, folder_label: folder_label }
	selected := editor.document().selected_text()
	initial := if selected.contains('\n') { ''.to_owned() } else { selected.clone() }
	editor.begin_prompt(.project_search, initial)
	editor.reset_project_search()
}

fn (editor &Editor) selected_project_folder() ?string {
	index := editor.project.selected
	if !editor.project.focused || index < 0 || index >= editor.project.tree.entries.len {
		return none
	}
	entry := &editor.project.tree.entries[index]
	return if entry.folder { entry.path.clone() } else { os.dir(entry.path) }
}

fn (mut editor Editor) begin_project_folder_search() {
	folder := editor.selected_project_folder() or {
		editor.report('Select a file or folder in the project sidebar first.')
		return
	}
	label := editor.project.tree.relative_path(&folder) or { editor.project.tree.title.clone() }
	editor.begin_project_search(folder, label)
}

fn (mut editor Editor) reset_project_search() {
	match editor.project_search.field {
		1 { editor.project_search.include = editor.prompt_text.clone() }
		2 { editor.project_search.exclude = editor.prompt_text.clone() }
		3 {
			// Editing the replacement doesn't search again.
			editor.project_search.replacement = editor.prompt_text.clone()
			return
		}
		else { editor.project_search.query = editor.prompt_text.clone() }
	}
	editor.restart_project_search(false)
}

fn (mut editor Editor) toggle_project_search_option(key u64) {
	editor.project_search_options = toggled_search_options(editor.project_search_options, key)
	editor.restart_project_search(false)
	editor.needs_redraw = true
}

// Follow the default result when retrying a stale command. If F5 is
// still restoring a selection, the visible result may be temporary.
fn (mut search ProjectTextSearch) confirm_default_match() {
	if search.refresh_path.len == 0 { search.chosen = true }
}

fn (mut editor Editor) remember_project_match(selected int) {
	mut search := &editor.project_search
	result := &search.matches[selected]
	search.refresh_path = result.path.clone()
	search.refresh_start = result.range.start
	search.refresh_ordinal = result.ordinal
	search.refresh_column = result.location.column
	search.refresh_indent_hash = result.indent.source_hash
	search.refresh_line_hash = result.line_hash
	search.refresh_trimmed_hash = result.trimmed_hash
	// Replacements update ranges and columns but leave the original excerpt
	// on every match sharing the edited line. Use the updated offset there.
	edited_line := search.matches.any(it.path == result.path && it.replacement != none
		&& it.location.line <= result.location.line
		&& result.location.line - it.location.line <= u32(it.line_breaks))
	search.refresh_partial = !search.file_scan_complete(&result.path)
	// A duplicate can confirm the same occurrence, but cannot identify
	// a reordered match even if only one copy survives the refresh.
	search.refresh_excerpt = if edited_line { ''.to_owned() } else { result.excerpt.clone() }
	search.refresh_excerpt_unique = search.refresh_excerpt.len > 0
		&& search.unique_excerpt(&result.path, &result.excerpt, result.location.column, none) == selected
	search.refresh_spacing = editorapp.ProjectMatchSpacing{
		line_hash: result.spacing.line_hash
		column: result.spacing.column
	}
	search.refresh_copy_count = 0
	search.refresh_variant_count = 0
	if !search.refresh_partial && !search.refresh_excerpt_unique && search.refresh_excerpt.len > 0 {
		copies := search.refresh_copies(false)
		search.refresh_copy_count = copies.len
		search.refresh_copy_index = copies.index(selected)
	}
	search.refresh_indent = if search.refresh_excerpt_unique
		&& search.unique_excerpt(&result.path, &result.excerpt, result.location.column, result.indent) == selected {
		result.indent
	} else { ?editorapp.ProjectMatchIndent(none) }
	// Formatting can merge distinct lines as well as existing duplicates.
	if search.refresh_excerpt.len > 0 && result.spacing.column > 0 {
		variants := search.refresh_copies(true)
		search.refresh_variant_count = variants.len
		search.refresh_variant_index = variants.index(selected)
	}
	search.refresh_folded = ''
	search.refresh_case_context = editorapp.ProjectMatchCase{}
	if editor.project_search_options.ignore_case && !search.refresh_partial
		&& (search.refresh_excerpt_unique || search.refresh_copy_count > 1)
		&& result.case_context.byte_column > 0 && result.replacement == none {
		spacing := &result.case_context.spacing
		search.refresh_case_context = editorapp.ProjectMatchCase{
			line_hash: result.case_context.line_hash
			byte_column: result.case_context.byte_column
			spacing: if spacing.column > 0 {
				editorapp.ProjectMatchSpacing{ line_hash: spacing.line_hash, column: spacing.column }
			} else { editorapp.ProjectMatchSpacing{} }
		}
		// Case folding can merge distinct spellings. Record their order
		// separately from exact copies and case-sensitive spacing variants.
		search.refresh_case_order = project_match_order(search.case_context_copies(false), selected)
		if spacing.column > 0 {
			search.refresh_case_spacing_order = project_match_order(search.case_context_copies(true), selected)
		}
	}
	if editor.project_search_options.ignore_case && search.refresh_excerpt_unique {
		key := result.folded_excerpt()
		if key.len > 0 {
			exact, spaced := search.folded_excerpt_matches(&key)
			if exact == selected {
				search.refresh_folded = key.clone()
				search.refresh_folded_allow_spacing = result.spacing.column > 0 && spaced == selected
			}
		}
	}
}

// Rerun the stored query without changing the field being edited. F5 also
// rebuilds the file list so newly created and moved files participate.
fn (mut editor Editor) restart_project_search(refresh_files bool) {
	// Zed doesn't search for a query that doesn't parse; the results of the
	// last search stay.
	query_error := editor.project_search_error()
	defer { drop_owned(query_error) }
	if query_error.len > 0 { return }
	if refresh_files {
		// Read first so a failed refresh leaves the previous results usable.
		files := editorapp.project_files(editor.project_search.files.root.clone()) or {
			editor.report(err.msg())
			return
		}
		editor.project_search.files = files
		// Open tabs take precedence over disk results. Refresh them even if
		// the query is empty or changes before the next search batch.
		for index in 0 .. editor.tabs.len {
			relative := editor.project_search_relative(&editor.tabs[index].document.path) or { continue }
			drop_owned(relative)
			// Keep the old rows until we capture the selection below.
			if editor.reload_changed_tab(index) {
				editor.forget_pending_search_save(&editor.tabs[index].document.path)
			}
		}
		editor.needs_redraw = true
	}
	selected := editor.project_search.selected
	if !refresh_files {
		editor.project_search.refresh_path = ''
		editor.project_search.folded = []string{}
	} else if selected >= 0 && selected < editor.project_search.matches.len
		&& (editor.project_search.refresh_path.len == 0 || editor.project_search.chosen) {
		editor.remember_project_match(selected)
	}
	editor.project_search.searched = editor.project_search.query.clone()
	editor.project_search.confirmed = false
	editor.project_search.scroll = 0
	editor.project_search.chosen = false
	editor.project_search.fold_pending = false
	editor.queue_search_edits(true)
	editor.reset_search_scan(refresh_files)
	editor.status = ''
}

fn (mut editor Editor) reset_search_scan(refresh bool) {
	if refresh {
		for result in editor.project_search.matches {
			if result.path in editor.project_search.pending_save_paths { continue }
			// Check the old rows before clearing them. A later draft may no
			// longer qualify for a search save even with a retained excerpt.
			path := os.join_path(editor.project_search.files.root, result.path)
			defer { drop_owned(path) }
			index := editor.tab_for_exact_path(&path) or { continue }
			included := editor.search_saves_tab(index)
			editor.project_search.pending_save_paths[result.path.clone()] = included
		}
	} else {
		editor.project_search.pending_save_paths = map[string]bool{}
	}
	mut search := &editor.project_search
	search.matches = []editorapp.ProjectTextMatch{}
	search.expansions = []SearchExpansion{}
	search.overflow_path = ''
	search.seen = map[string]bool{}
	search.edited_tabs.clear()
	search.stale_paths.clear()
	search.edited_links = map[string]bool{}
	search.next_tab = 0
	search.next_file = 0
	search.selected = 0
}

fn (mut editor Editor) queue_search_edits(prune_cache bool) {
	// Snapshot paths because opening a result can transfer its buffer to a
	// tab between search batches. Only dirty documents supply results
	// before the disk scan. Saved history never supplies missing matches.
	editor.project_search.pending_paths = []string{}
	for index := editor.project_search.buffers.len - 1; index >= 0; index-- {
		if editor.project_search.buffers[index].document.is_dirty() {
			editor.project_search.pending_paths << editor.project_search.buffers[index].absolute_path.clone()
		} else if prune_cache && (editor.project_search.buffers[index].saved_search.tab_id == 0
			|| !editor.project_search.buffers[index].document.retain_saved_history()) {
			editor.project_search.buffers.delete(index)
		}
	}
}

// project_search_dirty reports whether the search tab holds replacements in
// files no tab has open that aren't saved, as Zed's multibuffer is dirty.
fn (editor &Editor) project_search_dirty() bool {
	for index in 0 .. editor.project_search.buffers.len {
		if editor.project_search.buffers[index].document.is_dirty() { return true }
	}
	for index in 0 .. editor.tabs.len {
		if editor.search_saves_tab(index) && editor.tabs[index].document.is_dirty() { return true }
	}
	return false
}

// Multi-tab close and quit defer tab removal until all decisions are
// complete. Open files have their own prompts or stay open, so the search
// prompt must only save files held exclusively by the search tab.
fn (editor &Editor) search_saves_tab(index int) bool {
	if editor.pending !in [.none, .save_all, .close_tab] { return false }
	if editor.tabs[index].project_search { return false }
	// A refresh can remove the last match. Undo may also have returned
	// to an earlier replacement from the same search tab.
	origin := &editor.tabs[index].saved_search
	document := &editor.tabs[index].document
	same_origin := origin.tab_id != 0 && origin.path == document.path
	if same_origin {
		if editor.pending == .save_all {
			if document.has_pending_project_replacement(origin.tab_id) { return true }
		} else if document.at_project_replacement(origin.tab_id) { return true }
	}
	if editor.project_search.matches.len == 0 && editor.project_search.pending_save_paths.len == 0 { return false }
	relative := editor.project_search_relative(&editor.tabs[index].document.path) or { return false }
	defer { drop_owned(relative) }
	if included := editor.project_search.pending_save_paths[relative] {
		return included || editor.pending == .save_all
	}
	// Refresh can retain a path after its tab was reopened or edited.
	// Save All checks the whole group. Search needs a current match or
	// a replacement still backed by the original document history.
	mut checked_replacement := false
	for result in editor.project_search.matches {
		if result.path != relative { continue }
		if editor.pending == .save_all { return true }
		if result.replacement != none {
			if !same_origin || checked_replacement { continue }
			if !document.has_manual_edit_after(&origin.checkpoint) { return true }
			checked_replacement = true
			continue
		}
		if document.project_match_is_current(&result, &editor.project_search.searched,
			editor.project_search_options) { return true }
	}
	return false
}

// tab_dirty reports whether a tab has unsaved changes; the search tab's are
// its buffers'.
fn (editor &Editor) tab_dirty(index int) bool {
	if editor.tabs[index].project_search { return editor.project_search_dirty() }
	return editor.tabs[index].document.is_dirty()
}

fn (editor &Editor) has_dirty_tab() bool {
	for index in 0 .. editor.tabs.len {
		if editor.tab_dirty(index) { return true }
	}
	return false
}

fn (editor &Editor) has_clean_tab() bool {
	for index in 0 .. editor.tabs.len {
		if !editor.tab_dirty(index) { return true }
	}
	return false
}

// save_search_buffers saves the files the search tab changed, as saving
// Zed's search multibuffer does, and returns how many it saved.
fn (mut editor Editor) save_search_buffers() !int {
	mut progress := SaveAll{}
	editor.save_search_batch(mut progress) or {
		return error('${progress.summary()} ${err.msg()}')
	}
	return progress.saved
}

// Count each completed write immediately. A later file can still fail
// after all destinations have passed the initial checks.
fn (mut editor Editor) save_search_batch(mut progress SaveAll) ! {
	mut tabs := []int{}
	mut buffers := []int{}
	for index in 0 .. editor.tabs.len {
		if editor.search_saves_tab(index) && editor.tabs[index].document.is_dirty() {
			document := &editor.tabs[index].document
			document.check_save() or { return error('Cannot save ${document.path}. ${err.msg()}') }
			tabs << index
		}
	}
	for index in 0 .. editor.project_search.buffers.len {
		if !editor.project_search.buffers[index].document.is_dirty() { continue }
		document := &editor.project_search.buffers[index].document
		document.check_save() or { return error('Cannot save ${document.path}. ${err.msg()}') }
		buffers << index
	}
	for index in tabs {
		editor.save_tab(index) or {
			return error('Cannot save ${editor.tabs[index].document.path}. ${err.msg()}')
		}
		progress.saved++
	}
	for index in buffers {
		refresh_links := editor.project_search.has_edited_link(&editor.project_search.buffers[index].document.path)
		editor.project.save_tracked_document(mut editor.project_search.buffers[index].document) or {
			return error('Cannot save ${editor.project_search.buffers[index].document.path}. ${err.msg()}')
		}
		$if macos {
			editor.project_search.buffers[index].saved_search = editor.saved_search_origin(&editor.project_search.buffers[index].document)
		}
		if refresh_links { editor.rescan_project_paths(editor.project_search.files.root.clone()) }
		progress.saved++
	}
}

fn (editor &Editor) search_buffer_index(absolute_path &string) ?int {
	for index in 0 .. editor.project_search.buffers.len {
		if editor.project_search.buffers[index].absolute_path == *absolute_path { return index }
	}
	return none
}

fn (editor &Editor) unsaved_search_buffer(absolute_path &string) ?int {
	index := editor.search_buffer_index(absolute_path) or { return none }
	if !editor.project_search.buffers[index].document.is_dirty() { return none }
	return index
}

// Prefer the exact name when a replacement batch edited both hard links.
fn (editor &Editor) unsaved_search_file(path &string) ?int {
	if index := editor.unsaved_search_buffer(path) { return index }
	if editor.project_search.buffers.len == 0 || !os.exists(*path) { return none }
	for index in 0 .. editor.project_search.buffers.len {
		buffer := &editor.project_search.buffers[index]
		if buffer.document.is_dirty() && buffer_has_file_alias(&buffer.absolute_path, path) {
			return index
		}
	}
	return none
}

fn restore_search_buffer(mut buffers []SearchViewBuffer, mut tail []SearchViewBuffer) {
	buffers << tail.pop()
}

// Transfer the edited document without reopening its disk copy. The original
// baseline and undo history stay available even if the file disappeared.
fn (mut editor Editor) take_search_buffer(buffer int) SearchViewBuffer {
	// Pop owns the removed value. Preserve the save order of the other buffers.
	mut tail := []SearchViewBuffer{}
	for editor.project_search.buffers.len > buffer + 1 {
		tail << editor.project_search.buffers.pop()
	}
	mut owned := editor.project_search.buffers.pop()
	for tail.len > 0 { restore_search_buffer(mut editor.project_search.buffers, mut tail) }
	owned.document.select_range(0, 0)
	owned.document.check_disk()
	return owned
}

// project_search_skips_ignored reports whether the search leaves a file
// because Git ignores it, as Zed's does, open or not, until Include Ignored
// is on. The project's Git status tells, once its scan has run.
fn (editor &Editor) project_search_skips_ignored(path &string) bool {
	if editor.project_search_options.include_ignored { return false }
	return editor.project.tree.git_status(path) == .ignored
}

// Recheck visible excerpts after a Git scan. Ignored candidates stay out
// of seen so a removed rule can expose them without rerunning replacements.
fn (mut editor Editor) refresh_search_ignores() {
	if editor.project_search_options.include_ignored || editor.project_search.searched.len == 0 { return }
	mut stale := map[string]bool{}
	for i in 0 .. editor.project_search.matches.len {
		relative := &editor.project_search.matches[i].path
		if i > 0 && editor.project_search.matches[i - 1].path == *relative { continue }
		path := os.join_path(editor.project_search.files.root, *relative)
		defer { drop_owned(path) }
		if editor.project_search_skips_ignored(&path) {
			editor.project_search.seen.delete(relative.clone())
			stale[relative.clone()] = true
		}
	}
	editor.project_search.remove_search_results(&stale)
	mut retry := editor.project.tree.git_ignore_removed()
	if editor.project_search.truncated() {
		probe := os.join_path(editor.project_search.files.root, editor.project_search.overflow_path)
		defer { drop_owned(probe) }
		if stale.len > 0 || editor.project_search_skips_ignored(&probe) {
			editor.project_search.retry_overflow()
			retry = true
		}
	}
	if retry {
		editor.project_search.next_tab = 0
		editor.queue_search_edits(false)
		editor.project_search.next_file = 0
	}
}

// record_project_search_history keeps the confirmed search's query and
// filters in the project's histories, as Zed does when a search is
// confirmed: from the query with Enter, or as the results take the
// keyboard. Enter keeps it again; the results only once.
fn (mut editor Editor) record_project_search_history(again bool) {
	if editor.project_search.searched.len == 0 || (editor.project_search.confirmed && !again) { return }
	editor.project_search.confirmed = true
	editor.project_query_history.add(mut editor.project_search.query_cursor, editor.project_search.searched.clone())
	if !editor.project_search.filters { return }
	if editor.project_search.include.len > 0 {
		editor.project_include_history.add(mut editor.project_search.include_cursor, editor.project_search.include.clone())
	}
	if editor.project_search.exclude.len > 0 {
		editor.project_exclude_history.add(mut editor.project_search.exclude_cursor, editor.project_search.exclude.clone())
	}
}

// step_project_search_history recalls a field's previous or next entry, as
// Zed's Previous and Next History Query do in the search tab, and searches.
fn (mut editor Editor) step_project_search_history(up bool) {
	current := editor.prompt_text.clone()
	defer { drop_owned(current) }
	target := match editor.project_search.field {
		0 { editor.project_query_history.step(mut editor.project_search.query_cursor, &current, up) }
		1 { editor.project_include_history.step(mut editor.project_search.include_cursor, &current, up) }
		2 { editor.project_exclude_history.step(mut editor.project_search.exclude_cursor, &current, up) }
		else { ?string(none) }
	}
	text := target or { return }
	editor.prompt_text = text
	editor.prompt_cursor = editor.prompt_text.len
	editor.prompt_selection_start = 0
	editor.prompt_selection_end = 0
	editor.prompt_text_changed()
	editor.needs_redraw = true
}

// project_search_error is Zed's message for a regex query that doesn't
// parse, or ''.
fn (editor &Editor) project_search_error() string {
	if !editor.project_search_options.regex { return ''.to_owned() }
	return editorapp.regex_parse_error(&editor.project_search.query)
}

fn (search &ProjectTextSearch) truncated() bool {
	return search.overflow_path.len > 0
}

// The probe file is marked seen until retry_overflow queues it for another
// scan. Its visible matches remain incomplete in both states.
fn (search &ProjectTextSearch) file_scan_complete(path &string) bool {
	return *path != search.overflow_path && *path in search.seen
}

fn (search &ProjectTextSearch) may_resume_file(path &string) bool {
	return search.truncated() && !search.file_scan_complete(path)
}

// The discarded probe may be the first match of a file or follow a
// partial set of excerpts. Revisit that file before declaring completion.
fn (mut search ProjectTextSearch) retry_overflow() {
	if !search.truncated() { return }
	search.seen.delete(search.overflow_path.clone())
	search.overflow_path = ''
}

fn (search &ProjectTextSearch) has_pending_files() bool {
	// Closed files must stay unseen so opening a tab can add its matches.
	return !search.only_open_files() && (search.pending_paths.len > 0
		|| search.files.scanning() || search.next_file < search.files.len())
}

fn (editor &Editor) project_search_pending() bool {
	return editor.project_search.searched.len > 0
		&& !editor.project_search.truncated()
		&& (editor.project_search.next_tab < editor.tabs.len || editor.project_search.has_pending_files())
}

fn (mut editor Editor) advance_project_search() {
	// Keep the save group stable while Save All waits for a path or
	// overwrite confirmation, or while closing the search tab.
	if editor.pending == .save_all { return }
	if editor.pending == .close_tab && editor.prompt == .confirm_discard
		&& editor.tabs[editor.active_tab].project_search { return }
	for id in editor.project_search.edited_tabs {
		index := editor.navigation_tab_index(id) or { continue }
		if editor.search_matches_changed(index) {
			editor.refresh_search_link(&editor.tabs[index].document.path, index)
		}
	}
	editor.project_search.edited_tabs.clear()
	// Recheck after a rejected open or replacement. An immediate retry may
	// already have restored the file or created replacement history.
	for path in editor.project_search.stale_paths {
		if index := editor.tab_for_exact_path(&path) {
			if editor.search_matches_changed(index) { editor.refresh_search_link(&path, index) }
		} else if buffer := editor.search_buffer_index(&path) {
			if editor.document_matches_changed(&editor.project_search.buffers[buffer].document, SearchMatchCheck{}) {
				editor.refresh_stale_search_file(path.clone())
			}
		}
	}
	editor.project_search.stale_paths.clear()
	if !editor.project_search_pending() { return }
	before := editor.project_search.matches.len
	query := editor.project_search.searched.clone()
	defer { drop_owned(query) }
	deadline := time.sys_mono_now() + 8_000_000
	for _ in 0 .. 32 {
		if !editor.project_search_pending() || !editor.search_next_project_candidate(&query) { break }
		if editor.project_search.matches.len > project_search_limit {
			editor.project_search.overflow_path = editor.project_search.matches.last().path.clone()
			editor.project_search.matches.delete_last()
			break
		}
		if time.sys_mono_now() >= deadline { break }
	}
	if editor.project_search.matches.len != before || !editor.project_search_pending() {
		editor.needs_redraw = true
	}
	// Zed's search tab lists files in path order.
	$if macos {
		if editor.project_search.matches.len != before {
			if editor.project_search.fold_pending { editor.project_search.fold_results_from(before) }
			editor.sort_project_matches()
		}
	}
	if editor.project_search_pending() { return }
	editor.retain_dirty_search_paths()
	editor.project_search.fold_pending = false
	// A folded file can appear in a later batch. Prune its fold only
	// after the last candidate has been searched.
	$if macos {
		for i := editor.project_search.folded.len - 1; i >= 0; i-- {
			path := editor.project_search.folded[i]
			if !editor.project_search.may_resume_file(&path)
				&& !editor.project_search.matches.any(it.path == path) {
				editor.project_search.folded.delete(i)
			}
		}
	}
	if editor.project_search.refresh_path.len > 0 { editor.restore_project_match() }
}

// A rescan can remove the last match while a Save All conflict is still
// unresolved. Keep dirty members for conflict checks only. Fresh matches
// already left the pending set when their tabs were searched.
fn (mut editor Editor) retain_dirty_search_paths() {
	if editor.project_search.pending_save_paths.len == 0 { return }
	mut pending := map[string]bool{}
	for relative, _ in editor.project_search.pending_save_paths {
		path := os.join_path(editor.project_search.files.root, relative)
		defer { drop_owned(path) }
		index := editor.tab_for_exact_path(&path) or { continue }
		if editor.tabs[index].document.is_dirty() { pending[relative.clone()] = false }
	}
	editor.project_search.pending_save_paths = pending
}

fn (search &ProjectTextSearch) unique_excerpt(path &string, excerpt &string, column u32, indent ?editorapp.ProjectMatchIndent) int {
	mut found := -1
	mut candidates := 0
	mut same_line := -1
	mut best_preserved := -1
	for index, result in search.matches {
		if result.path != *path { continue }
		same_context := if indent != none {
			result.trimmed_hash == search.refresh_trimmed_hash
		} else {
			result.line_hash == search.refresh_line_hash
		}
		if original := indent {
			other := result.indent
			// A regex can consume varying amounts of indentation. Compare
			// the first matched content column, ignoring indentation alone.
			relative := int(result.location.column) - 1 - int(other.columns)
			previous := int(column) - 1 - int(original.columns)
			// Each leading space or tab occupies one byte.
			if -relative >= result.range.end - result.range.start
				|| imax(0, relative) != imax(0, previous) { continue }
			// Trailing whitespace alone can add or remove the preview ellipsis.
			// Compare previews only as a fallback for edits outside the excerpt.
			if !same_context && result.excerpt[other.excerpt_bytes..].trim_right(' ') != (*excerpt)[original.excerpt_bytes..].trim_right(' ') { continue }
		} else if result.location.column != column || result.excerpt != *excerpt { continue }
		found = index
		candidates++
		if !same_context { continue }
		// Identical previews can hide different tabs and spaces. Prefer
		// matches that preserve the original indentation or trailing whitespace.
		preserved := int(result.indent.source_hash == search.refresh_indent_hash)
			+ int(result.line_hash == search.refresh_line_hash)
		if preserved > best_preserved {
			best_preserved = preserved
			same_line = index
		} else if preserved == best_preserved {
			same_line = -1
		}
	}
	// Only break ties. An edit outside a unique preview can change its hash.
	return if candidates > 1 { same_line } else { found }
}

fn (search &ProjectTextSearch) refresh_copies(ignore_spacing bool) []int {
	mut copies := []int{}
	for index, result in search.matches {
		if result.path != search.refresh_path { continue }
		if ignore_spacing {
			if result.spacing != search.refresh_spacing { continue }
		} else if !search.same_refresh_line(&result) { continue }
		copies << index
	}
	return copies
}

// When the number of variants changes, the old file ordinal can identify
// a reformatted copy. It cannot distinguish copies that merely shifted
// after an unrelated insertion.
fn (search &ProjectTextSearch) prefer_reformatted_copy(candidate int, copies &[]int, variants &[]int) int {
	for variant in *variants {
		result := &search.matches[variant]
		if result.ordinal == search.refresh_ordinal && result.replacement == none
			&& (candidate < 0 || variant !in *copies) {
			return variant
		}
	}
	return candidate
}

fn (search &ProjectTextSearch) matching_excerpt_index() int {
	// Unrelated matches can change the file ordinal without changing
	// the selected line's position among identical copies.
	if !search.refresh_excerpt_unique {
		if search.refresh_copy_count > 1 && search.refresh_copy_index >= 0
			&& search.file_scan_complete(&search.refresh_path) {
			copies := search.refresh_copies(false)
			if copies.len != search.refresh_copy_count { return -1 }
			candidate := copies[search.refresh_copy_index]
			if search.refresh_variant_count > 1 {
				variants := search.refresh_copies(true)
				if variants.len != search.refresh_variant_count {
					return search.prefer_reformatted_copy(candidate, &copies, &variants)
				}
			}
			return candidate
		}
		return -1
	}
	mut index := search.unique_excerpt(&search.refresh_path, &search.refresh_excerpt, search.refresh_column, none)
	// A different line can share the preview at the old column after
	// the original moves. Prefer its full context across indentation.
	if search.refresh_indent != none && (index < 0 || search.matches[index].line_hash != search.refresh_line_hash) {
		candidate := search.unique_excerpt(&search.refresh_path, &search.refresh_excerpt,
			search.refresh_column, search.refresh_indent)
		if candidate >= 0 && (index < 0 || search.matches[candidate].trimmed_hash == search.refresh_trimmed_hash) {
			index = candidate
		}
	}
	return index
}

fn (search &ProjectTextSearch) case_context_copies(ignore_spacing bool) []int {
	key := &search.refresh_case_context
	mut copies := []int{}
	for index, result in search.matches {
		if result.path != search.refresh_path || result.replacement != none { continue }
		if ignore_spacing {
			if result.case_context.spacing != key.spacing { continue }
		} else if result.case_context.line_hash != key.line_hash
			|| result.case_context.byte_column != key.byte_column { continue }
		copies << index
	}
	return copies
}

// Fold each preview once. The occurrence marker stays in its word when
// comparing fields, so repeated words remain distinct across formatting.
fn (search &ProjectTextSearch) folded_excerpt_matches(key &string) (int, int) {
	words := key.fields()
	mut exact := -1
	mut spaced := -1
	mut count := 0
	for index, result in search.matches {
		if result.path != search.refresh_path { continue }
		folded := result.folded_excerpt()
		if folded == *key {
			if exact >= 0 { return -1, -1 }
			exact = index
		} else if folded.fields() != words { continue }
		spaced = index
		count++
	}
	return exact, if count == 1 { spaced } else { -1 }
}

fn (search &ProjectTextSearch) refreshed_excerpt_index() int {
	mut index := search.matching_excerpt_index()
	partial := search.refresh_partial || !search.file_scan_complete(&search.refresh_path)
	// Prefer full context over a clipped preview. Only complete scans
	// can establish the order of multiple whitespace variants.
	if search.refresh_variant_count > 0 && search.refresh_variant_index >= 0
		&& (search.refresh_variant_count == 1 || !partial)
		&& (index < 0 || search.matches[index].trimmed_hash != search.refresh_trimmed_hash) {
		variants := search.refresh_copies(true)
		if variants.len == search.refresh_variant_count {
			index = variants[search.refresh_variant_index]
		}
	}
	// A new exact copy can take the selected line's place in both the
	// exact and spacing groups when only its capitalization changed.
	if !partial && index >= 0 && search.refresh_copy_count > 1
		&& search.refresh_case_context.byte_column > 0
		&& search.matches[index].ordinal != search.refresh_ordinal {
		spaced := search.refresh_case_context.spacing.column > 0
		expected := if spaced { search.refresh_case_spacing_order.count } else { search.refresh_case_order.count }
		variants := search.case_context_copies(spaced)
		if variants.len != expected {
			copies := search.refresh_copies(spaced)
			index = search.prefer_reformatted_copy(index, &copies, &variants)
		}
	}
	// An unchanged preview can belong to a different line when the
	// distinguishing text is clipped. Prefer the full line when the copy count is stable.
	if !partial && search.refresh_case_context.byte_column > 0
		&& (index < 0 || (search.matches[index].trimmed_hash != search.refresh_trimmed_hash
		&& search.matches[index].spacing != search.refresh_spacing)) {
		copies := search.case_context_copies(false)
		mut candidate := search.refresh_case_order.restored_index(&copies)
		if search.refresh_case_context.spacing.column > 0
			&& (candidate < 0 || search.refresh_case_order.count > 1) {
			variants := search.case_context_copies(true)
			if search.refresh_case_spacing_order.count == variants.len {
				if candidate < 0 { candidate = search.refresh_case_spacing_order.restored_index(&variants) }
			} else if search.refresh_case_spacing_order.count > 1 {
				candidate = search.prefer_reformatted_copy(candidate, &copies, &variants)
			}
		}
		if candidate >= 0 { index = candidate }
	}
	if index < 0 && search.refresh_folded.len > 0 {
		exact, spaced := search.folded_excerpt_matches(&search.refresh_folded)
		index = if exact < 0 && search.refresh_folded_allow_spacing { spaced } else { exact }
	}
	// Either scan can hide a duplicate past the result limit. Follow a
	// reordered match only when both scans finished this file.
	if index >= 0 && partial && search.matches[index].ordinal != search.refresh_ordinal {
		return -1
	}
	return index
}

// A repeated line may be reformatted without changing its occurrence.
// Whitespace-only matches have no spacing key and need an exact comparison.
fn (search &ProjectTextSearch) same_refresh_occurrence(result &editorapp.ProjectTextMatch) bool {
	if result.ordinal != search.refresh_ordinal { return false }
	if result.range.start == search.refresh_start { return true }
	if search.refresh_excerpt.len == 0 { return false }
	if search.refresh_spacing.column > 0 { return result.spacing == search.refresh_spacing }
	return search.same_refresh_line(result)
}

fn (search &ProjectTextSearch) same_refresh_line(result &editorapp.ProjectTextMatch) bool {
	return result.location.column == search.refresh_column
		&& result.indent.source_hash == search.refresh_indent_hash
		&& result.line_hash == search.refresh_line_hash && result.excerpt == search.refresh_excerpt
}

fn (mut editor Editor) restore_project_match() {
	partial := editor.project_search.may_resume_file(&editor.project_search.refresh_path)
	defer {
		if editor.project_search.chosen || !partial {
			editor.project_search.refresh_path = ''
			editor.project_search.refresh_excerpt = ''
			editor.project_search.refresh_folded = ''
			editor.project_search.refresh_excerpt_unique = false
			editor.project_search.refresh_variant_count = 0
		}
	}
	// Navigation during the scan takes precedence over the old selection.
	if editor.project_search.chosen { return }
	// Another occurrence can move onto the old offset.
	mut selected := editor.project_search.refreshed_excerpt_index()
	if selected < 0 {
		for index, result in editor.project_search.matches {
			if result.path != editor.project_search.refresh_path { continue }
			if editor.project_search.same_refresh_occurrence(&result) {
				selected = index
				break
			}
			// Adjacent deletions can share an offset. Keep the first match
			// there as a fallback while looking for the original occurrence.
			if selected < 0 && result.range.start == editor.project_search.refresh_start {
				selected = index
			}
		}
	}
	if selected < 0 { return }
	editor.project_search.selected = selected
	// A partial file can still reveal a better match than the old offset,
	// or a duplicate of an excerpt that currently looks unique.
	editor.project_search.chosen = !partial
	$if macos { editor.reveal_search_view_match() }
}

fn project_hard_link_key(path &string) ?string {
	metadata := os.stat(*path) or { return none }
	if metadata.nlink < 2 || metadata.get_filetype() != .regular { return none }
	return '${metadata.dev}:${metadata.inode}'
}

fn (mut search ProjectTextSearch) remember_edited_link(path &string) {
	key := project_hard_link_key(path) or { return }
	if !editorapp.is_canonical_path(path) {
		drop_owned(key)
		return
	}
	search.edited_links[key] = true
}

fn (search &ProjectTextSearch) has_edited_link(path &string) bool {
	if search.edited_links.len == 0 { return false }
	key := project_hard_link_key(path) or { return false }
	defer { drop_owned(key) }
	return key in search.edited_links
}

// Only rows that can be released should trigger a retry. Otherwise a full
// page of retained replacements would keep restarting the same scan.
fn (editor &Editor) cached_matches_displace_tab(index int, before int) bool {
	for i in 0 .. before {
		relative := &editor.project_search.matches[i].path
		if editor.project_search.matches[i].replacement != none { continue }
		path := os.join_path(editor.project_search.files.root, *relative)
		defer { drop_owned(path) }
		tab := editor.tab_for_exact_path(&path) or { return true }
		if tab > index { return true }
	}
	return false
}

fn (mut editor Editor) search_next_project_candidate(query &string) bool {
	// Search open buffers first so modified and newly named files participate.
	// The canonical project-relative identity prevents duplicate disk results.
	if editor.project_search.next_tab < editor.tabs.len {
		index := editor.project_search.next_tab
		editor.project_search.next_tab++
		// Even an excluded edit can have another name inside the search.
		if editor.tabs[index].document.path.len > 0 && editor.tabs[index].document.is_dirty() {
			editor.project_search.remember_edited_link(&editor.tabs[index].document.path)
		}
		relative := editor.project_search_relative(&editor.tabs[index].document.path) or { return true }
		defer { drop_owned(relative) }
		// Keep the original Save All group while rescanning this tab.
		// Search-only saves now need a fresh match for this tab.
		pending := relative in editor.project_search.pending_save_paths
		if pending { editor.project_search.pending_save_paths[relative.clone()] = false }
		if relative in editor.project_search.seen { return true }
		if editor.project_search_skips_ignored(&editor.tabs[index].document.path) { return true }
		editor.project_search.seen[relative.clone()] = true
		if !editor.project_search.included(&relative) { return true }
		before := editor.project_search.matches.len
		editor.tabs[index].document.search_project_buffer(&relative, query, project_search_probe_limit,
			mut editor.project_search.matches, editor.project_search_options)
		if pending && editor.project_search.matches.len > before {
			editor.project_search.pending_save_paths.delete(relative.clone())
		}
		if editor.project_search.matches.len > project_search_limit && before > 0 {
			if !editor.cached_matches_displace_tab(index, before) { return true }
			if editor.project_search.chosen && editor.project_search.selected < before {
				editor.remember_project_match(editor.project_search.selected)
			}
			mut retained := []editorapp.ProjectTextMatch{}
			for result in editor.project_search.matches {
				if result.replacement != none { retained << result.clone() }
			}
			editor.project_search.chosen = false
			editor.queue_search_edits(false)
			editor.reset_search_scan(true)
			editor.project_search.matches = retained
			return false
		}
		return true
	}
	// Only queued edits need a buffer lookup. They precede the disk scan.
	queued := editor.project_search.pending_paths.len > 0
	target := editor.next_project_search_path() or { return false }
	defer { drop_owned(target) }
	buffer := if queued { editor.unsaved_search_buffer(&target) or { -1 } } else { -1 }
	if buffer >= 0 { editor.project_search.remember_edited_link(&target) }
	relative := editor.project_search_relative(&target) or { return true }
	defer { drop_owned(relative) }
	if relative in editor.project_search.seen { return true }
	if editor.project_search_skips_ignored(&target) { return true }
	editor.project_search.seen[relative.clone()] = true
	if !editor.project_search.included(&relative) { return true }
	// A file with replacements not yet saved is searched as it is now.
	if buffer >= 0 {
		editor.project_search.buffers[buffer].document.search_project_buffer(&relative, query, project_search_probe_limit,
			mut editor.project_search.matches, editor.project_search_options)
		return true
	}
	// All edited buffers run before disk candidates. Keep independent edits
	// under both names, but don't offer stale disk matches through an alias.
	if editor.project_search.has_edited_link(&target) {
		// A later rescan can search this alias once the edit moves away.
		editor.project_search.seen.delete(relative.clone())
		return true
	}
	editorapp.search_project_file(&target, &relative, query, project_search_probe_limit,
		mut editor.project_search.matches, editor.project_search_options)
	return true
}

fn (mut editor Editor) next_project_search_path() ?string {
	if editor.project_search.pending_paths.len > 0 {
		return editor.project_search.pending_paths.pop()
	}
	if editor.project_search.next_file >= editor.project_search.files.len() {
		editor.project_search.files.scan(64)
		if editor.project_search.next_file >= editor.project_search.files.len() { return none }
	}
	index := editor.project_search.next_file
	editor.project_search.next_file++
	indexed := editor.project_search.files.relative_path(index)
	defer { drop_owned(indexed) }
	path := os.join_path(editor.project_search.files.root, indexed)
	defer { drop_owned(path) }
	return os.real_path(path)
}

fn (editor &Editor) project_search_relative(path &string) ?string {
	root := &editor.project_search.files.root
	if path.len <= root.len || !path.starts_with(*root) { return none }
	if root.ends_with(os.path_separator) { return (*path)[root.len..] }
	if (*path)[root.len] != os.path_separator[0] || path.len == root.len + 1 { return none }
	return (*path)[root.len + 1..]
}

fn (mut editor Editor) move_project_match(rows int) {
	if editor.project_search.matches.len == 0 { return }
	editor.project_search.chosen = true
	editor.project_search.selected = imax(0, imin(editor.project_search.matches.len - 1,
		editor.project_search.selected + rows))
	editor.needs_redraw = true
}

fn (mut editor Editor) click_project_match(x f64, y f64) {
	layout := editor.picker_layout(editor.project_search.selected, project_search_row_height)
	index := layout.row_at(x, y) or { return }
	if index < editor.project_search.matches.len {
		editor.project_search.selected = index
		editor.project_search.chosen = true
		editor.open_project_match()
	}
}

// Recheck a rejected range on idle, keeping replacement rows attached
// to their original undo history.
fn (mut editor Editor) queue_stale_search_match(relative &string) {
	if editor.project_search.matches.any(it.path == *relative && it.replacement != none) {
		editor.report(project_match_changed_message)
		return
	}
	path := os.join_path(editor.project_search.files.root, *relative)
	if path !in editor.project_search.stale_paths { editor.project_search.stale_paths << path }
	editor.report(project_match_refresh_message)
}

fn (mut editor Editor) refresh_stale_search_file(path string) {
	editor.invalidate_document_matches(&path, &path)
	if editor.project_search.truncated() {
		// The changed file may free slots for previously omitted results.
		editor.rescan_project_paths(editor.project_search.files.root.clone())
	} else {
		editor.project_search.pending_paths << path
	}
}

fn (mut editor Editor) open_project_match() {
	if editor.project_search.matches.len == 0 { return }
	result := editor.project_search.matches[editor.project_search.selected].clone()
	target := os.join_path(editor.project_search.files.root, result.path)
	exact_tab := editor.tab_for_exact_path(&target) or { -1 }
	buffer := if exact_tab >= 0 { -1 } else { editor.unsaved_search_file(&target) or { -1 } }
	// Results already use canonical paths. A new link must not redirect a
	// disk result, but the original in-memory document is still available.
	if exact_tab < 0 && (buffer < 0 || editor.project_search.buffers[buffer].absolute_path != target)
		&& !editorapp.is_canonical_path(&target) {
		editor.report(project_match_changed_message)
		return
	}
	query := editor.project_search.searched.clone()
	options := editor.project_search_options
	index := if buffer >= 0 { -1 } else { editor.tab_for_path(&target) or { -1 } }
	// Polling pauses during search. Reload clean tabs before validating the
	// result and capturing the navigation origin in the updated document.
	reloaded := index >= 0 && editor.reload_changed_tab(index)
	// Finish navigation before refreshing the results. Once the prompt
	// closes, the reload check compares every range, including matches
	// that moved while the selected occurrence stayed in place.
	defer {
		if reloaded { editor.recheck_reloaded_search_tab(index) }
	}
	origin := editor.navigation_location()
	if index >= 0 {
		if !editor.tabs[index].document.project_match_is_current(&result, &query, options) {
			// A reload can move the selected occurrence without changing
			// the count. Only the exact tab supplies results for this path.
			if exact_tab >= 0 {
				editor.project_search.confirm_default_match()
				editor.queue_stale_search_match(&result.path)
			} else {
				editor.report(project_match_changed_message)
			}
			return
		}
		editor.promote_preview_tab(index)
		editor.activate_tab(index)
	} else {
		// Validate before transferring ownership. A stale result must
		// leave its unsaved document in the search tab.
		if buffer >= 0 && !editor.project_search.buffers[buffer].document.project_match_is_current(&result, &query, options) {
			editor.report(project_match_changed_message)
			return
		}
		tab := editor.read_file_tab_with_buffer(target.clone(), false, buffer) or {
			editor.report(err.msg())
			return
		}
		if buffer < 0 && !tab.document.project_match_is_current(&result, &query, options) {
			drop_owned(tab)
			// Keep replacement rows attached to their original undo history.
			if editor.project_search.matches.any(it.path == result.path && it.replacement != none) {
				editor.report(project_match_changed_message)
				return
			}
			editor.project_search.confirm_default_match()
			editor.refresh_stale_search_file(target)
			editor.report(project_match_refresh_message)
			return
		}
		editor.insert_tab(tab, editor.tabs.len)
	}
	// Opening a result confirms the selection even if F5 is still looking
	// for the previous occurrence. Failed opens leave the refresh intact.
	editor.project_search.chosen = true
	// The selected range was validated above, but other matches may
	// have moved. Remember the selection before refreshing the file.
	if index < 0 { editor.recheck_opened_file(editor.active_tab) }
	editor.dismiss_prompt()
	editor.focus_document()
	editor.status = ''
	editor.go_to_location(result.location)
	active := editor.active_tab
	editor.tabs[active].document.select_range(result.range.start, result.range.end)
	editor.record_navigation(origin)
	editor.tabs[active].search_query = query
	editor.tabs[active].search_options = options
	editor.remember_recent_file(active)
}

fn (mut editor Editor) draw_project_search() ! {
	layout := editor.picker_layout(editor.project_search.selected, project_search_row_height)
	title := if editor.project_search.folder_label.len > 0 {
		'Find in Folder · ${editor.project_search.folder_label}'
	} else {
		'Find in Project'.to_owned()
	}
	defer { drop_owned(title) }
	editor.draw_picker_header(layout, &title)!
	end := imin(editor.project_search.matches.len, layout.first + layout.rows)
	for index in layout.first .. end {
		result := &editor.project_search.matches[index]
		y := layout.top + picker_rows_top + (index - layout.first) * layout.row_height
		if index == editor.project_search.selected {
			editor.window.fill_rect(editorplatform.Rect{ x: layout.left + 12, y: y, width: layout.width - 24, height: layout.row_height }, editor.theme.selection)!
		}
		path := '${result.path}:${result.location.line}:${result.location.column}'
		editor.window.draw_ui_text(&path, layout.left + 20, y + 2, 12, editor.theme.muted)!
		editor.window.draw_ui_text(&result.excerpt, layout.left + 20, y + 19, 13, editor.theme.foreground)!
	}
	editor.window.pop_clip()!
	count := editor.project_search.matches.len
	hint := if editor.prompt_text.len == 0 {
		'Type text to search'
	} else if editor.project_search_pending() {
		'Searching…'
	} else if count == 0 {
		'No matches     F5  Refresh'
	} else if editor.project_search.truncated() {
		'First ${project_search_limit} matches     ↑ ↓  Select     Enter  Open     F5  Refresh'
	} else {
		'${count} found     ↑ ↓  Select     Enter  Open     F5  Refresh     Esc  Close'
	}
	footer_top := layout.top + layout.height - 58
	whole_word, match_case := search_option_labels(editor.project_search_options, editorplatform.shortcut_modifier())
	editor.window.push_clip(editorplatform.Rect{ x: layout.left + 20, y: footer_top, width: fmax(1, layout.width - 40), height: 56 })!
	editor.window.draw_ui_text(&hint, layout.left + 20, footer_top + 3, 12, editor.theme.muted)!
	editor.window.draw_ui_text(&whole_word, layout.left + 20, footer_top + 21, 12, editor.theme.muted)!
	editor.window.draw_ui_text(&match_case, layout.left + 20, footer_top + 39, 12, editor.theme.muted)!
	editor.window.pop_clip()!
}

// included applies the filters' globs to a project-relative path, as
// Zed's include and exclude PathMatchers do: a comma-separated glob, or a
// path the file is in, matches.
fn (search &ProjectTextSearch) included(relative &string) bool {
	if !search.filters { return true }
	if search.include.trim_space().len > 0 && !path_matches_any(relative, &search.include) { return false }
	if search.exclude.trim_space().len > 0 && path_matches_any(relative, &search.exclude) { return false }
	return true
}

fn path_matches_any(relative &string, patterns &string) bool {
	for raw in patterns.split(',') {
		pattern := raw.trim_space().trim_right('/')
		if pattern.len == 0 { continue }
		if *relative == pattern || relative.starts_with(pattern + '/') { return true }
		if glob_matches(&pattern, relative, 0, 0) { return true }
	}
	return false
}

// glob_matches follows globset's defaults, which Zed's PathMatcher uses:
// `*` and `**` match any characters, path separators too, and `?` one.
// Borrow both strings across retries. Each branch advances only its offsets.
fn glob_matches(pattern &string, path &string, pattern_start int, path_start int) bool {
	mut p := pattern_start
	mut at := path_start
	for p < pattern.len {
		if (*pattern)[p] == `*` {
			stars_start := p
			for p < pattern.len && (*pattern)[p] == `*` { p++ }
			// `**/` can skip zero folders or resume after a separator.
			folders := p - stars_start == 2 && p < pattern.len && (*pattern)[p] == `/`
			if folders { p++ }
			for next in at .. path.len + 1 {
				if folders && next != at && (*path)[next - 1] != `/` { continue }
				if glob_matches(pattern, path, p, next) { return true }
			}
			return false
		}
		if at == path.len || ((*pattern)[p] != `?` && (*pattern)[p] != (*path)[at]) { return false }
		p++
		at++
	}
	return at == path.len
}
