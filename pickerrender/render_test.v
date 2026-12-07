module pickerrender

import sync.arc

struct RenderLog {
mut:
	events           []string
	position         EditorPosition
	custom_editor    bool
	multi_select     bool = true
	matches          u64  = 2
	show_aside       bool
	aside_side       DocumentationSide = .right
	aside_index      ?u64              = u64(1)
	no_matches       ?string           = 'No results'
	width            f32               = 1000
	rem              f32               = 16
	drag             bool
	override_layout  bool
	rendered_layout  ?Layout
	maximum_height   ?f32 = f32(300)
	focus_count      u64
	released         []u64
	payload_releases int
	stored_layout    ?Layout
	stored_shape     Centered
}

fn record(log &arc.Arc[RenderLog], event string) {
	mut data := unsafe { &RenderLog(log.get()) }
	data.events << event
}

fn clear(log &arc.Arc[RenderLog]) {
	mut data := unsafe { &RenderLog(log.get()) }
	data.events.clear()
}

struct NativePayload implements Drop {
mut:
	log      arc.Arc[RenderLog]
	released bool
}

fn (payload &NativePayload) identity() u64 { return 77 }

fn (mut payload NativePayload) drop() {
	if !payload.released {
		mut data := unsafe { &RenderLog(payload.log.get()) }
		data.payload_releases++
		payload.released = true
	}
	payload.log.drop()
}

fn leaf(id string, log &arc.Arc[RenderLog]) Element {
	return native_element(id, NativePayload{ log: log.clone() })
}

struct Host {
	log arc.Arc[RenderLog]
}

struct Delegate {
	log arc.Arc[RenderLog]
}

struct FakeEditor {
	log arc.Arc[RenderLog]
}

struct FakeAside {
	log arc.Arc[RenderLog]
}

struct FakePreview {
	log arc.Arc[RenderLog]
}

fn (editor &FakeEditor) render() Element {
	record(&editor.log, 'editor')
	return leaf('editor', &editor.log)
}

fn (aside &FakeAside) render() Element {
	record(&aside.log, 'aside')
	return leaf('aside', &aside.log)
}

fn (preview &FakePreview) render(layout Layout) Element {
	record(&preview.log, 'preview:${layout}')
	return leaf('preview', &preview.log)
}

fn (preview &FakePreview) adjust_to_new_size() { record(&preview.log, 'adjust_preview') }

fn (host &Host) release(id u64) {
	mut data := unsafe { &RenderLog(host.log.get()) }
	data.released << id
}

fn (host &Host) ui_font_size() f32 {
	record(&host.log, 'font')
	return 18
}

fn (host &Host) viewport_size() Size {
	record(&host.log, 'viewport')
	return Size{host.log.get().width, 900}
}

fn (host &Host) rem_size() f32 {
	record(&host.log, 'rem')
	return host.log.get().rem
}

fn (host &Host) has_active_drag() bool {
	record(&host.log, 'active_drag')
	return host.log.get().drag
}

fn (host &Host) preview_layout_rendered(shape Shape, requested ?Layout, bounds SizeBounds) ?Layout {
	record(&host.log, 'layout')
	return if host.log.get().override_layout { host.log.get().rendered_layout } else { requested }
}

fn (host &Host) apply_results_size(shape Shape, layout ?Layout, bounds SizeBounds, fill_height bool) []Style {
	record(&host.log, 'results_size:${fill_height}')
	return [Style{ key: .width, value: 555, unit: .pixels }]
}

fn (host &Host) results_max_height(shape Shape, bounds SizeBounds, fill_height bool) ?f32 {
	record(&host.log, 'max_height:${fill_height}')
	return host.log.get().maximum_height
}

fn (host &Host) height(shape Shape, layout Layout, bounds SizeBounds) f32 {
	record(&host.log, 'height:${layout}')
	return 400
}

fn (host &Host) results_height(shape Shape, layout Layout, bounds SizeBounds) f32 {
	assert layout == .below
	record(&host.log, 'results_height')
	return 250
}

