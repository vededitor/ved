module imageviewer

import sync.arc
import math

fn release_native(_ u64) {}

fn cancel_native(_ u64) {}

struct TestHost {
mut:
	releases          arc.Atomic[int] @[required]
	cancellations     arc.Atomic[int] @[required]
	image             Entity          @[required]
	created           int = 1
	events            []string
	renders           []Entity
	metadata          ?ImageSize = ImageSize{ width: 400, height: 200 }
	paths             []FilePath = [path('/root/image.png')]
	filename          string     = 'image.png'
	deleted           bool
	git               bool = true
	icons             bool = true
	crumbs            bool = true
	ignored           bool
	has_entry         bool = true
	visible_worktrees uint = 2
	root_exists       bool = true
	image_handlers    []ImageEventHandler
	git_handlers      []GitEventHandler
	release_handlers  []ReleaseHandler
	mouse_up_handlers []ViewBinding
	editor_handlers   []ZoomEditorHandler
	observe_handlers  []ObserveHandler
	views             []ImageView
	zoom              f32 = 1.25
	editor_value      string
	db_workspace      ?u64       = u64(3)
	db_paths          []FilePath = [path('/root/image.png')]
	db_error          string
	unit_pending      int
	worktree_pending  int
	image_pending     int
	unit_error        string
	worktree_error    string
	image_error       string
	closed_window     bool
}

fn fixture(counter arc.Atomic[int], cancellations arc.Atomic[int]) TestHost {
	return TestHost{ releases: counter.clone(), cancellations: cancellations, image: new_entity(1, release_native, counter) }
}

fn fixture_host() TestHost { return fixture(arc.new_atomic(0), arc.new_atomic(0)) }

fn (mut h TestHost) entity() Entity {
	h.created++
	return new_entity(u64(h.created), release_native, h.releases.clone())
}

fn (mut h TestHost) request() NativeRequest {
	return NativeRequest{ native: h.entity(), cancel: cancel_native, cancellations: h.cancellations.clone() }
}

fn (h &TestHost) render_clones() []Entity {
	mut result := []Entity{}
	for i in 0 .. h.renders.len { result << h.renders[i].clone() }
	return result
}

fn (h &TestHost) path_clones() []FilePath {
	mut result := []FilePath{}
	for i in 0 .. h.paths.len { result << h.paths[i].clone() }
	return result
}

fn (h &TestHost) db_path_clones() []FilePath {
	mut result := []FilePath{}
	for i in 0 .. h.db_paths.len { result << h.db_paths[i].clone() }
	return result
}

fn (mut h TestHost) image_snapshot(_ &Entity) ImageSnapshot {
	return ImageSnapshot{ image: h.image.clone(), metadata: h.metadata, absolute_path: h.path_clones(), filename: h.filename.clone(), project_path: ProjectPath{ worktree_id: 7, path: path('image.png') }, deleted: h.deleted }
}

fn (mut h TestHost) get_render_image(image &Entity) []Entity {
	h.events << 'get:${image.id()}'
	return h.render_clones()
}

fn (mut h TestHost) use_render_image(image &Entity) []Entity {
	h.events << 'use:${image.id()}'
	return h.render_clones()
}

fn (mut h TestHost) drop_window_image(image &Entity) ! { h.events << 'atlas:${image.id()}' }

fn (mut h TestHost) drop_app_image(image &Entity) { h.events << 'app-drop:${image.id()}' }

fn (mut h TestHost) remove_asset(image &Entity) { h.events << 'asset:${image.id()}' }

fn (mut h TestHost) focus_handle() Entity { return h.entity() }

fn (mut h TestHost) subscribe_image(_ &Entity, handler ImageEventHandler) {
	h.image_handlers << handler
}

fn (mut h TestHost) subscribe_git(_ &Entity, handler GitEventHandler) { h.git_handlers << handler }

fn (mut h TestHost) on_release(handler ReleaseHandler) { h.release_handlers << handler }

fn (mut h TestHost) notify(_ &WeakEntity) { h.events << 'notify' }

fn (mut h TestHost) title_changed(_ &WeakEntity) { h.events << 'title' }

fn (mut h TestHost) reveal_path(_ &Entity, file &FilePath) {
	h.events << 'reveal:${file.bytes.bytestr()}'
}

