// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/editor/src/element/mouse.rs.
module editormouse

import sync.arc

pub struct Point {
pub:
	x f64
	y f64
}

pub struct Bounds {
pub:
	origin Point
	size   Point
}

pub fn (bounds Bounds) contains(point Point) bool {
	return point.x >= bounds.origin.x && point.y >= bounds.origin.y && point.x < bounds.origin.x + bounds.size.x && point.y < bounds.origin.y + bounds.size.y
}

pub struct DisplayPoint {
pub:
	row    u32
	column u32
}

pub struct PointForPosition {
pub:
	nearest_valid   DisplayPoint
	exact_unclipped DisplayPoint
	valid           bool
}

pub struct RowRange {
pub:
	start u32
	end   u32
}

pub struct Anchor {
pub:
	buffer_id u64
	offset    u64
	row       u32
	column    u32
}

pub struct Selection {
pub:
	id       u64
	start    Anchor
	end      Anchor
	reversed bool
}

pub struct HintGlyph {
pub:
	buffer_id ?u64
	hint_id   u64
	position  Anchor
	offset    int
}

pub struct CursorKey {
pub:
	replica_id   u64
	selection_id u64
}

pub fn (key CursorKey) map_key() string { return '${key.replica_id}:${key.selection_id}' }

pub struct RemoteSelection {
pub:
	replica_id u64
	selection  Selection
}

pub enum Bias {
	left
	right
}

pub enum SplitSide {
	left
	right
}

pub enum MouseButton {
	left
	right
	middle
	other
}

pub enum DispatchPhase {
	capture
	bubble
}

pub enum PressureStage {
	normal
	force
	other
}

pub enum ColumnarMode {
	from_mouse
	from_selection
}

pub enum DoubleClickInMultibuffer {
	select
	open
}

pub enum TouchPhase {
	started
	moved
	ended
	other
}

pub enum ScrollKind {
	pixels
	lines
}

pub struct Modifiers {
pub mut:
	shift     bool
	control   bool
	alt       bool
	secondary bool
}

pub fn (mods Modifiers) modified() bool {
	return mods.shift || mods.control || mods.alt || mods.secondary
}

pub struct MouseDownEvent {
pub:
	position    Point
	button      MouseButton
	click_count u32 = 1
	modifiers   Modifiers
}

pub struct MouseUpEvent {
pub:
	position    Point
	button      MouseButton
	click_count u32 = 1
	modifiers   Modifiers
}

pub struct MouseMoveEvent {
pub:
	position       Point
	pressed_button ?MouseButton
	modifiers      Modifiers
}

pub struct MousePressureEvent {
pub:
	position  Point
	stage     PressureStage
	modifiers Modifiers
}

pub struct ClickEvent {
pub:
	mouse     bool = true
	down      MouseDownEvent
	up        MouseUpEvent
	modifiers Modifiers
}

pub struct ScrollDelta {
pub:
	kind  ScrollKind
	delta Point
}

pub struct ScrollEvent {
pub:
	delta       ScrollDelta
	modifiers   Modifiers
	touch_phase TouchPhase
}

pub struct Hitbox {
pub:
	id     u64
	bounds Bounds
}

pub fn (box Hitbox) is_hovered(window &Window) bool { return window.hovered[box.id] }

pub fn (box Hitbox) should_handle_scroll(window &Window) bool { return window.scrollable[box.id] }

pub struct DiffHunk {
pub:
	unfolded     bool
	display_rows RowRange
	buffer_rows  RowRange
	hitbox       ?Hitbox
}

pub struct DiffControl {
pub:
	row    u32
	bounds Bounds
}

pub struct InlineBlame {
pub:
	bounds    Bounds
	buffer_id u64
	entry     string
}

pub struct BlamePopover {
pub:
	bounds         ?Bounds
	keyboard_grace bool
}

pub struct DiffIndicator {
pub:
	start  Anchor
	end    Anchor
	active bool
}

pub struct GutterIndicator {
pub:
	row    u32
	active bool
}

pub enum DragKind {
	none
	ready
	dragging
}

pub struct DragState {
pub mut:
	kind             DragKind
	selection        Selection
	click_position   Point
	down_time_ms     u64
	drop_cursor      Selection
	hide_drop_cursor bool
}

pub enum SelectKind {
	begin
	begin_columnar
	extend
	update
	end
}

pub struct SelectPhase {
pub:
	kind         SelectKind
	position     DisplayPoint
	click_count  u32
	add          bool
	reset        bool
	mode         ColumnarMode
	goal_column  u32
	scroll_delta Point
}

