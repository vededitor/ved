module editorheader

import sync.arc

fn release_native(_ u64) {}

struct TestHost {
mut:
	releases             arc.Atomic[int] @[required]
	created              int
	events               []string
	points               map[u64]TextPoint
	hovered_id           u64
	hover                bool
	moves                []StickyHoverHandler
	clicks               []StickyClickHandler
	path                 []string = ['src/main.rs']
	file                 bool     = true
	file_can_open        bool     = true
	selected_breadcrumbs bool     = true
	read_only            bool
	editable             bool        = true
	expanded             bool        = true
	status               ?FileStatus = FileStatus{ modified: true }
	diff                 ?DiffCount  = DiffCount{ added: 2, removed: 1 }
	opaque               bool        = true
	opaque_header        bool        = true
	conflict             bool
	dirty                bool   = true
	visible_worktrees    uint   = 2
	addon_controls       []bool = [false, true, true]
	next_addon           int
	root_is_dir          bool    = true
	worktree_visible     bool    = true
	entry                bool    = true
	canonical            ?string = '/canonical/main.rs'
	number_error         bool
	numbers              bool = true
}

fn (mut h TestHost) entity() Entity {
	h.created++
	return new_entity(u64(h.created), release_native, h.releases.clone())
}

fn (mut h TestHost) configuration() Configuration {
	return Configuration{ file_header_height: 2, excerpt_header_height: 1, header_padding: 0.5, default_title: 'untitled', window_line_height: 10, default_line_numbers: h.numbers, file_icons: true, ui_font_size: 16, buffer_font: h.entity() }
}

fn (mut h TestHost) theme() Theme {
	return Theme{ editor_background: Color{ role: 'editor' }, editor_gutter_background: Color{ role: 'gutter' }, editor_subheader_background: Color{ role: 'subheader' }, editor_line_number: Color{ role: 'number' }, panel_overlay_hover: Color{ role: 'overlay' }, border: Color{ role: 'border' }, border_variant: Color{ role: 'separator' }, border_focused: Color{ role: 'focused' }, element_hover: Color{ role: 'hover' }, element_selected: Color{ role: 'selected' }, text_disabled: Color{ role: 'disabled' }, text_muted: Color{ role: 'muted' }, opaque_window: h.opaque, opaque_subheader: h.opaque_header }
}

fn (mut h TestHost) point_for_anchor(_ &Snapshot, a Anchor, _ u64) TextPoint {
	return h.points[a.id] or { TextPoint{ row: u32(a.id) } }
}

fn (mut h TestHost) display_row(_ &Snapshot, p TextPoint) u32 { return p.row }

fn (mut h TestHost) buffer_anchor(_ &Snapshot, a Anchor) ?ResolvedAnchor {
	if a.id == 999 { return none }
	return ResolvedAnchor{ anchor: a, buffer_id: a.buffer_id }
}

fn (mut h TestHost) anchor_offset(_ &Snapshot, a Anchor, _ u64) u64 { return a.id }

fn (mut h TestHost) relative_line_delta(_ &Snapshot, base u32, row u32, wrapped bool) i64 {
	h.events << 'relative:${wrapped}'
	return i64(row) - i64(base)
}

fn (mut h TestHost) layout_line(_ &EditorElement, row u32, _ &Snapshot, _ f64, _ &WrapLookup) LineData {
	h.events << 'layout:${row}'
	return LineData{ native: h.entity() }
}

fn (mut h TestHost) shape_line_number(text string, _ Color) ShapedLine {
	h.events << 'number:${text}'
	return ShapedLine{ native: h.entity(), width: 8 }
}

fn (mut h TestHost) populate_point_diagnostics(_ &Snapshot, start u32, end u32, _ &LineData) {
	h.events << 'diagnostics:${start}:${end}'
}

fn (mut h TestHost) prepaint_line(_ &LineData, _ f64, _ Point, _ Point, offset f64, _ TextAlign, _ f64) []Entity {
	h.events << 'prepaint:${offset}'
	return [h.entity()]
}

fn (mut h TestHost) insert_hitbox(bounds Bounds, block bool) Hitbox {
	assert block
	h.events << 'hitbox'
	return Hitbox{ id: u64(h.events.len), bounds: bounds }
}

fn (mut h TestHost) prepaint_root(_ &Node, origin Point, width f64, min_content bool) {
	h.events << 'root:${origin.y}:${width}:${min_content}'
}

fn (mut h TestHost) whitespace_setting(_ &Entity) Whitespace { return .all }

