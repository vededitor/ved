// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/project_bookmarks/src/project_bookmarks.rs.
module projectbookmarks

import sync.arc

/// Toggles the project bookmarks search.
pub struct Registration {
pub:
	action     string = 'project_bookmarks::Toggle'
	preview    bool   = true
	reopenable bool
}

pub fn register_actions() Registration { return Registration{} }

pub struct WorkspaceToken {
pub:
	id u64
}

pub struct ProjectToken {
pub:
	id u64
}

// The buffer adapter resolves external stable anchors to snapshot byte offsets.
pub struct Anchor {
pub:
	offset int
}

pub struct Buffer {
pub:
	id           u64
	text         string
	path         string
	rooted_path  string
	file_present bool
	worktree_id  u64
}

pub struct Bookmark {
pub:
	label  string
	path   string
	buffer arc.Arc[Buffer]
	anchor Anchor
}

pub struct BookmarkSet {
pub:
	values []Bookmark
}

pub struct Candidate {
pub:
	id    int
	label string
}

pub struct FuzzyMatch {
pub:
	candidate_id int
	text         string
	positions    []int
}

pub type Matcher = fn (candidates &[]Candidate, query &string) ![]FuzzyMatch
pub type LoadBookmarks = fn (project &ProjectToken, forget_failed_paths bool) ![]Bookmark

pub fn unavailable_loader(_ &ProjectToken, _ bool) ![]Bookmark {
	return error('BookmarkStore adapter is not connected')
}

pub fn unavailable_matcher(_ &[]Candidate, _ &string) ![]FuzzyMatch {
	return error('fuzzy_nucleo.match_strings adapter is not connected')
}

pub struct Match {
	display_path string
	label        string
	buffer       arc.Arc[Buffer]
	positions    []int
	anchor       Anchor
	line_number  int
}

pub struct Delegate {
	workspace arc.Weak[WorkspaceToken]
	project   arc.Arc[ProjectToken]
	bookmarks arc.Arc[BookmarkSet]
mut:
	selected_match_index int
	matches              []Match
	dismiss_events       int
}

pub struct Labels {
pub:
	label               string
	positions           []int
	display_path        string
	line_suffix         string
	path_truncate_start bool = true
	path_small_muted    bool = true
	line_placeholder    bool = true
}

pub struct MatchView {
pub:
	id              int
	selected        bool
	icon            string = 'Bookmark'
	icon_small_info bool   = true
	sparse          bool   = true
	inset           bool   = true
	label_truncated bool   = true
	labels          Labels
}

pub struct Point {
pub:
	row    int
	column int
}

pub struct OpenRequest {
pub:
	workspace_id u64
	buffer_id    u64
	focus        bool
	activate     bool = true
	reuse        bool = true
	show         bool = true
	point        Point
}

pub type OpenEditor = fn (request &OpenRequest) !

pub fn unavailable_opener(_ &OpenRequest) ! {
	return error('workspace.open_project_item adapter is not connected')
}

pub struct PreviewUpdate {
pub:
	buffer       arc.Arc[Buffer]
	start_anchor Anchor
	end_anchor   Anchor
	range_start  int
	range_end    int
}

pub fn new_delegate(workspace arc.Weak[WorkspaceToken], project arc.Arc[ProjectToken], load LoadBookmarks) Delegate {
	// The executor resolves one shared load task. Failed loads become empty.
	values := load(project.get(), true) or { []Bookmark{} }
	return Delegate{ workspace: workspace, project: project, bookmarks: arc.new(BookmarkSet{values}) }
}

pub fn (d &Delegate) labels_for_match(m &Match) Labels {
	return Labels{ label: m.label.clone(), positions: m.positions.clone(), display_path: m.display_path.clone(), line_suffix: ':${m.line_number}' }
}

pub fn name() string { return 'bookmarks' }

pub fn (d &Delegate) match_count() int { return d.matches.len }

pub fn (d &Delegate) selected_index() int { return d.selected_match_index }