fn (mut h TestHost) settings() Settings {
	return Settings{ git_status: h.git, file_icons: h.icons, breadcrumbs: h.crumbs, buffer_font: h.entity(), editor_background: 'editor', panel_background: 'panel', border: 'border', text_color: 'text', small_text_rems: 0.75 }
}

fn (mut h TestHost) request_layout(w f32, height f32) u64 {
	assert w == 1 && height == 1
	return 123
}

fn (mut h TestHost) prepaint_root(_ &Node, bounds Bounds) {
	h.events << 'prepaint:${bounds.origin.x}:${bounds.origin.y}'
}

fn (mut h TestHost) paint(_ &Node) { h.events << 'paint' }

fn (mut h TestHost) register_mouse_up(binding ViewBinding) { h.mouse_up_handlers << binding }

fn (mut h TestHost) mutate_view(target &Entity, mutation ViewMutation) {
	h.events << 'mutate:${mutation.action}:${mutation.zoom}'
	if h.views.len > 0 {
		mut view := h.views.pop()
		mut identity := view.identity.upgrade() or { panic('live view') }
		defer { identity.release() }
		assert identity.id() == target.id()
		mutation.apply(mut view, mut h)
		h.views << view
	} else {
		if mutation.action == .set_zoom { h.zoom = mutation.zoom }
	}
}

fn (mut h TestHost) read_zoom(_ &Entity) f32 {
	return if h.views.len > 0 { h.views[0].zoom_level } else { h.zoom }
}

fn (mut h TestHost) log_error(message string) { h.events << 'error:${message}' }

fn (mut h TestHost) compact_path(file &FilePath) string { return file.bytes.bytestr() }

fn (mut h TestHost) file_icon(_ &FilePath) ?string { return 'image-icon' }

fn (mut h TestHost) git_status(_ &Entity, _ &ProjectPath) string {
	h.events << 'git'
	return 'modified'
}

fn (mut h TestHost) git_entry(_ &Entity, _ &ProjectPath) ?GitEntry {
	if !h.has_entry { return none }
	return GitEntry{ ignored: h.ignored }
}

fn (mut h TestHost) git_label_color(status string, ignored bool, selected bool) string {
	return '${status}:${ignored}:${selected}'
}

fn (mut h TestHost) breadcrumb_source(_ &Entity, _ &ProjectPath) BreadcrumbSource {
	return BreadcrumbSource{
		visible_worktrees: h.visible_worktrees
		root_names:        if h.root_exists {
			[path('root')]
		} else {
			[]FilePath{}
		}
		path_style:        'posix'
	}
}

fn (mut h TestHost) join_path(root &FilePath, relative &FilePath) FilePath {
	return path(root.bytes.bytestr() + '/' + relative.bytes.bytestr())
}

fn (mut h TestHost) display_path(file &FilePath, _ string) string { return file.bytes.bytestr() }

fn (mut h TestHost) new_single_line_editor() Entity {
	h.events << 'new-editor'
	return h.entity()
}

fn (mut h TestHost) set_editor_text(_ &Entity, value string) {
	h.editor_value = value
	h.events << 'text:${h.editor_value}'
}

fn (mut h TestHost) set_editor_style(_ &Entity, color string, center bool, small f32) {
	assert color == 'text' && center && small == 0.75
	h.events << 'style'
}

fn (mut h TestHost) select_all(_ &Entity) { h.events << 'select-all' }

fn (mut h TestHost) subscribe_editor(_ &Entity, handler ZoomEditorHandler) Entity {
	h.editor_handlers << handler
	return h.entity()
}

fn (mut h TestHost) focus_editor(_ &Entity) { h.events << 'focus-editor' }

fn (mut h TestHost) editor_text(_ &Entity) string { return h.editor_value.clone() }

fn (mut h TestHost) observe_image(_ &Entity, handler ObserveHandler) Entity {
	h.observe_handlers << handler
	return h.entity()
}

fn (mut h TestHost) blur() { h.events << 'blur' }

fn (mut h TestHost) stop_propagation() { h.events << 'stop' }

fn (mut h TestHost) invalid_item(file &FilePath, local bool, message string) Entity {
	h.events << 'invalid:${file.bytes.bytestr()}:${local}:${message}'
	return h.entity()
}

fn (mut h TestHost) register_project_item(kind string) { h.events << 'project:${kind}' }