fn (mut h TestHost) hovered(box Hitbox) bool { return box.id == h.hovered_id }

fn (mut h TestHost) register_mouse_move(handler StickyHoverHandler) { h.moves << handler }

fn (mut h TestHost) register_mouse_down(handler StickyClickHandler) { h.clicks << handler }

fn (mut h TestHost) refresh() { h.events << 'refresh' }

fn (mut h TestHost) nearest_valid_point(_ &Entity, _ Point, row u32, _ &LineData) TextPoint {
	return TextPoint{ row: row, column: 3 }
}

fn (mut h TestHost) display_point_anchor(_ &Entity, p TextPoint) Anchor {
	return Anchor{ buffer_id: 1, id: p.row }
}

fn (mut h TestHost) change_selection(_ &Entity, change SelectionChange) {
	assert change.clear_disjoint && change.character_mode
	h.events << 'select:${change.anchor.id}:${change.top_relative}'
}

fn (mut h TestHost) stop_propagation() { h.events << 'stop' }

fn (mut h TestHost) pixel_snap_bounds(bounds Bounds) Bounds {
	h.events << 'snap:${bounds.origin.y}'
	return bounds
}

fn (mut h TestHost) begin_layer() { h.events << 'layer' }

fn (mut h TestHost) end_layer() { h.events << 'end' }

fn (mut h TestHost) paint_quad(bounds Bounds, color Color) {
	h.events << 'quad:${color.role}:${bounds.origin.y}'
}

fn (mut h TestHost) push_mask(_ Bounds) { h.events << 'mask' }

fn (mut h TestHost) pop_mask() { h.events << 'unmask' }

fn (mut h TestHost) draw_line(_ &LineData, _ &EditorLayout, row u32, _ Point, _ f64, whitespace Whitespace, empty bool) {
	assert whitespace == .all && empty
	h.events << 'draw:${row}'
}

fn (mut h TestHost) paint_element(_ &Entity) { h.events << 'element' }

fn (mut h TestHost) paint_line_number(_ &ShapedLine, origin Point, _ f64, align TextAlign) ! {
	assert align == .left
	h.events << 'paint-number:${origin.x}'
	if h.number_error { return error('number-error') }
}

fn (mut h TestHost) log_error(message string) { h.events << 'error:${message}' }

fn (mut h TestHost) set_ibeam(_ Hitbox) { h.events << 'ibeam' }

fn (mut h TestHost) header_snapshot(_ &Entity, _ &Excerpt) HeaderSnapshot {
	mut files := []FileRef{}
	if h.file {
		files << FileRef{ native: h.entity(), relative_path: 'src/main.rs', path_style: .posix, can_open: h.file_can_open }
	}
	mut breadcrumbs := []Breadcrumbs{}
	if h.selected_breadcrumbs { breadcrumbs << Breadcrumbs{ native: h.entity() } }
	return HeaderSnapshot{
		buffer_snapshot:         h.entity()
		focus:                   h.entity()
		file:                    files
		read_only:               h.read_only
		editable:                h.editable
		all_diff_hunks_expanded: h.expanded
		status:                  h.status
		diff:                    h.diff
		buffer_present:          true
		buffer_conflict:         h.conflict
		buffer_dirty:            h.dirty
		visible_worktrees:       h.visible_worktrees
		focus_contains_focused:  true
		breadcrumbs:             breadcrumbs
		addons:                  [
			h.entity(),
			h.entity(),
			h.entity(),
		]
	}
}

fn (mut h TestHost) keyed_hover_state(_ u64) Entity { return h.entity() }

fn (mut h TestHost) hover_value(_ &Entity) bool { return h.hover }

fn (mut h TestHost) set_hover(_ &Entity, v bool) { h.hover = v }

fn (mut h TestHost) notify(_ &Entity) { h.events << 'notify' }

fn (mut h TestHost) resolve_file_path(_ &Entity, root bool) ?string {
	h.events << 'root-path:${root}'
	if h.path.len == 0 { return none }
	return h.path[0].clone()
}

fn (mut h TestHost) file_name(path &string, style PathStyle) ?string {
	if path.ends_with('/') { return none }
	return if style == .windows { path.all_after_last('\\') } else { path.all_after_last('/') }
}

fn (mut h TestHost) file_icon(_ &string) ?string { return 'file-rust' }

fn (mut h TestHost) chevron_icon(expanded bool) ?string {
	return if expanded { 'down' } else { 'right' }
}

