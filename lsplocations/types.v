// SPDX-License-Identifier: GPL-3.0-or-later
// crates/lsp_locations/src/lsp_locations.rs, pinned top400 revision.
module lsplocations

import sync.arc

@[noinit]
pub struct NativeEntity implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
fn (mut entity NativeEntity) drop() { entity.release(entity.id) }
pub fn entity(id u64, release fn (u64)) arc.Arc[NativeEntity] { return arc.new(NativeEntity{id: id, release: release}) }

pub struct ByteRange implements Copy { pub: start u64 end u64 }
pub struct Anchor implements Copy { pub: id u64 }
pub struct AnchorRange implements Copy { pub: start Anchor end Anchor }
pub struct Point implements Copy { pub: row u32 column u32 }
pub struct ProjectPath implements IClone { pub: worktree_id u64 path string }
pub struct Location implements IClone { pub: buffer arc.Arc[NativeEntity] range AnchorRange }
pub struct SyntaxHighlight implements Copy { pub: range ByteRange id u32 }
pub struct LocationMatch implements IClone {
pub:
	path ProjectPath
	buffer arc.Arc[NativeEntity]
	anchor_range AnchorRange
	range ByteRange
	display_text string
	syntax_highlights []SyntaxHighlight
	match_range ByteRange
	line_number u32
}
pub struct Snapshot { pub: native arc.Arc[NativeEntity] file []ProjectPath }
pub struct Chunk implements IClone { pub: text string syntax_highlight_id ?u32 }
pub struct NavigationEntry implements IClone { pub: native arc.Arc[NativeEntity] }

pub enum PickerKind { references definition declaration implementation type_definition }
pub fn (kind PickerKind) placeholder() string {
	return match kind {
		.references { 'Filter references…' }
		.definition { 'Filter definitions…' }
		.declaration { 'Filter declarations…' }
		.implementation { 'Filter implementations…' }
		.type_definition { 'Filter type definitions…' }
	}
}
pub fn (kind PickerKind) empty_message() string {
	return match kind {
		.references { 'No references found' }
		.definition { 'No definitions found' }
		.declaration { 'No declarations found' }
		.implementation { 'No implementations found' }
		.type_definition { 'No type definitions found' }
	}
}
pub enum OpenResultsIn { multibuffer picker }
pub enum DefinitionKind { symbol typ declaration implementation }
pub enum DispatchPhase { capture bubble }
pub struct DefinitionAction {
pub:
	editor arc.Weak[NativeEntity]
	position Anchor
	locations []Location
	kind DefinitionKind
	origin []NavigationEntry
}
pub enum EntryKind { header matched separator }
pub struct Entry implements IClone { pub: kind EntryKind path ProjectPath match_index int }
pub struct StringMatchCandidate implements IClone { pub: id int text string }
pub struct CandidateSet { pub: items []StringMatchCandidate }
pub struct LspLocationsDelegate implements Owned, Drop {
pub:
	kind PickerKind
	project arc.Arc[NativeEntity]
	editor arc.Weak[NativeEntity]
	all_matches []LocationMatch
	candidates arc.Arc[CandidateSet]
pub mut:
	origin []NavigationEntry
	matches []int
	entries []Entry
	selected int
	max_line_number u32
mut:
	dropped bool
}
pub struct LspLocationsPicker { pub: picker arc.Arc[NativeEntity] subscription arc.Arc[NativeEntity] }
pub struct PreviewData { pub: buffer arc.Arc[NativeEntity] anchor_range AnchorRange range ByteRange }
pub enum PollStatus { pending ready failed }
pub struct QueryPoll { pub: status PollStatus locations []Location error_message string }
pub struct OpenPoll { pub: status PollStatus error_message string }
pub struct FuzzyPoll { pub: ready bool indices []int }
pub struct Color implements Copy { pub: rgba [4]f32 }
pub struct HighlightStyle implements IClone { pub: native_style string background_color ?Color font_weight ?int }
pub struct StyledHighlight implements IClone { pub: range ByteRange style HighlightStyle }
pub struct FontSettings implements IClone { pub: family string features []string fallbacks []string size f32 weight int }
pub struct ThemeColors implements Copy { pub: text Color text_muted Color search_match_background Color }
pub struct TextStyle implements IClone { pub: color Color font FontSettings line_height f32 = 1 }
pub struct StyledLine implements IClone { pub: text string style TextStyle highlights []StyledHighlight }
pub struct RowPlan implements IClone {
pub:
	kind EntryKind
	divider_horizontal bool
	index int
	selected bool
	full_width bool
	minimum_width_zero bool
	padding_horizontal_rems f32
	padding_vertical_rems f32
	gap_rems f32
	header_label_gap_rems f32
	file_name string
	directory string
	directory_visible bool
	directory_muted bool
	directory_truncate_start bool
	icon ?string
	icon_muted bool
	icon_small bool
	labels_small bool
	list_spacing_sparse bool
	inset bool
	line_number string
	line_number_width_rems f32
	line_number_color Color
	line_number_align_end bool
	line_flex_one bool
	line_truncate bool
	text_small bool
	line StyledLine
}
pub struct PickerRender { pub: vertical_flex bool = true child arc.Arc[NativeEntity] }
