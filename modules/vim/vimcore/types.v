// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

import sync.arc

pub struct OptionalText implements IClone {
pub:
	present bool
	text    string
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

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

pub struct AnchorPair implements Copy {
pub:
	present bool
	opening Anchor
	closing Anchor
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

pub struct AnchorSelection implements Copy {
pub mut:
	id       u64
	start    Anchor
	end      Anchor
	reversed bool
	goal     SelectionGoal
}

pub fn (s &Selection) head() Point { return if s.reversed { s.start } else { s.end } }

pub fn (s &Selection) tail() Point { return if s.reversed { s.end } else { s.start } }

pub fn (s &Selection) is_empty() bool { return s.start == s.end }

pub fn (s &AnchorSelection) head() Anchor { return if s.reversed { s.start } else { s.end } }

pub fn (s &AnchorSelection) tail() Anchor { return if s.reversed { s.end } else { s.start } }

pub fn (mut s Selection) collapse(point Point, goal SelectionGoal) {
	s.start = point
	s.end = point
	s.reversed = false
	s.goal = goal
}

pub fn (mut s AnchorSelection) collapse(point Anchor, goal SelectionGoal) {
	s.start = point
	s.end = point
	s.reversed = false
	s.goal = goal
}

pub fn point_compare(a Point, b Point) int {
	return if a.row < b.row {
		-1
	} else if a.row > b.row {
		1
	} else if a.column < b.column {
		-1
	} else if a.column > b.column {
		1
	} else {
		0
	}
}

pub fn (mut s Selection) set_head_tail(head Point, tail Point, goal SelectionGoal) {
	s.reversed = point_compare(head, tail) < 0
	s.start = if s.reversed { head } else { tail }
	s.end = if s.reversed { tail } else { head }
	s.goal = goal
}

pub fn (mut s Selection) set_head(head Point, goal SelectionGoal) {
	tail := s.tail()
	s.set_head_tail(head, tail, goal)
}

pub enum ResourceKind {
	editor
	workspace
	pane
	subscription
	command
	replayer
	runtime
}

pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	kind    ResourceKind
	state   string
	release fn (&NativeResource) = no_release
}

fn no_release(_ &NativeResource) {}

@[markused]
pub fn (mut resource NativeResource) drop() {
	resource.release(&resource)
	unsafe { resource.state.free() }
}

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeResource]
}

pub fn handle(resource NativeResource) Handle { return Handle{ owner: arc.new(resource) } }

pub fn (h &Handle) clone() Handle { return Handle{ owner: h.owner.clone() } }

pub fn (h &Handle) id() u64 { return h.owner.get().id }

pub fn (h &'a Handle) resource['a]() &'a NativeResource { return h.owner.get() }

@[markused]
pub fn (mut h Handle) drop() { h.owner.drop() }

pub struct WeakHandle implements Owned, IClone, Drop {
	owner arc.Weak[NativeResource]
}

pub fn (h &Handle) downgrade() WeakHandle { return WeakHandle{ owner: h.owner.downgrade() } }

pub fn (h &WeakHandle) clone() WeakHandle { return WeakHandle{ owner: h.owner.clone() } }

pub fn (h &WeakHandle) upgrade() ?Handle {
	if owner := h.owner.upgrade() { return Handle{ owner: owner } }
	return none
}

@[markused]
pub fn (mut h WeakHandle) drop() { h.owner.drop() }

pub struct TextValue implements Owned, Drop {
pub:
	text string
}

@[markused]
fn (mut t TextValue) drop() {
	unsafe { t.text.free() }
}

pub struct SharedText implements Owned, IClone, Drop {
	owner arc.Arc[TextValue]
}

pub fn shared_text(text string) SharedText {
	return SharedText{ owner: arc.new(TextValue{ text: text }) }
}

pub fn (t &SharedText) clone() SharedText { return SharedText{ owner: t.owner.clone() } }

pub fn (t &'a SharedText) text['a]() &'a string { return &t.owner.get().text }

@[markused]
pub fn (mut t SharedText) drop() { t.owner.drop() }

pub enum CursorShape {
	bar
	block
	underline
	hollow
}

pub enum InsertCursorSetting {
	inherit
	bar
	block
	underline
	hollow
}