fn (mut h TestHost) alt_click_text() string { return 'Alt-click' }

fn (mut h TestHost) addon_control(_ &Entity, _ &Excerpt, _ &Entity) ?Entity {
	index := h.next_addon
	h.next_addon++
	h.events << 'control:${index}'
	if index < h.addon_controls.len && h.addon_controls[index] { return h.entity() }
	return none
}

fn (mut h TestHost) render_breadcrumbs(_ &Breadcrumbs, _ &Entity, _ &Entity, ellipsis bool) Entity {
	assert ellipsis
	h.events << 'breadcrumbs'
	return h.entity()
}

fn (mut h TestHost) toggle_fold_all(_ &Entity) { h.events << 'all' }

fn (mut h TestHost) fold_buffer(_ &Entity, id u64) { h.events << 'fold:${id}' }

fn (mut h TestHost) unfold_buffer(_ &Entity, id u64) { h.events << 'unfold:${id}' }

fn (mut h TestHost) open_excerpts(_ &Entity, jump JumpData, secondary bool) {
	h.events << 'open:${jump.anchor.id}:${secondary}'
}

fn (mut h TestHost) menu_source(_ &Entity, _ &FileRef) ?MenuSource {
	mut entry := ?WorktreeEntry(none)
	if h.entry { entry = WorktreeEntry{ id: 9, canonical_path: h.canonical } }
	return MenuSource{ root_directory: '/root', root_is_dir: h.root_is_dir, visible: h.worktree_visible, entry: entry }
}

fn (mut h TestHost) absolutize(root &string, relative &string) string {
	return '${*root}/${*relative}'
}

fn (mut h TestHost) parent_path(path &string) ?string {
	if !path.contains('/') { return none }
	return path.all_before_last('/')
}

fn (mut h TestHost) display_path(path &string, _ PathStyle) string { return path.clone() }

fn (mut h TestHost) current_addons(_ &Entity) []Entity { return [h.entity(), h.entity()] }

fn (mut h TestHost) extend_menu(_ &Entity, mut menu Menu, _ &Entity) {
	h.events << 'extend'
	menu.entries << MenuEntry{ label: 'Addon' }
}

fn (mut h TestHost) write_clipboard(text string) { h.events << 'clipboard:${text}' }

fn (mut h TestHost) reveal_in_project_panel(_ &Entity, id u64) { h.events << 'reveal:${id}' }

fn (mut h TestHost) open_terminal(path string, local bool) {
	h.events << 'terminal:${path}:${local}'
}

struct Wraps {}

fn (_ &Wraps) is_wrapped(_ uint) bool { return false }

fn make_editor(mut h TestHost) EditorElement {
	return EditorElement{ editor: h.entity(), style: EditorStyle{ background: Color{ role: 'content' } } }
}

fn item(start u64, end u64) StickyItem {
	return StickyItem{ selection_start: Anchor{ id: start }, source_text_start: Anchor{ id: start }, range_end: Anchor{ id: end } }
}

fn excerpt() Excerpt {
	return Excerpt{ buffer_id: 1, context_start: Anchor{ buffer_id: 1, id: 1 }, context_end: Anchor{ buffer_id: 1, id: 40 }, primary_start: Anchor{ buffer_id: 1, id: 3 } }
}

fn fixture_host() TestHost { return TestHost{ releases: arc.new_atomic(0) } }

fn test_nested_sticky_rows_skip_duplicates_short_scopes_and_fractional_pushout() {
	mut h := fixture_host()
	editor := make_editor(mut h)
	snapshot := Snapshot{
		native:       h.entity()
		scroll_top:   8.5
		sticky_items: [
			item(1, 30),
			item(3, 10),
			item(3, 20),
			item(4, 5),
			item(10, 20),
			item(20, 21),
		]
	}
	rows := editor.sticky_headers(&snapshot, mut h)
	assert rows.len == 2
	assert rows[0].sticky_row == 1 && rows[0].offset == 0
	assert rows[1].sticky_row == 3 && rows[1].offset == 0.5
	assert editor.should_show_buffer_headers()
	split := EditorElement{ editor: h.entity(), split_side: 'left' }
	assert !split.should_show_buffer_headers()
}