fn (mut h TestHost) register_serializable_item(kind string) { h.events << 'serializable:${kind}' }

fn (mut h TestHost) workspace_database_id(_ &Entity) ?u64 { return h.db_workspace }

fn (mut h TestHost) enter_window() !Entity {
	if h.closed_window { return error('window closed') }
	return h.entity()
}

fn (mut h TestHost) global_db() ImageViewerDb { return ImageViewerDb{ native: h.entity() } }

fn (mut h TestHost) db_get_blob(_ &Entity, query string, item u64, workspace u64) ![]FilePath {
	assert query == get_image_path_sql
	h.events << 'get-path:${item}:${workspace}'
	if h.db_error != '' { return error(h.db_error) }
	return h.db_path_clones()
}

fn (mut h TestHost) db_begin_save(_ &Entity, query string, item u64, workspace u64, file &FilePath) NativeRequest {
	assert query == save_image_path_sql
	h.events << 'save:${item}:${workspace}:${file.bytes}'
	return h.request()
}

fn (mut h TestHost) poll_unit(_ &Entity) UnitPoll {
	if h.unit_pending > 0 {
		h.unit_pending--
		return UnitPoll{ state: .pending }
	}
	if h.unit_error != '' { return UnitPoll{ state: .failed, message: h.unit_error.clone() } }
	return UnitPoll{ state: .ready }
}

fn (mut h TestHost) delete_unloaded_items(db ImageViewerDb, table string, workspace u64, alive []u64) NativeRequest {
	mut owned := db
	defer { owned.drop() }
	h.events << 'cleanup:${table}:${workspace}:${alive}'
	return h.request()
}

fn (mut h TestHost) begin_find_worktree(_ &Entity, file &FilePath, visible bool) NativeRequest {
	assert !visible
	h.events << 'find:${file.bytes.bytestr()}'
	return h.request()
}

fn (mut h TestHost) poll_worktree(_ &Entity) WorktreePoll {
	if h.worktree_pending > 0 {
		h.worktree_pending--
		return WorktreePoll{ state: .pending }
	}
	if h.worktree_error != '' {
		return WorktreePoll{ state: .failed, message: h.worktree_error.clone() }
	}
	return WorktreePoll{ state: .ready, worktree: [h.entity()], worktree_id: 7, relative_path: path('image.png') }
}

fn (mut h TestHost) begin_open_image(_ &Entity, file &ProjectPath) NativeRequest {
	h.events << 'open:${file.worktree_id}:${file.path.bytes.bytestr()}'
	return h.request()
}

fn (mut h TestHost) poll_image(_ &Entity) ImagePoll {
	if h.image_pending > 0 {
		h.image_pending--
		return ImagePoll{ state: .pending }
	}
	if h.image_error != '' { return ImagePoll{ state: .failed, message: h.image_error.clone() } }
	return ImagePoll{ state: .ready, image_item: [h.entity()] }
}

fn (mut h TestHost) allocate_view_identity() Entity { return h.entity() }

fn (mut h TestHost) store_new_view(identity Entity, view ImageView) Entity {
	h.views << view
	return identity
}

fn (mut h TestHost) log_debug(message string) { h.events << 'debug:${message}' }

fn make_view(owner &Entity, mut h TestHost) ImageView {
	return new_image_view(owner, h.entity(), h.entity(), mut h)
}

fn close_enough(a f32, b f32) bool { return math.abs(f64(a - b)) < 0.0001 }

fn test_zoom_clamps_anchors_resets_and_fit_is_not_upscaled() {
	mut h := fixture_host()
	owner := h.entity()
	mut view := make_view(&owner, mut h)
	view.container_bounds = Bounds{ origin: Point{ x: 10, y: 20 }, size: Size{ width: 200, height: 100 } }
	view.pan_offset = Point{ x: 10, y: 5 }
	view.set_zoom(2, Point{ x: 160, y: 70 }, mut h)
	assert view.zoom_level == 2 && view.pan_offset == Point{ x: -30, y: 10 }
	view.set_zoom(100, none, mut h)
	assert view.zoom_level == 20
	view.set_zoom(-1, none, mut h)
	assert view.zoom_level == 0.1
	view.zoom_in(mut h)
	view.zoom_out(mut h)
	assert close_enough(view.zoom_level, 0.1)
	view.fit_to_view(mut h)
	assert view.zoom_level == 0.5 && view.pan_offset == Point{}
	view.zoom_to_actual_size(mut h)
	assert view.zoom_level == 1
	view.reset_zoom(mut h)
	assert view.zoom_level == 1
	assert compute_fit_to_view_zoom(Bounds{ size: Size{ width: 1000, height: 1000 } }, ImageSize{ width: 1, height: 1 }) == 1
	assert compute_fit_to_view_zoom(Bounds{ size: Size{ width: 100, height: 0 } }, ImageSize{ width: 200, height: 0 }) == 0.5
}