fn (host &Host) preview_height(shape Shape, layout Layout, bounds SizeBounds) f32 {
	assert layout == .below
	record(&host.log, 'preview_height')
	return 150
}

fn (host &Host) preview_width(shape Shape, layout Layout, bounds SizeBounds) f32 {
	assert layout == .right
	record(&host.log, 'preview_width')
	return 200
}

fn (host &Host) apply_height(shape Shape, layout Layout, bounds SizeBounds) []Style {
	assert layout == .right
	record(&host.log, 'apply_height')
	return [Style{ key: .height, value: 400, unit: .pixels }]
}

fn (host &Host) horizontal_offset(shape Shape) f32 {
	record(&host.log, 'horizontal_offset')
	return -12
}

fn (host &Host) render_resize(control ResizeControl) Element {
	record(&host.log, 'resize:${control.edge}:${control.layout}')
	return leaf('resize:${control.edge}', &host.log)
}

fn (host &Host) render_element_container(container &ElementContainer) Element {
	assert container.handle.id() == 9
	record(&host.log, 'container:${container.kind}')
	return leaf('container', &host.log)
}

fn (host &Host) render_footer() []Element {
	record(&host.log, 'footer')
	return [leaf('footer', &host.log)]
}

fn (host &Host) focus_handle() Handle {
	mut data := unsafe { &RenderLog(host.log.get()) }
	data.focus_count++
	record(&host.log, 'focus')
	return handle(100 + data.focus_count, Host{host.log.clone()})
}

fn (host &Host) tooltip_for_action(title string, action Action, focus_id u64) Element {
	assert title == 'Toggle Multi Select' && action == .toggle_multi_select && focus_id > 100
	record(&host.log, 'tooltip:${focus_id}')
	return leaf('tooltip', &host.log)
}

fn (host &Host) dispatch_picker_action(action Action) {
	record(&host.log, 'picker_action:${action}')
}

fn (host &Host) dispatch_window_action(action Action) {
	record(&host.log, 'window_action:${action}')
}

fn (host &Host) centered_and_relative(position PositionAndShape, layout ?Layout) Centered {
	assert position.left == 10 && position.right == 610
	record(&host.log, 'centered')
	return Centered{ width: RelativeSize{0.5, 0}, height: RelativeSize{0.4, 0}, preview_size: 0.25 }
}

fn (host &Host) store_shape_for_this_layout(name string, layout ?Layout, centered Centered) {
	assert name == 'FixturePicker'
	mut data := unsafe { &RenderLog(host.log.get()) }
	data.stored_layout = layout
	data.stored_shape = centered
	record(&host.log, 'store_shape')
}

fn (delegate &Delegate) render_editor(editor &EditorHandle) EditorRender {
	record(&delegate.log, 'custom_editor')
	if delegate.log.get().custom_editor {
		return EditorRender{ custom: true, content: leaf('custom_editor', &delegate.log) }
	}
	return EditorRender{}
}

fn (delegate &Delegate) editor_position() EditorPosition {
	record(&delegate.log, 'position')
	return delegate.log.get().position
}

fn (delegate &Delegate) searchbar_trailer() []Element {
	record(&delegate.log, 'trailer')
	return [leaf('trailer', &delegate.log)]
}

fn (delegate &Delegate) supports_multi_select() bool {
	record(&delegate.log, 'supports_multi')
	return delegate.log.get().multi_select
}

fn (delegate &Delegate) documentation_aside() AsideResult {
	record(&delegate.log, 'documentation_aside')
	if delegate.log.get().show_aside {
		return AsideResult{ present: true, aside: documentation_aside(delegate.log.get().aside_side, FakeAside{delegate.log.clone()}) }
	}
	return AsideResult{}
}

fn (delegate &Delegate) match_count() u64 {
	record(&delegate.log, 'match_count')
	return delegate.log.get().matches
}

fn (delegate &Delegate) render_header() []Element {
	record(&delegate.log, 'header')
	return [leaf('header', &delegate.log)]
}

fn (delegate &Delegate) no_matches_text() ?string {
	record(&delegate.log, 'no_matches')
	return delegate.log.get().no_matches
}