fn test_scope_column_uses_source_only_on_same_row() {
	mut h := fixture_host()
	h.points[1] = TextPoint{ row: 1, column: 2 }
	h.points[2] = TextPoint{ row: 1, column: 7 }
	h.points[3] = TextPoint{ row: 2, column: 9 }
	editor := make_editor(mut h)
	one := Snapshot{ native: h.entity(), scroll_top: 4, sticky_items: [StickyItem{ selection_start: Anchor{ id: 1 }, source_text_start: Anchor{ id: 2 }, range_end: Anchor{ id: 20 } }] }
	two := Snapshot{ native: h.entity(), scroll_top: 4, sticky_items: [StickyItem{ selection_start: Anchor{ id: 1 }, source_text_start: Anchor{ id: 3 }, range_end: Anchor{ id: 20 } }] }
	a := editor.sticky_headers(&one, mut h)
	b := editor.sticky_headers(&two, mut h)
	assert a[0].start_point.column == 7 && b[0].start_point.column == 0
}

fn test_jump_selection_inclusive_excerpt_end_and_fallback_saturate() {
	mut h := fixture_host()
	ex := excerpt()
	snapshot := Snapshot{ native: h.entity(), scroll_anchor_top: 4, excerpts: [Excerpt{ buffer_id: 2, context_start: Anchor{ buffer_id: 2, id: 10 }, context_end: Anchor{ buffer_id: 2, id: 15 } }] }
	jump := header_jump_data(&snapshot, 5, 3, &ex, {
		u64(1): Anchor{ buffer_id: 2, id: 15 }
	}, mut h)
	assert jump.anchor.buffer_id == 2 && jump.position.row == 15 && jump.line_offset_from_top == 9
	fallback := header_jump_data(&snapshot, 0, 1, &ex, {
		u64(1): Anchor{ id: 999 }
	}, mut h)
	assert fallback.anchor.id == 3 && fallback.line_offset_from_top == 0
	missing := header_jump_data(&snapshot, 5, 1, &ex, {
		u64(1): Anchor{ buffer_id: 2, id: 25 }
	}, mut h)
	assert missing.line_offset_from_top == 26
}

fn test_sticky_buffer_gradient_prepaint_and_next_header_collision() {
	mut h := fixture_host()
	editor := make_editor(mut h)
	ex := excerpt()
	snapshot := Snapshot{ native: h.entity() }
	result := editor.layout_sticky_buffer_header(&ex, Point{ y: 9.5 }, 10, 5, &snapshot, Hitbox{ bounds: Bounds{ origin: Point{ y: 100 }, size: Size{ width: 90 } } }, [u64(1)], [
		BlockLayout{ is_buffer_header: false, row: 10 },
		BlockLayout{ is_buffer_header: true },
		BlockLayout{ is_buffer_header: true, row: 11 },
		BlockLayout{ is_buffer_header: true, row: 12 },
	], map[u64]Anchor{}, mut h)
	assert result.origin.y == 95 && result.available_width == 85 && result.min_content_height
	assert result.root.children[0].gradient[0].start_color.opacity == 0
	assert result.root.children[0].gradient[0].end_offset == 0.6
	assert 'root:95.0:85.0:true' in h.events
}

fn test_layout_reverses_prepaint_relative_numbers_and_restores_row_order() {
	mut h := fixture_host()
	editor := make_editor(mut h)
	snapshot := Snapshot{
		native:       h.entity()
		scroll_top:   8.5
		sticky_items: [
			item(1, 30),
			item(3, 20),
		]
	}
	options := LayoutOptions{ editor_width: 100, line_height: 10, gutter_hitbox: Hitbox{ bounds: Bounds{ size: Size{ width: 20 } } }, text_hitbox: Hitbox{ bounds: Bounds{ origin: Point{ x: 20 }, size: Size{ width: 80 } } }, relative_line_numbers: .wrapped, relative_to: 3 }
	headers := editor.layout_sticky_headers(&snapshot, options, Wraps{}, mut h) or { panic('expected rows') }
	assert headers.lines.len == 2 && headers.lines[0].row == 1 && headers.lines[1].row == 3
	assert headers.lines[1].offset == 10 && headers.lines[0].available_text_width == 80
	assert h.events.index('layout:3') < h.events.index('layout:1')
	assert 'number:4' in h.events && 'number:2' in h.events && 'relative:true' in h.events
	empty := Snapshot{ native: h.entity() }
	result := editor.layout_sticky_headers(&empty, options, Wraps{}, mut h)
	assert result == none
}

