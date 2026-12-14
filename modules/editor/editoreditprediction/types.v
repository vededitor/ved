// SPDX-License-Identifier: GPL-3.0-or-later
// crates/editor/src/edit_prediction.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module editoreditprediction

import sync.arc

pub struct Point implements Copy {
pub:
	row    int
	column int
}

// Native CRDT identity is retained. Offsets/points are resolved through Host;
// these tokens are never silently treated as byte offsets by production logic.
pub struct Anchor implements Copy {
pub:
	id        u64
	buffer_id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end   int
}

pub struct RowRange implements Copy {
pub:
	start int
	end   int
}

pub struct Selection implements Copy {
pub:
	start    Anchor
	end      Anchor
	reversed bool
}

pub fn (selection Selection) head() Anchor {
	return if selection.reversed { selection.start } else { selection.end }
}

pub struct BufferSnapshot implements IClone {
pub:
	owners    []arc.Arc[NativeResource]
	buffer_id u64
	version   u64
	text      string
	file_path string
	has_file  bool
}

pub struct MultiBufferSnapshot implements IClone {
pub:
	owners  []arc.Arc[NativeResource]
	buffers []BufferSnapshot
	len     int
	max_row int
}

// BEGIN editor_edit_prediction adapted L24
// TODO could be a the native buffer Anchor identity?
// END editor_edit_prediction adapted
pub struct Edit implements IClone {
pub:
	range AnchorRange
	text  arc.Arc[string]
}

// BEGIN editor_edit_prediction adapted L26
// Predicted cursor position as (anchor, offset_from_anchor).
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L27
// The anchor is in multibuffer coordinates; after applying edits,
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L28
// resolve the anchor and add the offset to get the final cursor position.
// END editor_edit_prediction adapted
pub struct PredictedCursor implements Copy {
pub:
	anchor Anchor
	offset int
}

pub struct EditPreview implements IClone {
pub:
	owners    []arc.Arc[NativeResource]
	id        u64
	text      string
	start_row int
	end_row   int
}

pub enum DisplayMode {
	tab_accept
	diff_popover
	inline
}

// BEGIN editor_edit_prediction adapted L34
// Move to a specific location in the active editor
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L39
// Move to a specific location in a different editor (not the active one)
// END editor_edit_prediction adapted
pub enum PredictionKind {
	edit
	move_within
	move_outside
}

pub struct Prediction implements IClone {
pub:
	kind            PredictionKind
	edits           []Edit
	cursor_position ?PredictedCursor
	edit_preview    []EditPreview
	display_mode    DisplayMode
	snapshot        BufferSnapshot
	target          Anchor
}

pub struct PredictionState implements IClone {
pub:
	completion         Prediction
	completion_id      string
	has_completion_id  bool
	inlay_ids          []u64
	invalidation_range ?AnchorRange
}

pub struct PredictionSettings implements Copy {
pub:
	enabled                   bool
	show_in_menu              bool
	preview_requires_modifier bool
}

pub struct ScrollAnchor implements Copy {
pub:
	id u64
	x  f64
	y  f64
}

// BEGIN editor_edit_prediction adapted L68
// Inactive preview: the modifier is not pressed.
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L70
// Active preview: the modifier is pressed.
// END editor_edit_prediction adapted
pub struct PredictionPreview implements IClone {
pub mut:
	active                    bool
	released_fast             bool
	since_millis              i64
	previous_scroll_positions []ScrollAnchor
}

pub struct PositionMap implements IClone {
pub:
	visible_rows  RowRange
	scroll_anchor ScrollAnchor
	snapshot      MultiBufferSnapshot
}

