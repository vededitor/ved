module elementcore

import sync.arc

struct ReleaseCount implements Drop {
	counter arc.Atomic[int]
}

fn (mut lease ReleaseCount) drop() {
	lease.counter.add(1)
	lease.counter.drop()
}

struct TestId {
	name   string
	code   u64
	leases []ReleaseCount
}

fn (id &TestId) equals(other &IdValue) bool {
	if other is TestId { return id.name == other.name }
	return false
}

fn (id &TestId) display() string { return id.name.clone() }

fn (id &TestId) debug() string { return 'id(${id.name})' }

// Controlled imported hash primitive: collisions are intentional in tests.
fn (id &TestId) fx_hash(seed u64) u64 { return seed * 37 + id.code }

fn sample_id(name string, code u64) ElementId {
	return element_id(TestId{ name: name, code: code })
}

struct Writer {
mut:
	values []u64
}

fn (mut writer Writer) write_u64(value u64) { writer.values << value }

struct MockFocus {
mut:
	lookups   []u64
	available bool = true
}

fn no_release(_id u64) {}

fn (mut registry MockFocus) for_id(id u64) ?FocusHandle {
	registry.lookups << id
	if !registry.available { return none }
	return focus_handle(id, no_release)
}

struct MockWindow {
mut:
	inspect            bool = true
	a11y               bool = true
	push_node          bool = true
	scale              f32  = 2
	focus              ?u64
	bounds             Bounds = Bounds{ origin: Point{ x: 2, y: 3 }, size: Size{ width: 20, height: 30 } }
	events             []string
	styles             []Display
	computed           []AvailableSize
	nodes              map[u64]A11yNode
	node_bounds        map[u64]Bounds
	debug              []NodeDebugInfo
	inspector_paths    []string
	inspector_sources  []SourceLocation
	synthetic_creators []NodeCreator
	active_dispatch    u64
	dispatch_depth     int
	a11y_depth         int
	offset             Point
	offsets            []Point
}

fn (host &MockWindow) inspector_enabled() bool { return host.inspect }

fn (host &MockWindow) a11y_active() bool { return host.a11y }

fn (host &MockWindow) scale_factor() f32 { return host.scale }

fn (_host &MockWindow) current_view_type_name() ?string { return 'TestView'.to_owned() }

fn (host &MockWindow) layout_bounds(_id u64) Bounds { return host.bounds }

fn (host &MockWindow) focus_id() ?u64 { return host.focus }

fn (mut host MockWindow) request_layout(style Style, children []u64, mut _app App) u64 {
	assert children.len == 0
	host.styles << style.display
	host.events << 'request'
	return u64(host.styles.len)
}

fn (mut host MockWindow) compute_layout(id u64, available AvailableSize, mut _app App) {
	assert id > 0
	host.computed << available
	host.events << 'compute'
}

fn (mut host MockWindow) build_inspector_element_id(path InspectorElementPath) InspectorElementId {
	host.inspector_paths << path.global_id.str()
	host.inspector_sources << path.source_location.clone()
	return InspectorElementId{ key: 'inspector-${host.inspector_paths.len}' }
}

fn (mut host MockWindow) record_a11y_bounds(id u64, bounds Bounds) {
	host.node_bounds[id] = bounds
	host.events << 'a11y-bounds'
}

fn (mut host MockWindow) push_a11y_node(id u64, node A11yNode) bool {
	host.nodes[id] = node
	host.events << 'a11y-push'
	if host.push_node { host.a11y_depth++ }
	return host.push_node
}

fn (mut host MockWindow) record_a11y_debug(_id u64, info NodeDebugInfo) { host.debug << info }

fn (mut host MockWindow) pop_a11y_node() {
	host.events << 'a11y-pop'
	host.a11y_depth--
}

fn (mut host MockWindow) append_synthetic_node(parent u64, id u64, node A11yNode, creator ?NodeCreator) {
	assert parent > 0 && host.a11y_depth == 1
	host.events << 'synthetic'
	host.nodes[id] = node
	if value := creator { host.synthetic_creators << value }
}

fn (mut host MockWindow) push_dispatch_node() u64 {
	host.events << 'dispatch-push'
	host.dispatch_depth++
	return 19
}

fn (mut host MockWindow) pop_dispatch_node() {
	host.events << 'dispatch-pop'
	host.dispatch_depth--
}

fn (mut host MockWindow) set_active_dispatch_node(id u64) {
	host.events << 'dispatch-active'
	host.active_dispatch = id
}