fn test_paint_layers_mask_hover_border_and_registered_input() {
	mut h := fixture_host()
	mut editor := make_editor(mut h)
	snapshot := Snapshot{
		native:       h.entity()
		scroll_top:   8.5
		sticky_items: [
			item(1, 30),
			item(3, 20),
		]
	}
	gutter := Hitbox{ bounds: Bounds{ size: Size{ width: 20 } } }
	text_box := Hitbox{ bounds: Bounds{ origin: Point{ x: 20 }, size: Size{ width: 80 } } }
	headers := editor.layout_sticky_headers(&snapshot, LayoutOptions{ line_height: 10, gutter_hitbox: gutter, text_hitbox: text_box, gutter_dimensions: GutterDimensions{ right_padding: 2 } }, Wraps{}, mut h) or { panic('rows') }
	h.hovered_id = headers.lines[1].hitbox.id
	h.number_error = true
	mut layout := EditorLayout{ position_map: PositionMap{ native: h.entity(), text_hitbox: text_box, line_height: 10 }, gutter_hitbox: gutter, sticky_headers: [headers] }
	editor.paint_sticky_headers(mut layout, mut h)
	assert layout.sticky_headers.len == 1 && h.clicks.len == 2 && h.moves.len == 1
	assert h.events.index('draw:3') < h.events.index('draw:1')
	assert 'quad:overlay:10.0' in h.events && 'quad:separator:20.0' in h.events
	assert 'paint-number:10.0' in h.events && 'error:number-error' in h.events
	click := h.clicks.pop()
	click.handle(MouseEvent{ bubble: false, left: true }, mut h)
	click.handle(MouseEvent{ bubble: true, left: true }, mut h)
	assert 'select:3:1.0' in h.events && h.events[h.events.len - 1] == 'stop'
	move := h.moves.pop()
	h.hovered_id = 0
	move.handle(MouseEvent{ bubble: true }, mut h)
	assert h.events[h.events.len - 1] == 'refresh'
}

fn test_file_status_priority() {
	assert file_status_label_color(none) == .normal
	assert file_status_label_color(FileStatus{ conflicted: true, modified: true, deleted: true, created: true }) == .conflict
	assert file_status_label_color(FileStatus{ modified: true, deleted: true }) == .modified
	assert file_status_label_color(FileStatus{ deleted: true, created: true }) == .disabled
	assert file_status_label_color(FileStatus{ created: true }) == .created
}

fn find_node['a](node &'a Node, id string) ?&'a Node {
	if node.id == id { return node }
	for i in 0 .. node.children.len {
		if found := find_node(&node.children[i], id) { return found }
	}
	return none
}

fn test_render_selected_folded_diff_breadcrumbs_addon_and_callbacks() {
	mut h := fixture_host()
	editor := h.entity()
	ex := excerpt()
	root := render_buffer_header(&editor, &ex, true, true, true, JumpData{ anchor: Anchor{ id: 17 } }, mut h)
	border := &root.children[0].children[0]
	assert border.color[0].role == 'focused' && border.properties['shadow'] == 'md'
	assert h.next_addon == 2 && 'breadcrumbs' in h.events
	open := find_node(&root, 'open-file-button') or { panic('open') }
	assert open.properties['key_binding'] == 'OpenExcerpts' && open.color[0].opacity == 0.6
	open.actions[0].handle(MouseEvent{ secondary: true }, mut h)
	toggle := find_node(&root, 'toggle-buffer-fold') or { panic('toggle') }
	toggle.actions[0].handle(MouseEvent{ alt: true }, mut h)
	toggle.actions[0].handle(MouseEvent{}, mut h)
	path := find_node(&root, 'path_header_block') or { panic('path') }
	path.actions[0].handle(MouseEvent{ left: true }, mut h)
	path.actions[1].handle(MouseEvent{ alt: true }, mut h)
	path.actions[1].handle(MouseEvent{}, mut h)
	assert 'open:17:true' in h.events && 'all' in h.events && 'unfold:1' in h.events && 'stop' in h.events
	name := find_node(&root, 'filename-button') or { panic('name') }
	assert name.tooltip[0].meta == 'src/main.rs' && name.children[1].text == 'main.rs'
	root.children[0].hover[0].handle(true, mut h)
	root.children[0].hover[0].handle(true, mut h)
	assert h.events.filter(it == 'notify').len == 1
}