fn (delegate &Delegate) documentation_aside_index() ?u64 {
	record(&delegate.log, 'aside_index')
	return delegate.log.get().aside_index
}

fn (delegate &Delegate) name() string {
	record(&delegate.log, 'name')
	return 'FixturePicker'
}

fn fixture(log &arc.Arc[RenderLog], config PickerConfig, empty bool, kind ContainerKind) Picker {
	head := if empty {
		empty_head(leaf('empty_head', log))
	} else {
		editor_head(editor_handle(FakeEditor{log.clone()}))
	}
	return new_picker(Delegate{log.clone()}, Host{log.clone()}, head, ElementContainer{kind, handle(9, Host{log.clone()})}, config)
}

fn has_id(root &Element, id string) bool {
	if root.read().id == id { return true }
	for index in 0 .. root.read().children.len {
		if has_id(&root.read().children[index], id) { return true }
	}
	return false
}

fn find_id(root &Element, id string) Element {
	if root.read().id == id { return root.clone() }
	for index in 0 .. root.read().children.len {
		child := &root.read().children[index]
		if has_id(child, id) { return find_id(child, id) }
	}
	panic('missing element ${id}')
}

fn count_id(root &Element, id string) int {
	mut count := if root.read().id == id { 1 } else { 0 }
	for index in 0 .. root.read().children.len {
		count += count_id(&root.read().children[index], id)
	}
	return count
}

fn test_default_editor_result_action_order_and_toggle_dispatch() {
	log := arc.new(RenderLog{})
	picker := fixture(&log, PickerConfig{ show_scrollbar: true, select_instead_of_open: true, fill_height: true }, false, .list)
	menu := picker.render_results()
	assert menu.read().key_context == ['Picker']
	assert menu.style(.width) or { panic('width') } == Style{ key: .width, value: 555, unit: .pixels }
	assert menu.read().children[0].read().kind == .canvas
	assert menu.read().actions.len == 20
	for index in 0 .. menu.read().actions.len {
		handler := &menu.read().actions[index]
		assert handler.action == picker_actions()[index]
		assert handler.invoke()
	}
	assert log.get().events.contains('picker_action:multi_select_next')
	results := find_id(&menu, 'element-container')
	assert results.has_style(.overflow_hidden) && results.has_style(.max_height)
	assert results.read().scrollbars.len == 1
	assert results.read().scrollbars[0].container.kind == .list
	assert results.read().children[0].read().id == 'header'
	assert results.read().children[1].read().id == 'container'
	editor_wrapper := &menu.read().children[1]
	assert editor_wrapper.read().children[0].read().kind == .horizontal
	assert editor_wrapper.read().children[1].read().kind == .divider
	assert editor_wrapper.read().children[0].has_style(.h_9)
	toggle := find_id(&menu, 'picker-multi-select-toggle')
	assert toggle.read().toggled && toggle.has_style(.small_icon)
	clear(&log)
	assert toggle.read().click[0].invoke()
	assert log.get().events == ['window_action:toggle_multi_select']
	tooltip := toggle.read().tooltip[0].render(&Host{log.clone()})
	assert tooltip.read().id == 'tooltip'
}

fn test_end_custom_and_empty_heads_and_no_match_branches() {
	log := arc.new(RenderLog{ position: .end, matches: 0 })
	picker := fixture(&log, PickerConfig{}, false, .uniform_list)
	menu := picker.render_results()
	assert menu.read().children[1].has_style(.py_2)
	empty := find_id(&menu, 'empty_state')
	assert empty.has_style(.disabled) && empty.has_style(.sparse) && empty.has_style(.inset)
	assert empty.read().children[0].read().text == 'No results'
	assert !has_id(&menu, 'element-container')
	last := &menu.read().children[menu.read().children.len - 1]
	assert last.read().children[0].read().kind == .divider
	mut data := unsafe { &RenderLog(log.get()) }
	data.custom_editor = true
	clear(&log)
	custom := picker.render_editor(&picker.state.get().head.editor)
	assert custom.read().id == 'custom_editor'
	assert log.get().events == ['custom_editor']
	data.no_matches = none
	empty_picker := fixture(&log, PickerConfig{}, true, .list)
	empty_menu := empty_picker.render_results()
	assert count_id(&empty_menu, 'empty_head') == 2
	assert !has_id(&empty_menu, 'empty_state') && !has_id(&empty_menu, 'custom_editor')
	assert empty_menu.read().children[1].read().kind == .horizontal
	assert empty_menu.read().children[empty_menu.read().children.len - 1].read().kind == .div
}

