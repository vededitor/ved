// vtest vflags: -ownership -enable-globals
module uistickyitems

import sync.arc

__global (
	sticky_trace []string
	sticky_releases []u64
	sticky_origins []Point
	sticky_spaces []Size
	sticky_owner_releases int
)

fn test_anchor_boundaries_drift_and_cloned_payload() {
	entries := [Candidate{level: 3, label: 'a'}, Candidate{level: 2, label: 'b'}, Candidate{level: 1, label: 'c'}, Candidate{level: 0, label: 'd'}]
	anchor := find_sticky_anchor(&entries, 10) or { panic('no anchor') }
	assert anchor.drifting && anchor.index == 11 && anchor.entry.label == 'b'
	assert entries[1].label == 'b'
	flat := [Candidate{level: 1}, Candidate{level: 1}, Candidate{level: 0}]
	assert !(find_sticky_anchor(&flat, 4) or { panic('no flat anchor') }).drifting
	below := [Candidate{level: 0}, Candidate{level: 0}]
	assert (find_sticky_anchor(&below, 4) or { panic('no below anchor') }).index == 5
	assert find_sticky_anchor(&[]Candidate{}, 0) == none
	assert find_sticky_anchor(&[Candidate{level: 2}], 0) == none
}

fn sticky_layout(id u64, space Size) { sticky_trace << 'layout:${id}'; sticky_spaces << space }
fn sticky_prepaint(id u64, origin Point) { sticky_trace << 'prepaint:${id}'; sticky_origins << origin }
fn sticky_paint(id u64) { sticky_trace << 'paint:${id}' }
fn sticky_release(id u64) { sticky_releases << id }
fn fixture_element(id u64) Element { return element(ElementApi{id: id, layout: sticky_layout, prepaint: sticky_prepaint, paint: sticky_paint, release: sticky_release}) }
fn compute_entries(_ &[]string, visible Range) []Candidate {
	assert visible.start == 10
	return [Candidate{level: 3, label: 'a'}, Candidate{level: 2, label: 'b'}, Candidate{level: 1, label: 'c'}, Candidate{level: 0, label: 'd'}]
}
fn render_entries(_ &[]string, candidate Candidate) []Element {
	assert candidate.label == 'b'
	return [fixture_element(101), fixture_element(102), fixture_element(103)]
}
fn compute_decoration(payload &[]string, indents &[]int, bounds Bounds, _ Point, height f32) Element {
	assert height == 10 && bounds.size.width == 50
	mut id := if payload[0] == 'first' { u64(200) } else { u64(300) }
	if indents.len == 1 { assert indents[0] == 1; id++ } else { assert *indents == [0, 0]; id += 2 }
	return fixture_element(id)
}

fn sticky_computation_scope() {
	items := sticky_items(Callbacks[Candidate]{compute: compute_entries, render: render_entries})
		.with_decoration(Decoration{api: arc.new(DecorationApi{payload: ['first'], compute: compute_decoration})})
		.with_decoration(Decoration{api: arc.new(DecorationApi{payload: ['second'], compute: compute_decoration})})
	result := items.compute(Range{start: 10, end: 14}, Bounds{origin: Point{x: 5, y: 10}, size: Size{width: 50, height: 100}}, Point{x: -7, y: -115}, 10, 100)
	assert result.drifting_element.len == 1 && result.rest_elements.len == 2
	assert result.drifting_decoration.len == 1 && result.rest_decorations.len == 2
	assert sticky_releases == [u64(201)]
	assert sticky_origins[4] == Point{x: 5, y: 120}
	assert sticky_origins[5] == Point{x: 5, y: 125}
	assert sticky_origins[6] == Point{x: 5, y: 135}
	assert sticky_spaces[0] == Size{width: 57, height: 100}
	assert sticky_spaces[4] == Size{width: 57, height: 10}
	assert result.id() == none && result.source_location() == none
	result.prepaint()
	sticky_trace.clear()
	result.paint()
	assert sticky_trace == ['paint:103', 'paint:301', 'paint:102', 'paint:101', 'paint:202', 'paint:302']
}

fn test_geometry_prepaint_paint_order_and_final_release() {
	sticky_trace = []string{}
	sticky_releases = []u64{}
	sticky_origins = []Point{}
	sticky_spaces = []Size{}
	sticky_computation_scope()
	assert sticky_releases.len == 7
	mut releases := sticky_releases.clone()
	releases.sort()
	assert releases == [u64(101), 102, 103, 201, 202, 301, 302]
}

fn no_entries(_ &[]string, _ Range) []Candidate { return []Candidate{} }
struct TestLayout {}
fn (_ TestLayout) request_default_layout() u64 { return 42 }
fn test_no_anchor_and_default_layout() {
	items := sticky_items(Callbacks[Candidate]{compute: no_entries, render: render_entries})
	result := items.compute(Range{}, Bounds{}, Point{}, 20, 0)
	assert result.rest_elements.len == 0 && result.drifting_element.len == 0
	host := LayoutHost(TestLayout{})
	assert result.request_layout(&host) == 42
}

fn sticky_native_release(_ u64) { sticky_owner_releases++ }
fn sticky_captured_scope() arc.Weak[NativeOwner] {
	owner := arc.new(NativeOwner{id: 1, release: sticky_native_release})
	weak := owner.downgrade()
	items := sticky_items(Callbacks[Candidate]{owners: [owner.clone()], compute: no_entries, render: render_entries})
		.with_decoration(Decoration{api: arc.new(DecorationApi{owners: [owner.clone()], compute: compute_decoration})})
	result := items.compute(Range{}, Bounds{}, Point{}, 20, 0)
	assert result.rest_elements.len == 0
	value := element(ElementApi{id: 2, owners: [owner.clone()], layout: sticky_layout, prepaint: sticky_prepaint, paint: sticky_paint, release: sticky_release})
	assert value.api.get().id == 2
	return weak
}

fn test_callback_and_element_capture_owners_release() {
	sticky_owner_releases = 0
	weak := sticky_captured_scope()
	assert weak.upgrade() == none
	assert sticky_owner_releases == 1
}
