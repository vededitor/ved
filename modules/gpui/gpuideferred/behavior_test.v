module gpuideferred

#include "@VMODROOT/modules/gpui/gpuideferred/fixture.h"
fn C.zed_deferred_reset()
fn C.zed_deferred_release(u64)
fn C.zed_deferred_count(int) int

fn release_element(id u64) { C.zed_deferred_release(id) }

fn layout_element(id u64, mut window Window, mut app App) LayoutId {
	window.native_id += 1
	app.native_id += 2
	return LayoutId(id + 100)
}

fn test_deferred_layout_transfer_and_drop() {
	C.zed_deferred_reset()
	mut app := App{}
	mut window := Window{offset: Point{4, 9}}
	mut element := deferred(AnyElement{7, layout_element, release_element})
	assert element.id() == none
	assert element.source_location() == none
	assert element.request_layout(mut window, mut app) == 107
	assert window.native_id == 1 && app.native_id == 2
	element.prepaint(mut window)
	assert element.child.len == 0
	assert window.draws.len == 1
	assert window.draws[0].offset == Point{4, 9}
	assert window.draws[0].priority == 0
	assert window.draws[0].content_mask == none
	element.paint()
	drop_owned(element)
	assert C.zed_deferred_count(7) == 0
	drop_owned(window)
	assert C.zed_deferred_count(7) == 1
}

fn test_priority_builders_and_unpainted_child_release() {
	C.zed_deferred_reset()
	mut window := Window{}
	mut first := deferred(AnyElement{1, layout_element, release_element}).with_priority(4)
	mut second := deferred(AnyElement{2, layout_element, release_element}).priority(8)
	first.prepaint(mut window)
	second.prepaint(mut window)
	assert window.draws[0].priority == 4
	assert window.draws[1].priority == 8
	drop_owned(window)
	assert C.zed_deferred_count(1) == 1
	assert C.zed_deferred_count(2) == 1
	unpainted := deferred(AnyElement{3, layout_element, release_element})
	drop_owned(unpainted)
	assert C.zed_deferred_count(3) == 1
}
