// vtest vflags: -ownership -gc none -enable-globals
module editormouse

import sync.arc

__global cancelled_tasks int
__global native_editor_drops int

struct ProbeEditor implements Drop {
	text string
}

fn (resource &ProbeEditor) editor_resource_marker() {}

fn (mut resource ProbeEditor) drop() { native_editor_drops++ }

struct ProbeTask {
mut:
	cancelled bool
}

fn (mut task ProbeTask) cancel() {
	assert !task.cancelled
	task.cancelled = true
	cancelled_tasks++
}

struct ProbeMenu {
	text string
}

fn (menu &ProbeMenu) menu_resource_marker() {}

struct ProbeElement {
	menu      arc.Arc[MenuOwner]
	placement MenuPlacement
}

fn (element &ProbeElement) element_resource_marker() {}

struct GridGeometry {
	worktree bool = true
	hint     ?HintGlyph
	remote   ?RemoteSelection
}

fn (geometry &GridGeometry) point_for_position(position Point) PointForPosition {
	point := DisplayPoint{ row: float_row(position.y / 10), column: float_row(position.x / 10) }
	return PointForPosition{ nearest_valid: point, exact_unclipped: point, valid: position.x >= 0 && position.y >= 0 }
}

fn (geometry &GridGeometry) inlay_hint_glyph_for_position(position Point) ?HintGlyph {
	return geometry.hint
}

fn (geometry &GridGeometry) display_point_to_anchor(point DisplayPoint, bias Bias) Anchor {
	return Anchor{ buffer_id: 1, offset: u64(point.row) * 100 + point.column, row: point.row, column: point.column }
}

fn (geometry &GridGeometry) anchor_to_display(anchor Anchor) DisplayPoint {
	return DisplayPoint{ row: anchor.row, column: anchor.column }
}

fn (geometry &GridGeometry) display_to_pixel(point DisplayPoint) ?Point {
	return Point{ x: f64(point.column) * 10, y: f64(point.row) * 10 }
}

fn (geometry &GridGeometry) anchor_to_pixel(anchor Anchor) ?Point {
	return geometry.display_to_pixel(geometry.anchor_to_display(anchor))
}

fn (geometry &GridGeometry) display_to_buffer_row(row u32) u32 { return row + 100 }

fn (geometry &GridGeometry) has_worktree_file(anchor Anchor) bool { return geometry.worktree }

fn (geometry &GridGeometry) line_len(row u32) u32 { return 100 }

fn (geometry &GridGeometry) clip_point(point DisplayPoint, bias Bias) DisplayPoint { return point }

fn (geometry &GridGeometry) remote_selection(start Anchor, end Anchor) ?RemoteSelection {
	return geometry.remote
}

struct ProbeServices {
mut:
	actions        []Action
	timers         []TimerContinuation
	contains_hint  bool
	resolved       bool
	accepts_hint   bool
	activates_hint bool
	intersects     bool
	columnar       ?ColumnarMode
	primary        ?string
	apply_count    int
}

fn (mut services ProbeServices) execute(action Action, snapshot &PositionMap) {
	services.actions << action
}

fn (mut services ProbeServices) schedule(continuation TimerContinuation) TaskHandle {
	services.timers << continuation
	return TaskHandle{ resource: ProbeTask{} }
}

fn (mut services ProbeServices) inlay_command_contains(snapshot &PositionMap, glyph ?HintGlyph) bool {
	return services.contains_hint
}

fn (mut services ProbeServices) hint_is_resolved(hint HintGlyph) bool { return services.resolved }

fn (mut services ProbeServices) apply_hint_edits(hint HintGlyph) bool {
	services.apply_count++
	return services.accepts_hint
}

fn (mut services ProbeServices) activate_inlay_command(snapshot &PositionMap, down ?HintGlyph, up ?HintGlyph) bool {
	return services.activates_hint
}

fn (mut services ProbeServices) columnar_mode(modifiers Modifiers) ?ColumnarMode {
	return services.columnar
}

fn (mut services ProbeServices) add_selection(modifiers Modifiers) bool { return modifiers.alt }

fn (mut services ProbeServices) link_modifier(modifiers Modifiers) bool {
	return modifiers.control || modifiers.secondary
}