fn test_documentation_aside_bounds_sides_and_exact_width_threshold() {
	log := arc.new(RenderLog{ show_aside: true })
	mut picker := fixture(&log, PickerConfig{}, true, .list)
	first := picker.render_results()
	assert first.read().kind == .div && first.read().children.len == 1
	assert !has_id(&first, 'aside') && 'aside' !in log.get().events
	canvas := &first.read().children[0].read().children[0]
	canvas.read().canvas[0].prepaint(Bounds{Point{10, 100}, Size{500, 400}})
	canvas.read().canvas[0].paint()
	picker.set_item_bounds(1, Bounds{Point{20, 150}, Size{450, 40}})
	second := picker.render_results()
	assert second.read().children.len == 2 && has_id(&second, 'aside')
	attached := &second.read().children[1]
	assert attached.has_style(.left_full) && attached.has_style(.ml_1)
	assert (attached.style(.top) or { panic('top') }).value == 50
	assert (attached.style(.height) or { panic('height') }).value == 40
	rem_container := &attached.read().children[0]
	assert rem_container.has_style(.max_w_96) && rem_container.has_style(.occlude)
	assert (rem_container.style(.ui_rem_size) or { panic('rem') }).value == 18
	mut data := unsafe { &RenderLog(log.get()) }
	data.aside_side = .left
	left := picker.render_results()
	assert left.read().children[1].has_style(.right_full) && left.read().children[1].has_style(.mr_1)
	data.width = 800
	clear(&log)
	narrow := picker.render_results()
	assert narrow.read().kind == .vertical && narrow.has_style(.gap_1)
	assert narrow.read().children[0].has_style(.max_w_48)
	assert narrow.read().children[0].read().children[0].read().id == 'aside'
	assert 'aside_index' !in log.get().events
	data.width = 1000
	data.rem = 20
	assert picker.render_results().has_style(.gap_1)
}

fn test_preview_layout_fallback_borders_clipping_and_resize_order() {
	log := arc.new(RenderLog{ override_layout: true, rendered_layout: Layout.below })
	mut picker := fixture(&log, PickerConfig{ resizable: true, draws_own_container: true }, true, .list)
		.with_preview(preview(.right, FakePreview{log.clone()}))
	root := picker.render()
	assert root.read().kind == .div && root.has_style(.relative)
	assert (root.style(.left) or { panic('left') }).value == -12
	wrapped := &root.read().children[0]
	assert wrapped.has_style(.overflow_hidden) && (wrapped.style(.elevation) or { panic('elevation') }).value == 3
	below := &wrapped.read().children[0]
	assert below.read().kind == .horizontal
	column := &below.read().children[0]
	assert (column.style(.height) or { panic('height') }).value == 400
	assert column.read().children[0].has_style(.overflow_hidden)
	assert column.read().children[1].has_style(.border_t_1)
	assert !column.read().children[1].has_style(.overflow_hidden)
	assert 'preview:right' in log.get().events
	assert log.get().events.filter(it.starts_with('resize:')) == [
		'resize:middle:below',
		'resize:left:below',
		'resize:right:below',
		'resize:bottom:below',
		'resize:left_corner:below',
		'resize:right_corner:below',
	]
	mut data := unsafe { &RenderLog(log.get()) }
	data.rendered_layout = Layout.right
	clear(&log)
	right_root := picker.render()
	right := &right_root.read().children[0].read().children[0]
	assert right.read().kind == .vertical
	row := &right.read().children[0]
	assert row.read().children[0].has_style(.flex_one) && row.read().children[0].has_style(.height_full)
	pane := &row.read().children[1]
	assert pane.has_style(.border_l_1) && pane.has_style(.overflow_hidden)
	assert (pane.style(.width) or { panic('width') }).value == 200
	assert (pane.style(.height) or { panic('height') }).value == 400
	assert log.get().events.filter(it.starts_with('resize:'))[0] == 'resize:middle:right'
	data.override_layout = false
	mut hidden := fixture(&log, PickerConfig{}, true, .list).with_preview(preview(.hidden, FakePreview{log.clone()}))
	hidden_root := hidden.render()
	assert hidden_root.read().children[0].has_style(.overflow_hidden)
	assert !has_id(&hidden_root, 'preview')
	menu := &hidden_root.read().children[0].read().children[0]
	assert menu.read().key_context == ['Picker', 'with_preview']
	mut plain := fixture(&log, PickerConfig{}, true, .list)
	plain_root := plain.render()
	assert !plain_root.read().children[0].has_style(.overflow_hidden)
}

