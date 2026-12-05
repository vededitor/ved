// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/editor/src/element/header.rs.
module editorheader

import sync.arc

pub struct NativeLease implements Drop {
pub:
	id       u64
	release  fn (u64)        @[required]
	releases arc.Atomic[int] @[required]
}

fn (mut lease NativeLease) drop() {
	lease.release(lease.id)
	lease.releases.add(1)
	lease.releases.drop()
}

pub struct Entity implements IClone {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn new_entity(id u64, release fn (u64), releases arc.Atomic[int]) Entity {
	return Entity{ owner: arc.new(NativeLease{ id: id, release: release, releases: releases }) }
}

pub fn (entity &Entity) clone() Entity { return Entity{ owner: entity.owner.clone() } }

pub fn (entity &Entity) id() u64 { return entity.owner.get().id }

pub fn (entity &Entity) strong_count() u64 { return entity.owner.strong_count() }

pub fn (entity &'a Entity) lease['a]() &'a NativeLease { return entity.owner.get() }

pub fn (mut entity Entity) release() { entity.owner.drop() }

pub struct WeakEntity {
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (entity &Entity) downgrade() WeakEntity {
	return WeakEntity{ owner: entity.owner.downgrade() }
}

pub fn (weak &WeakEntity) clone() WeakEntity { return WeakEntity{ owner: weak.owner.clone() } }

pub fn (weak &WeakEntity) upgrade() ?Entity {
	owner := weak.owner.upgrade() or { return none }
	return Entity{ owner: owner }
}

pub fn (mut weak WeakEntity) release() { weak.owner.drop() }

pub struct Point {
pub:
	x f64
	y f64
}

pub struct Size {
pub:
	width  f64
	height f64
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub fn (bounds Bounds) right() f64 { return bounds.origin.x + bounds.size.width }

pub fn (bounds Bounds) bottom() f64 { return bounds.origin.y + bounds.size.height }

pub struct TextPoint {
pub:
	row    u32
	column u32
}

pub struct Anchor {
pub:
	buffer_id u64
	id        u64
}

pub struct StickyItem {
pub:
	selection_start   Anchor
	source_text_start Anchor
	range_end         Anchor
}

pub struct Excerpt {
pub:
	buffer_id     u64
	context_start Anchor
	context_end   Anchor
	primary_start Anchor
}

pub struct ResolvedAnchor {
pub:
	anchor    Anchor
	buffer_id u64
}

pub struct Snapshot {
pub:
	native            Entity @[required]
	scroll_top        f64
	scroll_anchor_top f64
	show_line_numbers ?bool
	sticky_items      []StickyItem
	excerpts          []Excerpt
}

pub struct StickyHeader {
pub:
	sticky_row  u32
	start_point TextPoint
	offset      f64
}

pub struct JumpData {
pub:
	anchor               Anchor
	position             TextPoint
	line_offset_from_top u32
}

pub struct BlockLayout {
pub:
	is_buffer_header bool
	row              ?u32
}

pub struct Hitbox {
pub:
	id     u64
	bounds Bounds
}

pub struct GutterDimensions {
pub:
	right_padding f64
}

pub enum RelativeLineNumbers {
	disabled
	logical
	wrapped
}

pub enum TextAlign {
	left
	center
	right
}

pub enum Whitespace {
	none
	all
	selection
	boundary
	trailing
}

pub struct Color implements IClone {
pub:
	role    string
	opacity f64 = 1.0
}

pub fn (color &Color) clone() Color {
	return Color{ role: color.role.clone(), opacity: color.opacity }
}

pub fn (color &Color) with_opacity(value f64) Color {
	return Color{ role: color.role.clone(), opacity: value }
}

pub struct Theme {
pub:
	editor_background           Color
	editor_gutter_background    Color
	editor_subheader_background Color
	editor_line_number          Color
	panel_overlay_hover         Color
	border                      Color
	border_variant              Color
	border_focused              Color
	element_hover               Color
	element_selected            Color
	text_disabled               Color
	text_muted                  Color
	opaque_window               bool
	opaque_subheader            bool
}

pub struct Configuration implements Drop {
pub mut:
	file_header_height    u32    @[required]
	excerpt_header_height u32    @[required]
	header_padding        f64    @[required]
	default_title         string @[required]
	window_line_height    f64    @[required]
	default_line_numbers  bool
	file_icons            bool
	ui_font_size          f64
	buffer_font           Entity @[required]
}

pub struct EditorStyle {
pub:
	background Color
	text_align TextAlign
}

pub struct EditorElement {
pub:
	editor     Entity @[required]
	split_side ?string
	style      EditorStyle
}

pub struct PositionMap {
pub:
	native      Entity @[required]
	text_hitbox Hitbox
	line_height f64
}

pub struct EditorLayout {
pub:
	position_map   PositionMap @[required]
	gutter_hitbox  Hitbox
	content_origin Point
pub mut:
	sticky_headers []StickyHeaders
}

pub struct LineData {
pub:
	native Entity @[required]
}

pub struct ShapedLine {
pub:
	native Entity @[required]
	width  f64
}

pub struct StickyHeaderLine {
pub:
	row                  u32
	offset               f64
	line                 arc.Arc[LineData] @[required]
	line_number          []ShapedLine
	available_text_width f64
	hitbox               Hitbox
pub mut:
	elements []Entity
}

pub struct StickyHeaders {
pub:
	gutter_background    Color
	content_background   Color
	gutter_right_padding f64
pub mut:
	lines []StickyHeaderLine
}

pub interface WrapLookup {
	is_wrapped(row uint) bool
}

pub struct LayoutOptions {
pub:
	editor_width          f64
	line_height           f64
	scroll_pixel_position Point
	content_origin        Point
	gutter_dimensions     GutterDimensions
	gutter_hitbox         Hitbox
	text_hitbox           Hitbox
	relative_line_numbers RelativeLineNumbers
	relative_to           ?u32
}

pub struct MouseEvent {
pub:
	position  Point
	bubble    bool
	left      bool
	alt       bool
	secondary bool
}

pub struct StickyHoverHandler {
pub:
	hitboxes []Hitbox
	hovered  ?u64
}

pub struct StickyClickHandler {
pub:
	editor       Entity @[required]
	hitbox       Hitbox
	row          u32
	line         arc.Arc[LineData] @[required]
	position_map Entity            @[required]
	line_index   uint
}

pub struct SelectionChange {
pub:
	anchor         Anchor
	top_relative   f64
	clear_disjoint bool = true
	character_mode bool = true
}

pub struct FileStatus {
pub:
	conflicted bool
	modified   bool
	deleted    bool
	created    bool
}

pub enum LabelColor {
	normal
	conflict
	modified
	disabled
	created
	warning
	accent
	muted
}

pub struct DiffCount {
pub:
	added   u64
	removed u64
}

pub enum PathStyle {
	posix
	windows
}

pub struct FileRef {
pub:
	native        Entity @[required]
	relative_path string
	path_style    PathStyle
	can_open      bool
}

pub fn (file &FileRef) clone() FileRef {
	return FileRef{ native: file.native.clone(), relative_path: file.relative_path.clone(), path_style: file.path_style, can_open: file.can_open }
}

pub struct Breadcrumbs {
pub:
	native Entity @[required]
}

pub struct HeaderSnapshot {
pub:
	buffer_snapshot         Entity @[required]
	focus                   Entity @[required]
	file                    []FileRef
	read_only               bool
	editable                bool = true
	all_diff_hunks_expanded bool
	status                  ?FileStatus
	diff                    ?DiffCount
	buffer_present          bool
	buffer_conflict         bool
	buffer_dirty            bool
	visible_worktrees       uint
	focus_contains_focused  bool
	breadcrumbs             []Breadcrumbs
	addons                  []Entity
}

pub struct WorktreeEntry {
pub:
	id             u64
	canonical_path ?string
}

pub struct MenuSource {
pub:
	root_directory string
	root_is_dir    bool
	visible        bool
	entry          ?WorktreeEntry
}

pub enum NodeKind {
	div
	h_flex
	v_flex
	label
	button
	button_like
	icon
	indicator
	native
	diff_stat
	rem_size
	gradient
	right_click_menu
}

pub struct Gradient {
pub:
	angle        f64
	start_color  Color
	start_offset f64
	end_color    Color
	end_offset   f64
}

pub struct Tooltip {
pub:
	label  string
	action ?string
	meta   string
	focus  []Entity
}

pub enum ActionKind {
	toggle_fold
	open_file
	path_click
	stop_mouse
	copy_path
	reveal_project
	open_terminal
}

pub struct Action {
pub:
	kind      ActionKind
	owners    []Entity
	listeners []WeakEntity
	buffer_id u64
	folded    bool
	jump      JumpData
	text      string
	entry_id  u64
}

pub struct HoverAction {
pub:
	state Entity @[required]
}

pub struct MenuEntry {
pub:
	label       string
	action_name ?string
	callback    []Action
	native      []Entity
	separator   bool
}

pub struct Menu {
pub mut:
	entries []MenuEntry
	context []Entity
}

pub struct MenuFactory {
pub:
	editor          Entity @[required]
	focus           Entity @[required]
	file            []FileRef
	buffer_snapshot Entity @[required]
}

pub struct Node {
pub:
	kind        NodeKind
	id          string
	text        string
	properties  map[string]string
	color       []Color
	label_color ?LabelColor
	gradient    []Gradient
	tooltip     []Tooltip
	actions     []Action
	hover       []HoverAction
	menu        []MenuFactory
	native      []Entity
	children    []Node
}

pub struct BufferHeaderLayout {
pub:
	root               Node
	origin             Point
	available_width    f64
	min_content_height bool = true
}

// Only imported editor/display-map/layout/GPUI services are supplied by Host.
// Source-local selection, painting order, menu conditions and event bodies are V.
pub interface Host {
mut:
	configuration() Configuration
	theme() Theme
	point_for_anchor(snapshot &Snapshot, anchor Anchor, buffer_id u64) TextPoint
	display_row(snapshot &Snapshot, point TextPoint) u32
	buffer_anchor(snapshot &Snapshot, anchor Anchor) ?ResolvedAnchor
	anchor_offset(snapshot &Snapshot, anchor Anchor, buffer_id u64) u64
	relative_line_delta(snapshot &Snapshot, base u32, row u32, wrapped bool) i64
	layout_line(editor &EditorElement, row u32, snapshot &Snapshot, width f64, wrapping &WrapLookup) LineData
	shape_line_number(text string, color Color) ShapedLine
	populate_point_diagnostics(snapshot &Snapshot, row_start u32, row_end u32, line &LineData)
	prepaint_line(line &LineData, line_height f64, scroll Point, origin Point, offset f64, align TextAlign, width f64) []Entity
	insert_hitbox(bounds Bounds, block_except_scroll bool) Hitbox
	prepaint_root(root &Node, origin Point, available_width f64, min_content bool)
	whitespace_setting(editor &Entity) Whitespace
	hovered(hitbox Hitbox) bool
	register_mouse_move(handler StickyHoverHandler)
	register_mouse_down(handler StickyClickHandler)
	refresh()
	nearest_valid_point(position_map &Entity, position Point, row u32, line &LineData) TextPoint
	display_point_anchor(editor &Entity, point TextPoint) Anchor
	change_selection(editor &Entity, change SelectionChange)
	stop_propagation()
	pixel_snap_bounds(bounds Bounds) Bounds
	begin_layer()
	end_layer()
	paint_quad(bounds Bounds, color Color)
	push_mask(bounds Bounds)
	pop_mask()
	draw_line(line &LineData, layout &EditorLayout, row u32, origin Point, offset f64, whitespace Whitespace, extra_diagnostics_empty bool)
	paint_element(element &Entity)
	paint_line_number(line &ShapedLine, origin Point, height f64, align TextAlign) !
	log_error(message string)
	set_ibeam(hitbox Hitbox)
	header_snapshot(editor &Entity, excerpt &Excerpt) HeaderSnapshot
	keyed_hover_state(buffer_id u64) Entity
	hover_value(state &Entity) bool
	set_hover(state &Entity, value bool)
	notify(state &Entity)
	resolve_file_path(snapshot &Entity, include_root bool) ?string
	file_name(path &string, style PathStyle) ?string
	file_icon(filename &string) ?string
	chevron_icon(expanded bool) ?string
	alt_click_text() string
	addon_control(addon &Entity, excerpt &Excerpt, buffer_snapshot &Entity) ?Entity
	render_breadcrumbs(breadcrumbs &Breadcrumbs, font &Entity, editor &Entity, ellipsis bool) Entity
	toggle_fold_all(editor &Entity)
	fold_buffer(editor &Entity, buffer_id u64)
	unfold_buffer(editor &Entity, buffer_id u64)
	open_excerpts(editor &Entity, jump JumpData, secondary bool)
	menu_source(editor &Entity, file &FileRef) ?MenuSource
	absolutize(root &string, relative &string) string
	parent_path(path &string) ?string
	display_path(path &string, style PathStyle) string
	current_addons(editor &Entity) []Entity
	extend_menu(addon &Entity, mut menu Menu, buffer_snapshot &Entity)
	write_clipboard(text string)
	reveal_in_project_panel(editor &Entity, entry_id u64)
	open_terminal(working_directory string, local bool)
}

pub fn (action &Action) clone() Action {
	mut owners := []Entity{}
	for i in 0 .. action.owners.len { owners << action.owners[i].clone() }
	mut listeners := []WeakEntity{}
	for i in 0 .. action.listeners.len { listeners << action.listeners[i].clone() }
	return Action{ kind: action.kind, owners: owners, listeners: listeners, buffer_id: action.buffer_id, folded: action.folded, jump: action.jump, text: action.text.clone(), entry_id: action.entry_id }
}

pub fn (entry &MenuEntry) clone() MenuEntry {
	mut callbacks := []Action{}
	for i in 0 .. entry.callback.len { callbacks << entry.callback[i].clone() }
	mut native := []Entity{}
	for i in 0 .. entry.native.len { native << entry.native[i].clone() }
	return MenuEntry{ label: entry.label.clone(), action_name: entry.action_name, callback: callbacks, native: native, separator: entry.separator }
}

pub fn (menu &Menu) clone() Menu {
	mut entries := []MenuEntry{}
	for i in 0 .. menu.entries.len { entries << menu.entries[i].clone() }
	mut context := []Entity{}
	for i in 0 .. menu.context.len { context << menu.context[i].clone() }
	return Menu{ entries: entries, context: context }
}

fn (mut config Configuration) drop() {
	config.buffer_font.release()
	config.default_title = ''
}