pub struct InsertModeCursorShape implements Copy {
pub:
	inherit bool = true
	shape   CursorShape
}

pub struct CursorShapeSettings implements Copy {
pub:
	normal  CursorShape = .block
	replace CursorShape = .underline
	visual  CursorShape = .block
	insert  InsertModeCursorShape
}

pub enum ModeContent {
	normal
	insert
}

pub enum UseSystemClipboard {
	always
	never
	on_yank
}

pub struct VimSettings implements Owned, IClone, Drop {
pub mut:
	default_mode                         Mode
	toggle_relative_line_numbers         bool
	use_system_clipboard                 UseSystemClipboard
	use_smartcase_find                   bool
	use_regex_search                     bool
	gdefault                             bool
	custom_digraphs                      map[string]SharedText
	highlight_on_yank_duration           u64
	cursor_shape                         CursorShapeSettings
	show_edit_predictions_in_normal_mode bool
}

pub struct CursorSettingsContent implements Copy {
pub:
	normal  ?CursorShape
	replace ?CursorShape
	visual  ?CursorShape
	insert  ?InsertCursorSetting
}

pub struct VimSettingsContent implements Owned, IClone, Drop {
pub mut:
	default_mode                         ?ModeContent
	toggle_relative_line_numbers         ?bool
	use_system_clipboard                 ?UseSystemClipboard
	use_smartcase_find                   ?bool
	use_regex_search                     ?bool
	gdefault                             ?bool
	custom_digraphs                      ?map[string]SharedText
	highlight_on_yank_duration           ?u64
	cursor_shape                         ?CursorSettingsContent
	show_edit_predictions_in_normal_mode ?bool
}

pub struct SettingsContent implements Owned, IClone, Drop {
pub mut:
	vim ?VimSettingsContent
}

pub struct VimEditorSettingsState implements Copy {
pub:
	cursor_shape               CursorShape
	clip_at_line_ends          bool
	collapse_matches           bool
	input_enabled              bool
	expects_character_input    bool
	autoindent                 bool
	cursor_offset_on_selection bool
	line_mode                  bool
	hide_edit_predictions      bool
}

pub struct SnapshotData implements Owned, IClone, Drop {
pub mut:
	editor_id         u64
	full_mode         bool
	use_modal_editing bool = true
	focused           bool
	leader_id         ?u64
	selections        []Selection
	point_selections  []Selection
	anchors           []AnchorSelection
	pending           ?AnchorSelection
	newest_index      int
	oldest_index      int
	first_index       int
}

@[markused]
pub fn (mut data SnapshotData) drop() {
	data.selections = []Selection{}
	data.point_selections = []Selection{}
	data.anchors = []AnchorSelection{}
	data.pending = none
}

pub struct Snapshot implements Owned, IClone, Drop {
	owner arc.Arc[SnapshotData]
}

pub fn snapshot(data SnapshotData) Snapshot { return Snapshot{ owner: arc.new(data) } }

pub fn (s &Snapshot) clone() Snapshot { return Snapshot{ owner: s.owner.clone() } }

pub fn (s &'a Snapshot) data['a]() &'a SnapshotData { return s.owner.get() }

@[markused]
pub fn (mut s Snapshot) drop() { s.owner.drop() }

pub enum PointOperation {
	move_right
	move_left
	motion_right
	clip_point
	clip_at_line_end
	previous_line_boundary
	anchor_to_display
	anchor_to_point
	buffer_to_display
	display_to_buffer
	anchor_before
	compare_anchors
	// Clip the buffer point with the requested bias and read the next scalar.
	buffer_character_at
}

pub struct PointQuery implements Copy {
pub:
	operation    PointOperation
	point        Point
	anchor       Anchor
	other_anchor Anchor
	bias         Bias
	count        u64 = 1
}

pub struct PointReply implements Copy {
pub:
	point    Point
	anchor   Anchor
	ordering int
	character ?rune
}

pub struct NavigationOverlay implements IClone {
pub:
	label      string
	range      AnchorRange
	extra_json string
}

pub struct Replacement implements IClone {
pub:
	range AnchorRange
	text  string
}

pub struct VisualModeState implements IClone {
pub:
	mode     Mode
	reversed []bool
}