fn test_resize_completion_persists_requested_layout_before_adjusting_preview() {
	log := arc.new(RenderLog{ drag: true, override_layout: true, rendered_layout: Layout.below })
	mut picker := fixture(&log, PickerConfig{
		shape: Shape{
			kind:     .resizing
			position: PositionAndShape{ left: 10, right: 610, top: 20, bottom: 420, preview: 200 }
		}
	}, true, .list)
		.with_preview(preview(.right, FakePreview{log.clone()}))
	picker.finish_any_completed_resize()
	assert picker.shape().kind == .resizing && log.get().events == ['active_drag']
	mut data := unsafe { &RenderLog(log.get()) }
	data.drag = false
	clear(&log)
	picker.finish_any_completed_resize()
	assert log.get().events == ['active_drag', 'layout', 'centered', 'name', 'store_shape',
		'adjust_preview']
	assert picker.shape().kind == .horizontally_centered
	assert picker.shape().centered == log.get().stored_shape
	assert log.get().stored_layout == ?Layout(Layout.right)
	clear(&log)
	picker.finish_any_completed_resize()
	assert log.get().events.len == 0
}

fn tree_after_picker_scope(log &arc.Arc[RenderLog]) Element {
	picker := fixture(log, PickerConfig{ show_scrollbar: true }, false, .uniform_list)
	return picker.render_results()
}

fn consume_tree(tree Element) {
	assert tree.read().kind == .vertical
}

fn test_callback_lifetimes_shared_focus_and_container_release() {
	log := arc.new(RenderLog{})
	tree := tree_after_picker_scope(&log)
	assert !tree.read().actions[0].invoke()
	assert u64(9) !in log.get().released && u64(101) !in log.get().released
	mut toggle := find_id(&tree, 'picker-multi-select-toggle')
	assert !toggle.read().click[0].invoke()
	toggle.drop()
	consume_tree(tree)
	assert log.get().released.filter(it == 9).len == 1
	assert log.get().released.filter(it == 101).len == 1
	assert log.get().payload_releases > 0
	assert log.strong_count() == 1
}

fn repeated_render(log &arc.Arc[RenderLog]) {
	mut picker := fixture(log, PickerConfig{ resizable: true, show_scrollbar: true }, false, .list)
		.with_preview(preview(.below, FakePreview{log.clone()}))
	root := picker.render()
	assert root.read().children.len == 6
}

fn test_rendered_nodes_and_native_payloads_release_after_each_frame() {
	log := arc.new(RenderLog{})
	for _ in 0 .. 4 {
		repeated_render(&log)
		assert log.strong_count() == 1
	}
	assert log.get().released.filter(it == 9).len == 4
	assert log.get().focus_count == 4
	assert log.get().released.len == 8
	mut data := unsafe { &RenderLog(log.get()) }
	data.custom_editor = true
	data.show_aside = true
	data.width = 800
	for _ in 0 .. 2 { repeated_render(&log); assert log.strong_count() == 1 }
	assert log.get().released.filter(it == 9).len == 6
	assert log.get().focus_count == 4
	assert log.get().released.len == 10
}