fn test_scroll_line_conversion_modifier_zoom_drag_and_pinch() {
	mut h := fixture_host()
	owner := h.entity()
	mut view := make_view(&owner, mut h)
	view.handle_scroll_wheel(ScrollEvent{ delta: Point{ x: 2, y: -1 }, lines: true }, mut h)
	assert view.pan_offset == Point{ x: 40, y: -20 }
	view.handle_scroll_wheel(ScrollEvent{ delta: Point{ y: 1 }, lines: true, control: true }, mut h)
	assert close_enough(view.zoom_level, 1.2)
	view.handle_scroll_wheel(ScrollEvent{ delta: Point{ y: -20 }, platform: true }, mut h)
	assert close_enough(view.zoom_level, 1)
	view.handle_mouse_down(MouseEvent{ button: .right }, mut h)
	assert !view.is_dragging()
	view.handle_mouse_down(MouseEvent{ button: .middle, position: Point{ x: 10, y: 10 } }, mut h)
	view.handle_mouse_move(MouseEvent{ position: Point{ x: 15, y: 5 } }, mut h)
	assert view.pan_offset == Point{ x: 45, y: -25 }
	view.handle_mouse_up(MouseEvent{}, mut h)
	assert !view.is_dragging()
	view.handle_pinch(PinchEvent{ delta: 0.5 }, mut h)
	assert close_enough(view.zoom_level, 1.5)
}

fn test_pending_image_replacement_same_render_and_asset_release() {
	mut h := fixture_host()
	owner := h.entity()
	mut view := make_view(&owner, mut h)
	a := h.image.clone()
	b := h.entity()
	render1 := h.entity()
	render2 := h.entity()
	mut pending := []Entity{}
	view.update_displayed_image(&a, mut pending, mut h)
	assert view.pending_image.len == 1
	mut first := [render1.clone()]
	view.update_displayed_image(&a, mut first, mut h)
	assert view.pending_image.len == 0 && view.displayed_image[0].source_image.id() == a.id()
	before := h.events.len
	mut same := [render1.clone()]
	view.update_displayed_image(&a, mut same, mut h)
	assert h.events.len == before
	mut next := [render2.clone()]
	view.update_displayed_image(&a, mut next, mut h)
	assert 'atlas:${render1.id()}' in h.events && 'asset:${a.id()}' !in h.events
	mut new_source := [render1.clone()]
	view.update_displayed_image(&b, mut new_source, mut h)
	assert 'atlas:${render2.id()}' in h.events && 'asset:${a.id()}' in h.events
	mut waiting := []Entity{}
	view.update_displayed_image(&a, mut waiting, mut h)
	mut waiting_other := []Entity{}
	view.update_displayed_image(&b, mut waiting_other, mut h)
	assert view.pending_image[0].id() == b.id()
}

fn test_first_layout_fit_checkerboard_and_drag_global_mouseup() {
	mut h := fixture_host()
	owner := h.entity()
	mut view := make_view(&owner, mut h)
	h.renders = [h.entity()]
	element := new_image_content(owner.clone())
	assert element.id() == none && element.source_location() == none && element.request_layout(mut h) == 123
	bounds := Bounds{ origin: Point{ x: 7, y: 9 }, size: Size{ width: 200, height: 200 } }
	view.last_mouse_position = Point{ x: 1, y: 1 }
	state := element.prepaint(mut view, bounds, mut h) or { panic('prepaint') }
	assert view.zoom_level == 0.5 && state.dragging
	assert state.root.children[0].properties['left'] == '0.0' && state.root.children[0].properties['top'] == '50.0'
	assert state.root.children[0].children[0].children[0].properties['square_size'] == '16.0'
	mut states := [state]
	element.paint(mut states, mut h)
	assert states.len == 0 && h.mouse_up_handlers.len == 1 && h.events[h.events.len - 1] == 'paint'
	h.views << view
	handler := h.mouse_up_handlers.pop()
	handler.handle(ViewMutation{ mouse: MouseEvent{ bubble: false } }, mut h)
	assert h.views[0].is_dragging()
	handler.handle(ViewMutation{ mouse: MouseEvent{ bubble: true } }, mut h)
	assert !h.views[0].is_dragging()
}

