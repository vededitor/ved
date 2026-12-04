// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/editor/src/code_lens.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module codelens

import sync.arc

pub const empty_lens_fallback_title = '0 references'
pub const code_lens_separator = ' | '

pub struct Anchor implements Copy {
pub:
	id u64
	buffer_id u64
	raw_text_anchor bool = true
}

pub struct Point implements Copy {
pub:
	row u32
	column u32
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end Anchor
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end u64
}

// These resource owners carry the native buffer, project, editor or task identity.
// Their release callback is invoked once when the final Arc or task owner drops.
pub struct NativeResource implements Drop {
pub:
	id u64
	release fn (u64) = ignore_release
}

fn (mut resource NativeResource) drop() {
	if resource.id != 0 { resource.release(resource.id) }
}

fn ignore_release(_ u64) {}

pub struct Snapshot implements IClone {
pub:
	owners []arc.Arc[NativeResource]
	buffer_ids []u64
}

pub struct VisibleRange implements Copy {
pub:
	buffer_id u64
	range OffsetRange
}

pub enum LspActionKind {
	code_lens
	code_action
	command
}

pub struct Command implements IClone {
pub:
	title string
	command string
	// Each entry is one serialized serde_json::Value; no stringification is lost.
	arguments []string
}

pub struct CodeAction implements IClone {
pub:
	server_id u64
	range AnchorRange
	kind LspActionKind
	command ?Command
	resolved bool
	// Opaque native action/workspace-edit data is retained by its real owner.
	owners []arc.Arc[NativeResource]
}

pub struct CodeLensItem implements IClone {
pub:
	title ?arc.Arc[string]
	action CodeAction
}

pub struct PositionedLens implements IClone {
pub:
	position Anchor
	item CodeLensItem
}

pub struct CodeLensLine implements IClone {
pub:
	position Anchor
	indent_column u32
	items []CodeLensItem
}

pub struct CodeLensBlock implements IClone {
pub:
	block_id u64
	anchor Anchor
	line CodeLensLine
}

pub struct CodeLensState implements Owned {
pub mut:
	blocks map[u64][]CodeLensBlock
	actions map[u64]map[u64]CodeAction
	resolve_task ?NativeResource
}

pub fn default_code_lens_state() CodeLensState {
	return CodeLensState{}
}

// enabled=false represents Editor.code_lens=None. State is empty in that state.
// Identity is a true shared owner, so delayed callbacks can test Weak::upgrade.
pub struct Editor implements Owned {
pub mut:
	identity arc.Arc[NativeResource]
	project ?arc.Arc[NativeResource]
	workspace ?arc.Arc[NativeResource]
	enabled bool
	lsp_data_enabled bool = true
	state CodeLensState
}

pub fn new_editor(identity NativeResource) Editor {
	return Editor{identity: arc.new(identity), state: default_code_lens_state()}
}

pub struct TaskTemplate implements IClone {
pub:
	cwd ?string
	data string
}

pub struct TaskContext implements IClone {
pub:
	cwd ?string
}

pub enum TaskSourceKind {
	lsp
	abs_path
}

pub struct TaskSource implements IClone {
pub:
	kind TaskSourceKind
	server_id u64
	language_name string
	id_base string
	abs_path string
}

pub struct ResolvedTask implements Owned {
pub:
	owner NativeResource
	data string
}

pub enum ClientCommandKind {
	schedule_task
	show_locations
}

pub struct ClientCommand implements IClone {
pub:
	kind ClientCommandKind
	task_template TaskTemplate
}

pub struct RunnableKey implements Copy {
pub:
	buffer_id u64
	row u32
}

pub enum RunnableTaskStatus {
	running
	succeeded
	failed
}

pub struct TaskCompletion implements Owned {
pub:
	editor arc.Weak[NativeResource]
	key RunnableKey
}

pub struct Location implements IClone {
pub:
	uri string
	range LocationRange
}

pub struct LspPosition implements Copy {
pub:
	line u32
	character u32
}

pub struct LocationRange implements Copy {
pub:
	start LspPosition
	end LspPosition
}

pub struct HoverLink implements IClone {
pub:
	location Location
	server_id u64
}

pub struct NavigationEntry implements IClone {
pub:
	owners []arc.Arc[NativeResource]
	id u64
}

pub struct FetchTask implements Owned {
pub:
	editor arc.Weak[NativeResource]
	project arc.Weak[NativeResource]
	buffer arc.Arc[NativeResource]
	buffer_id u64
}

pub struct ResolveRequest implements Owned {
pub:
	buffer_id u64
	task NativeResource
}

pub struct ResolveCompletion implements IClone {
pub:
	has_action bool = true
	buffer_id u64
	lens_id u64
	action CodeAction
}

pub struct ResolveBatch implements Owned {
pub:
	editor arc.Weak[NativeResource]
pub mut:
	requests []ResolveRequest
}

pub struct RendererData implements Owned {
pub:
	line CodeLensLine
	editor arc.Weak[NativeResource]
}

pub struct RenderBlock implements IClone {
pub:
	data arc.Arc[RendererData]
}

pub struct BlockProperties implements IClone {
pub:
	above Anchor
	height int = 1
	spacer bool = true
	priority int
	render RenderBlock
}

pub struct RendererReplacement implements IClone {
pub:
	block_id u64
	render RenderBlock
}

// GPUI theme colors preserve their floating-point HSLA channels.
pub struct Color implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct RenderStyle implements IClone {
pub:
	font_id u64
	font_owners []arc.Arc[NativeResource]
	font_size_pixels f32
	em_width f32
	has_code_lens_foreground bool
	code_lens_foreground Color
	text_muted Color
	text Color
}

pub struct RenderChild implements IClone {
pub:
	font_id u64
	font_owners []arc.Arc[NativeResource]
	id int
	title string
	is_separator bool
	font_size_pixels f32
	color Color
	hover_color Color
	clickable bool
	stop_left_mouse_down bool
	stop_right_mouse_down bool
	// Index in the original line, not the compacted visible list.
	item_index int
}

pub struct RenderedLine implements IClone {
pub:
	renderer RenderBlock
	block_id u64
	padding_left f32
	full_height bool = true
	flex_row bool = true
	items_end bool = true
	children []RenderChild
}