fn (mut services ProbeServices) selection_intersects(snapshot &PositionMap, point PointForPosition, selection Selection) bool {
	return services.intersects
}

fn (mut services ProbeServices) read_primary() ?string {
	if text := services.primary { return text.clone() }
	return none
}

fn (mut services ProbeServices) filter_scroll_delta(delta Point, phase TouchPhase) Point {
	return delta
}

fn (mut services ProbeServices) prepaint_menu(menu arc.Arc[MenuOwner], placement MenuPlacement) Element {
	return Element{ resource: ProbeElement{ menu: menu, placement: placement } }
}

fn position_fixture(geometry GridGeometry) PositionMap {
	return PositionMap{ geometry: geometry, text_hitbox: Hitbox{ id: 1, bounds: Bounds{ size: Point{100, 100} } }, gutter_hitbox: Hitbox{ id: 2, bounds: Bounds{ size: Point{10, 100} } }, line_height: 10, em_layout_width: 10, scroll_max: Point{100, 100} }
}

fn editor_fixture(services ProbeServices) Editor {
	return Editor{ identity: editor_identity(ProbeEditor{ text: 'native editor'.to_owned() }), services: services }
}

fn hover_window() Window {
	return Window{ hovered: {
		u64(1): true
	}, scrollable: {
		u64(1): true
	} }
}

fn last_kind(editor &Editor) ActionKind {
	if editor.services is ProbeServices { return editor.services.actions.last().kind }
	panic('fixture')
}

fn last_phase(editor &Editor) SelectPhase {
	if editor.services is ProbeServices { return editor.services.actions.last().select }
	panic('fixture')
}

fn action_count(editor &Editor, kind ActionKind) int {
	mut count := 0
	if editor.services is ProbeServices {
		for action in editor.services.actions { if action.kind == kind { count++ } }
	}
	return count
}

fn take_timer(mut editor Editor) TimerContinuation {
	if mut editor.services is ProbeServices { return editor.services.timers.pop() }
	panic('fixture')
}

fn timer_count(editor &Editor) int {
	if editor.services is ProbeServices { return editor.services.timers.len }
	return 0
}

fn test_gutter_selection_and_shift_extension() {
	mut editor := editor_fixture(ProbeServices{})
	position_map := position_fixture(GridGeometry{})
	mut window := hover_window()
	window.hovered[2] = true
	mut cx := Context{}
	event := MouseDownEvent{ position: Point{20, 20}, modifiers: Modifiers{ shift: true } }
	mouse_left_down(mut editor, &event, &position_map, &LineNumbers{}, mut window, mut cx)
	assert last_phase(&editor).kind == .extend
	assert last_phase(&editor).click_count == 3
	assert cx.propagation_stopped
}

fn test_inlay_application_only_consumes_resolved_accepted_hint() {
	mut editor := editor_fixture(ProbeServices{ resolved: true, accepts_hint: true })
	position_map := position_fixture(GridGeometry{ hint: HintGlyph{ buffer_id: u64(1), hint_id: 7 } })
	mut window := hover_window()
	mut cx := Context{}
	event := MouseDownEvent{ position: Point{20, 20}, click_count: 2 }
	mouse_left_down(mut editor, &event, &position_map, &LineNumbers{}, mut window, mut cx)
	assert action_count(&editor, .select) == 0
	assert cx.propagation_stopped
	if editor.services is ProbeServices {
		assert editor.services.apply_count == 1
	}
}

fn test_double_click_opens_excerpt_or_alt_selects() {
	mut editor := editor_fixture(ProbeServices{})
	editor.singleton = false
	editor.settings = Settings{ double_click_in_multibuffer: .open }
	position_map := position_fixture(GridGeometry{})
	mut window := hover_window()
	mut cx := Context{}
	mouse_left_down(mut editor, &MouseDownEvent{ position: Point{20, 20}, click_count: 2 }, &position_map, &LineNumbers{}, mut window, mut cx)
	assert last_kind(&editor) == .open_excerpts
	assert !cx.propagation_stopped
	mouse_left_down(mut editor, &MouseDownEvent{ position: Point{20, 20}, click_count: 2, modifiers: Modifiers{ alt: true } }, &position_map, &LineNumbers{}, mut window, mut cx)
	assert last_phase(&editor).kind == .begin && !last_phase(&editor).add
}

