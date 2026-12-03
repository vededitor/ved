// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Rust input.rs translated to V ownership mode.
module editorinput

import sync.arc

pub struct Range implements Copy {
pub mut:
	start int
	end   int
}

pub fn (r Range) is_empty() bool { return r.start == r.end }

pub fn (r Range) contains(other Range) bool { return r.start <= other.start && r.end >= other.end }

pub struct Point implements Copy {
pub mut:
	row    int
	column int
}

pub enum Bias {
	left
	right
}

pub struct Anchor implements Copy {
pub:
	offset int
	bias   Bias
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct Selection implements Copy {
pub mut:
	id              u64
	start           int
	end             int
	reversed        bool
	horizontal_goal ?f64
}

pub fn (s Selection) head() int { return if s.reversed { s.start } else { s.end } }

pub fn (s Selection) tail() int { return if s.reversed { s.end } else { s.start } }

pub fn (s Selection) range() Range { return Range{s.start, s.end} }

pub fn (s Selection) is_empty() bool { return s.start == s.end }

pub fn (mut s Selection) set_head(offset int) {
	tail := s.tail()
	s.start = min(tail, offset)
	s.end = max(tail, offset)
	s.reversed = offset < tail
	s.horizontal_goal = none
}

// Arc<str> clones share an allocation; they never copy the inserted payload.
pub struct Text implements Owned, IClone, Drop {
	data arc.Arc[string]
}

pub fn text(value string) Text { return Text{ data: arc.new(value) } }

pub fn (s &Text) clone() Text { return Text{ data: s.data.clone() } }

pub fn (s &Text) copy_string() string { return s.data.get().clone() }

pub fn (s &Text) len() int { return s.data.get().len }

pub fn (s &Text) strong_count() u64 { return s.data.strong_count() }

@[markused]
pub fn (mut s Text) drop() { s.data.drop() }

pub struct BracketPair implements IClone {
pub:
	start    string
	end      string
	close    bool = true
	surround bool = true
	newline  bool
	enabled  bool = true
}

pub struct BlockComment implements IClone {
pub:
	start    string
	end      string
	prefix   string
	tab_size int
}

pub struct TaskList implements IClone {
pub:
	prefixes     []string
	continuation string
}

pub struct OrderedList implements IClone {
pub:
	pattern string
	format  string
}

pub enum IndentKind {
	space
	tab
}

pub struct Indent implements Copy {
pub mut:
	len  int
	kind IndentKind
}

pub fn (i Indent) chars() string {
	return if i.kind == .space { ' '.repeat(i.len) } else { '\t'.repeat(i.len) }
}

pub fn (i Indent) outdent_len(tab_size int) int {
	if i.kind == .tab { return 1 }
	size := max(1, tab_size)
	return if i.len % size == 0 { size } else { i.len % size }
}

pub enum Autoindent {
	disabled
	each_line
	preserve_single_line
	block
}

pub enum LanguageAutoindent {
	disabled
	keep_indent
	syntax_aware
}

pub struct Language implements IClone {
pub:
	brackets                            []BracketPair
	line_comments                       []string
	block_comment                       ?BlockComment
	documentation_comment               ?BlockComment
	task_lists                          []TaskList
	unordered_lists                     []string
	ordered_lists                       []OrderedList
	use_autoclose                       bool = true
	use_auto_surround                   bool = true
	always_treat_brackets_as_autoclosed bool
	extend_comment_on_newline           bool               = true
	extend_list_on_newline              bool               = true
	auto_indent                         LanguageAutoindent = .syntax_aware
	tab_size                            int                = 4
	comment_scope                       bool
	// Exact language classifiers are external. This set configures the usual
	// should_autoclose_before result when constructing the snapshot.
	autoclose_before string = ' \t\r\n)]}>,;:'
	classifier_id    u64
}

pub struct LanguageRegion implements IClone {
pub:
	range    Range
	language Language
}

// A flattened MultiBuffer snapshot retains the exact excerpt-to-buffer map.
pub struct BufferSpan implements Copy {
pub:
	range        Range
	buffer_id    u64
	buffer_start int
	buffer_len   int
	editable     bool = true
}

pub struct SyntaxPair implements Copy {
pub:
	open         Range
	close        Range
	newline_only bool
}

pub struct LineIndent implements Copy {
pub:
	row    int
	indent Indent
}

pub struct ClosingIndent implements Copy {
pub:
	position int
	indent   Indent
}

pub struct Snapshot implements IClone {
pub:
	text              string
	spans             []BufferSpan
	languages         []LanguageRegion
	syntax_pairs      []SyntaxPair
	syntax_ancestors  []Range
	suggested_indents []LineIndent
	closing_indents   []ClosingIndent
	read_only         bool
	version           u64
}

pub struct AutocloseRegion implements IClone {
pub mut:
	selection_id u64
	range        Range
	pair         BracketPair
	valid        bool = true
}

pub struct LinkedRangeSet implements IClone {
pub:
	buffer_id u64
	base      Range
	linked    []Range
}

pub struct BufferRange implements Copy {
pub:
	buffer_id u64
	range     Range
}

pub struct Edit implements IClone {
pub:
	range Range
	text  Text
	// Zero denotes the flattened multi-buffer; other IDs address linked buffers.
	buffer_id u64
	// Origin revision of underlying-buffer ranges, resolved by the adapter.
	source_version ?u64
}

pub struct EditRequest implements Owned {
pub:
	edits         []Edit
	anchors       []Anchor
	autoindent    Autoindent
	non_coalesce  bool
	linked_ranges []LinkedRangeSet
}

pub struct EditResult implements Owned {
pub:
	snapshot      Snapshot
	resolved      []int
	linked_ranges []LinkedRangeSet
}

pub struct SelectionPlan implements Copy {
	selection Selection
	start     Anchor
	end       Anchor
	delta     int
}

pub struct NewAutoclose implements IClone {
	anchor       Anchor
	delta        int
	selection_id u64
	pair         BracketPair
}

pub struct DeleteAction implements Copy {
pub:
	ignore_newlines bool
	ignore_brackets bool
}

pub enum Movement {
	previous_word
	previous_subword
	next_word
	next_subword
}

pub struct ToggleComments implements Copy {
pub:
	ignore_indent       bool
	comment_empty_lines bool
	advance_downwards   bool
}

pub struct InsertSnippet implements IClone {
pub:
	snippet  ?string
	language ?string
	name     ?string
}

pub struct Utf16Selection implements Copy {
pub:
	range    Range
	reversed bool
}

pub struct Bounds implements Copy {
pub:
	x      f64
	y      f64
	width  f64
	height f64
}

pub struct Layout implements Copy {
pub:
	em_width     f64
	em_advance   f64
	line_height  f64
	gutter_width f64
	scroll_x     f64
	scroll_y     f64
}

pub struct DisplayPosition implements Copy {
pub:
	row int
	x   f64
}

pub struct NewlineConfig implements IClone {
pub mut:
	kind                         NewlineKind
	additional_indent            Indent
	extra_line_additional_indent ?Indent
	prevent_auto_indent          bool
	continuation                 string
}

pub enum NewlineKind {
	// Insert a newline with optional indentation and a second blank line.
	newline
	// Remove an empty top-level list marker.
	clear_current_line
	// Outdent an empty nested item and retain its continuation marker.
	unindent_current_line
}

pub struct Editor implements Owned {
pub mut:
	snapshot                        Snapshot
	selections                      []Selection
	newest_selection_id             u64
	input_enabled                   bool       = true
	expects_character_input         bool       = true
	autoindent_mode                 Autoindent = .each_line
	use_autoclose                   bool       = true
	use_auto_surround               bool       = true
	auto_replace_emoji_shortcode    bool
	extend_comment_on_newline       bool = true
	extend_list_on_newline          bool = true
	autoclose_regions               []AutocloseRegion
	linked_edit_ranges              []LinkedRangeSet
	marked_ranges                   ?[]Range
	pending_ranges                  ?[]Range
	ime_transaction                 ?u64
	focused                         bool = true
	single_line                     bool
	hard_wrap                       bool
	has_active_edit_prediction      bool
	show_edit_predictions_in_menu   bool
	auto_signature_help             bool
	show_signature_help_after_edits bool
mut:
	host              Host
	temporary_ranges  []Range
	transaction_depth int
	transaction_id    ?u64
}

pub fn new_editor(snapshot Snapshot, selections []Selection, host Host) Editor {
	$if !ownership ? {
		$compile_error('editorinput requires V -ownership')
	}
	mut newest := u64(0)
	for selection in selections { if selection.id > newest { newest = selection.id } }
	return Editor{ snapshot: snapshot, selections: selections, newest_selection_id: newest, host: host }
}

fn min(a int, b int) int { return if a < b { a } else { b } }

fn max(a int, b int) int { return if a > b { a } else { b } }

pub struct OptionalTicket {
pub:
	value ?u64
}
