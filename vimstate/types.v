// SPDX-License-Identifier: GPL-3.0-or-later
module vimstate

import sync.arc

pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

@[markused]
fn (mut value Resource) drop() { value.release(value.id) }

pub struct SharedText {
pub:
	value string
}

pub struct PathValue {
pub:
	raw string
}

pub fn text_owner(value string) arc.Arc[vimstate.SharedText] {
	return arc.new(SharedText{ value: value })
}

pub fn path_owner(raw string) arc.Arc[vimstate.PathValue] { return arc.new(PathValue{ raw: raw }) }

pub struct OptionalText implements IClone {
pub:
	present bool
	text    string
}

pub fn some_text(text string) OptionalText { return OptionalText{ present: true, text: text } }

pub struct Window implements Copy {
pub:
	id u64
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct TextAnchor implements Copy {
pub:
	token     u64
	buffer_id u64
}

pub struct Anchor implements Copy {
pub:
	token     u64
	buffer_id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct AnchorPair implements Copy {
pub:
	present bool
	opening Anchor
	closing Anchor
}

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct SignedRange implements Copy {
pub:
	start i64
	end   i64
}

pub enum Bias {
	left
	right
}

pub enum Mode {
	normal
	insert
	replace
	visual
	visual_line
	visual_block
	helix_normal
	helix_select
}

pub enum OperatorKind {
	change
	delete
	yank
	replace
	object
	find_forward
	find_backward
	sneak
	sneak_backward
	add_surrounds
	change_surrounds
	delete_surrounds
	mark
	jump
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
	digraph
	literal
	register
	record_register
	replay_register
	toggle_comments
	toggle_block_comments
	replace_with_register
	exchange
	helix_match
	helix_next
	helix_previous
	helix_surround_add
	helix_surround_replace
	helix_surround_delete
	helix_jump
}

pub enum HelixJumpBehaviour {
	move
	move_to_word_start
	extend
	extend_to_word_start
}

pub struct HelixJumpLabel implements Copy {
pub:
	label [2]rune
	range AnchorRange
}

pub struct SurroundTarget implements IClone {
pub:
	encoded string
}

pub struct ObjectTarget implements IClone {
pub:
	encoded string
}

pub struct Operator implements IClone {
pub:
	kind       OperatorKind
	around     bool
	before     bool
	after      bool
	multiline  bool
	first_char ?rune
	// Typically no need to configure this as `SendKeystrokes` can be used - see #23088.
	surround_target []SurroundTarget
	object_target   []ObjectTarget
	/// Represents whether the opening bracket was used for the target
	/// object.
	opening bool
	/// Computed anchors for the opening and closing bracket characters,
	bracket_anchors []AnchorPair
	line            bool
	prefix          OptionalText
	replaced_char   ?rune
	behaviour       HelixJumpBehaviour
	labels          []HelixJumpLabel
}

pub enum RecordedSelectionKind {
	none
	visual
	single_line
	visual_block
	visual_line
}

pub struct RecordedSelection implements Copy {
pub:
	kind RecordedSelectionKind
	rows u32
	cols u32
}

pub struct ClipboardSelection implements IClone {
pub:
	encoded_json string
}

pub struct ClipboardMetadata implements IClone {
pub:
	present    bool
	selections []ClipboardSelection
}

pub struct Register implements IClone {
pub:
	text                 arc.Arc[vimstate.SharedText]
	clipboard_selections ClipboardMetadata
}

pub enum ClipboardEntryKind {
	string_value
	other
}

pub struct ClipboardEntry implements IClone {
pub:
	kind     ClipboardEntryKind
	text     string
	metadata ClipboardMetadata
	native   []arc.Arc[vimstate.Resource]
}

pub struct ClipboardItem implements IClone {
pub:
	entries []ClipboardEntry
}

pub enum UseSystemClipboard {
	never
	always
	on_yank
}

pub enum Platform {
	linux
	freebsd
	other
}

pub struct MotionKind implements Copy {
pub:
	linewise bool
}

pub struct Motion implements IClone {
pub:
	encoded string
}

pub struct ActionBox implements Owned {
pub:
	resource     Resource
	clone_native fn (&Resource) Resource = missing_action_clone
}

pub fn (action &ActionBox) clone() ActionBox {
	return ActionBox{ resource: action.clone_native(&action.resource), clone_native: action.clone_native }
}

pub enum ReplayKind {
	action
	insertion
}

pub struct ReplayableAction {
pub:
	kind                   ReplayKind
	actions                []ActionBox
	text                   []arc.Arc[vimstate.SharedText]
	utf16_range_to_replace ?SignedRange
}

pub fn (action &ReplayableAction) clone() ReplayableAction {
	match action.kind {
		.action {
			assert action.actions.len == 1
			return ReplayableAction{ kind: .action, actions: [action.actions[0].clone()] }
		}
		.insertion {
			assert action.text.len == 1
			return ReplayableAction{ kind: .insertion, text: [action.text[0].clone()], utf16_range_to_replace: action.utf16_range_to_replace }
		}
	}
}

pub struct NamedRegister {
pub:
	name  rune
	value Register
}

pub struct NamedRecording {
pub:
	name rune
pub mut:
	actions []ReplayableAction
}

pub struct MarksOwner {
pub:
	workspace_id u64
	owner        arc.Arc[vimstate.Resource]
}

pub struct VimGlobals {
pub mut:
	last_find     []Motion
	dot_recording bool
	dot_replaying bool
	/// pre_count is the number before an operator is specified (3 in 3d2d)
	pre_count ?uint
	/// post_count is the number after an operator is specified (2 in 3d2d)
	post_count                       ?uint
	forced_motion                    bool
	stop_recording_after_next_action bool
	ignore_current_insertion         bool
	recording_count                  ?uint
	recorded_count                   ?uint
	recording_actions                []ReplayableAction
	recorded_actions                 []ReplayableAction
	recorded_selection               RecordedSelection
	/// The register being written to by the active `q{register}` macro
	/// recording.
	recording_register ?rune
	/// The register that was selected at the start of the current
	/// dot-recording, for example, `"ap`.
	recording_register_for_dot ?rune
	/// The register from the last completed dot-recording. Used when replaying
	/// with `.`.
	recorded_register_for_dot ?rune
	last_recorded_register    ?rune
	last_replayed_register    ?rune
	replayer                  []Resource
	last_yank                 []arc.Arc[vimstate.SharedText]
	registers                 []NamedRegister
	recordings                []NamedRecording
	focused                   []arc.Weak[vimstate.Resource]
	marks                     []MarksOwner
}

pub struct AppState {
pub mut:
	globals VimGlobals
}

pub struct Registration {
pub mut:
	was_enabled ?bool
}

pub enum ObserveKind {
	keystrokes
	new_registers_workspace
	new_marks_workspace
	settings
	new_workspace
}

pub struct WorkspaceSnapshot {
pub:
	id             u64
	database_id    ?i64
	project        arc.Arc[vimstate.Resource]
	active_editor  []arc.Arc[vimstate.Resource]
	focused_editor []arc.Arc[vimstate.Resource]
	editors        []arc.Arc[vimstate.Resource]
}

pub struct MultiWorkspaceSnapshot {
pub:
	workspaces []arc.Arc[vimstate.Resource]
}

pub struct EditorSnapshot {
pub:
	multibuffer arc.Arc[vimstate.Resource]
	head        Anchor
}

pub struct MultiBufferSnapshot {
pub:
	owner        arc.Arc[vimstate.Resource]
	entity_id    u64
	singleton_id ?u64
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        arc.Arc[vimstate.PathValue]
}

pub enum PathStyle {
	posix
	windows
}

pub struct WorktreeSnapshot {
pub:
	id       u64
	abs_path arc.Arc[vimstate.PathValue]
	style    PathStyle
}

pub struct NamedAnchors implements IClone {
pub:
	name    string
	anchors []Anchor
}

pub struct NamedTextAnchors implements IClone {
pub:
	name    string
	anchors []TextAnchor
}

pub struct NamedPoints implements IClone {
pub:
	name   string
	points []Point
}

pub struct AnchorGroup implements IClone {
pub:
	entity_id u64
pub mut:
	entries []NamedAnchors
}

pub struct TextAnchorGroup implements IClone {
pub:
	buffer_id u64
pub mut:
	entries []NamedTextAnchors
}

pub struct PointTable implements IClone {
pub mut:
	entries []NamedPoints
}

pub enum MarkLocationKind {
	buffer
	path
}

pub struct MarkLocation implements IClone {
pub:
	kind      MarkLocationKind
	entity_id u64
	paths     []arc.Arc[vimstate.PathValue]
}

pub fn buffer_location(id u64) MarkLocation { return MarkLocation{ kind: .buffer, entity_id: id } }

pub fn path_location(path arc.Arc[vimstate.PathValue]) MarkLocation {
	return MarkLocation{ kind: .path, paths: [path] }
}

pub enum MarkKind {
	local
	buffer
	path
}

pub struct Mark {
pub:
	kind      MarkKind
	entity_id u64
	anchors   []Anchor
	paths     []arc.Arc[vimstate.PathValue]
	points    []Point
}

pub struct NamedLocation implements IClone {
pub:
	name     string
	location MarkLocation
}

pub struct SerializedPath {
pub:
	path arc.Arc[vimstate.PathValue]
pub mut:
	marks PointTable
}

pub struct WatchedBuffer {
pub:
	buffer_id u64
	location  MarkLocation
	changed   Resource
	released  Resource
}

pub struct MarksState {
pub:
	owner        arc.Weak[vimstate.Resource]
	workspace    arc.Weak[vimstate.Resource]
	subscription Resource
pub mut:
	multibuffer_marks []AnchorGroup
	buffer_marks      []TextAnchorGroup
	watched_buffers   []WatchedBuffer
	serialized_marks  []SerializedPath
	global_marks      []NamedLocation
}

pub enum BufferEvent {
	edited
	file_handle_changed
	other
}

pub struct NamePath {
pub:
	name string
	path arc.Arc[vimstate.PathValue]
}

pub struct SerializedMark {
pub:
	path   arc.Arc[vimstate.PathValue]
	name   string
	points []Point
}

pub struct LoadedMarks implements Owned {
pub:
	marks        []SerializedMark
	global_paths []NamePath
}

pub struct LoadMarksJob implements Owned {
pub:
	state arc.Weak[vimstate.Resource]
}

pub struct VimDb {
pub:
	connection arc.Arc[vimstate.Resource]
}

pub enum DatabaseJobKind {
	set_marks
	delete_mark
	set_global_path
	delete_global_path
}

pub struct DatabaseJob implements Owned {
pub:
	kind         DatabaseJobKind
	connection   arc.Arc[vimstate.Resource]
	workspace_id i64
	path         []arc.Arc[vimstate.PathValue]
	name         string
	marks        PointTable
}

pub enum SqlValueKind {
	integer
	text
	path
}

pub struct SqlValue implements IClone {
pub:
	kind    SqlValueKind
	integer i64
	text    string
	paths   []arc.Arc[vimstate.PathValue]
}

pub struct SqlMarkRow {
pub:
	path  arc.Arc[vimstate.PathValue]
	name  string
	value string
}

pub struct SearchState {
pub mut:
	direction            int
	count                uint
	cmd_f_search         bool
	prior_selections     []AnchorRange
	prior_operator       []Operator
	prior_mode           Mode
	helix_select         bool
	dismiss_subscription []Resource
}

pub enum Color {
	none
	text_accent
	text_muted
	editor_foreground
	text
	element_selected
}

pub struct FontSpec implements IClone {
pub:
	family    string
	features  []string
	fallbacks []string
	weight    int
	style     string
}

pub struct Theme implements IClone {
pub:
	font        FontSpec
	font_size   f32
	line_height f32
}

pub struct HighlightStyle implements IClone {
pub:
	color  Color
	native []arc.Arc[vimstate.Resource]
}

pub struct HighlightRun implements IClone {
pub:
	range ByteRange
	style HighlightStyle
}

pub struct TextStyle implements IClone {
pub:
	color       Color
	font        FontSpec
	font_size   f32
	line_height f32
}

pub struct StyledSegment {
pub:
	text       string
	style      TextStyle
	highlights []HighlightRun
}

pub struct Row {
pub:
	selected    bool
	font_buffer bool = true
	text_buffer bool = true
	height      f32
	px          f32 = 2
	gap         f32
	segments    []StyledSegment
}

pub struct RegisterMatch {
pub:
	name     rune
	contents arc.Arc[vimstate.SharedText]
}

pub struct RegistersViewDelegate {
pub mut:
	selection int
	matches   []RegisterMatch
}

pub struct ReadyTask implements Owned {}

pub enum ModalKind {
	registers
	marks
}

pub struct RegistersView {
pub:
	initial_width_rem f32  = 36
	nonsearchable     bool = true
	uniform           bool = true
pub mut:
	delegate RegistersViewDelegate
}

pub enum MarksInfoKind {
	path
	title
	content
}

pub struct MarksMatchInfo implements IClone {
pub:
	kind       MarksInfoKind
	paths      []arc.Arc[vimstate.PathValue]
	title      string
	line       string
	highlights []HighlightRun
}

pub struct MarksMatch implements IClone {
pub:
	name     string
	position Point
	info     MarksMatchInfo
}

pub struct Chunk implements IClone {
pub:
	text         string
	highlight_id ?u32
}

pub struct MarksViewDelegate {
pub:
	workspace arc.Weak[vimstate.Resource]
pub mut:
	selection          int
	matches            []MarksMatch
	point_column_width int
}

pub struct MarksView {
pub:
	initial_width_rem f32  = 36
	nonsearchable     bool = true
	uniform           bool = true
pub mut:
	delegate MarksViewDelegate
}

pub struct UpdateMarksJob implements Owned {
pub:
	workspace []arc.Arc[vimstate.Resource]
	picker    arc.Weak[vimstate.Resource]
}

pub struct MarksMatchesUpdate implements Owned {
pub mut:
	matches            []MarksMatch
	point_column_width int
}

pub struct MarksReadInput {
pub:
	workspace arc.Arc[vimstate.Resource]
	editor    arc.Arc[vimstate.Resource]
}

pub struct RegisterModalJob implements Owned {
pub:
	editors []arc.Arc[vimstate.Resource]
}

pub struct MarksModalJob implements Owned {
pub:
	workspace arc.Weak[vimstate.Resource]
}

pub enum WatchKind {
	changed
	released
}

pub struct PointPair implements Copy {
pub:
	row    u32
	column u32
}

pub struct LineRequest implements Copy {
pub:
	row         u32
	tree_sitter bool = true
	diagnostics bool = true
}

pub struct DatabaseDomain {
pub:
	name         string
	dependencies []string
	migrations   []string
}

fn missing_action_clone(_resource &Resource) Resource {
	panic('vimstate: imported boxed action clone is not installed')
}
