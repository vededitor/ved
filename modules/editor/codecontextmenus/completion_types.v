// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed code_context_menus.rs.
module codecontextmenus

import sync.arc

pub const menu_gap = f32(4)
pub const menu_aside_x_padding = f32(16)
pub const menu_aside_min_width = f32(260)
pub const menu_aside_max_width = f32(500)
pub const completion_menu_min_width = f32(280)
pub const completion_menu_max_width = f32(540)
pub const code_action_menu_min_width = f32(220)
pub const code_action_menu_max_width = f32(540)

pub struct Anchor implements Copy {
pub mut:
	id u64
}

pub struct AnchorRange implements Copy {
pub mut:
	start Anchor
	end   Anchor
}

pub struct IndexRange implements Copy {
pub mut:
	start int
	end   int
}

pub struct Offset implements Copy {
pub mut:
	x f32
	y f32
}

pub struct CodeLabel implements Owned, IClone, Drop {
pub mut:
	native       []ActionHandle
	text         string
	filter_range ByteRange
	highlights   []Highlight
}

pub fn (label &CodeLabel) filter_text() string {
	return label.text[label.filter_range.start..label.filter_range.end]
}

pub enum CompletionSourceKind {
	custom
	lsp
	dap
}

pub enum DocumentationKind {
	none
	single_line
	multiline_markdown
	multiline_plain_text
	single_and_multiline_plain_text
	noninteractive_markdown
	undocumented
}

pub struct Documentation implements Owned, IClone, Drop {
pub mut:
	kind       DocumentationKind
	text       string
	plain_text []string
}

pub struct CompletionGroup implements Owned, IClone {
pub mut:
	id    string
	label []string
}

pub struct SnippetKey implements Copy {
pub mut:
	first  u64
	second u64
}

pub struct Completion implements Owned, IClone, Drop {
pub mut:
	replace_range             AnchorRange
	new_text                  string
	label                     CodeLabel
	filter_text               string
	match_start               ?Anchor
	snippet_deduplication_key ?SnippetKey
	icon_path                 []string
	icon_color                ?Color
	color                     ?Color
	documentation             Documentation
	source_kind               CompletionSourceKind
	kind                      ?int
	deprecated                bool
	sort_text                 []string
	sort_kind                 int = 4
	sort_label                string
	group                     []CompletionGroup
	native                    []ActionHandle
}

pub fn (completion &Completion) is_snippet_kind() bool {
	return completion.source_kind == .lsp && completion.kind == ?int(15)
}

pub enum SnippetSortOrder {
	top
	bottom
	inline
	none
}

pub enum MenuSourceKind {
	normal
	snippets_only
	snippet_choices
	words
}

pub struct CompletionsMenuSource implements Copy {
pub mut:
	kind             MenuSourceKind
	ignore_threshold bool
}

pub struct CompletionDisplayOptions implements Copy {
pub mut:
	dynamic_width bool
}

pub enum EntryKind {
	match_entry
	divider
	group_header
}

pub struct CompletionMenuEntry implements Owned, IClone {
pub mut:
	kind    EntryKind
	matches []StringMatch
	label   string
}

pub fn match_entry(value StringMatch) CompletionMenuEntry {
	return CompletionMenuEntry{ matches: [value] }
}

pub fn (entry &CompletionMenuEntry) as_match() ?StringMatch {
	if entry.kind == .match_entry && entry.matches.len > 0 { return entry.matches[0].clone() }
	return none
}

pub fn (entry &CompletionMenuEntry) is_selectable() bool { return entry.kind == .match_entry }

pub struct StringMatchCandidate implements Owned, IClone {
pub mut:
	id     u64
	string string
}

pub struct CandidateBatch implements Owned, IClone {
pub mut:
	query_start ?Anchor
	candidates  []StringMatchCandidate
}

pub struct CandidateBatches implements Owned, IClone {
pub mut:
	values []CandidateBatch
}

pub struct Candidates implements Owned, IClone {
pub mut:
	values []StringMatchCandidate
}

pub struct MatchSlot implements Owned, IClone {
pub mut:
	values []StringMatch
}

pub struct LabelMatches implements Owned, IClone, Drop {
pub mut:
	values []MatchSlot
}

pub struct Completions implements Owned, IClone, Drop {
pub mut:
	values []Completion
}

pub struct Entries implements Owned, IClone, Drop {
pub mut:
	values []CompletionMenuEntry
}

pub struct LastRange implements Owned, IClone {
pub mut:
	values []IndexRange
}

pub struct CompletionMatchResults implements Owned, IClone, Drop {
pub mut:
	filter_matches []StringMatch
	label_matches  []MatchSlot
}

pub struct LabelMatchState implements Owned, IClone, Drop {
pub mut:
	candidates    arc.Arc[Candidates]
	label_matches Shared[LabelMatches]
}

