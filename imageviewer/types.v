// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/image_viewer/src/image_viewer.rs.
module imageviewer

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

pub const min_zoom = f32(0.1)
pub const max_zoom = f32(20)
pub const zoom_step = f32(1.1)
pub const scroll_line_multiplier = f32(20)
pub const base_square_size = f32(32)
pub const zoom_editor_min_digits = 3 // Reserve room for common values like 100%.
pub const zoom_editor_max_digits = 4 // MAX_ZOOM is 2000%.
pub const zoom_editor_approx_char_width = f32(8) // Approximate width of one small UI digit.
pub const zoom_editor_horizontal_padding = f32(12) // Extra room for cursor and editor edge padding.

pub enum ViewAction {
	/// Zoom in the image.
	zoom_in
	/// Zoom out the image.
	zoom_out
	/// Reset zoom to 100%.
	reset_zoom
	/// Fit the image to view.
	fit_to_view
	/// Zoom to actual size (100%).
	zoom_to_actual_size
	reveal_in_file_manager
	scroll
	pinch
	mouse_down_left
	mouse_down_middle
	mouse_up_left
	mouse_up_middle
	mouse_move
	release_drag
	set_zoom
}

pub struct Point {
pub:
	x f32
	y f32
}

pub fn (a Point) plus(b Point) Point { return Point{ x: a.x + b.x, y: a.y + b.y } }

pub fn (a Point) minus(b Point) Point { return Point{ x: a.x - b.x, y: a.y - b.y } }

