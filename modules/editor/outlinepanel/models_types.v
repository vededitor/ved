// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import modules.project.gitstore

pub type GitSummary = gitstore.GitSummary
pub type FileStatus = gitstore.FileStatus

pub const search_match_context_size = 40
pub const truncated_context_mark = '…'

pub enum AnchorKind {
	normal
	minimum
	maximum
}

// Native anchor identity is separate from coordinates in a captured snapshot.
// The host supplies offset and excerpt projections; these IDs do not guess a
// CRDT position or create a native anchor from an integer offset.
pub struct Anchor {
pub mut:
	id         u64
	buffer_id  u64
	excerpt_id u64
	kind       AnchorKind
}

pub struct AnchorRange {
pub mut:
	start Anchor
	end   Anchor
}

pub struct OffsetRange {
pub mut:
	start int
	end   int
}

pub struct ExcerptRange {
pub mut:
	context AnchorRange
	primary AnchorRange
}

pub struct HighlightRange implements IClone {
pub mut:
	range OffsetRange
	style HighlightStyle
}

pub struct Outline implements IClone {
pub mut:
	depth                 int
	range                 AnchorRange
	selection_range       AnchorRange
	source_range_for_text AnchorRange
	text                  string
	highlight_ranges      []HighlightRange
	name_ranges           []OffsetRange
	body_range            ?AnchorRange
	annotation_range      ?AnchorRange
}

pub struct StringMatch implements IClone {
pub mut:
	candidate_id int
	score        f64
	positions    []int
	text         string @[json: 'string']
}

pub struct StringMatchCandidate implements IClone {
pub mut:
	id   int
	text string
}

pub enum SelectedEntryKind {
	none
	invalidated
	valid
}

pub struct SelectedEntry implements IClone {
pub mut:
	kind  SelectedEntryKind
	entry ?PanelEntry
	index int
}

pub struct FsChildren {
pub mut:
	files int
	dirs  int
}

pub enum CachedEntriesUpdate {
	entries
	contents
}

pub struct CachedEntry implements IClone {
pub mut:
	depth        int
	string_match ?StringMatch
	entry        PanelEntry
}

pub enum CollapsedEntryKind {
	dir
	file
	external_file
	excerpt
	outline
}

pub struct CollapsedEntry implements IClone {
pub mut:
	kind        CollapsedEntryKind
	worktree_id u64
	buffer_id   u64
	path        string
	excerpt     ExcerptRange
	range       AnchorRange
}

pub enum OutlineStateKind {
	not_fetched
	outlines
	invalidated
}

pub struct OutlineState implements IClone {
pub mut:
	kind  OutlineStateKind
	items []Outline
}

pub struct BufferOutlines implements IClone {
pub mut:
	excerpts []ExcerptRange
	outlines OutlineState
}

pub struct IndexedOutline implements IClone {
pub mut:
	outline      Outline
	ranked_range OffsetRange
	collapsed    bool
}

pub struct ExcerptOutlines implements IClone {
pub mut:
	excerpt           ExcerptRange
	ranked_range      OffsetRange
	expanded          bool
	visible           []Outline
	children_to_cache []int
}

pub struct FoldedDirsEntry implements IClone {
pub mut:
	worktree_id     u64
	first_buffer_id u64
	entries         []FsEntryPath
}

pub enum PanelEntryKind {
	fs
	folded_dirs
	outline
	search
}

pub struct PanelEntry implements IClone {
pub mut:
	kind    PanelEntryKind
	fs      FsEntry
	folded  FoldedDirsEntry
	outline OutlineEntry
	search  SearchEntry
}

pub enum SearchKind {
	project
	buffer
}

pub struct SearchEntry {
pub mut:
	match_range    AnchorRange
	kind           SearchKind
	render_data_id u64
}

pub struct SearchMatch {
pub mut:
	range          AnchorRange
	render_data_id u64
}

pub struct SearchData implements IClone {
pub mut:
	context_range        AnchorRange
	context_text         string
	truncated_left       bool
	truncated_right      bool
	search_match_indices []OffsetRange
	highlights_data_id   u64
}

pub struct SearchPrecomputed implements IClone {
pub mut:
	multi_buffer_snapshot MultiBufferSnapshot
	matches_by_buffer     map[u64][]SearchMatch
	folded_buffers        map[u64]bool
}

pub struct HighlightArguments implements IClone {
pub mut:
	multi_buffer_snapshot MultiBufferSnapshot
	match_range           AnchorRange
	render_data_id        u64
}

