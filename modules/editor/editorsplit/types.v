// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

import modules.text.multibuffer

pub enum DiffViewStyle { unified split }
pub enum SplitSide { left right }
pub enum Propagation { propagate stop }
pub enum SoftWrapKind { git_diff none editor_width bounded }
pub struct SoftWrap { pub: kind SoftWrapKind preferred_line_length int }
pub enum SearchDirection { previous next }
pub enum SeedQuery { never selection always }
pub enum ToolbarLocation { hidden primary secondary }
pub enum ItemBufferKind { singleton multi_buffer }
pub enum EntityType { splittable_editor editor other }

pub struct SearchToken { pub: value u64 }

pub struct EditorConfiguration {
pub:
	expand_all_diff_hunks bool
	runnables bool = true
	code_lens bool = true
	inline_diagnostics bool = true
	minimap bool = true
	default_diff_renderer bool
	number_deleted_lines bool
	delegate_expand_excerpts bool
	lhs_diff_renderer bool
	delegate_open_excerpts bool
	vertical_scrollbar bool = true
	lsp_data bool = true
	diagnostics bool = true
	mouse_wheel_zoom bool = true
	rhs_action_target ?WeakHandle
	splittable_target ?WeakHandle
}

pub struct MultiBufferConfiguration {
pub:
	capability multibuffer.Capability = .read_only
	show_headers bool = true
	all_diff_hunks_expanded bool = true
}

pub struct EditorInfo implements IClone {
pub:
	mouse_wheel_zoom bool = true
	soft_wrap_override ?SoftWrap
	display_map_id u64
	style EditorStyle
}

pub struct EditorStyle implements IClone {
pub:
	font_family string
	font_size f32
	line_height f32
	theme_id u64
}

pub struct WidthMetrics {
pub:
	minimum_columns f32
	font_size_pixels f32
	em_advance ?f32
}

pub struct BufferSelections implements IClone {
pub:
	buffer_id u64
	ranges []multibuffer.OffsetRange
	scroll_offset ?u32
}

pub struct TranslatedSelections {
pub:
	buffer NativeHandle
	ranges []multibuffer.OffsetRange
	scroll_offset ?u32
}

pub struct PathDiff {
pub:
	path multibuffer.PathKey
	diff NativeHandle
}

pub struct SearchQuery implements IClone {
pub:
	// Retain any additional native SearchQuery data used by the external engine.
	native_data ?NativeHandle
	text string
	replacement string
	case_sensitive bool
	whole_word bool
	regex bool
}

pub struct SaveOptions {
pub:
	native_data ?NativeHandle
	format bool = true
	remove_trailing_whitespace bool = true
	ensure_final_newline bool = true
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path string
}

pub struct TabContentParams {
pub:
	native_data ?NativeHandle
	detail int
	selected bool
	preview bool
	max_width f32
}

pub struct HighlightedText implements IClone {
pub:
	text string
	highlights []multibuffer.OffsetRange
}

pub struct Breadcrumbs implements IClone {
pub:
	items []HighlightedText
	font ?string
}

pub struct PixelPoint { pub: x f32 y f32 }

pub struct Icon implements IClone { pub: name string color_id u64 size f32 }

pub enum EditorEventKind { expand_excerpts_requested buffer_fold_toggled open_excerpts_requested other }

pub struct EditorEvent implements IClone {
pub:
	kind EditorEventKind
	excerpt_anchors []multibuffer.Anchor
	lines u32
	direction multibuffer.ExpandExcerptDirection
	selections []BufferSelections
	split ?SplitSide
	native_event_id u64
}

pub struct SearchEvent implements IClone {
pub:
	native_event_id u64
	matches_invalidated bool
}

pub struct ItemEvent implements IClone {
pub:
	native_event_id u64
	kind string
}

pub struct ProjectItem {
pub:
	entity NativeHandle
	path ?ProjectPath
}

pub enum UiKind { empty container native_editor split_view icon_button tooltip canvas text modifiers native_element }
// Preserve the source's div(), h_flex() and v_flex() choices in native UI
// descriptions. A tooltip applies this layout to its content, not its shell.
pub enum UiLayout { flow horizontal_flex vertical_flex }
pub enum UiAction { none unified split toggle_split activate_left activate_right toggle_breakpoint enable_breakpoint disable_breakpoint edit_log_breakpoint inline_assist toggle_soft_wrap open_minimum_split_width }

pub struct UiElement {
pub:
	kind UiKind
	layout UiLayout
	id string
	text string
	icon string
	selected bool
	small_icon bool
	// text_ui_sm for text containers; TextSize::Small for modifier glyphs.
	small_text bool
	muted bool
	full_size bool
	absolute bool
	gap f32
	action UiAction
	secondary_action UiAction
	capture_action bool
	target ?NativeHandle
	resources []NativeHandle
	style EditorStyle
	actions []UiAction
	children []UiElement
}

pub struct SplitRender {
pub:
	element UiElement
	owner WeakHandle
	last_width ?f32
}

pub struct DeferredInit {
pub:
	owner WeakHandle
	workspace WeakHandle
	rhs_editor WeakHandle
	style DiffViewStyle
}

pub struct DeferredCursor {
pub:
	owner WeakHandle
	from_rhs bool
	source_point multibuffer.Point
}

pub struct DeferredWidth {
pub:
	owner WeakHandle
	width f32
}

pub enum SubscriptionKind { rhs_editor_event rhs_search_event settings release lhs_editor_event lhs_search_event focus_left focus_right }

pub struct SearchTask implements Owned, Drop {
pub:
	task NativeHandle
	token SearchToken
	with_token bool
}

pub struct SearchResult {
pub:
	matches []multibuffer.AnchorRange
	token SearchToken
}