pub fn (a Point) times(r f32) Point { return Point{ x: a.x * r, y: a.y * r } }

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct ImageSize {
pub:
	width  u32
	height u32
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct FilePath implements IClone {
pub:
	bytes []u8
}

pub fn path(text string) FilePath { return FilePath{ bytes: text.bytes() } }

pub fn (p &FilePath) clone() FilePath { return FilePath{ bytes: p.bytes.clone() } }

pub struct ProjectPath {
pub:
	worktree_id u64
	path        FilePath
}

pub fn (p &ProjectPath) clone() ProjectPath {
	return ProjectPath{ worktree_id: p.worktree_id, path: p.path.clone() }
}

pub struct ImageSnapshot implements Drop {
pub mut:
	image         Entity @[required]
	metadata      ?ImageSize
	absolute_path []FilePath
	filename      string
	project_path  ProjectPath
	deleted       bool
}

pub struct Settings implements Drop {
pub mut:
	git_status        bool
	file_icons        bool
	breadcrumbs       bool
	buffer_font       Entity @[required]
	editor_background string
	panel_background  string
	border            string
	text_color        string
	small_text_rems   f32
}

fn (mut settings Settings) drop() {
	settings.buffer_font.release()
	settings.editor_background = ''
	settings.panel_background = ''
	settings.border = ''
	settings.text_color = ''
}

pub struct GitEntry {
pub:
	ignored bool
}

pub struct BreadcrumbSource {
pub:
	visible_worktrees uint
	root_names        []FilePath
	path_style        string
}

pub enum ImageEvent {
	metadata_updated
	file_handle_changed
	reloaded
	reload_needed
}

pub enum GitEvent {
	diff_base_changed
	other
}

pub enum ItemEvent {
	update_tab
	update_breadcrumbs
}

pub enum Location {
	hidden
	primary_left
	primary_right
}

pub enum Button {
	left
	middle
	right
	other
}

pub struct ScrollEvent {
pub:
	position Point
	delta    Point
	lines    bool
	control  bool
	platform bool
}

pub struct MouseEvent {
pub:
	position Point
	button   Button
	bubble   bool
}

pub struct PinchEvent {
pub:
	position Point
	delta    f32
}

pub struct KeyEvent {
pub:
	control  bool
	platform bool
	key_char ?string
}

pub struct ViewMutation {
pub:
	action ViewAction
	zoom   f32
	scroll ScrollEvent
	mouse  MouseEvent
	pinch  PinchEvent
}

pub enum BindingEvent {
	action
	click
	scroll
	pinch
	mouse_down_left
	mouse_down_middle
	mouse_up_left
	mouse_up_middle
	mouse_move
	mouse_up_any
	mouse_down_right
}

pub struct ViewBinding {
pub:
	event    BindingEvent
	target   WeakEntity @[required]
	mutation ViewMutation
}

pub struct ImageEventHandler {
pub:
	target WeakEntity @[required]
}

pub struct GitEventHandler {
pub:
	target WeakEntity @[required]
}

pub struct ReleaseHandler {
pub:
	image_item Entity @[required]
}

pub struct DisplayedImage {
pub mut:
	source_image Entity @[required]
	render_image Entity @[required]
}

pub struct ImageView {
pub:
	identity   WeakEntity @[required]
	image_item Entity     @[required]
	project    Entity     @[required]
	focus      Entity     @[required]
pub mut:
	zoom_level          f32 = 1
	pan_offset          Point
	last_mouse_position ?Point
	container_bounds    ?Bounds
	image_size          ?ImageSize
	pending_image       []Entity
	displayed_image     []DisplayedImage
}

pub struct ImageContentElement {
pub:
	image_view Entity @[required]
}

pub struct PrepaintState {
pub mut:
	root     Node
	dragging bool
}

pub enum NodeKind {
	div
	h_flex
	label
	icon
	icon_button
	image
	image_content
	checkerboard
	editor
	invalid_item
}

pub struct Tooltip {
pub:
	label  string
	action string
	meta   string
}

pub enum ToolbarAction {
	start_edit
	cancel
	confirm
	key_filter
}

pub struct ToolbarBinding {
pub:
	target WeakEntity @[required]
	action ToolbarAction
}

pub struct Node {
pub:
	kind             NodeKind
	id               string
	text             string
	properties       map[string]string
	tooltip          []Tooltip
	native           []Entity
	view_bindings    []ViewBinding
	toolbar_bindings []ToolbarBinding
	content          []ImageContentElement
	children         []Node
}

pub struct TabParams {
pub:
	selected   bool
	preview    bool
	detail     ?uint
	text_color string
}

pub struct Breadcrumbs {
pub:
	text       string
	highlights []int
	font       Entity @[required]
}

pub struct ProjectItemRef {
pub:
	entity Entity @[required]
}

pub struct InvalidItem {
pub:
	native Entity @[required]
}

pub enum EditorEvent {
	blurred
	edited
	other
}

pub struct ZoomEditorHandler {
pub:
	toolbar WeakEntity @[required]
}

pub struct ObserveHandler {
pub:
	toolbar WeakEntity @[required]
}

pub struct ImageViewToolbarControls {
pub:
	identity WeakEntity @[required]
pub mut:
	image_view        []WeakEntity
	subscription      []Entity
	zoom_editor       []Entity
	zoom_subscription []Entity
}

pub enum AsyncState {
	pending
	ready
	failed
}

pub struct WorktreePoll implements Drop {
pub mut:
	state         AsyncState
	worktree      []Entity
	worktree_id   u64
	relative_path FilePath
	message       string
}

pub struct ImagePoll implements Drop {
pub mut:
	state      AsyncState
	image_item []Entity
	message    string
}

pub struct UnitPoll {
pub:
	state   AsyncState
	message string
}

pub struct NativeRequest implements Drop {
pub mut:
	native        Entity          @[required]
	cancel        fn (u64)        @[required]
	cancellations arc.Atomic[int] @[required]
	pending       bool = true
}

fn (mut request NativeRequest) drop() {
	if request.pending {
		request.cancel(request.native.id())
		request.cancellations.add(1)
		request.pending = false
	}
	request.native.release()
	request.cancellations.drop()
}

pub struct ImageViewerDb implements Drop {
pub mut:
	native Entity @[required]
}

fn (mut db ImageViewerDb) drop() { db.native.release() }

pub interface Host {
mut:
	image_snapshot(item &Entity) ImageSnapshot
	get_render_image(image &Entity) []Entity
	use_render_image(image &Entity) []Entity
	drop_window_image(render_image &Entity) !
	drop_app_image(render_image &Entity)
	remove_asset(image &Entity)
	focus_handle() Entity
	subscribe_image(item &Entity, handler ImageEventHandler)
	subscribe_git(project &Entity, handler GitEventHandler)
	on_release(handler ReleaseHandler)
	notify(target &WeakEntity)
	title_changed(target &WeakEntity)
	reveal_path(project &Entity, path &FilePath)
	settings() Settings
	request_layout(width_fraction f32, height_fraction f32) u64
	prepaint_root(root &Node, bounds Bounds)
	paint(root &Node)
	register_mouse_up(binding ViewBinding)
	mutate_view(target &Entity, mutation ViewMutation)
	read_zoom(target &Entity) f32
	log_error(message string)
	compact_path(path &FilePath) string
	file_icon(path &FilePath) ?string
	git_status(project &Entity, path &ProjectPath) string
	git_entry(project &Entity, path &ProjectPath) ?GitEntry
	git_label_color(status string, ignored bool, selected bool) string
	breadcrumb_source(project &Entity, path &ProjectPath) BreadcrumbSource
	join_path(root &FilePath, relative &FilePath) FilePath
	display_path(path &FilePath, style string) string
	new_single_line_editor() Entity
	set_editor_text(editor &Entity, text string)
	set_editor_style(editor &Entity, color string, centered bool, small_rems f32)
	select_all(editor &Entity)
	subscribe_editor(editor &Entity, handler ZoomEditorHandler) Entity
	focus_editor(editor &Entity)
	editor_text(editor &Entity) string
	observe_image(view &Entity, handler ObserveHandler) Entity
	blur()
	stop_propagation()
	invalid_item(path &FilePath, local bool, message string) Entity
	register_project_item(kind string)
	register_serializable_item(kind string)
	workspace_database_id(workspace &Entity) ?u64
	enter_window() !Entity
	global_db() ImageViewerDb
	db_get_blob(db &Entity, query string, item_id u64, workspace_id u64) ![]FilePath
	db_begin_save(db &Entity, query string, item_id u64, workspace_id u64, image_path &FilePath) NativeRequest
	poll_unit(request &Entity) UnitPoll
	delete_unloaded_items(db ImageViewerDb, table string, workspace_id u64, alive_items []u64) NativeRequest
	begin_find_worktree(project &Entity, image_path &FilePath, visible bool) NativeRequest
	poll_worktree(request &Entity) WorktreePoll
	begin_open_image(project &Entity, path &ProjectPath) NativeRequest
	poll_image(request &Entity) ImagePoll
	allocate_view_identity() Entity
	store_new_view(identity Entity, view ImageView) Entity
	log_debug(message string)
}

fn (mut snapshot ImageSnapshot) drop() {
	snapshot.image.release()
	snapshot.absolute_path = []FilePath{}
	snapshot.filename = ''
	snapshot.project_path = ProjectPath{}
}

pub enum ImageViewEvent {
	title_changed
}

pub interface ProjectItemVisitor {
mut:
	visit(id u64, item &Entity)
}

fn (mut result WorktreePoll) drop() {
	result.worktree = []Entity{}
	result.relative_path = FilePath{}
	result.message = ''
}

fn (mut result ImagePoll) drop() {
	result.image_item = []Entity{}
	result.message = ''
}
