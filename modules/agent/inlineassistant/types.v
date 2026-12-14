// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed agent_ui/src/inline_assistant.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb.
module inlineassistant

import sync.arc

pub const prompt_history_max_len = 20

pub struct Point implements Copy {
pub mut:
	row    u32
	column u32
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct Selection implements Copy {
pub mut:
	id       u64
	start    Point
	end      Point
	reversed bool
}

pub struct Anchor implements Copy {
pub:
	id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct AnchorPosition implements Copy {
pub:
	offset      u64
	point       Point
	display_row f64
	order       i64
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct DeletedRows implements Copy {
pub:
	new_row           Anchor
	old_start         u32
	old_end_inclusive u32
}

pub struct ScrollPosition implements Copy {
pub:
	x f64
	y f64
}

pub struct Margins implements Copy, IClone {
pub:
	gutter_width f64
	text_width   f64
}

pub struct Snapshot implements IClone, Drop {
pub mut:
	id             u64
	selections     []Selection
	newest         Selection
	newest_offsets OffsetRange
	lines          []string
	creases        map[u32]PointRange
	closing_braces map[string][]rune
	anchors        map[u64]AnchorPosition
	buffer_points  map[string]Point
}

pub fn (snapshot &Snapshot) position(anchor Anchor) !AnchorPosition {
	if anchor.id !in snapshot.anchors {
		return error('inlineassistant: missing native anchor ${anchor.id} in snapshot ${snapshot.id}')
	}
	return snapshot.anchors[anchor.id]
}

pub fn (snapshot &Snapshot) line_len(row u32) !u32 {
	if int(row) >= snapshot.lines.len {
		return error('inlineassistant: native line ${row} unavailable')
	}
	return u32(snapshot.lines[row].len)
}

fn point_before(a Point, b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

fn point_le(a Point, b Point) bool { return a == b || point_before(a, b) }

fn rust_whitespace(c rune) bool {
	return c == ` ` || (c >= 0x09 && c <= 0x0d) || c == 0x85 || c == 0xa0 || c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c == 0x2028 || c == 0x2029 || c == 0x202f || c == 0x205f || c == 0x3000
}

pub struct Lease implements Owned, Drop {
pub:
	id      string
	release fn (&string) = missing_release
}

@[markused]
pub fn (mut lease Lease) drop() {
	if lease.id.len > 0 { (lease.release)(&lease.id) }
	unsafe { lease.id.free() }
}

fn missing_release(id &string) {
	panic('inlineassistant: missing native release adapter for ${*id}')
}

pub struct Resource implements Owned {
pub:
	id     u64
	name   string
	leases []arc.Arc[Lease]
}

pub struct Buffer implements Owned {
pub:
	id       u64
	language []string
	leases   []arc.Arc[Lease]
}

pub struct MultiBuffer implements Owned {
pub:
	id     u64
	leases []arc.Arc[Lease]
}

pub struct Terminal implements Owned {
pub:
	id     u64
	leases []arc.Arc[Lease]
}

pub struct Project implements Owned {
pub:
	id     u64
	leases []arc.Arc[Lease]
}

pub struct ThreadStore implements Owned {
pub:
	id     u64
	leases []arc.Arc[Lease]
}

pub struct MentionSet implements Owned {
pub:
	id     u64
	leases []arc.Arc[Lease]
}

pub struct ContextTask implements Owned {
pub:
	id       string
	lease    arc.Arc[Lease]
	mentions arc.Arc[MentionSet]
}

pub struct PromptBuffer implements Owned {
pub:
	text Shared[Text]
}

pub struct Text implements IClone, Drop {
pub:
	value string
}

pub struct Model implements Owned, IClone {
pub:
	id       string
	provider string
	leases   []arc.Arc[Lease]
}

pub struct Configuration implements IClone {
pub:
	kind     ConfigurationKind
	message  string
	provider string
}

pub enum ConfigurationKind {
	ready
	provider_not_authenticated
	error
}

pub enum CodegenStatus {
	idle
	pending
	done
	error
}

pub struct Alternative implements Owned {
pub:
	id         u64
	message_id []string
	leases     []arc.Arc[Lease]
}

pub struct CodegenData implements IClone, Drop {
pub mut:
	status              CodegenStatus
	error_message       string
	alternative         []arc.Arc[Alternative]
	edit_position       ?Anchor
	last_equal_ranges   []AnchorRange
	inserted_row_ranges []AnchorRange
	deleted_row_ranges  []DeletedRows
	old_snapshot        Snapshot
	old_buffer          []arc.Arc[Buffer]
}

pub struct Codegen implements Owned {
pub:
	id                  u64
	session_id          string
	range               AnchorRange
	initial_transaction ?u64
	editor              arc.Weak[Editor]
	buffer              arc.Arc[MultiBuffer]
	prompt_builder      arc.Arc[Resource]
	state               Shared[CodegenData]
	leases              []arc.Arc[Lease]
}

pub struct PromptData implements IClone, Drop {
pub mut:
	max_row                    u32
	focused                    bool
	contains_focus             bool
	show_cursor_when_unfocused bool
	linked                     bool = true
	mentions                   []arc.Arc[MentionSet]
}

pub struct PromptEditor implements Owned {
pub:
	id           u64
	assist_id    u64
	session_id   string
	history      []string
	buffer       arc.Arc[PromptBuffer]
	codegen      arc.Arc[Codegen]
	fs           arc.Arc[Resource]
	thread_store arc.Arc[ThreadStore]
	project      arc.Weak[Project]
	workspace    arc.Weak[Workspace]
	margins      Shared[Margins]
	state        Shared[PromptData]
	leases       []arc.Arc[Lease]
}

pub struct DeletedEditor implements Owned {
pub:
	id      u64
	max_row u32
	buffer  arc.Arc[Buffer]
	range   PointRange
	options DeletedEditorOptions
	leases  []arc.Arc[Lease]
}

pub struct DeletedEditorOptions implements Copy {
pub:
	readonly               bool = true
	without_headers        bool = true
	context_lines          u32
	scrollbars             bool
	minimap                bool
	soft_wrap              bool
	wrap_guides            bool
	gutter                 bool
	offset_content         bool
	mouse_wheel_zoom       bool
	forbid_vertical_scroll bool = true
	edit_predictions       bool
	highlight_all_deleted  bool = true
}

pub enum BlockKind {
	prompt
	tool_description
	end_border
	deleted_lines
}

pub enum BlockPlacement {
	above
	below
}

pub enum BlockStyle {
	sticky
	flex
}

pub struct Block implements IClone, Drop {
pub mut:
	kind      BlockKind
	anchor    Anchor
	placement BlockPlacement
	style     BlockStyle
	height    ?u32
	priority  int
	prompt    []arc.Arc[PromptEditor]
	deleted   []arc.Arc[DeletedEditor]
}

pub struct BlockRender implements IClone, Drop {
pub mut:
	kind                      BlockKind
	prompt                    []arc.Arc[PromptEditor]
	deleted                   []arc.Arc[DeletedEditor]
	block_mouse_except_scroll bool
	background                string
	size_full                 bool
	height_pixels             f64
	left_padding              f64
	border_color              string
	border_top_pixels         f64
}

pub struct Highlights implements IClone, Drop {
pub mut:
	foreground        []AnchorRange
	pending           []AnchorRange
	transformed       []AnchorRange
	inserted          []AnchorRange
	foreground_fade   f64    = 0.6
	pending_color     string = 'info_background'
	transformed_color string = 'info'
	inserted_color    string = 'info_background'
	clear_rows_first  bool   = true
}

pub struct EditorData implements IClone, Drop {
pub mut:
	snapshot               Snapshot
	scroll                 ScrollPosition
	visible_lines          ?f64
	vertical_scroll_margin f64
	active_edit_prediction bool
	focused                bool
	block_rows             map[u64]f64
	blocks                 map[u64]Block
	highlights             Highlights
}

pub struct Editor implements Owned {
pub:
	id     u64
	buffer arc.Arc[MultiBuffer]
	state  Shared[EditorData]
	leases []arc.Arc[Lease]
}

pub fn editor(id u64, data EditorData) arc.Arc[Editor] {
	return editor_with_buffer(id, data, arc.new(MultiBuffer{ id: id }))
}

pub fn editor_with_buffer(id u64, data EditorData, buffer arc.Arc[MultiBuffer]) arc.Arc[Editor] {
	return arc.new(Editor{ id: id, buffer: buffer, state: share(data) })
}

pub struct WorkspaceData implements IClone, Drop {
pub mut:
	terminal_panel_exists      bool
	terminal_panel_focused     bool
	terminal_assistant_enabled bool
	terminal_panel_active      []arc.Arc[Terminal]
	agent_panel_exists         bool
	agent_terminal             []arc.Arc[Terminal]
	agent_terminal_focused     bool
	active_editor              []arc.Arc[Editor]
	active_terminal            []arc.Arc[Terminal]
}

pub struct Workspace implements Owned {
pub:
	id           u64
	state        Shared[WorkspaceData]
	project      arc.Arc[Project]
	thread_store arc.Arc[ThreadStore]
	leases       []arc.Arc[Lease]
}

pub struct Target implements Owned, IClone, Drop {
pub mut:
	editor   []arc.Arc[Editor]
	terminal []arc.Arc[Terminal]
}

pub struct ScrollLock implements Copy {
pub:
	assist_id         u64
	distance_from_top f64
}

pub struct EditorInlineAssists implements Owned, IClone, Drop {
pub mut:
	editor                   arc.Weak[Editor]
	assist_ids               []u64
	scroll_lock              ?ScrollLock
	highlight_update_pending bool
	watcher                  []arc.Arc[Lease]
	subscriptions            []arc.Arc[Lease]
}

pub struct InlineAssistGroup implements IClone, Drop {
pub mut:
	assist_ids       []u64
	linked           bool = true
	active_assist_id ?u64
}

pub struct InlineAssistGroupId implements Copy {
pub mut:
	value u64
}

pub fn (mut id InlineAssistGroupId) post_inc() u64 {
	result := id.value
	id.value++
	return result
}

pub fn new_group() InlineAssistGroup { return InlineAssistGroup{} }

pub struct Decorations implements IClone, Drop {
pub mut:
	prompt_block_id            u64
	prompt_editor              arc.Arc[PromptEditor]
	removed_line_block_ids     []u64
	model_explanation_block_id ?u64
	tool_description_block_id  ?u64
	end_block_id               u64
}

pub struct InlineAssist implements Owned, IClone, Drop {
pub mut:
	id            u64
	group_id      u64
	range         AnchorRange
	editor_id     u64
	editor        arc.Weak[Editor]
	codegen       arc.Arc[Codegen]
	workspace     arc.Weak[Workspace]
	subscriptions []arc.Arc[Lease]
	decorations   []Decorations
}

pub struct WorkspaceRegistration implements Owned, IClone {
pub:
	workspace     arc.Weak[Workspace]
	subscriptions []arc.Arc[Lease]
}

pub struct PendingDialog implements Owned, IClone {
pub:
	lease     arc.Arc[Lease]
	workspace arc.Weak[Workspace]
	window_id u64
}

pub struct InlineAssistant implements Owned, Drop {
pub:
	backend        arc.Arc[Backend]
	fs             arc.Arc[Resource]
	prompt_builder arc.Arc[Resource]
pub mut:
	next_assist_id       u64
	next_assist_group_id InlineAssistGroupId
	assists              map[u64]InlineAssist
	assists_by_editor    map[u64]EditorInlineAssists
	assist_groups        map[u64]InlineAssistGroup
	confirmed_assists    map[u64]arc.Arc[Alternative]
	prompt_history       []string
	registrations        []WorkspaceRegistration
	subscriptions        []arc.Arc[Lease]
	authentication_tasks []arc.Arc[Lease]
	dialogs              []PendingDialog
	errors               []string
	environment          Environment
}

pub fn (mut assistant InlineAssistant) drop() {
	assistant.assists.clear()
	assistant.assists_by_editor.clear()
	assistant.assist_groups.clear()
	assistant.confirmed_assists.clear()
	assistant.prompt_history.clear()
	assistant.registrations.clear()
	assistant.subscriptions.clear()
	assistant.authentication_tasks.clear()
	assistant.dialogs.clear()
	assistant.errors.clear()
	assistant.environment = Environment{}
	unsafe {
		assistant.assists.free()
		assistant.assists_by_editor.free()
		assistant.assist_groups.free()
		assistant.confirmed_assists.free()
		assistant.prompt_history.free()
		assistant.registrations.free()
		assistant.subscriptions.free()
		assistant.authentication_tasks.free()
		assistant.dialogs.free()
		assistant.errors.free()
	}
	assistant.backend.drop()
	assistant.fs.drop()
	assistant.prompt_builder.drop()
}

pub struct Environment implements IClone {
pub mut:
	enabled           bool = true
	disable_ai        bool
	windows           []u64
	current_window_id u64
	model             []arc.Arc[Model]
}

pub fn (assistant &'a InlineAssistant) service_name['a]() &'a string {
	return &assistant.backend.get().name
}

fn min_u64(a u64, b u64) u64 { return if a < b { a } else { b } }

fn min_f64(a f64, b f64) f64 { return if a < b { a } else { b } }

fn max_f64(a f64, b f64) f64 { return if a > b { a } else { b } }