fn test_line_number_link_and_gutter_context_guard() {
	mut editor := editor_fixture(ProbeServices{})
	editor.singleton = false
	position_map := position_fixture(GridGeometry{})
	lines := LineNumbers{ segments: {
		u32(102): [Bounds{ origin: Point{10, 10}, size: Point{30, 30} }]
	} }
	mut window := hover_window()
	mut cx := Context{}
	mouse_left_down(mut editor, &MouseDownEvent{ position: Point{20, 20} }, &position_map, &lines, mut window, mut cx)
	assert last_kind(&editor) == .open_excerpts && cx.propagation_stopped
	window.hovered[2] = true
	before := action_count(&editor, .gutter_context_menu)
	mouse_right_down(mut editor, &MouseDownEvent{ position: Point{5, 20} }, &position_map, mut window, mut cx)
	assert action_count(&editor, .gutter_context_menu) == before
	editor.has_project = true
	mouse_right_down(mut editor, &MouseDownEvent{ position: Point{5, 20} }, &position_map, mut window, mut cx)
	assert action_count(&editor, .gutter_context_menu) == before + 1
}

fn test_drag_delay_falls_back_to_selection_then_starts_drag() {
	mut editor := editor_fixture(ProbeServices{ intersects: true })
	editor.settings = Settings{ drag_enabled: true, drag_delay_ms: 100 }
	position_map := position_fixture(GridGeometry{})
	mut window := hover_window()
	mut cx := Context{ now_ms: 20 }
	down := MouseDownEvent{ position: Point{20, 20} }
	mouse_left_down(mut editor, &down, &position_map, &LineNumbers{}, mut window, mut cx)
	assert editor.selection_drag.kind == .ready
	cx.now_ms = 30
	move := MouseMoveEvent{ position: Point{30, 30} }
	mouse_dragged(mut editor, &move, &position_map, mut window, mut cx)
	assert editor.selection_drag.kind == .none
	assert last_phase(&editor).kind == .update
	mouse_left_down(mut editor, &down, &position_map, &LineNumbers{}, mut window, mut cx)
	cx.now_ms = 200
	mouse_dragged(mut editor, &move, &position_map, mut window, mut cx)
	assert editor.selection_drag.kind == .dragging
	assert last_kind(&editor) == .apply_scroll_delta
}

fn test_ready_mouse_up_collapses_and_drag_drop_copy_modifier() {
	mut editor := editor_fixture(ProbeServices{})
	position_map := position_fixture(GridGeometry{})
	mut window := hover_window()
	mut cx := Context{}
	editor.selection_drag = DragState{ kind: .ready, click_position: Point{20, 20} }
	mouse_up(mut editor, &MouseUpEvent{ position: Point{20, 20} }, &position_map, mut window, mut cx)
	assert editor.selection_drag.kind == .none && last_phase(&editor).click_count == 1
	editor.selection_drag = DragState{ kind: .dragging }
	mouse_up(mut editor, &MouseUpEvent{ position: Point{30, 30}, modifiers: Modifiers{ control: true } }, &position_map, mut window, mut cx)
	assert last_kind(&editor) == .move_selection_on_drop
	if editor.services is ProbeServices {
		assert !editor.services.actions.last().flag
	}
}

fn test_primary_paste_respects_readonly_and_selection_end() {
	mut editor := editor_fixture(ProbeServices{ primary: 'clipboard'.to_owned() })
	editor.settings = Settings{ middle_click_paste: true }
	position_map := position_fixture(GridGeometry{})
	mut window := hover_window()
	mut cx := Context{ is_primary_selection_platform: true }
	mouse_up(mut editor, &MouseUpEvent{ position: Point{20, 20}, button: .middle }, &position_map, mut window, mut cx)
	assert last_kind(&editor) == .insert
	if editor.services is ProbeServices {
		assert editor.services.actions.last().text == 'clipboard'
	}
	editor.read_only = true
	mouse_up(mut editor, &MouseUpEvent{ position: Point{20, 20}, button: .middle }, &position_map, mut window, mut cx)
	assert action_count(&editor, .insert) == 1
}