pub fn label_match_state(completions &[]Completion) LabelMatchState {
	mut values := []StringMatchCandidate{}
	for i, completion in completions {
		values << StringMatchCandidate{ id: u64(i), string: completion.label.filter_text() }
	}
	return LabelMatchState{ candidates: arc.new(Candidates{ values: values }), label_matches: share(LabelMatches{ values: []MatchSlot{len: completions.len} }) }
}

pub struct ScrollData implements Copy {
pub mut:
	y_flipped bool
	offset    Offset
	height    f32
}

pub struct ScrollHandle implements Owned, IClone, Drop {
pub mut:
	native ActionHandle
	data   Shared[ScrollData]
}

pub fn scroll_handle(native ActionHandle, data ScrollData) ScrollHandle {
	return ScrollHandle{ native: native, data: share(data) }
}

pub enum ScrollbarVisibility {
	auto
	always
	never
}

pub struct CompletionMenuScrollBarSetting implements Copy {}

pub fn (_ CompletionMenuScrollBarSetting) visibility(settings &CompletionSettings) ScrollbarVisibility {
	return settings.scrollbar
}

pub enum DetailAlignment {
	left
	right
}

pub enum ItemKindDisplay {
	off
	symbol
}

pub struct CompletionSettings implements Copy {
pub mut:
	scrollbar        ScrollbarVisibility
	detail_alignment DetailAlignment
	item_kind        ItemKindDisplay
}

pub struct CompletionStyle implements Owned, IClone {
pub mut:
	local_player_cursor    Color
	local_player_selection Color
	syntax                 map[string]HighlightStyle
	text                   HighlightStyle
	text_muted             Color
}

pub struct MarkdownState implements Copy {
pub mut:
	parsing bool
	focused bool
}

pub struct Markdown implements Owned, Drop {
pub mut:
	native   ActionHandle
	observer []ActionHandle
	state    Shared[MarkdownState]
}

pub enum CacheKeyKind {
	candidate
	completion_match
}

pub struct MarkdownCacheKey implements Owned, IClone {
pub mut:
	kind            CacheKeyKind
	candidate_id    u64
	new_text        string
	markdown_source string
}

pub struct MarkdownCacheEntry implements Owned, IClone, Drop {
pub mut:
	key      MarkdownCacheKey
	markdown arc.Arc[Markdown]
}

pub struct MarkdownCache implements Owned, IClone, Drop {
pub mut:
	entries []MarkdownCacheEntry
}

pub struct MarkdownResult implements Owned, IClone, Drop {
pub mut:
	markdown []arc.Arc[Markdown]
	parsing  bool
}

pub struct Cancellation implements Owned, IClone, Drop {
	state Shared[bool]
}

pub fn cancellation() Cancellation { return Cancellation{ state: share(false) } }

pub fn (flag &Cancellation) cancelled() bool { return flag.state.snapshot() }

pub fn (flag &Cancellation) cancel() { flag.state.replace(true) }

pub struct MenuInit implements Owned, Drop {
pub mut:
	id                            u64
	source                        CompletionsMenuSource
	sort_completions              bool
	show_completion_documentation bool
	initial_position              Anchor
	initial_query                 []arc.Arc[string]
	is_incomplete                 bool
	buffer                        ActionHandle
	editor                        WeakActionHandle
	completions                   []Completion
	scroll_handle                 []ScrollHandle
	display_options               CompletionDisplayOptions
	snippet_sort_order            SnippetSortOrder
	language_registry             []ActionHandle
	language                      []string
	host                          arc.Arc[CompletionHost]
}

pub struct CompletionsMenu implements Owned, Drop {
pub mut:
	id                            u64
	source                        CompletionsMenuSource
	sort_completions              bool
	initial_position              Anchor
	initial_query                 []arc.Arc[string]
	is_incomplete                 bool
	buffer                        ActionHandle
	editor                        WeakActionHandle
	completions                   Shared[Completions]
	match_candidates              arc.Arc[CandidateBatches]
	label_match_state             LabelMatchState
	entries                       Shared[Entries]
	scroll_handle                 ScrollHandle
	scroll_handle_aside           ScrollHandle
	resolve_completions           bool
	show_completion_documentation bool
	last_rendered_range           Shared[LastRange]
	language_registry             []ActionHandle
	language                      []string
	display_options               CompletionDisplayOptions
	snippet_sort_order            SnippetSortOrder
	host                          arc.Arc[CompletionHost]
	selected_item                 int
	cancel_filter                 Cancellation
	filter_task                   []FilterJob
	markdown_cache                Shared[MarkdownCache]
	errors                        []string
	dropped                       bool
}

pub struct TextSources implements Owned, Drop {
pub mut:
	values []string
}

pub struct ProviderCapture implements Owned, Drop {
pub mut:
	values []ActionHandle
}

pub fn (completion &Completion) effective_kind() ?int {
	return if completion.source_kind == .lsp { completion.kind } else { none }
}

pub fn (completion &Completion) effective_color() ?Color {
	return if completion.source_kind == .lsp && completion.kind == ?int(16) {
		completion.color
	} else {
		none
	}
}