pub fn (mut d Delegate) set_selected_index(index int) { d.selected_match_index = index }

pub fn (d &Delegate) placeholder_text() string { return 'Search for a bookmark...' }

pub struct MatchTask {
	query     string
	bookmarks arc.Arc[BookmarkSet]
}

pub fn (d &Delegate) update_matches(query string) MatchTask {
	return MatchTask{query, d.bookmarks.clone()}
}

pub fn (task MatchTask) run(mut d Delegate, visible_worktrees &[]u64, matcher Matcher) ! {
	mut candidates := []Candidate{}
	for i, b in task.bookmarks.get().values { candidates << Candidate{i, b.label.clone()} }
	matches := matcher(&candidates, &task.query)!
	mut unique := map[u64]bool{}
	for id in visible_worktrees { unique[*id] = true }
	multiple := unique.len > 1
	mut results := []Match{}
	for mat in matches {
		if mat.candidate_id < 0 || mat.candidate_id >= task.bookmarks.get().values.len { continue }
		b := &task.bookmarks.get().values[mat.candidate_id]
		buffer := b.buffer.get()
		include_root := multiple || buffer.worktree_id !in unique
		display_path := if buffer.file_present {
			if include_root { buffer.rooted_path.clone() } else { buffer.path.clone() }
		} else {
			b.path.clone()
		}
		point := point_for_anchor(buffer, b.anchor)
		results << Match{ display_path: display_path, label: mat.text.clone(), positions: mat.positions.clone(), buffer: b.buffer.clone(), anchor: b.anchor, line_number: point.row + 1 }
	}
	d.matches = results
	d.selected_match_index = 0
}

pub fn (mut d Delegate) confirm(secondary bool, open OpenEditor) !bool {
	workspace := d.workspace.upgrade() or { return false }
	if d.selected_match_index < 0 || d.selected_match_index >= d.matches.len { return false }
	selected := &d.matches[d.selected_match_index]
	request := OpenRequest{ workspace_id: workspace.get().id, buffer_id: selected.buffer.get().id, focus: !secondary, point: point_for_anchor(selected.buffer.get(), selected.anchor) }
	open(&request)!
	d.dismiss_events++
	return true
}

pub fn (mut d Delegate) dismissed() {}

pub fn (d &Delegate) dismiss_count() int { return d.dismiss_events }

pub fn (d &Delegate) render_match(index int, selected bool) ?MatchView {
	if index < 0 || index >= d.matches.len { return none }
	return MatchView{ id: index, selected: selected, labels: d.labels_for_match(&d.matches[index]) }
}

pub fn (d &Delegate) try_get_preview_data_for_match() ?PreviewUpdate {
	if d.selected_match_index < 0 || d.selected_match_index >= d.matches.len { return none }
	selected := &d.matches[d.selected_match_index]
	buffer := selected.buffer.get()
	offset := clipped_offset(buffer, selected.anchor.offset)
	point := point_for_anchor(buffer, selected.anchor)
	return PreviewUpdate{ buffer: selected.buffer.clone(), start_anchor: Anchor{offset_for_row(buffer, point.row)}, end_anchor: Anchor{offset_for_row(buffer, point.row + 1)}, range_start: offset, range_end: offset }
}

fn clipped_offset(buffer &Buffer, offset int) int {
	return if offset < 0 {
		0
	} else if offset > buffer.text.len {
		buffer.text.len
	} else {
		offset
	}
}

fn point_for_anchor(buffer &Buffer, anchor Anchor) Point {
	end := clipped_offset(buffer, anchor.offset)
	mut row := 0
	mut start := 0
	for i in 0 .. end {
		if buffer.text[i] == `\n` {
			row++
			start = i + 1
		}
	}
	return Point{row, end - start}
}

fn offset_for_row(buffer &Buffer, row int) int {
	if row <= 0 { return 0 }
	mut current := 0
	for i in 0 .. buffer.text.len {
		if buffer.text[i] == `\n` {
			current++
			if current == row { return i + 1 }
		}
	}
	return buffer.text.len
}