pub struct Modifiers implements Copy {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub fn (modifiers Modifiers) modified() bool {
	return modifiers.control || modifiers.alt || modifiers.shift || modifiers.platform || modifiers.function
}

pub struct Keystroke implements IClone {
pub:
	key           string
	modifiers     Modifiers
	platform_text string
}

pub struct KeyBinding implements IClone {
pub:
	keystrokes []Keystroke
}

pub enum Granularity {
	full
	word
	line
}

pub enum KeybindSurface {
	inline
	cursor_popover_compact
	cursor_popover_expanded
}

pub enum KeybindAction {
	accept
	preview
}

pub struct KeybindDisplay implements IClone {
pub:
	displayed_keystroke      []Keystroke
	action                   KeybindAction
	missing_accept_keystroke bool
	show_hold_label          bool
}

pub enum MenuKind {
	none
	completions
	other
}

pub enum MenuPredictionPolicy {
	by_provider
}

pub enum RequestTrigger {
	explicit
	vim_mode_changed
	prediction_accepted
	prediction_partially_accepted
	other
}

pub enum DiscardReason {
	ignored
	rejected
	accepted
	other
}

pub enum SuggestionDisplayType {
	jump
	diff_popover
	ghost_text
}

// Unique native subscription/task ownership. The callback releases exactly one
// acquired handle. A zero ID is an empty placeholder, never a live native object.
pub struct NativeResource implements Owned, Drop {
pub mut:
	id u64
pub:
	release fn (u64) = missing_release
}

pub fn (mut resource NativeResource) drop() {
	if resource.id != 0 {
		resource.release(resource.id)
		resource.id = 0
	}
}

pub struct Provider {
pub:
	native                 NativeResource
	name                   string
	show_in_menu           bool
	supports_jump          bool = true
	show_tab_accept_marker bool
}

pub struct ProviderObservation implements Owned {
pub:
	native NativeResource
	target arc.Weak[NativeResource]
}

pub struct BufferPosition implements IClone {
pub:
	buffer BufferSnapshot
	anchor Anchor
}

pub struct ScopeSettings implements Owned, IClone {
pub:
	owners                    []arc.Arc[NativeResource]
	show_predictions          bool = true
	preview_requires_modifier bool
	disabled_scopes           []string
	scope_name                string
	has_scope_name            bool
	file_enabled              bool = true
}

pub enum SuggestionKind {
	local
	jump
}

pub struct Suggestion implements IClone {
pub:
	kind            SuggestionKind
	id              string
	has_id          bool
	edits           []Edit
	cursor_position ?PredictedCursor
	edit_preview    []EditPreview
	snapshot        BufferSnapshot
	target          Anchor
}

pub struct Inlay implements IClone {
pub:
	id     u64
	anchor Anchor
	text   arc.Arc[string]
}

pub struct ThemeStatus implements IClone {
pub:
	predictive                  string
	created_background          string
	deleted_background          string
	highlighted_line_background string
}

pub struct HighlightStyle implements IClone {
pub:
	color                string
	has_color            bool
	background_color     string
	has_background_color bool
}

pub struct EditPredictionStyles implements IClone {
pub:
	insertion  HighlightStyle
	whitespace HighlightStyle
}

pub struct HighlightedText implements IClone {
pub:
	text       string
	highlights []HighlightSpan
}

pub struct HighlightSpan implements IClone {
pub:
	start    int
	end      int
	style_id u64
	style    HighlightStyle
}

pub struct Editor implements Owned {
pub:
	lifetime arc.Arc[NativeResource]
pub mut:
	snapshot              MultiBufferSnapshot
	selection             Selection
	selection_count       int = 1
	settings              PredictionSettings
	preview               PredictionPreview
	active                []PredictionState
	stale                 []PredictionState
	providers             []arc.Arc[Provider]
	observations          []ProviderObservation
	position_maps         []PositionMap
	focused               bool
	full_mode             bool = true
	minimap               bool
	read_only             bool
	following_leader      bool
	ime_transaction       bool
	hidden_for_vim        bool
	in_leading_whitespace bool
	snippet_active        bool
	menu_visible          bool
	menu_kind             MenuKind
	menu_policy           MenuPredictionPolicy
	completion_task_count int
	show_override         ?bool
	next_inlay_id         u64
	last_transaction_id   ?u64
	workspace_owners      []arc.Arc[NativeResource]
	native_events         []Effect
}