fn test_link_requires_modifier_at_both_ends_and_pressure_transition() {
	mut editor := editor_fixture(ProbeServices{})
	position_map := position_fixture(GridGeometry{})
	mut window := hover_window()
	mut cx := Context{}
	click(mut editor, &ClickEvent{ down: MouseDownEvent{}, up: MouseUpEvent{ position: Point{20, 20} }, modifiers: Modifiers{ control: true } }, &position_map, mut window, mut cx)
	assert action_count(&editor, .click_hovered_link) == 0
	click(mut editor, &ClickEvent{ down: MouseDownEvent{ modifiers: Modifiers{ control: true } }, up: MouseUpEvent{ position: Point{20, 20}, modifiers: Modifiers{ control: true } }, modifiers: Modifiers{ control: true } }, &position_map, mut window, mut cx)
	assert action_count(&editor, .click_hovered_link) == 1
	pressure_click(mut editor, &MousePressureEvent{ stage: .force }, &position_map, mut window, mut cx)
	assert action_count(&editor, .click_hovered_link) == 1
	pressure_click(mut editor, &MousePressureEvent{ stage: .normal }, &position_map, mut window, mut cx)
	pressure_click(mut editor, &MousePressureEvent{ stage: .force }, &position_map, mut window, mut cx)
	assert action_count(&editor, .click_hovered_link) == 2
}

fn test_diff_indicator_delayed_activation_suppresses_gutter() {
	cancelled_tasks = 0
	mut editor := editor_fixture(ProbeServices{})
	editor.show_diff_review_button = true
	position_map := position_fixture(GridGeometry{})
	mut window := hover_window()
	window.hovered[1] = false
	window.hovered[2] = true
	mut cx := Context{ diff_review_feature: true }
	event := MouseMoveEvent{ position: Point{5, 20} }
	mouse_moved(mut editor, &event, &position_map, none, mut window, mut cx)
	assert timer_count(&editor) == 2
	gutter_task := take_timer(mut editor)
	review_task := take_timer(mut editor)
	cx.now_ms = 200
	assert gutter_task.run(mut editor, mut cx)
	assert review_task.run(mut editor, mut cx)
	mouse_moved(mut editor, &event, &position_map, none, mut window, mut cx)
	assert editor.gutter_indicator == none
	assert cancelled_tasks == 1
}

fn test_untitled_gutter_hides_button_and_blame_keyboard_grace() {
	mut editor := editor_fixture(ProbeServices{})
	editor.blame_popover = BlamePopover{ keyboard_grace: true }
	position_map := position_fixture(GridGeometry{ worktree: false })
	mut window := hover_window()
	window.hovered[2] = true
	mut cx := Context{}
	mouse_moved(mut editor, &MouseMoveEvent{ position: Point{5, 20} }, &position_map, none, mut window, mut cx)
	assert editor.gutter_indicator == none && timer_count(&editor) == 0
	assert action_count(&editor, .hide_blame_popover) == 0
}

fn test_cursor_expiry_and_replacement_cancel_old_task() {
	cancelled_tasks = 0
	mut editor := editor_fixture(ProbeServices{})
	editor.has_collaboration_hub = true
	position_map := position_fixture(GridGeometry{ remote: RemoteSelection{ replica_id: 5, selection: Selection{ id: 7 } } })
	mut window := hover_window()
	mut cx := Context{}
	update_visible_cursor(mut editor, DisplayPoint{}, &position_map, mut window, mut cx)
	update_visible_cursor(mut editor, DisplayPoint{}, &position_map, mut window, mut cx)
	assert cancelled_tasks == 1 && editor.hovered_cursors.len == 1
	task := take_timer(mut editor)
	cx.now_ms = 2000
	assert task.run(mut editor, mut cx)
	assert cancelled_tasks == 2 && editor.hovered_cursors.len == 0
}

