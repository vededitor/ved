// SPDX-License-Identifier: GPL-3.0-or-later
module vimnormal

import sync.arc

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct Anchor implements Copy {
pub:
	id u64
}

pub enum GoalKind {
	none
	horizontal_position
	horizontal_range
}

pub struct SelectionGoal implements Copy {
pub:
	kind  GoalKind
	start f32
	end   f32
}

pub struct Selection implements Copy {
pub mut:
	id       u64
	start    Point
	end      Point
	reversed bool
	goal     SelectionGoal
}

pub fn (selection &Selection) head() Point {
	return if selection.reversed { selection.start } else { selection.end }
}

pub fn (selection &Selection) is_empty() bool { return selection.start == selection.end }

pub fn (mut selection Selection) collapse(point Point, goal SelectionGoal) {
	row := point.row
	column := point.column
	selection.start = point
	selection.end = Point{ row: row, column: column }
	selection.reversed = false
	selection.goal = goal
}

pub enum Mode {
	normal
	insert
	visual
	visual_line
	visual_block
	helix_normal
}

pub fn (mode Mode) is_visual() bool { return mode in [.visual, .visual_line, .visual_block] }

pub enum MotionKind {
	left
	right
	current_line
	end_of_line
	external
}

pub struct Motion implements Copy {
pub:
	kind              MotionKind
	id                u64
	display_lines     bool
	push_to_jump_list bool
}

pub struct Object implements Copy {
pub:
	id u64
}

pub enum OperatorKind {
	none
	change
	delete
	yank
	add_surrounds
	indent
	outdent
	auto_indent
	rewrap
	shell_command
	lowercase
	uppercase
	opposite_case
	rot13
	rot47
	toggle_comments
	toggle_block_comments
	replace_with_register
	exchange
	object
	helix_match
	helix_next
	helix_previous
	delete_surrounds
	change_surrounds
	namespace
}

pub struct Operator implements IClone {
pub:
	kind            OperatorKind
	around          bool
	has_target      bool
	target          Object
	opening         bool
	bracket_anchors []Anchor
}

pub struct VimState {
pub mut:
	mode              Mode
	temp_mode         bool
	undo_last_line_tx ?u64
}

pub enum AutoIndentMode {
	none
	language
}

pub struct LineInfo implements IClone {
pub:
	length             u32
	auto_indent        AutoIndentMode
	indent_and_comment string
}

pub struct SnapshotData implements IClone {
pub:
	id                 u64
	buffer_selections  []Selection
	display_selections []Selection
	lines              []LineInfo
	clip_at_line_ends  bool
	newest_head        Anchor
	last_change        []Anchor
}

// A snapshot owns its immutable backing. Native anchors keep their original
// identities; point/offset conversion is supplied by the editor adapter.
pub struct Snapshot implements IClone {
pub:
	data arc.Arc[SnapshotData]
}

pub fn new_snapshot(data SnapshotData) Snapshot { return Snapshot{ data: arc.new(data) } }

pub fn (snapshot &Snapshot) line(row u32) LineInfo {
	data := snapshot.data.get()
	assert int(row) < data.lines.len
	return data.lines[int(row)].clone()
}

pub enum CoordinateKind {
	point
	offset
}

pub struct Coordinate implements Copy {
pub:
	kind   CoordinateKind
	point  Point
	offset u64
}

pub struct Edit implements IClone {
pub:
	start Coordinate
	end   Coordinate
	text  string
}

pub fn point_edit(start Point, end Point, text string) Edit {
	return Edit{ start: Coordinate{ point: start }, end: Coordinate{ point: end }, text: text }
}

pub enum EditMode {
	plain
	before_with_autoindent
	with_autoindent
}