fn (mut host MockWindow) push_absolute_element_offset(origin Point) {
	host.offsets << host.offset
	host.offset = origin
	host.events << 'offset-push'
}

fn (mut host MockWindow) pop_absolute_element_offset() {
	host.offset = host.offsets.pop()
	host.events << 'offset-pop'
}

fn mock(mut window Window) &MockWindow {
	if mut window.host is MockWindow { return &window.host }
	panic('unexpected WindowHost')
}

fn make_window() Window { return Window{ host: MockWindow{} } }

fn make_app() App { return App{ focus_handles: MockFocus{} } }

struct ObservedState {
	lease ReleaseCount
mut:
	value int
}

fn (_state &ObservedState) state_type() string { return 'observed' }

struct ProbeElement {
	lease          ReleaseCount
	state_releases arc.Atomic[int]
	ids            []ElementId
	sources        []SourceLocation
	role           bool
	new_focus      ?u64
mut:
	visits    int
	synthetic bool
}

fn (element &ProbeElement) element_id() ?ElementId {
	if element.ids.len == 0 { return none }
	return element.ids[0].clone()
}

fn (element &ProbeElement) element_source_location() ?SourceLocation {
	if element.sources.len == 0 { return none }
	return element.sources[0].clone()
}

fn (element &ProbeElement) element_a11y_role() ?string {
	if element.role { return 'button'.to_owned() }
	return none
}

fn (_element &ProbeElement) element_write_a11y_info(mut node A11yNode) {
	node.properties['name'] = 'probe'
}

fn (mut element ProbeElement) element_request_layout(ids &[]GlobalElementId, inspector &[]InspectorElementId, mut window Window, mut app App) LayoutRequest {
	assert ids.len == element.ids.len
	if ids.len == 1 {
		assert window.element_id_stack.matches(&(*ids)[0])
	}
	if inspector.len > 0 {
		assert (*inspector)[0].key.starts_with('inspector-')
	}
	element.visits++
	return LayoutRequest{
		layout_id: window.host.request_layout(Style{}, []u64{}, mut app)
		state:     state(ObservedState{ lease: ReleaseCount{ counter: element.state_releases.clone() }, value: 11 })
	}
}

fn (mut element ProbeElement) element_prepaint(ids &[]GlobalElementId, _inspector &[]InspectorElementId, bounds Bounds, mut request State, mut window Window, mut _app App) State {
	if ids.len > 0 {
		assert window.element_id_stack.matches(&(*ids)[0])
	}
	mut native := mock(mut window)
	assert native.dispatch_depth == 1 && bounds == native.bounds
	native.events << 'prepaint'
	if focus := element.new_focus { native.focus = focus }
	mut prior_view := request.downcast_mut(type_key[ObservedState]()) or { panic('layout state type changed') }
	assert read_state(&prior_view) == 11
	increase_state(mut prior_view, 3)
	element.visits++
	return state(ObservedState{ lease: ReleaseCount{ counter: element.state_releases.clone() }, value: 17 })
}

fn (mut element ProbeElement) element_a11y_synthetic_children(mut prepaint State, mut builder A11ySubtreeBuilder) {
	mut painted_view := prepaint.downcast_mut(type_key[ObservedState]()) or { panic('prepaint state type changed') }
	increase_state(mut painted_view, 1)
	element.synthetic = true
	builder.append(499, A11yNode{ role: 'text'.to_owned() })
}

fn (mut element ProbeElement) element_paint(ids &[]GlobalElementId, _inspector &[]InspectorElementId, _bounds Bounds, mut request State, mut prepaint State, mut window Window, mut _app App) {
	if ids.len > 0 {
		assert window.element_id_stack.matches(&(*ids)[0])
	}
	mut native := mock(mut window)
	assert native.active_dispatch == 19 && native.dispatch_depth == 0
	native.events << 'paint'
	mut prior_view := request.downcast_mut(type_key[ObservedState]()) or { panic('layout state type changed') }
	mut painted_view := prepaint.downcast_mut(type_key[ObservedState]()) or { panic('prepaint state type changed') }
	assert read_state(&prior_view) == 14
	assert read_state(&painted_view) == if element.synthetic { 18 } else { 17 }
	increase_state(mut prior_view, 1)
	increase_state(mut painted_view, 2)
	element.visits++
}