fn test_transparent_readonly_unselected_and_missing_path_conditions() {
	mut h := fixture_host()
	h.opaque = false
	h.opaque_header = false
	h.read_only = true
	h.expanded = false
	h.editable = false
	h.path = []string{}
	h.file = false
	editor := h.entity()
	ex := excerpt()
	root := render_buffer_header(&editor, &ex, false, false, true, JumpData{}, mut h)
	border := &root.children[0].children[0]
	assert 'shadow' !in border.properties && 'background' !in border.properties
	assert find_node(&root, 'open-file-button') == none
	assert find_node(&root, 'buffer-header-diff-stat:1') == none
	name := find_node(&root, 'filename-button') or { panic('name') }
	assert name.children[1].text == 'untitled'
	color := name.children[1].label_color or { panic('label color') }
	assert color == .normal
	assert 'breadcrumbs' !in h.events
	assert border.children.len == 3
}

fn test_context_menu_canonical_relative_visibility_order_and_actions() {
	mut h := fixture_host()
	editor := h.entity()
	ex := excerpt()
	root := render_buffer_header(&editor, &ex, false, false, false, JumpData{}, mut h)
	menu := root.menu[0].build(mut h)
	assert menu.entries.len == 7 && menu.entries[0].label == 'Copy Path' && menu.entries[1].label == 'Copy Relative Path' && menu.entries[2].separator
	assert menu.entries[3].label == 'Reveal In Project Panel' && menu.entries[4].label == 'Open in Terminal'
	for i in [0, 1, 3, 4] { menu.entries[i].callback[0].handle(MouseEvent{}, mut h) }
	assert 'clipboard:/canonical/main.rs' in h.events && 'clipboard:src/main.rs' in h.events && 'reveal:9' in h.events && 'terminal:/canonical:false' in h.events
	h.entry = false
	h.root_is_dir = false
	h.worktree_visible = false
	absent := root.menu[0].build(mut h)
	assert absent.entries.len == 2 && absent.entries[0].label == 'Addon'
	h.entry = true
	h.canonical = none
	h.root_is_dir = true
	h.worktree_visible = false
	hidden := root.menu[0].build(mut h)
	assert hidden.entries.len == 6 && hidden.entries[3].label == 'Open in Terminal'
	hidden.entries[0].callback[0].handle(MouseEvent{}, mut h)
	assert h.events[h.events.len - 1] == 'clipboard:/root/src/main.rs'
}

fn render_lifecycle_scope(counter arc.Atomic[int]) int {
	mut h := TestHost{ releases: counter }
	mut editor := h.entity()
	weak := editor.downgrade()
	ex := excerpt()
	mut trees := [render_buffer_header(&editor, &ex, false, true, false, JumpData{}, mut h)]
	editor.release()
	mut live := weak.upgrade() or { panic('render owners should retain editor') }
	live.release()
	menu := trees[0].menu[0].build(mut h)
	trees = []Node{}
	assert weak.upgrade() == none
	before := h.events.len
	menu.entries[0].callback[0].handle(MouseEvent{}, mut h)
	assert h.events.len == before
	return h.created
}

fn test_native_render_owners_survive_editor_and_weak_menu_expires() {
	counter := arc.new_atomic(0)
	count := render_lifecycle_scope(counter.clone())
	assert counter.load() == count
}

fn sticky_lifecycle_scope(counter arc.Atomic[int]) int {
	mut h := TestHost{ releases: counter }
	mut editor := make_editor(mut h)
	snapshot := Snapshot{
		native:       h.entity()
		scroll_top:   8.5
		sticky_items: [
			item(1, 30),
			item(3, 20),
		]
	}
	gutter := Hitbox{ bounds: Bounds{ size: Size{ width: 20 } } }
	text_box := Hitbox{ bounds: Bounds{ origin: Point{ x: 20 }, size: Size{ width: 80 } } }
	headers := editor.layout_sticky_headers(&snapshot, LayoutOptions{ line_height: 10, gutter_hitbox: gutter, text_hitbox: text_box }, Wraps{}, mut h) or { panic('rows') }
	mut layout := EditorLayout{ position_map: PositionMap{ native: h.entity(), text_hitbox: text_box, line_height: 10 }, gutter_hitbox: gutter, sticky_headers: [headers] }
	editor.paint_sticky_headers(mut layout, mut h)
	assert editor.editor.strong_count() == 3
	assert h.clicks[0].line.strong_count() == 2
	layout.sticky_headers = []StickyHeaders{}
	assert h.clicks[0].line.strong_count() == 1
	return h.created
}

fn test_sticky_registered_handlers_own_line_and_editor_until_window_releases() {
	counter := arc.new_atomic(0)
	created := sticky_lifecycle_scope(counter.clone())
	assert counter.load() == created
}
