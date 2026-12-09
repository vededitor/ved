// vtest vflags: -ownership
module gpuiinspector

import sync.arc

struct Window { mut: refreshes int }
fn (mut window Window) refresh() { window.refreshes++ }
struct State { value int }
fn (_ &State) type_key() string { return 'State' }
fn increment(mut slot StateSlot, mut _ Ui2Window) int {
	mut value := 0
	if slot.values.len > 0 {
		current := &slot.values[0]
		if current is State { value = current.value }
	}
	value++
	slot.values = [InspectorState(State{value: value})]
	return value
}
fn make_id(instance u64) InspectorElementId {
	return InspectorElementId{path: arc.new(InspectorElementPath{global_id: ['root'], source_file: 'test.v', source_line: 1}), instance_id: instance}
}
fn test_selection_picking_state_and_no_active_state_retention() {
	mut window := Ui2Window(Window{})
	mut inspector := new()
	assert inspector.is_picking()
	assert inspector.with_active_element_state[int](&borrowed_test_input_1, mut window, increment) == 1
	assert inspector.with_active_element_state[int](&borrowed_test_input_1, mut window, increment) == 1
	inspector.hover(make_id(1), mut window)
	assert inspector.with_active_element_state[int](&borrowed_test_input_1, mut window, increment) == 1
	assert inspector.with_active_element_state[int](&borrowed_test_input_1, mut window, increment) == 2
	inspector.select(make_id(1), mut window)
	assert !inspector.is_picking()
	inspector.hover(make_id(2), mut window)
	assert (inspector.active_element_id() or { panic('missing') }).instance_id == 1
	inspector.start_picking()
	inspector.hover(make_id(2), mut window)
	assert inspector.with_active_element_state[int](&borrowed_test_input_1, mut window, increment) == 1
	if mut window is Window { assert window.refreshes == 2 }
	mut cx := Ui2Context{}
	assert inspector.render(mut window, mut cx).kind == 'empty'
}
fn add_suffix(value string) string { return value + '!'}
fn test_reflection_consumes_and_returns_owning_value() {
	reflection := FunctionReflection[string]{name: 'add_suffix', function: add_suffix}
	assert reflection.invoke('owned'.to_owned()) == 'owned!'
	other := reflection.clone()
	assert other.invoke('copy'.to_owned()) == 'copy!'
}

const borrowed_test_input_1 = 'State'

struct Factory {}
fn (_ &Factory) create(mut window Ui2Window, mut cx Ui2Context) InspectorElementRenderer {
	assert 'State' !in cx.inspector_element_registry.factories_by_type_id
	window.refresh()
	return StateRenderer{}
}
struct StateRenderer { mut: calls int }
fn (mut renderer StateRenderer) render(id InspectorElementId, value &InspectorState, mut _ Ui2Window, mut cx Ui2Context) Element {
	assert id.instance_id == 3
	assert cx.inspector_element_registry.factories_by_type_id['State'].len == 1
	renderer.calls++
	if value is State { return Element{kind: 'state', payload: '${value.value}:${renderer.calls}'} }
	panic('unexpected state')
}
struct RootRenderer {}
fn (_ &RootRenderer) render(mut inspector Inspector, mut window Ui2Window, mut cx Ui2Context) Element {
	assert cx.inspector_renderer.len == 0
	states := inspector.render_inspector_states(mut window, mut cx)
	assert states.len == 1
	return Element{kind: 'root', payload: states[0].payload.clone()}
}
fn test_lazy_factory_cached_renderer_and_temporarily_removed_global_callback() {
	mut inspector := new()
	mut window := Ui2Window(Window{})
	inspector.select(make_id(3), mut window)
	assert inspector.with_active_element_state[int](&borrowed_test_input_1, mut window, increment) == 1
	mut cx := Ui2Context{}
	cx.inspector_element_registry.register('State', Factory{})
	cx.inspector_renderer << InspectorRenderer(RootRenderer{})
	first := inspector.render(mut window, mut cx)
	second := inspector.render(mut window, mut cx)
	assert first.payload == '1:1' && second.payload == '1:2'
	assert cx.inspector_renderer.len == 1
	assert inspector.active_element_id() != none
	if mut window is Window { assert window.refreshes == 2 }
}