fn test_autoscroll_scaling_and_pending_selection_update() {
	assert scale_vertical_mouse_autoscroll_delta(10000) == 3
	assert scale_horizontal_mouse_autoscroll_delta(10000) > 3
	mut editor := editor_fixture(ProbeServices{})
	editor.pending_selection = true
	editor.settings = Settings{ horizontal_scroll_margin: 1 }
	position_map := position_fixture(GridGeometry{})
	mut window := hover_window()
	mut cx := Context{}
	mouse_dragged(mut editor, &MouseMoveEvent{ position: Point{-10, -10} }, &position_map, mut window, mut cx)
	assert last_phase(&editor).kind == .update
	assert last_phase(&editor).scroll_delta.x < 0 && last_phase(&editor).scroll_delta.y < 0
}

fn listener_scope() arc.Weak[NativeEditor] {
	mut editor := editor_fixture(ProbeServices{ activates_hint: true })
	weak := editor.identity.downgrade()
	element := EditorElement{ editor: editor.identity.clone() }
	layout := EditorLayout{ position_map: arc.new(position_fixture(GridGeometry{})), line_numbers: arc.new(LineNumbers{}), hitbox: Hitbox{ id: 1 } }
	mut listeners := element.paint_mouse_listeners(&layout) or { panic('listeners missing') }
	assert editor.identity.strong_count() == 4
	mut window := hover_window()
	mut cx := Context{}
	listeners.mouse_down(mut editor, &MouseDownEvent{ position: Point{20, 20} }, .capture, mut window, mut cx)
	assert editor.pending_mouse_down == none
	listeners.mouse_down(mut editor, &MouseDownEvent{ position: Point{20, 20} }, .bubble, mut window, mut cx)
	assert editor.pending_mouse_down != none
	cx.propagation_stopped = true
	listeners.mouse_up_capture(mut editor, &MouseUpEvent{ position: Point{20, 20} }, mut window, mut cx)
	assert editor.pending_mouse_down == none && listeners.captured_mouse_down != none
	assert cx.refreshes == 1
	cx.propagation_stopped = false
	listeners.click_bubble(mut editor, &MouseUpEvent{ position: Point{20, 20} }, mut window, mut cx)
	assert listeners.captured_mouse_down == none && cx.propagation_stopped
	return weak
}

fn test_listener_captures_own_editor_and_capture_phase_always_clears() {
	native_editor_drops = 0
	weak := listener_scope()
	assert weak.upgrade() == none
	assert native_editor_drops == 1
}

fn test_scroll_coalesces_from_captured_anchor_and_zoom_uses_original_delta() {
	mut editor := editor_fixture(ProbeServices{})
	element := EditorElement{ editor: editor.identity.clone() }
	position_map := PositionMap{ geometry: GridGeometry{}, snapshot_scroll_position: Point{10, 10}, scroll_max: Point{100, 100}, line_height: 10, em_layout_width: 10 }
	layout := EditorLayout{ position_map: arc.new(position_map), line_numbers: arc.new(LineNumbers{}), hitbox: Hitbox{ id: 1 }, settings: Settings{ scroll_sensitivity: 1, fast_scroll_sensitivity: 4 } }
	mut listener := element.paint_scroll_wheel_listener(&layout)
	mut window := hover_window()
	mut cx := Context{}
	event := ScrollEvent{ delta: ScrollDelta{ delta: Point{10, 10} } }
	listener.scroll(mut editor, &event, .bubble, mut window, mut cx)
	listener.scroll(mut editor, &event, .bubble, mut window, mut cx)
	if editor.services is ProbeServices {
		assert editor.services.actions.last().delta == Point{8, 8}
	}
	editor.enable_mouse_wheel_zoom = true
	editor.settings = Settings{ mouse_wheel_zoom: true }
	zoom := ScrollEvent{ delta: ScrollDelta{ delta: Point{0, 3} }, modifiers: Modifiers{ secondary: true } }
	listener.scroll(mut editor, &zoom, .bubble, mut window, mut cx)
	assert last_kind(&editor) == .zoom_font
	if editor.services is ProbeServices {
		assert editor.services.actions.last().scroll_delta.delta.y == 3
	}
	assert coalesce_scroll(ScrollDelta{ delta: Point{4, 4} }, ScrollDelta{ delta: Point{-1, 2} }).delta == Point{-1, 6}
}