fn test_metadata_git_title_notifications_and_release_callback() {
	mut h := fixture_host()
	owner := h.entity()
	mut view := make_view(&owner, mut h)
	h.metadata = ImageSize{ width: 20, height: 10 }
	view.on_image_event(.reload_needed, mut h)
	assert h.events.filter(it == 'title').len == 0
	view.on_image_event(.reloaded, mut h)
	dimensions := view.image_size or { panic('dimensions') }
	assert dimensions.width == 20
	git := h.git_handlers.pop()
	git.handle(.other, mut h)
	git.handle(.diff_base_changed, mut h)
	assert h.events.filter(it == 'title').len == 2
	h.renders = [h.entity()]
	release := h.release_handlers.pop()
	release.run(mut h)
	assert 'app-drop:${h.renders[0].id()}' in h.events && 'asset:${h.image.id()}' in h.events
	assert to_item_events(.title_changed) == [ItemEvent.update_tab, .update_breadcrumbs]
}

fn test_item_path_git_icons_breadcrumbs_and_split_state() {
	mut h := fixture_host()
	owner := h.entity()
	mut view := make_view(&owner, mut h)
	tooltip := view.tab_tooltip_text(mut h) or { panic('path') }
	assert tooltip == '/root/image.png'
	tab := view.tab_content(TabParams{ selected: true, preview: true, text_color: 'normal' }, mut h)
	assert tab.text == 'image.png' && tab.properties['color'] == 'modified:false:true' && tab.properties['italic'] == 'true'
	icon := view.tab_icon(mut h) or { panic('icon') }
	assert icon.text == 'image-icon'
	crumbs := view.breadcrumbs(mut h) or { panic('crumbs') }
	assert crumbs.text == 'root/image.png' && crumbs.highlights.len == 0
	h.visible_worktrees = 1
	assert breadcrumbs_text_for_image(&view.project, &view.image_item, mut h) == 'image.png'
	h.has_entry = false
	plain := view.tab_content(TabParams{ text_color: 'normal' }, mut h)
	assert plain.properties['color'] == 'normal'
	h.icons = false
	assert view.tab_icon(mut h) == none
	h.crumbs = false
	assert view.breadcrumb_location(mut h) == .hidden
	h.deleted = true
	assert view.has_deleted_file(mut h) && view.buffer_kind() == 'singleton' && view.can_split()
	view.zoom_level = 3
	view.pan_offset = Point{ x: 5, y: 7 }
	view.container_bounds = Bounds{}
	view.last_mouse_position = Point{}
	split := view.clone_on_split(mut h)
	assert split.id() > 0 && h.views[0].zoom_level == 3 && h.views[0].pan_offset == Point{ x: 5, y: 7 }
	assert h.views[0].container_bounds == none && h.views[0].last_mouse_position == none && h.views[0].pending_image.len == 0 && h.views[0].displayed_image.len == 0
	assert !view.should_serialize(.title_changed) && serialized_item_kind() == 'ImageView'
	init(mut h)
	assert 'project:ImageView' in h.events && 'serializable:ImageView' in h.events
}

