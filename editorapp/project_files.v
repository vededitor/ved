// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import fuzzymatcher
import os
import sync.arc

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
	matcher      fuzzymatcher.Matcher
	cancel       arc.Atomic[bool] = arc.new_atomic(false)
	has_query    bool
	literal_path string
}

pub fn (search &FileSearch) has_query() bool { return search.has_query }

pub fn file_search(query &string) FileSearch {
	if query.len == 0 { return FileSearch{} }
	mut search := FileSearch{ has_query: true }
	if parsed := parse_path_location(query) {
		pattern := (*query)[..parsed.path_end]
		search.matcher = fuzzymatcher.from_query(&pattern, true, true)
		search.location = parsed.location
		search.literal_path = query.clone()
	} else {
		search.matcher = fuzzymatcher.from_query(query, true, true)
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

// is_recent reports whether a file came from the recently opened paths.
pub fn (files &ProjectFiles) is_recent(id int) bool { return files.files[id].text in files.seeded_paths }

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

fn visible_recent_file(path &string, relative &string) bool {
	parts := relative.split(os.path_separator)
	defer { drop_owned(parts) }
	for index in 0 .. parts.len {
		if !visible_project_name(&parts[index]) { return false }
	}
	// A formerly local ancestor may have been replaced with a symlink.
	if project_entry_type(path) != .regular { return false }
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
		if relative in files.seeded_paths {
			drop_owned(relative)
			continue
		}
		path := os.join_path(files.root, relative)
		match project_entry_type(&path) {
			.directory { files.folders << relative }
			.regular { files.files << fuzzymatcher.string_candidate(files.files.len, relative) }
			else {}
		}
	}
}

struct PositionsResult {
	positions []int
}

// positions returns the query's matched byte positions in a file's
// relative path, for highlights, or none without a match.
pub fn (mut search FileSearch) positions(files &ProjectFiles, id int) []int {
	if !search.has_query { return []int{} }
	empty_prefix := []rune{}
	mut found := []PositionsResult{}
	search.matcher.match_candidates[fuzzymatcher.StringCandidate, PositionsResult](&empty_prefix, &empty_prefix,
		&files.files[id..id + 1], mut found, &search.cancel, fn (_ &fuzzymatcher.StringCandidate, _ f64, positions &[]int) PositionsResult {
		return PositionsResult{ positions: positions.clone() }
	})
	result := if found.len > 0 { found[0].positions.clone() } else { []int{} }
	drop_owned(found)
	return result
}

pub fn (mut search FileSearch) match_batch(files &ProjectFiles, first int, end int) {
	search.matches.clear()
	if !search.has_query {
		for id in first .. end { search.matches << FileMatch{ id: id } }
		return
	}
	empty_prefix := []rune{}
	search.matcher.match_candidates[fuzzymatcher.StringCandidate, FileMatch](&empty_prefix, &empty_prefix,
		&files.files[first..end], mut search.matches, &search.cancel, fn (candidate &fuzzymatcher.StringCandidate, score f64, _ &[]int) FileMatch {
		return FileMatch{ id: candidate.id, score: score }
	})
	if search.literal_path.len == 0 { return }
	// An exact filename may have a suffix that looks like a location.
	for mut found in search.matches {
		path := &files.files[found.id].text
		start := path.len - search.literal_path.len
		found.literal = path.ends_with(search.literal_path)
			&& (start == 0 || (*path)[start - 1] == os.path_separator[0])
	}
}