fn probe(counter &arc.Atomic[int], states &arc.Atomic[int], identified bool, role bool, focus ?u64) ProbeElement {
	mut ids := []ElementId{}
	if identified { ids << sample_id('child', 7) }
	return ProbeElement{
		lease:          ReleaseCount{ counter: counter.clone() }
		state_releases: states.clone()
		ids:            ids
		sources:        [SourceLocation{ file: 'widget.rs', line: 10, column: 4 }]
		role:           role
		new_focus:      focus
	}
}

fn available(width f32) AvailableSize {
	return AvailableSize{ width: AvailableSpace{ kind: .definite, pixels: width }, height: AvailableSpace{ kind: .max_content } }
}

fn test_global_ids_share_paths_compare_collisions_hash_and_display() {
	ids := [sample_id('parent', 4), sample_id('leaf', 7)]
	mut first := global_element_id(&ids)
	mut shared := first.clone()
	mut independent := global_element_id(&ids)
	assert first.eq(&shared) && first.eq(&independent)
	assert arc.ptr_eq(&first.ids, &shared.ids)
	assert !arc.ptr_eq(&first.ids, &independent.ids)
	assert first.str() == 'parent.leaf'
	assert first.accesskit_node_id() == 155
	assert first.deref().len == 2
	mut writer := Writer{}
	first.hash(mut writer)
	assert writer.values == [u64(155)]
	other_ids := [sample_id('parent', 4), sample_id('collision', 7)]
	mut other := global_element_id(&other_ids)
	assert first.path_hash == other.path_hash && !first.eq(&other)
	mut empty := default_global_element_id()
	assert empty.str() == '' && empty.accesskit_node_id() == 0
	other.drop()
	empty.drop()
	independent.drop()
	shared.drop()
	first.drop()
}

fn test_global_id_keeps_native_id_alive_and_releases_last_shared_owner() {
	counter := arc.new_atomic(0)
	mut ids := [element_id(TestId{ name: 'owned'.to_owned(), code: 1, leases: [ReleaseCount{ counter: counter.clone() }] })]
	mut global := global_element_id(&ids)
	mut shared := global.clone()
	drop_owned(ids.pop())
	assert counter.load() == 0
	global.drop()
	assert counter.load() == 0 && shared.str() == 'owned'
	shared.drop()
	assert counter.load() == 1
}

fn test_stack_hash_prefixes_and_prepare_id_balance() {
	mut window := make_window()
	window.element_id_stack.push(sample_id('root', 3))
	mut global := prepare_element_id(sample_id('child', 8), mut window)
	assert global.str() == 'root.child' && global.path_hash.value == 119
	assert window.element_id_stack.matches(&global)
	window.element_id_stack.pop()
	mut prefix := window.element_id_stack.global_id()
	assert prefix.str() == 'root' && prefix.path_hash.value == 3
	window.element_id_stack.pop()
	assert window.element_id_stack.len() == 0
	prefix.drop()
	global.drop()
}

fn test_drawable_full_lifecycle_returns_original_owned_states() {
	counter := arc.new_atomic(0)
	states := arc.new_atomic(0)
	mut window := make_window()
	mut app := make_app()
	window.element_id_stack.push(sample_id('root', 3))
	mut drawn := drawable(probe(&counter, &states, true, true, none))
	assert drawn.phase() == .start
	assert drawn.request_layout(mut window, mut app) == 1
	assert drawn.phase() == .request_layout && window.element_id_stack.len() == 1
	drawn.prepaint(mut window, mut app)
	assert drawn.phase() == .prepaint && window.element_id_stack.len() == 1
	mut output := drawn.paint(mut window, mut app)
	assert drawn.phase() == .painted && window.element_id_stack.len() == 1
	assert states.load() == 0
	mut layout_view := output.request_layout.downcast_mut(type_key[ObservedState]()) or { panic('layout missing') }
	mut prepaint_view := output.prepaint.downcast_mut(type_key[ObservedState]()) or { panic('prepaint missing') }
	assert read_state(&layout_view) == 15 && read_state(&prepaint_view) == 20
	mut inner_view := drawn.downcast_mut(type_key[ProbeElement]()) or { panic('element missing') }
	inner := inner_view.value()
	if inner is ProbeElement {
		assert inner.visits == 3
	} else {
		panic('wrong element')
	}
	drawn.drop()
	assert counter.load() == 1 && states.load() == 0
	output.request_layout.drop()
	output.prepaint.drop()
	assert states.load() == 2
	mut native := mock(mut window)
	assert native.events == ['request', 'a11y-bounds', 'a11y-push', 'dispatch-push', 'prepaint',
		'dispatch-pop', 'synthetic', 'a11y-pop', 'dispatch-active', 'paint']
	assert native.a11y_depth == 0 && native.dispatch_depth == 0
	assert native.inspector_paths == ['root.child']
	assert native.inspector_sources[0].file == 'widget.rs'
	assert native.nodes[118].bounds == A11yRect{ x0: 4, y0: 6, x1: 44, y1: 66 }
	assert native.nodes[118].properties['name'] == 'probe'
	assert native.node_bounds[118] == native.bounds
	assert native.debug.len == 1 && !native.debug[0].synthetic
	assert native.synthetic_creators.len == 1
	assert native.synthetic_creators[0].element_id or { '' } == 'id(child)'
}