fn test_scroll_sensitivity_minimum_and_vertical_lock() {
	mut editor := editor_fixture(ProbeServices{})
	editor.forbid_vertical_scroll = true
	element := EditorElement{ editor: editor.identity.clone() }
	layout := EditorLayout{ position_map: arc.new(PositionMap{ geometry: GridGeometry{}, snapshot_scroll_position: Point{10, 10}, scroll_max: Point{100, 100}, line_height: 10, em_layout_width: 10 }), line_numbers: arc.new(LineNumbers{}), hitbox: Hitbox{ id: 1 }, settings: Settings{ scroll_sensitivity: 0, fast_scroll_sensitivity: -1 } }
	mut listener := element.paint_scroll_wheel_listener(&layout)
	assert listener.base_sensitivity == 0.01 && listener.fast_sensitivity == 0.01
	mut window := hover_window()
	mut cx := Context{}
	listener.scroll(mut editor, &ScrollEvent{ delta: ScrollDelta{ kind: .lines, delta: Point{1, 1} } }, .bubble, mut window, mut cx)
	if editor.services is ProbeServices {
		assert editor.services.actions.last().delta == Point{9.99, 10}
	}
}

fn render_menu_once(mut editor Editor, position_map &PositionMap) {
	element := layout_mouse_context_menu(mut editor, position_map, RowRange{ start: 0, end: 5 }, Point{}) or { panic('expected menu') }
	if element.resource is ProbeElement {
		assert element.resource.placement.margin == 8 && element.resource.placement.priority == 1
		assert element.resource.placement.min_content
	}
}

fn test_context_menu_visibility_and_cloned_native_menu_owner() {
	mut editor := editor_fixture(ProbeServices{})
	owner := arc.new(MenuOwner{ resource: ProbeMenu{ text: 'menu'.to_owned() } })
	editor.mouse_context_menu = menu_slot(MouseContextMenu{ position: MenuPosition{ kind: .pinned_to_editor, source: Anchor{ row: 10 } }, menu: owner.clone() })
	position_map := position_fixture(GridGeometry{})
	assert layout_mouse_context_menu(mut editor, &position_map, RowRange{ start: 0, end: 5 }, Point{}) == none
	assert owner.strong_count() == 2
	editor.mouse_context_menu = menu_slot(MouseContextMenu{ position: MenuPosition{ kind: .pinned_to_editor, source: Anchor{ row: 10 }, offset: Point{ y: -100 } }, menu: owner.clone() })
	render_menu_once(mut editor, &position_map)
	assert owner.strong_count() == 2
}

fn test_hunk_hitbox_wins_over_selection() {
	mut editor := editor_fixture(ProbeServices{})
	position_map := PositionMap{ geometry: GridGeometry{}, text_hitbox: Hitbox{ id: 1 }, display_hunks: [DiffHunk{ unfolded: true, buffer_rows: RowRange{ start: 2, end: 4 }, hitbox: Hitbox{ id: 3 } }] }
	mut window := hover_window()
	window.hovered[3] = true
	mut cx := Context{}
	mouse_left_down(mut editor, &MouseDownEvent{}, &position_map, &LineNumbers{}, mut window, mut cx)
	assert last_kind(&editor) == .toggle_diff_hunk
	assert action_count(&editor, .select) == 0 && cx.notifications == 1
}

fn test_inline_blame_snapshot_is_borrowed_across_moves() {
	mut editor := editor_fixture(ProbeServices{})
	position_map := PositionMap{
		geometry: GridGeometry{}
		text_hitbox: Hitbox{id: 1}
		inline_blame: InlineBlame{bounds: Bounds{size: Point{100,100}}, buffer_id: 2, entry: 'commit details'.to_owned()}
	}
	mut window := hover_window()
	mut cx := Context{}
	for _ in 0 .. 3 {
		mouse_moved(mut editor, &MouseMoveEvent{position: Point{20,20}}, &position_map, none, mut window, mut cx)
	}
	assert action_count(&editor, .show_blame_popover) == 3
	if blame := position_map.inline_blame { assert blame.entry == 'commit details' }
}
