// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.search.fuzzymatcher
import modules.search.fuzzynucleo
import os

pub struct FileMatch implements Copy {
pub:
	id    int
	score f64
pub mut:
	literal bool
}

pub struct FileSearch implements Owned {
pub mut:
	matches  []FileMatch
	location ?FileLocation
mut:
	// Zed 1.31.0's file finder ranks paths with nucleo through fuzzy_nucleo.
	query        ?fuzzynucleo.PathQuery
	has_query    bool
	literal_path string
}

pub fn (search &FileSearch) has_query() bool { return search.has_query }

pub fn file_search(query &string) FileSearch {
	if query.len == 0 { return FileSearch{} }
	mut search := FileSearch{ has_query: true }
	if parsed := parse_path_location(query) {
		pattern := (*query)[..parsed.path_end]
		search.query = fuzzynucleo.path_query(&pattern, .ignore)
		search.location = parsed.location
		search.literal_path = query.clone()
	} else {
		search.query = fuzzynucleo.path_query(query, .ignore)
	}
	return search
}

// file_query_path is a file query's path without a trailing line and
// column, valid or not, as Zed's path_query drops them.
pub fn file_query_path(query &string) string {
	mut end := query.len
	for _ in 0 .. 2 {
		colon := (*query)[..end].last_index(':') or { break }
		suffix := (*query)[colon + 1..end]
		if suffix.len == 0 || !suffix.bytes().all(it.is_digit() || it == `-`) { break }
		end = colon
	}
	return (*query)[..end].clone()
}

// Scan shallow folders first. Keep the current directory listing between
// steps so an editor event can run between batches of filesystem calls.
pub struct ProjectFiles implements Owned {
pub:
	root string
mut:
	folders      []string
	next_folder  int
	folder       string
	names        []string
	next_name    int
	files        []fuzzymatcher.StringCandidate
	// Both kinds skip duplicate scan results. Only recent files have a true value.
	seeded_paths map[string]bool
}

pub fn project_files(root string) !ProjectFiles {
	mut names := read_project_names(&root)!
	names.sort()
	return ProjectFiles{ root: root, names: names }
}

pub fn (files &ProjectFiles) scanning() bool {
	return files.next_name < files.names.len || files.next_folder < files.folders.len
}

pub fn (files &ProjectFiles) len() int { return files.files.len }

pub fn (files &ProjectFiles) relative_path(id int) string { return files.files[id].text.clone() }

// has_path compares a candidate without allocating a copy of its path.
pub fn (files &ProjectFiles) has_path(id int, relative &string) bool {
	return files.files[id].text == *relative
}

// is_recent reports whether a file came from the recently opened paths.
pub fn (files &ProjectFiles) is_recent(id int) bool { return files.seeded_paths[files.files[id].text] }

pub fn (files &ProjectFiles) path_relative_to_root(path &string) ?string {
	return project_relative_path(&files.root, path)
}

pub fn (mut files ProjectFiles) seed_recent_paths(paths &[]string) {
	for index := paths.len - 1; index >= 0; index-- {
		path := &(*paths)[index]
		relative := files.path_relative_to_root(path) or { continue }
		if relative in files.seeded_paths || !visible_recent_file(path, &relative) {
			drop_owned(relative)
			continue
		}
		files.seeded_paths[relative.clone()] = true
		files.files << fuzzymatcher.string_candidate(files.files.len, relative)
	}
}

// An open buffer can share its former file path with a new directory.
pub fn (mut files ProjectFiles) seed_buffer_path(path &string) {
	relative := files.path_relative_to_root(path) or { return }
	if relative in files.seeded_paths || !visible_file_path(&relative) {
		drop_owned(relative)
		return
	}
	files.seeded_paths[relative.clone()] = false
	files.files << fuzzymatcher.string_candidate(files.files.len, relative)
}

pub fn (files &ProjectFiles) is_buffer_only(relative &string) bool {
	recent := files.seeded_paths[*relative] or { return false }
	return !recent
}

fn visible_file_path(relative &string) bool {
	parts := relative.split(os.path_separator)
	defer { drop_owned(parts) }
	for index in 0 .. parts.len {
		if !visible_project_name(&parts[index]) { return false }
	}
	return true
}

fn visible_recent_file(path &string, relative &string) bool {
	if !visible_file_path(relative) { return false }
	// A formerly local ancestor may have been replaced with a symlink.
	return project_entry_type(path) == .regular && is_canonical_path(path)
}

// A stored document path may now resolve elsewhere through a replacement link.
pub fn is_canonical_path(path &string) bool {
	canonical := os.real_path(*path)
	defer { unsafe { canonical.free() } }
	return canonical == *path
}

pub fn (mut files ProjectFiles) scan(budget int) {
	for _ in 0 .. budget {
		if files.next_name >= files.names.len {
			if files.next_folder >= files.folders.len { return }
			files.folder = files.folders[files.next_folder].clone()
			files.next_folder++
			directory := os.join_path(files.root, files.folder)
			files.names = read_project_names(&directory) or { []string{} }
			files.names.sort()
			files.next_name = 0
			continue
		}
		name := &files.names[files.next_name]
		files.next_name++
		if !visible_project_name(name) { continue }
		relative := os.join_path(files.folder, *name)
		path := os.join_path(files.root, relative)
		match project_entry_type(&path) {
			// A seeded tab must not hide the replacement folder's contents.
			.directory { files.folders << relative }
			.regular {
				if relative in files.seeded_paths {
					drop_owned(relative)
					continue
				}
				files.files << fuzzymatcher.string_candidate(files.files.len, relative)
			}
			else {}
		}
	}
}

// positions returns the query's matched byte positions in a file's
// relative path, for highlights, or none without a match.
pub fn (mut search FileSearch) positions(files &ProjectFiles, id int) []int {
	if !search.has_query { return []int{} }
	mut query := search.query or { return []int{} }
	found := query.match_path(&files.files[id].text) or { return []int{} }
	search.query = query
	return found.positions.clone()
}

pub fn (mut search FileSearch) match_batch(files &ProjectFiles, first int, end int) {
	search.matches.clear()
	if !search.has_query {
		for id in first .. end { search.matches << FileMatch{ id: id } }
		return
	}
	mut query := search.query or { return }
	bag := query.bag()
	for id in first .. end {
		candidate := unsafe { &files.files[id] }
		if !candidate.bag.is_superset(bag) { continue }
		found := query.match_path(&candidate.text) or { continue }
		search.matches << FileMatch{ id: candidate.id, score: found.score }
	}
	search.query = query
	if search.literal_path.len == 0 { return }
	// An exact filename may have a suffix that looks like a location.
	for mut found in search.matches {
		path := &files.files[found.id].text
		start := path.len - search.literal_path.len
		found.literal = path.ends_with(search.literal_path)
			&& (start == 0 || (*path)[start - 1] == os.path_separator[0])
	}
}