fn test_root_layout_caches_available_space_and_preserves_state() {
	counter := arc.new_atomic(0)
	states := arc.new_atomic(0)
	mut window := make_window()
	mut app := make_app()
	mut element := drawable(probe(&counter, &states, true, false, none))
	assert element.layout_as_root(available(40), mut window, mut app) == Size{ width: 20, height: 30 }
	element.layout_as_root(available(40), mut window, mut app)
	element.layout_as_root(available(80), mut window, mut app)
	mut native := mock(mut window)
	assert native.styles.len == 1 && native.computed.len == 2
	assert native.computed[1] == available(80)
	element.prepaint(mut window, mut app)
	element.object_paint(mut window, mut app)
	assert states.load() == 2
	element.drop()
	assert counter.load() == 1
}

fn test_any_element_returns_only_new_focus_and_restores_absolute_offset() {
	counter := arc.new_atomic(0)
	states := arc.new_atomic(0)
	mut window := make_window()
	mut app := make_app()
	mut element := into_any(probe(&counter, &states, true, false, u64(42)))
	mut focus := element.prepaint_as_root(Point{ x: 100, y: 200 }, available(60), mut window, mut app) or { panic('new focus missing') }
	assert focus.id() == 42
	focus.drop()
	mut native := mock(mut window)
	assert native.offset == Point{} && native.offsets.len == 0
	assert native.events.index('compute') < native.events.index('offset-push')
	assert native.events.last() == 'offset-pop'
	element.paint(mut window, mut app)
	assert states.load() == 2
	element.drop()
	assert counter.load() == 1
}

fn test_existing_focus_and_missing_focus_registry_do_not_return_handles() {
	for existing in [false, true] {
		counter := arc.new_atomic(0)
		states := arc.new_atomic(0)
		mut window := make_window()
		mut app := App{ focus_handles: MockFocus{ available: false } }
		mut native := mock(mut window)
		if existing { native.focus = u64(9) }
		mut element := into_any(probe(&counter, &states, false, false, u64(42)))
		element.request_layout(mut window, mut app)
		assert element.prepaint(mut window, mut app) == none
		if app.focus_handles is MockFocus {
			assert app.focus_handles.lookups.len == if existing { 0 } else { 1 }
		}
		element.drop()
		assert counter.load() == 1 && states.load() == 2
	}
}

fn test_accessibility_requires_active_tree_id_role_and_successful_push() {
	for choice in 0 .. 4 {
		counter := arc.new_atomic(0)
		states := arc.new_atomic(0)
		mut window := make_window()
		mut app := make_app()
		mut native := mock(mut window)
		if choice == 0 { native.a11y = false }
		if choice == 3 { native.push_node = false }
		mut element := drawable(probe(&counter, &states, choice != 1, choice != 2, none))
		element.request_layout(mut window, mut app)
		element.prepaint(mut window, mut app)
		element.object_paint(mut window, mut app)
		assert native.synthetic_creators.len == 0 && native.debug.len == 0
		assert native.a11y_depth == 0 && 'a11y-pop' !in native.events
		assert ('a11y-push' in native.events) == (choice == 3)
		element.drop()
		assert counter.load() == 1 && states.load() == 2
	}
}

fn test_release_build_has_no_inspector_or_debug_creator_but_keeps_a11y() {
	counter := arc.new_atomic(0)
	states := arc.new_atomic(0)
	mut window := Window{ features: BuildFeatures{ inspector: false, debug_assertions: false }, host: MockWindow{} }
	mut app := make_app()
	mut element := drawable(probe(&counter, &states, true, true, none))
	element.request_layout(mut window, mut app)
	element.prepaint(mut window, mut app)
	mut native := mock(mut window)
	assert native.inspector_paths.len == 0 && native.debug.len == 0
	assert native.synthetic_creators.len == 0 && 499 in native.nodes
	element.drop()
	assert counter.load() == 1 && states.load() == 2
}

