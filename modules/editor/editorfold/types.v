// SPDX-License-Identifier: GPL-3.0-or-later
// crates/editor/src/fold.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module editorfold

import modules.project.lsplogstore as native

pub const serialization_throttle_ms = u64(200)
pub const newline_type_tag = 'editorfold.NewlineFold'

pub enum Bias {
	left
	right
}

pub enum EditorMode {
	normal
	minimap
	single_line
}

pub enum SnapshotKind {
	buffer
	display
	editor
}

pub enum CreaseKind {
	inline
	block
}

pub enum PollState {
	pending
	ready
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub fn (a Point) cmp(b Point) int {
	if a.row < b.row { return -1 }
	if a.row > b.row { return 1 }
	if a.column < b.column { return -1 }
	if a.column > b.column { return 1 }
	return 0
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub fn (range PointRange) sorted() PointRange {
	return if range.start.cmp(range.end) <= 0 {
		range
	} else {
		PointRange{ start: range.end, end: range.start }
	}
}

pub fn (range PointRange) overlaps(other PointRange) bool {
	return range.start.cmp(other.end) < 0 && other.start.cmp(range.end) < 0
}

pub struct OffsetRange {
pub:
	start u64
	end   u64
}

pub struct Anchor {
pub:
	token     u64
	buffer_id u64
	bias      Bias
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub type TextRange = AnchorRange | OffsetRange | PointRange

pub struct Selection implements IClone {
pub:
	start         Point
	end           Point
	reversed      bool
	display_range PointRange
	anchors       AnchorRange
}

pub fn (selection &Selection) range() PointRange {
	return PointRange{ start: selection.start, end: selection.end }
}

pub fn (selection &Selection) head() Point {
	return if selection.reversed { selection.start } else { selection.end }
}

pub fn (selection &Selection) is_empty() bool { return selection.start == selection.end }

pub struct ToggleCallback implements IClone {
pub:
	strong     []native.Entity
	weak       []native.WeakEntity
	row        u32
	custom     bool
	was_folded bool
}

pub struct RenderPlan implements IClone {
pub:
	kind          string
	id            string
	expanded      bool
	toggle_state  bool
	text          string
	background    string
	border_color  string
	border_bottom f32
	size_full     bool
	font          string
	callbacks     []ToggleCallback
	owners        []native.Entity
}

pub struct Placeholder implements IClone {
pub:
	renderers       []native.Entity
	constrain_width bool = true
	merge_adjacent  bool = true
	type_tag        ?string
	collapsed_text  ?string
	render_spec     []RenderPlan
}

pub struct Crease implements IClone {
pub:
	kind           CreaseKind
	range          TextRange = PointRange{}
	placeholder    Placeholder
	render_toggle  []native.Entity
	render_trailer []native.Entity
}

pub struct Fold implements IClone {
pub:
	range       AnchorRange
	placeholder Placeholder
}

pub struct CreaseAtRow implements IClone {
pub:
	row    u32
	crease Crease
}

pub struct TextObjectRange {
pub:
	range           TextRange = PointRange{}
	inside_function bool
}

pub struct Snapshot implements IClone {
pub:
	owner                  native.Entity @[required]
	text                   string
	max_point              Point
	singleton              bool
	item_singleton         bool
	gutter_hovered         bool
	use_lsp_folding_ranges bool
	selections             []Selection
	adjusted               []Selection
	newest                 Selection
	disjoint_anchors       []AnchorRange
	pending_anchors        []AnchorRange
	all_buffer_ids         []u64
	text_objects           []TextObjectRange
	placeholder            Placeholder
}

pub struct GutterDimensions {
pub:
	margin        f32
	right_padding f32
}

/// The width of the space reserved for the fold indicators,
/// use alongside 'justify_end' and `gutter_width` to
/// right align content with the line numbers
pub fn (gutter &GutterDimensions) fold_area_width() f32 {
	return gutter.margin + gutter.right_padding
}

pub struct FoldedBuffers {
	buffer_ids []u64
pub:
	owner native.Entity @[required]
}

pub fn folded_buffer_view(owner native.Entity, ids []u64) FoldedBuffers {
	return FoldedBuffers{ owner: owner, buffer_ids: ids }
}

pub fn (view &'a FoldedBuffers) ids['a]() &'a []u64 { return &view.buffer_ids }

pub struct RendererWidth {
pub:
	id    u64
	width f32
}

pub struct RemovedCrease {
pub:
	id    u64
	range AnchorRange
}

pub struct StoredFold implements IClone {
pub:
	start             u64
	end               u64
	start_fingerprint ?string
	end_fingerprint   ?string
}

pub struct BufferFoldEvent {
pub:
	ids    []u64
	folded bool
}

pub struct Settings {
pub:
	restore_empty_tab bool
}

pub struct Editor {
pub:
	identity    native.WeakEntity @[required]
	buffer      native.Entity     @[required]
	display_map native.Entity     @[required]
	mode        EditorMode
pub mut:
	scrollbar_dirty       bool
	indent_guides_dirty   bool
	toggle_multiple_tasks []native.Entity
	serialize_tasks       []native.Entity
	folding_newlines      []native.Entity
}

pub fn new_editor(identity &native.Entity, buffer native.Entity, display native.Entity, mode EditorMode) Editor {
	return Editor{ identity: identity.downgrade(), buffer: buffer, display_map: display, mode: mode }
}

pub enum WorkKind {
	fold_all
	unfold_all
	persist
	newlines
}

pub struct Work {
pub:
	kind         WorkKind
	editor       native.WeakEntity @[required]
	database     []native.Entity
	workspace_id i64
	file_path    string
	folds        []StoredFold
pub mut:
	stage    int
	requests []native.Entity
	done     bool
}

pub struct NativePoll {
pub:
	state         PollState
	error_message string
}

pub struct NewlineScan {
pub:
	snapshot Snapshot @[required]
	existing []Fold
}

pub struct NewlineChanges {
pub:
	new_ranges      []AnchorRange
	existing_ranges []AnchorRange
}

pub struct NewlinePoll {
pub:
	state PollState
pub mut:
	values []NewlineChanges
}

// GPUI entities, buffer snapshots, DisplayMap, selection collections, settings,
// EditorDb and executor primitives live outside this source file. Host exposes
// their typed boundary; every fold decision and async continuation lives here.
pub interface Host {
mut:
	snapshot(editor &Editor, kind SnapshotKind) Snapshot
	crease(snapshot &Snapshot, row u32, explicit_only bool) ?Crease
	is_line_folded(snapshot &Snapshot, row u32) bool
	starts_indent(snapshot &Snapshot, row u32) bool
	line_length(snapshot &Snapshot, row u32, display bool) u32
	line_blank(snapshot &Snapshot, row u32) bool
	raw_indent(snapshot &Snapshot, row u32) u32
	to_display(snapshot &Snapshot, point Point) Point
	to_buffer(snapshot &Snapshot, point Point) Point
	range_to_points(snapshot &Snapshot, range TextRange) PointRange
	range_to_offsets(snapshot &Snapshot, range TextRange) OffsetRange
	anchor(snapshot &Snapshot, offset u64, bias Bias) Anchor
	buffer_ids_for_range(snapshot &Snapshot, range AnchorRange) []u64
	folds_in_range(snapshot &Snapshot, range TextRange) []Fold
	folded_buffers(display &native.Entity) FoldedBuffers
	map_fold(display &native.Entity, creases []Crease)
	map_unfold(display &native.Entity, ranges []TextRange, inclusive bool)
	map_remove_type(display &native.Entity, ranges []TextRange, type_tag string)
	map_fold_buffers(display &native.Entity, ids []u64)
	map_unfold_buffers(display &native.Entity, ids []u64)
	remove_buffer_selections(editor &Editor, snapshot &Snapshot, ids &[]u64) bool
	invalidate_selection_goals(editor &Editor, snapshot &Snapshot)
	autoscroll_fit(editor &Editor)
	update_data_on_scroll(editor &Editor, update bool)
	inlay_visibility_changed(editor &Editor)
	emit(event BufferFoldEvent)
	notify()
	disable_header(display &native.Entity, buffer_id u64)
	update_widths(display &native.Entity, widths []RendererWidth) bool
	placeholder(display &native.Entity) Placeholder
	insert_creases(display &native.Entity, creases []Crease) []u64
	remove_creases(display &native.Entity, ids []u64) []RemovedCrease
	render_toggle(renderer &native.Entity, row u32, folded bool, callback ToggleCallback) RenderPlan
	render_trailer(renderer &native.Entity, row u32, folded bool) RenderPlan
	settings() Settings
	update_restoration(editor &Editor, ranges []PointRange)
	workspace_id(editor &Editor) ?i64
	file_path(buffer &native.Entity) ?string
	database() native.Entity
	spawn(work Work) native.Entity
	start_timer(ms u64) native.Entity
	delete_file_folds(db &native.Entity, workspace_id i64, file_path string) native.Entity
	save_file_folds(db &native.Entity, workspace_id i64, file_path string, folds []StoredFold) native.Entity
	get_file_folds(workspace_id i64, file_path &string) ![]StoredFold
	poll_native(task &native.Entity) NativePoll
	start_newline_scan(scan NewlineScan) native.Entity
	poll_newline_scan(task &native.Entity) NewlinePoll
	log_error(message string)
}

fn max_u32(a u32, b u32) u32 { return if a > b { a } else { b } }

fn min_u64(a u64, b u64) u64 { return if a < b { a } else { b } }

fn max_u64(a u64, b u64) u64 { return if a > b { a } else { b } }