fn test_toolbar_editor_sanitization_width_key_filter_commit_and_reset() {
	mut h := fixture_host()
	owner := h.entity()
	toolbar_owner := h.entity()
	mut toolbar := new_toolbar(&toolbar_owner)
	assert activate_toolbar(mut toolbar, &owner, mut h) == .primary_right
	toolbar.start_editing_zoom(mut h)
	assert h.editor_value == '125' && toolbar.zoom_subscription.len == 1
	editor := toolbar.editor_owner() or { panic('editor') }
	h.editor_value = 'a1٢2-3%456'
	handler := h.editor_handlers.pop()
	handler.handle(mut toolbar, &editor, .edited, mut h)
	assert h.editor_value == '1234'
	root := toolbar.render(mut h)
	assert root.children.len == 4 && root.children[1].properties['width'] == '44.0'
	root.children[1].toolbar_bindings[0].handle(mut toolbar, KeyEvent{ key_char: 'x' }, mut h)
	assert h.events[h.events.len - 1] == 'stop'
	before := h.events.len
	root.children[1].toolbar_bindings[0].handle(mut toolbar, KeyEvent{ key_char: 'x', control: true }, mut h)
	assert h.events.len == before
	root.children[1].toolbar_bindings[1].handle(mut toolbar, KeyEvent{}, mut h)
	assert h.events[h.events.len - 1] == 'blur'
	toolbar.commit_edit(mut h)
	assert toolbar.zoom_editor.len == 0 && close_enough(h.zoom, 12.34)
	label := toolbar.render(mut h)
	assert label.children[1].children[0].text == '1234%'
	label.children[1].view_bindings[0].handle(ViewMutation{ mouse: MouseEvent{ button: .right } }, mut h)
	assert h.events[h.events.len - 1].starts_with('mutate:reset_zoom')
	toolbar.start_editing_zoom(mut h)
	h.editor_value = '0'
	toolbar.commit_edit(mut h)
	assert toolbar.zoom_editor.len == 0
	assert toolbar.set_active_pane_item(&[]Entity{}, mut h) == .hidden && toolbar.subscription.len == 0
}

fn test_toolbar_weak_expiry_and_retained_editor_node() {
	mut h := fixture_host()
	mut owner := h.entity()
	toolbar_owner := h.entity()
	mut toolbar := new_toolbar(&toolbar_owner)
	activate_toolbar(mut toolbar, &owner, mut h)
	toolbar.start_editing_zoom(mut h)
	weak := toolbar.zoom_editor[0].downgrade()
	mut roots := [toolbar.render(mut h)]
	toolbar.cancel_edit(mut h)
	mut live := weak.upgrade() or { panic('render owns editor') }
	live.release()
	roots = []Node{}
	assert weak.upgrade() == none
	owner.release()
	root := toolbar.render(mut h)
	assert root.kind == .div && root.children.len == 0
	toolbar.start_editing_zoom(mut h)
	assert toolbar.zoom_editor.len == 0
}

fn test_zoom_percentage_rust_unicode_plus_and_u32_bounds() {
	assert parse_zoom_percentage('\u00a0+150\u3000')! == 150
	assert parse_zoom_percentage('+4294967295')! == u32(4294967295)
	assert parse_zoom_percentage('0001')! == 1
	for invalid in ['', '+', '-0', '1_50', '0x10', '1e3', '++1', '4294967296', '١٥٠'] {
		if _ := parse_zoom_percentage(invalid.clone()) {
			assert false, invalid
		}
	}
	mut h := fixture_host()
	owner := h.entity()
	toolbar_owner := h.entity()
	mut toolbar := new_toolbar(&toolbar_owner)
	activate_toolbar(mut toolbar, &owner, mut h)
	toolbar.start_editing_zoom(mut h)
	h.editor_value = '\u00a0+150\u3000'
	toolbar.commit_edit(mut h)
	assert close_enough(h.zoom, 1.5)
}

fn test_zoom_percentage_rust_saturating_float_display() {
	assert rounded_zoom_percentage(f32(math.nan())) == 0
	assert rounded_zoom_percentage(f32(math.inf(1))) == 2147483647
	assert rounded_zoom_percentage(f32(math.inf(-1))) == -2147483648
	assert rounded_zoom_percentage(f32(1e30)) == 2147483647
	assert rounded_zoom_percentage(f32(-1e30)) == -2147483648
	assert rounded_zoom_percentage(1.255) == 126
	assert rounded_zoom_percentage(-1.255) == -126
	mut h := fixture_host()
	owner := h.entity()
	toolbar_owner := h.entity()
	mut toolbar := new_toolbar(&toolbar_owner)
	activate_toolbar(mut toolbar, &owner, mut h)
	h.zoom = f32(math.nan())
	toolbar.start_editing_zoom(mut h)
	assert h.editor_value == '0'
	toolbar.cancel_edit(mut h)
	h.zoom = f32(math.inf(1))
	root := toolbar.render(mut h)
	assert root.children[1].children[0].text == '2147483647%'
}