pub enum Bias {
	left
	right
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct AnchorSelection implements Copy {
pub:
	id       u64
	start    Anchor
	end      Anchor
	reversed bool
	goal     SelectionGoal
}

pub struct SelectionEffects implements Copy {
pub:
	no_scroll   bool
	nav_history bool
}

pub enum PointOperation {
	motion
	move_right
	move_left
	saturating_right
	saturating_left
	start_of_line
	first_non_whitespace
	next_line_end
	end_of_line
	relative_buffer_row
	anchor_before
	anchor_after
	display_point_to_anchor
	anchor_to_display
	anchor_to_buffer
	display_to_buffer
	buffer_to_display
	display_to_offset
}

pub struct PointQuery implements Copy {
pub:
	operation PointOperation
	point     Point
	anchor    Anchor
	goal      SelectionGoal
	motion    Motion
	count     ?u64
	row_delta int
	bias      Bias
}

pub struct PointReply implements Copy {
pub:
	valid  bool = true
	point  Point
	goal   SelectionGoal
	anchor Anchor
	offset u64
}

pub enum CommandKind {
	start_recording
	record_current_action
	stop_recording
	switch_mode
	take_count
	take_forced_motion
	pop_operator
	maybe_pop_operator
	clear_operator
	push_operator
	motion_operator
	object_operator
	prepare_bracket_pair
	select_current_object
	select_next_object
	select_previous_object
	begin_transaction
	end_transaction
	set_clip
	select_display
	select_anchor_ranges
	edit
	newline
	join_lines
	store_visual_marks
	toggle_comments
	toggle_block_comments
	get_mark
	buffer_location
	set_status_label
	original_selection_anchors
	visual_delete
	modify_undo_selection
	go_to_reference
	undo
	redo
	buffer_undo
	buffer_redo
	text_for_anchor_ranges
	invert_last_change
	convert_case
	paste
	register_actions
	register_module
	helix_enabled
	indent_selection
	expand_indent_motion
	expand_indent_object
}

pub enum IndentDirection {
	inward
	outward
	auto
}

pub enum ConvertTarget {
	lower_case
	upper_case
	opposite_case
	rot13
	rot47
}

pub enum Direction {
	previous
	next
}

pub enum MarkKind {
	none
	local
	remote
}

pub struct BufferLocation implements IClone {
pub:
	found         bool
	has_file      bool
	local         bool
	absolute_path string
	full_path     string
	display_path  string
	lines         u32
	current_line  u32
	dirty         bool
}

pub struct Command implements IClone {
pub:
	kind            CommandKind
	mode            Mode
	reset           bool
	flag            bool
	count           ?u64
	forced_motion   bool
	motion          Motion
	object          Object
	operator        Operator
	around          bool
	opening         bool
	indent          IndentDirection
	convert         ConvertTarget
	direction       Direction
	transaction     ?u64
	text            string
	edits           []Edit
	edit_mode       EditMode
	selections      []Selection
	anchor_ranges   []AnchorRange
	undo_selections []AnchorSelection
	anchors         []Anchor
	effects         SelectionEffects
	actions         []Action
}

pub struct Reply implements IClone {
pub:
	count             ?u64
	flag              bool
	transaction       ?u64
	operator          Operator
	anchors           []Anchor
	anchor_selections []AnchorSelection
	mark_kind         MarkKind
	location          BufferLocation
	texts             []string
}

// The resource is an owned external editor/GPUI context. Its callback releases
// the native handle exactly once when the final Arc owner leaves scope.
pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut resource NativeResource) drop() { if resource.id != 0 { resource.release(resource.id) } }

pub struct EditorAdapter implements IClone {
pub:
	resource arc.Arc[NativeResource]
	snapshot fn (&NativeResource) !Snapshot = missing_snapshot
	point    fn (&NativeResource, &Snapshot, &PointQuery) !PointReply = missing_point
	command  fn (&NativeResource, mut VimState, &Command) !Reply      = missing_command
}

fn missing_snapshot(_ &NativeResource) !Snapshot {
	return error('vimnormal: connect Editor snapshot')
}

fn missing_point(_ &NativeResource, _ &Snapshot, query &PointQuery) !PointReply {
	return error('vimnormal: connect editor/motion ${query.operation}')
}

fn missing_command(_ &NativeResource, mut _ VimState, command &Command) !Reply {
	return error('vimnormal: connect editor/Vim ${command.kind}')
}

pub fn placeholder_editor() EditorAdapter {
	return EditorAdapter{ resource: arc.new(NativeResource{}) }
}

pub struct Vim {
pub mut:
	state  VimState
	editor EditorAdapter
}

pub fn new_vim(editor EditorAdapter) Vim { return Vim{ editor: editor } }

fn (mut vim Vim) call(command Command) !Reply {
	return vim.editor.command(vim.editor.resource.get(), mut vim.state, &command)
}

fn (vim &Vim) snapshot() !Snapshot { return vim.editor.snapshot(vim.editor.resource.get()) }

fn (vim &Vim) point(snapshot &Snapshot, query PointQuery) !PointReply {
	return vim.editor.point(vim.editor.resource.get(), snapshot, &query)
}

pub struct Count implements Copy {
pub:
	value ?u64
}

fn (mut vim Vim) count() !Count {
	reply := vim.call(Command{ kind: .take_count })!
	return Count{ value: reply.count }
}

fn (mut vim Vim) forced() !bool {
	reply := vim.call(Command{ kind: .take_forced_motion })!
	return reply.flag
}

fn (mut vim Vim) switch_mode(mode Mode, reset bool) ! {
	vim.call(Command{ kind: .switch_mode, mode: mode, reset: reset })!
}

fn (mut vim Vim) select_display(selections []Selection, effects SelectionEffects) ! {
	vim.call(Command{ kind: .select_display, selections: selections, effects: effects })!
}

fn (mut vim Vim) select_anchors(anchors &[]Anchor, effects SelectionEffects) ! {
	mut ranges := []AnchorRange{cap: anchors.len}
	for anchor in *anchors { ranges << AnchorRange{ start: anchor, end: anchor } }
	vim.call(Command{ kind: .select_anchor_ranges, anchor_ranges: ranges, effects: effects })!
}
