module vimchange

pub enum Mode { normal insert replace visual visual_line visual_block helix_normal helix_select }
pub enum MotionKind { exclusive inclusive linewise }
pub enum MotionType { left right end_of_line wrapping_left start_of_line next_word_start next_subword_start current_line down up other }
pub enum ObjectType { paragraph sentence other }
pub enum Bias { left right }
pub enum SelectionEffects { default_effects no_scroll }
pub enum ConvertTarget { lower_case upper_case opposite_case rot13 rot47 }
pub enum GoalKind { none horizontal horizontal_range wrapped_position native }

pub struct Point {
pub mut:
	row u32
	column u32
}
pub struct DisplayPoint {
pub mut:
	row u32
	column u32
}
// The sibling selection goal is retained without flattening native variants.
pub struct SelectionGoal implements IClone {
pub:
	kind GoalKind
	horizontal f64
	horizontal_end f64
	wrapped_row u32
	wrapped_horizontal f32
	native_payload []u8
}
pub struct Selection implements IClone {
pub mut:
	id u64
	start DisplayPoint
	end DisplayPoint
	reversed bool
	goal SelectionGoal
}
pub fn (selection &Selection) head() DisplayPoint { return if selection.reversed { selection.start } else { selection.end } }
pub fn (mut selection Selection) collapse_to(point DisplayPoint, goal SelectionGoal) {
	selection.start = point
	selection.end = point
	selection.reversed = false
	selection.goal = goal
}
pub struct PointSelection implements IClone {
pub:
	id u64
	start Point
	end Point
	reversed bool
	goal SelectionGoal
}
pub struct PointRange { pub: start Point end Point }
pub struct CharAt { pub: ch rune offset u64 }
pub struct Anchor implements IClone { pub: native_payload []u8 }
pub struct TextLayoutDetails { pub: native_payload []u8 }
pub struct Motion implements IClone {
pub:
	kind MotionType
	ignore_punctuation bool
	native_payload []u8
}
pub struct Object implements IClone { pub: kind ObjectType native_payload []u8 }

pub interface CharacterClassifier { is_whitespace(ch rune) bool }
pub interface Snapshot {
	to_point(point DisplayPoint) Point
	to_offset(point DisplayPoint, bias Bias) u64
	point_to_display(point Point) DisplayPoint
	offset_to_display(offset u64) DisplayPoint
	clip_display(point DisplayPoint, bias Bias) DisplayPoint
	clip_point(point Point, bias Bias) Point
	max_point() Point
	line_len(row u32) u32
	chars_at(offset u64) []CharAt
	char_classifier_at(point Point) CharacterClassifier
	anchor(point DisplayPoint, bias Bias) Anchor
	anchor_to_display(anchor &Anchor) DisplayPoint
	text_for_range(range PointRange) string
}

pub interface MotionService {
	expand_selection(motion &Motion, snapshot &Snapshot, mut selection Selection, times ?u64, details &TextLayoutDetails, forced bool) ?MotionKind
	next_char(snapshot &Snapshot, point DisplayPoint, wrap bool) DisplayPoint
	next_word_end(snapshot &Snapshot, point DisplayPoint, ignore_punctuation bool, times u64, wrap bool, always_advance bool) DisplayPoint
	next_subword_end(snapshot &Snapshot, point DisplayPoint, ignore_punctuation bool, times u64, wrap bool) DisplayPoint
}
pub interface ObjectService {
	expand_selection(object &Object, snapshot &Snapshot, mut selection Selection, around bool, times ?u64) bool
	target_visual_mode(object &Object, mode Mode, around bool) Mode
}

// An editor handle owns its external entity/window/context captures. Calls are
// synchronous within its transaction; returned snapshots own their backing
// native storage. Selection replacement applies the sibling editor's normal
// selection normalization, exactly at the end of each source change_selections.
pub interface Editor {
mut:
	text_layout_details() TextLayoutDetails
	begin_transaction()
	end_transaction()
	set_clip_at_line_ends(enabled bool)
	snapshot() Snapshot
	selections() []Selection
	adjusted_selections() []PointSelection
	change_selections(selections []Selection, effects SelectionEffects)
	select_ranges(ranges []PointRange, effects SelectionEffects)
	copy_selections_content(kind MotionKind)
	copy_ranges(kind MotionKind, linewise_register bool, ranges []PointRange)
	delete_selections_with_linked_edits()
	refresh_edit_prediction(debounce bool, force bool, trigger EditPredictionRequestTrigger)
	convert(target ConvertTarget)
	edit(range PointRange, text string)
}
pub enum EditPredictionRequestTrigger { buffer_edit }

pub interface App {
mut:
	update_editor() ?Editor
	stop_recording()
	record_current_action()
	store_visual_marks()
	take_count() ?u64
	take_forced_motion()
	switch_mode(mode Mode, preserve_selection bool)
}
pub struct Context {
pub:
	motions MotionService
	objects ObjectService
pub mut:
	app App
}
pub struct Vim { pub mut: mode Mode }

pub fn (mut vim Vim) switch_mode(mode Mode, preserve_selection bool, mut cx Context) {
	vim.mode = mode
	cx.app.switch_mode(mode, preserve_selection)
}

pub fn rune_byte_len(ch rune) u64 {
	if ch < 0x80 { return 1 }
	if ch < 0x800 { return 2 }
	if ch < 0x10000 { return 3 }
	return 4
}
