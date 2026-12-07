// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import fuzzymatcher
import os
import sync.arc

pub struct FileMatch implements Copy {
pub:
	id    int
	score f64
}

pub struct FileSearch implements Owned {
pub mut:
	matches []FileMatch
mut:
	matcher   fuzzymatcher.Matcher
	cancel    arc.Atomic[bool] = arc.new_atomic(false)
	has_query bool
}

pub fn file_search(query &string) FileSearch {
	if query.len == 0 { return FileSearch{} }
	return FileSearch{
		matcher: fuzzymatcher.from_query(query, true, true)
		has_query: true
	}
}

// Scan shallow folders first. Keep the current directory listing between
// steps so an editor event can run between batches of filesystem calls.
pub struct ProjectFiles implements Owned {
pub:
	root string
mut:
	folders     []string
	next_folder int
	folder      string
	names       []string
	next_name   int
	files       []fuzzymatcher.StringCandidate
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
			.directory { files.folders << relative }
			.regular { files.files << fuzzymatcher.string_candidate(files.files.len, relative) }
			else {}
		}
	}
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
}