fn test_canceling_each_draw_phase_drops_elements_and_states_once() {
	for completed in 0 .. 4 {
		counter := arc.new_atomic(0)
		states := arc.new_atomic(0)
		mut window := make_window()
		mut app := make_app()
		mut element := into_any(probe(&counter, &states, true, false, none))
		if completed > 0 { element.request_layout(mut window, mut app) }
		if completed > 1 { drop_owned(element.prepaint(mut window, mut app)) }
		if completed > 2 { element.paint(mut window, mut app) }
		element.drop()
		assert counter.load() == 1
		assert states.load() == if completed == 0 {
			0
		} else if completed == 1 {
			1
		} else {
			2
		}
	}
}

fn test_into_any_avoids_double_box_but_explicit_constructor_boxes_again() {
	mut original := into_any(Empty{})
	assert original.downcast_mut(type_key[Empty]()) != none
	mut reused := into_any(original)
	assert reused.downcast_mut(type_key[Empty]()) != none
	assert reused.downcast_mut(type_key[AnyElement]()) == none
	mut boxed := new_please_call_into_any_to_avoid_double_box(reused)
	assert boxed.downcast_mut(type_key[AnyElement]()) != none
	assert boxed.downcast_mut(type_key[Empty]()) == none
	mut window := make_window()
	mut app := make_app()
	boxed.layout_as_root(available(20), mut window, mut app)
	assert boxed.prepaint(mut window, mut app) == none
	boxed.paint(mut window, mut app)
	mut native := mock(mut window)
	assert native.styles == [.none]
	boxed.drop()
}

struct Parent {
mut:
	elements []AnyElement
}

fn (mut parent Parent) extend(elements []AnyElement) {
	mut owned := elements
	for owned.len > 0 { parent.elements << owned.pop_left() }
}

struct Component {
	value string
}

fn (component Component) render_once(mut _window Window, mut _app App) AnyElement {
	assert component.value == 'component'
	return into_any(Empty{})
}

fn test_builder_and_render_traits_preserve_conversion_and_child_order() {
	mut window := make_window()
	mut app := make_app()
	mut empty := Empty{}
	mut rendered := render_view(mut empty, mut window, mut app)
	assert rendered.downcast_mut(type_key[Empty]()) != none
	mut rendered_once := render_once(Component{ value: 'component'.to_owned() }, mut window, mut app)
	assert rendered_once.downcast_mut(type_key[Empty]()) != none
	parent := child(Parent{}, Empty{})
	mut all := children(parent, [Element(Empty{}), Element(Empty{})])
	extend_parent(mut all, [into_any(Empty{})])
	assert all.elements.len == 4
	assert all.elements[0].downcast_mut(type_key[Empty]()) != none
	plain := into_element('identity'.to_owned())
	assert plain == 'identity'
	rendered.drop()
	rendered_once.drop()
}

fn test_default_accessibility_and_empty_element_have_no_side_effects() {
	mut empty := Empty{}
	assert element_identifier(&empty) == none
	assert element_source_location(&empty) == none
	assert default_a11y_role() == none
	mut window := make_window()
	mut app := make_app()
	mut requested := element_request_layout(mut empty, &[]GlobalElementId{}, &[]InspectorElementId{}, mut window, mut app)
	assert requested.state.type_name() == 'unit'
	mut painted := element_prepaint(mut empty, &[]GlobalElementId{}, &[]InspectorElementId{}, Bounds{}, mut requested.state, mut window, mut app)
	element_paint(mut empty, &[]GlobalElementId{}, &[]InspectorElementId{}, Bounds{}, mut requested.state, mut painted, mut window, mut app)
	assert painted.type_name() == 'unit'
	mut native := mock(mut window)
	assert native.events == ['request'] && native.styles == [.none]
}

fn read_state(view &StateBorrow) int {
	value := view.value()
	if value is ObservedState { return value.value }
	panic('wrong state type')
}

fn increase_state(mut view StateBorrow, increment int) {
	mut value := view.value()
	if mut value is ObservedState { value.value += increment } else { panic('wrong state type') }
}