fn test_deserialize_pending_order_success_errors_and_window_close() {
	mut h := fixture_host()
	h.worktree_pending = 1
	h.image_pending = 1
	mut task := deserialize(h.entity(), 3, 8, mut h)
	assert task.poll(mut h) == .pending && task.stage == .worktree
	assert task.poll(mut h) == .pending && task.stage == .image
	assert task.poll(mut h) == .ready && h.views.len == 1
	assert h.events.index('get-path:8:3') < h.events.index('find:/root/image.png') && h.events.index('find:/root/image.png') < h.events.index('open:7:image.png')
	result := task.image_view() or { panic('view') }
	assert result.id() > 0
	h.db_paths = []FilePath{}
	mut absent := deserialize(h.entity(), 3, 9, mut h)
	assert absent.poll(mut h) == .failed && absent.message == 'No image path found'
	h.db_paths = [path('/other')]
	h.worktree_error = 'missing'
	mut missing := deserialize(h.entity(), 3, 10, mut h)
	assert missing.poll(mut h) == .failed && missing.message == 'Path not found: missing'
	h.worktree_error = ''
	h.closed_window = true
	mut closed := deserialize(h.entity(), 3, 11, mut h)
	assert closed.poll(mut h) == .failed && closed.message == 'window closed'
}

fn test_serialization_native_blob_pending_failure_and_cleanup_query() {
	mut h := fixture_host()
	owner := h.entity()
	view := make_view(&owner, mut h)
	workspace := h.entity()
	h.paths = [FilePath{ bytes: [u8(0xff), 0x2f, 0x61] }]
	h.unit_pending = 1
	mut task := view.serialize(&workspace, 9, mut h) or { panic('save') }
	assert task.poll(mut h) == .pending
	assert task.poll(mut h) == .ready
	assert 'save:9:3:[255, 47, 97]' in h.events
	h.db_workspace = none
	assert view.serialize(&workspace, 1, mut h) == none
	mut request := cleanup(3, [u64(9), 10], mut h)
	request.pending = false
	assert 'cleanup:image_viewers:3:[9, 10]' in h.events
	assert migrations[0].contains('item_id INTEGER UNIQUE') && migrations[0].contains('ON DELETE CASCADE') && migrations[0].ends_with('STRICT;')
}

fn cancelled_task_scope(mut h TestHost) {
	h.worktree_pending = 2
	mut task := deserialize(h.entity(), 3, 1, mut h)
	assert task.poll(mut h) == .pending
}

fn test_dropping_pending_deserialize_cancels_owning_native_request() {
	mut h := fixture_host()
	cancelled_task_scope(mut h)
	assert h.cancellations.load() == 1
}

fn complete_lifecycle_scope(counter arc.Atomic[int], cancelled arc.Atomic[int]) int {
	mut h := fixture(counter, cancelled)
	owner := h.entity()
	toolbar_owner := h.entity()
	mut view := make_view(&owner, mut h)
	h.renders = [h.entity()]
	mut roots := [view.render(mut h)]
	content := new_image_content(owner.clone())
	state := content.prepaint(mut view, Bounds{ size: Size{ width: 200, height: 200 } }, mut h) or { panic('state') }
	mut states := [state]
	content.paint(mut states, mut h)
	mut toolbar := new_toolbar(&toolbar_owner)
	activate_toolbar(mut toolbar, &owner, mut h)
	toolbar.start_editing_zoom(mut h)
	roots << toolbar.render(mut h)
	toolbar.cancel_edit(mut h)
	mut task := deserialize(h.entity(), 3, 8, mut h)
	assert task.poll(mut h) == .ready
	result := task.image_view() or { panic('result') }
	assert result.id() > 0
	workspace := h.entity()
	mut save := view.serialize(&workspace, 8, mut h) or { panic('save') }
	assert save.poll(mut h) == .ready
	return h.created
}

fn test_complete_resource_graph_releases_images_views_editors_tasks_and_subscriptions() {
	counter := arc.new_atomic(0)
	cancelled := arc.new_atomic(0)
	created := complete_lifecycle_scope(counter.clone(), cancelled.clone())
	assert counter.load() == created
	assert cancelled.load() == 0
}

fn activate_toolbar(mut toolbar ImageViewToolbarControls, owner &Entity, mut h TestHost) Location {
	mut active := [owner.clone()]
	result := toolbar.set_active_pane_item(&active, mut h)
	active = []Entity{}
	return result
}