pub struct Settings {
pub:
	double_click_in_multibuffer DoubleClickInMultibuffer
	drag_enabled                bool
	drag_delay_ms               u64
	middle_click_paste          bool
	scroll_sensitivity          f64 = 1
	fast_scroll_sensitivity     f64 = 4
	mouse_wheel_zoom            bool
	horizontal_scroll_margin    f64
}

pub struct FontStyle {
pub:
	family string
	size   f64 = 16
}

pub interface TextMetrics {
	em_width(style &FontStyle) ?f64
}

pub struct MissingTextMetrics {}

pub fn (metrics &MissingTextMetrics) em_width(style &FontStyle) ?f64 { return none }

pub struct Window {
pub mut:
	default_prevented bool
	hovered           map[u64]bool
	scrollable        map[u64]bool
	text_metrics      TextMetrics = MissingTextMetrics{}
}

pub struct Context {
pub mut:
	now_ms                        u64
	is_macos                      bool
	is_primary_selection_platform bool
	diff_review_feature           bool
	notifications                 u64
	propagation_stopped           bool
	refreshes                     u64
}

pub fn (mut cx Context) notify() { cx.notifications++ }

pub fn (mut cx Context) stop_propagation() { cx.propagation_stopped = true }

pub fn (mut cx Context) refresh() { cx.refreshes++ }

pub interface PositionGeometry {
	point_for_position(position Point) PointForPosition
	inlay_hint_glyph_for_position(position Point) ?HintGlyph
	display_point_to_anchor(point DisplayPoint, bias Bias) Anchor
	anchor_to_display(anchor Anchor) DisplayPoint
	display_to_pixel(point DisplayPoint) ?Point
	anchor_to_pixel(anchor Anchor) ?Point
	display_to_buffer_row(row u32) u32
	has_worktree_file(anchor Anchor) bool
	line_len(row u32) u32
	clip_point(point DisplayPoint, bias Bias) DisplayPoint
	remote_selection(start Anchor, end Anchor) ?RemoteSelection
}

pub struct PositionMap {
pub:
	geometry                 PositionGeometry
	text_hitbox              Hitbox
	gutter_hitbox            Hitbox
	diff_hunk_controls       []DiffControl
	display_hunks            []DiffHunk
	inline_blame             ?InlineBlame
	line_height              f64 = 16
	em_layout_width          f64 = 8
	scroll_position          Point
	snapshot_scroll_position Point
	scroll_max               Point
}

pub struct LineNumbers {
pub:
	segments map[u32][]Bounds
}

pub interface EditorResource {
	editor_resource_marker()
}

pub struct EmptyEditorResource {}

pub fn (resource &EmptyEditorResource) editor_resource_marker() {}

pub struct NativeEditor {
pub:
	resource EditorResource
}

pub fn editor_identity(resource EditorResource) arc.Arc[NativeEditor] {
	return arc.new(NativeEditor{ resource: resource })
}

pub interface TaskResource {
mut:
	cancel()
}

pub struct TaskHandle implements Drop {
pub mut:
	resource TaskResource
}

pub fn (mut task TaskHandle) drop() { task.resource.cancel() }

pub enum TimerKind {
	diff_indicator
	gutter_indicator
	cursor_expiry
}

pub struct TimerContinuation {
pub:
	editor arc.Weak[NativeEditor]
	kind   TimerKind
	cursor CursorKey
	due_ms u64
}

pub interface MenuResource {
	menu_resource_marker()
}

pub interface ElementResource {
	element_resource_marker()
}

pub struct MenuOwner {
pub:
	resource MenuResource
}

pub struct Element {
pub:
	resource ElementResource
}

pub enum MenuPositionKind {
	pinned_to_screen
	pinned_to_editor
}

pub struct MenuPosition {
pub:
	kind   MenuPositionKind
	screen Point
	source Anchor
	offset Point
}

pub struct MouseContextMenu {
pub:
	position MenuPosition
	menu     arc.Arc[MenuOwner]
}

pub struct MenuPlacement {
pub:
	position    Point
	margin      f64  = 8
	priority    int  = 1
	min_content bool = true
}

pub enum ActionKind {
	set_gutter_hovered
	update_diff_review_drag
	show_blame_popover
	hide_blame_popover
	update_hovered_link
	hover_at
	update_inlay_link
	hide_hovered_link
	toggle_diff_hunk
	open_excerpts
	select
	gutter_context_menu
	deploy_context_menu
	end_diff_review_drag
	move_selection_on_drop
	insert
	click_hovered_link
	apply_scroll_delta
	scroll
	zoom_font
}