pub struct HelixAppendState implements IClone {
pub:
	selections_before_append []AnchorRange
	cursors_after_append     []AnchorRange
}

pub struct SearchState implements Owned, IClone {
pub mut:
	direction            int
	count                u64
	cmd_f_search         bool
	prior_selections     []AnchorRange
	prior_operator       []Operator
	prior_mode           Mode
	helix_select         bool
	dismiss_subscription []Handle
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

pub enum FindKind {
	forward
	backward
	sneak
	sneak_backward
}

pub struct Motion implements Copy {
pub:
	kind        FindKind
	before      bool
	after       bool
	char        rune
	first_char  rune
	second_char rune
	multiline   bool
	smartcase   bool
}

pub struct RegisterData implements IClone {
pub:
	text                 string
	clipboard_selections ?[]string
}

pub enum ReplayKind {
	action
	insertion
}

pub struct ReplayableAction implements Owned, IClone {
pub:
	kind        ReplayKind
	action      Action
	text        []SharedText
	utf16_range ?SignedRange
}

pub struct Vim implements Owned, Drop {
pub mut:
	id                            u64
	mode                          Mode
	last_mode                     Mode
	temp_mode                     bool
	status_label                  []SharedText
	exit_temporary_mode           bool
	operator_stack                []Operator
	replacements                  []Replacement
	stored_visual_mode            ?VisualModeState
	current_tx                    ?u64
	current_anchor                ?AnchorSelection
	helix_append_state            ?HelixAppendState
	undo_modes                    map[u64]Mode
	undo_last_line_tx             ?u64
	extended_pending_selection_id ?u64
	selected_register             ?rune
	search                        SearchState
	last_command                  ?string
	running_command               []Handle
	subscriptions                 []Handle
mut:
	editor_ref WeakHandle
	self_ref   []WeakVim
	closed     bool
}

pub struct Globals implements Owned, Drop {
pub mut:
	settings                         VimSettings
	vim_enabled                      bool
	helix_enabled                    bool
	editor_cursor                    ?CursorShape
	dot_recording                    bool
	dot_replaying                    bool
	pre_count                        ?u64
	post_count                       ?u64
	forced_motion                    bool
	recording_count                  ?u64
	recorded_count                   ?u64
	recording_register_for_dot       ?rune
	recorded_register_for_dot        ?rune
	recording_actions                []ReplayableAction
	recorded_actions                 []ReplayableAction
	recorded_selection               RecordedSelection
	stop_recording_after_next_action bool
	last_find                        ?Motion
	focused                          []WeakVim
	replayer                         []Handle
	closed                           bool
}

// Borrow the optional owner explicitly: a by-value generic argument would
// create an extra implicit clone before the explicit retained copy.
fn copy_option[T](value &?T) ?T {
	if item := *value {
		$if T is string || T is $struct || T is $array || T is $map {
			return item.clone()
		} $else {
			return item
		}
	}
	return none
}

// Result<Option<T>> uses an owned zero-or-one container; V does not nest ! and ?.
pub struct OptionalHandle implements Owned, IClone, Drop {
pub mut:
	values []Handle
}

@[markused]
pub fn (mut option OptionalHandle) drop() {
	for i in 0 .. option.values.len { option.values[i].drop() }
	option.values = []Handle{}
}

pub struct SettingsRegistration implements Owned, IClone, Drop {
pub mut:
	observers []SettingsObserver
}

@[markused]
pub fn (mut result SettingsRegistration) drop() {
	for i in 0 .. result.observers.len { result.observers[i].drop() }
	result.observers = []SettingsObserver{}
}

pub fn (m &Motion) clone() Motion {
	return Motion{ kind: m.kind, before: m.before, after: m.after, char: rune(int(m.char)), first_char: rune(int(m.first_char)), second_char: rune(int(m.second_char)), multiline: m.multiline, smartcase: m.smartcase }
}

@[markused]
pub fn (mut settings VimSettings) drop() { settings.custom_digraphs = map[string]SharedText{} }

@[markused]
pub fn (mut settings VimSettingsContent) drop() { settings.custom_digraphs = none }

@[markused]
pub fn (mut content SettingsContent) drop() { content.vim = none }