pub struct SearchCache implements IClone {
pub mut:
	next_id          u64 = 1
	data_by_id       map[u64]SearchData
	highlights_by_id map[u64][]HighlightRange
}

pub struct SearchState implements IClone {
pub mut:
	kind                  SearchKind
	query                 string
	matches               []SearchMatch
	theme                 map[u32]HighlightStyle
	highlight_queue       []HighlightArguments
	highlight_waiting     ?u64
	pending_notifications int
	closed                bool
}

pub enum ItemsDisplayModeKind {
	outline
	search
}

pub struct ItemsDisplayMode implements IClone {
pub mut:
	kind   ItemsDisplayModeKind
	search SearchState
}

pub enum OutlineEntryKind {
	excerpt
	outline
}

pub struct OutlineEntry implements IClone {
pub mut:
	kind    OutlineEntryKind
	excerpt ExcerptRange
	outline Outline
}

pub struct FsEntryPath implements IClone {
pub mut:
	path        string
	git_summary GitSummary
	is_ignored  bool
}

pub struct FsEntryFile implements IClone {
pub mut:
	worktree_id u64
	entry       FsEntryPath
	buffer_id   u64
	excerpts    []ExcerptRange
	is_deleted  bool
}

pub struct FsEntryDirectory implements IClone {
pub mut:
	worktree_id     u64
	first_buffer_id u64
	entry           FsEntryPath
}

pub struct FsEntryExternalFile implements IClone {
pub mut:
	buffer_id u64
	excerpts  []ExcerptRange
}

pub enum FsEntryKind {
	external_file
	directory
	file
}

pub struct FsEntry implements IClone {
pub mut:
	kind          FsEntryKind
	file          FsEntryFile
	directory     FsEntryDirectory
	external_file FsEntryExternalFile
}

pub enum DiskState {
	deleted
	historic
	present
	new_file
}

pub struct DiskStateData {
pub mut:
	kind        DiskState
	was_deleted bool
}

pub struct DirectoryElementId implements IClone {
pub mut:
	name        string
	worktree_id u64
}

pub fn (a &Anchor) key() string { return '${int(a.kind)}:${a.buffer_id}:${a.excerpt_id}:${a.id}' }

pub fn (r &AnchorRange) key() string { return r.start.key() + '/' + r.end.key() }

pub fn (e &ExcerptRange) key() string { return e.context.key() + '|' + e.primary.key() }

pub fn (r &OffsetRange) contains(position int) bool {
	return r.start <= position && position < r.end
}

pub fn outline_child_key(range AnchorRange, depth int) string { return '${range.key()}@${depth}' }

pub fn (entry &CollapsedEntry) key() string {
	return match entry.kind {
		.dir { 'dir:${entry.worktree_id}:${entry.path.len}:${entry.path}' }
		.file { 'file:${entry.worktree_id}:${entry.buffer_id}' }
		.external_file { 'external:${entry.buffer_id}' }
		.excerpt { 'excerpt:${entry.excerpt.key()}' }
		.outline { 'outline:${entry.range.key()}' }
	}
}

// Native fuzzy positions are UTF-8 byte offsets. Adjacent matched characters
// form one range; their encoded lengths can exceed one byte.
pub fn (m &StringMatch) ranges() []OffsetRange {
	mut ranges := []OffsetRange{}
	mut position := 0
	for position < m.positions.len {
		start := m.positions[position]
		position++
		char_len := m.char_len_at_index(start) or {
			eprintln('Invariant violation: Index ${start} out of range or not on a utf-8 boundary in string ${m.text}')
			break
		}
		mut end := start + char_len
		mut valid := true
		for position < m.positions.len && end == m.positions[position] {
			length := m.char_len_at_index(end) or {
				eprintln('Invariant violation: Index ${end} out of range or not on a utf-8 boundary in string ${m.text}')
				valid = false
				break
			}
			end += length
			position++
		}
		if !valid { break }
		ranges << OffsetRange{ start: start, end: end }
	}
	return ranges
}

// Gets the byte length of the UTF-8 character at a byte offset. An index
// outside the string or inside a multibyte character has no character length.
fn (m &StringMatch) char_len_at_index(index int) ?int {
	if index < 0 || index >= m.text.len || (m.text[index] & 0xc0) == 0x80 {
		return none
	}
	length := utf8_char_len(m.text[index])
	if index + length > m.text.len { return none }
	return length
}