pub struct Action {
pub:
	kind         ActionKind
	position     DisplayPoint
	point        PointForPosition
	mouse        Point
	has_mouse    bool
	row          u32
	row_range    RowRange
	line_offset  u32
	buffer_id    u64
	anchor       ?Anchor
	hint         ?HintGlyph
	flag         bool
	secondary    bool
	shift        bool
	modifiers    Modifiers
	selection    Selection
	select       SelectPhase
	delta        Point
	scroll_delta ScrollDelta
	text         string
}

// Synchronous commands map to imported Editor methods; commands own text
// payloads. Snapshot arguments are borrowed only for the call. Timer and UI
// adapters consume actual owners and return native cancellation/UI owners.
pub interface EditorServices {
mut:
	execute(action Action, snapshot &PositionMap)
	schedule(continuation TimerContinuation) TaskHandle
	inlay_command_contains(snapshot &PositionMap, glyph ?HintGlyph) bool
	hint_is_resolved(hint HintGlyph) bool
	apply_hint_edits(hint HintGlyph) bool
	activate_inlay_command(snapshot &PositionMap, down ?HintGlyph, up ?HintGlyph) bool
	columnar_mode(modifiers Modifiers) ?ColumnarMode
	add_selection(modifiers Modifiers) bool
	link_modifier(modifiers Modifiers) bool
	selection_intersects(snapshot &PositionMap, point PointForPosition, selection Selection) bool
	read_primary() ?string
	filter_scroll_delta(delta Point, phase TouchPhase) Point
	prepaint_menu(menu arc.Arc[MenuOwner], placement MenuPlacement) Element
}

pub struct Editor {
pub:
	identity arc.Arc[NativeEditor]
pub mut:
	services                   EditorServices
	settings                   Settings
	diff_review_drag           bool
	hovered_diff_hunk_row      ?u32
	blame_popover              ?BlamePopover
	show_diff_review_button    bool
	ai_disabled                bool
	diff_indicator             ?DiffIndicator
	diff_indicator_task        ?TaskHandle
	gutter_indicator           ?GutterIndicator
	gutter_indicator_task      ?TaskHandle
	mouse_context_menu         MouseContextMenuSlot
	hover_focused              bool
	pending_mouse_down         ?MouseDownEvent
	prev_pressure_stage        ?PressureStage
	selection_drag             DragState
	newest_selection           Selection
	pending_selection          bool
	pending_nonempty_selection bool
	autoscroll_requested       bool
	singleton                  bool = true
	read_only                  bool
	has_project                bool
	gutter_right_padding       f64
	enable_mouse_wheel_zoom    bool
	forbid_vertical_scroll     bool
	font_style                 FontStyle
	next_selection_id          u64
	has_collaboration_hub      bool
	hovered_cursors            map[string]TaskHandle
}

pub struct EditorElement {
pub:
	editor     arc.Arc[NativeEditor]
	split_side ?SplitSide
}

pub struct EditorLayout {
pub:
	minimap      bool
	position_map arc.Arc[PositionMap]
	line_numbers arc.Arc[LineNumbers]
	hitbox       Hitbox
	settings     Settings
}

pub struct ScrollListener {
pub:
	editor           arc.Arc[NativeEditor]
	position_map     arc.Arc[PositionMap]
	hitbox           Hitbox
	base_sensitivity f64
	fast_sensitivity f64
pub mut:
	delta ScrollDelta
}

pub struct MouseListeners {
pub:
	editor       arc.Arc[NativeEditor]
	position_map arc.Arc[PositionMap]
	line_numbers arc.Arc[LineNumbers]
	split_side   ?SplitSide
pub mut:
	captured_mouse_down ?MouseDownEvent
	scroll              ScrollListener
}

// An optional owning menu uses zero-or-one storage so `as_ref` is a real
// lifetime-bound borrow; matching an owning Option field otherwise moves it.
pub struct MouseContextMenuSlot {
mut:
	values []MouseContextMenu
}

pub fn menu_slot(menu MouseContextMenu) MouseContextMenuSlot {
	return MouseContextMenuSlot{ values: [menu] }
}

pub fn (slot &MouseContextMenuSlot) is_some() bool { return slot.values.len != 0 }

pub fn (slot &'a MouseContextMenuSlot) as_ref['a]() ?&'a MouseContextMenu {
	if slot.values.len == 0 { return none }
	return &slot.values[0]
}
