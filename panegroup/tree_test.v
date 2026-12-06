module panegroup

import math
import sync.arc

struct TreeFixture {
mut:
	releases map[u64]int
}

__global tree_fixture = TreeFixture{}

fn reset_tree_fixture() { tree_fixture.releases = map[u64]int{} }

fn tree_release(_ NativeKind, id u64) { tree_fixture.releases[id]++ }

fn tree_pane(id u64) arc.Arc[Native] { return own_native(id, .pane, tree_release) }

fn tree_expired(weak &arc.Weak[Native]) bool {
	mut owner := weak.upgrade() or { return true }
	owner.drop()
	return false
}

fn test_tree_pane_list_retains_snapshot_through_split_swap_and_cleanup() {
	reset_tree_fixture()
	mut first := tree_pane(90)
	mut second := tree_pane(91)
	mut third := tree_pane(92)
	weak_first := first.downgrade()
	mut group := new(first.clone())
	mut original := group.panes()
	// Retaining the root allocation does not clone individual native owners.
	assert first.strong_count() == 2
	group.split(&first, &second, .right)
	assert original.len == 1 && original.at(0).get().id == 90
	mut split_snapshot := group.panes()
	group.split(&second, &third, .down)
	group.swap(&first, &third)
	assert split_snapshot.len == 2
	assert split_snapshot.at(0).get().id == 90 && split_snapshot.at(1).get().id == 91
	group.remove(&second) or { panic(err) }
	group.drop()
	first.drop()
	second.drop()
	third.drop()
	assert original.at(0).get().id == 90
	assert !tree_expired(&weak_first)
	split_snapshot.drop()
	assert tree_fixture.releases[91] == 1 && tree_fixture.releases[92] == 1
	original.drop()
	assert tree_expired(&weak_first) && tree_fixture.releases[90] == 1
}

fn pane_ids(group &PaneGroup) []u64 {
	mut ids := []u64{}
	panes := group.panes()
	for i in 0 .. panes.len { ids << panes.at(i).get().id }
	return ids
}

fn test_tree_pane_list_scope_drop_releases_snapshot_guard() {
	reset_tree_fixture()
	mut first := tree_pane(93)
	weak_first := first.downgrade()
	mut group := new(first.clone())
	assert group.storage.strong_count() == 1
	assert pane_ids(&group) == [u64(93)]
	// The helper's borrowed list must release its root guard on return.
	assert group.storage.strong_count() == 1
	assert first.strong_count() == 2
	first.drop()
	group.drop()
	assert tree_expired(&weak_first)
	assert tree_fixture.releases[93] == 1
}

fn test_tree_replacing_root_releases_old_variant_and_collapsed_axis() {
	reset_tree_fixture()
	mut first := tree_pane(94)
	mut second := tree_pane(95)
	weak_first := first.downgrade()
	weak_second := second.downgrade()
	mut group := new(first.clone())
	group.split(&first, &second, .right)
	assert first.strong_count() == 2
	assert second.strong_count() == 2
	flex_weak := group.root().axes[0].flexes.downgrade()
	boxes_weak := group.root().axes[0].bounding_boxes.downgrade()
	assert group.remove(&second) or { panic(err) }
	assert group.root().kind == .pane
	assert tree_flex_expired(&flex_weak)
	assert tree_boxes_expired(&boxes_weak)
	assert first.strong_count() == 2
	assert second.strong_count() == 1
	first.drop()
	second.drop()
	group.drop()
	assert tree_expired(&weak_first) && tree_expired(&weak_second)
	assert tree_fixture.releases[94] == 1 && tree_fixture.releases[95] == 1
}

fn approximately(left f32, right f32) bool { return math.abs(left - right) < 0.0001 }

fn rect(x f32, y f32, width f32, height f32) Bounds {
	return Bounds{ origin: Point{ x: x, y: y }, size: Size{ width: width, height: height } }
}

fn present(bounds Bounds) BoundsSlot { return BoundsSlot{ present: true, value: bounds } }

struct TreeHost {
	PlaceholderHost
mut:
	positions map[u64]Point
}

fn (host &TreeHost) cursor_position(pane &arc.Arc[Native]) ?Point {
	return host.positions[pane.get().id] or { return none }
}

fn test_tree_directions_pixel_bounds_and_defaults() {
	assert all_directions() == [SplitDirection.up, .down, .left, .right]!
	assert vertical(Settings{ vertical_direction: .left }) == .left
	assert horizontal(Settings{ horizontal_direction: .up }) == .up
	box := rect(10, 20, 30, 40)
	assert box.contains(Point{ x: 10, y: 20 })
	assert !box.contains(Point{ x: 40, y: 20 })
	assert !box.contains(Point{ x: 10, y: 60 })
	assert SplitDirection.right.edge(box) == 40
	assert SplitDirection.down.edge(box) == 60
	assert SplitDirection.left.axis() == .horizontal
	assert SplitDirection.up.opposite() == .down
	assert !SplitDirection.left.increasing()
	assert SplitDirection.down.increasing()
	for direction in all_directions() {
		name := direction.display()
		assert (parse_split_direction(&name) or { panic(err) }) == direction
		encoded := '"${name}"'
		assert (split_direction_from_json(&encoded) or { panic(err) }) == direction
	}
	uppercase := 'Up'
	uppercase_json := '"RIGHT"'
	number_json := '1'
	escaped_json := '"r\\u0069ght"'
	if _ := parse_split_direction(&uppercase) {
		assert false
	}
	if _ := split_direction_from_json(&uppercase_json) {
		assert false
	}
	if _ := split_direction_from_json(&number_json) {
		assert false
	}
	assert (split_direction_from_json(&escaped_json) or { panic(err) }) == .right
	assert split_direction_json_schema() == '{"type":"string","enum":["up","down","left","right"]}'
	assert box.union(rect(5, 15, 40, 50)) == rect(5, 15, 40, 50)
	assert pixel_cmp(f32(-0.0), f32(0)) == 0
	assert pixel_cmp(f32(math.nan()), 1) > 0
}

fn test_tree_split_fallback_nested_order_and_last_native_owners() {
	reset_tree_fixture()
	mut first := tree_pane(1)
	mut second := tree_pane(2)
	mut third := tree_pane(3)
	mut fourth := tree_pane(4)
	mut absent := tree_pane(9)
	weak_first := first.downgrade()
	weak_second := second.downgrade()
	weak_third := third.downgrade()
	weak_fourth := fourth.downgrade()
	mut group := new(first.clone())
	group.split(&first, &second, .right)
	assert group.root().axes[0].axis == .horizontal
	assert pane_ids(&group) == [u64(1), 2]
	group.split(&second, &third, .down)
	assert group.root().axes[0].members[1].axes[0].axis == .vertical
	assert pane_ids(&group) == [u64(1), 2, 3]
	assert group.full_height_column_count() == 2
	group.split(&absent, &fourth, .left)
	assert pane_ids(&group) == [u64(4), 1, 2, 3]
	assert group.full_height_column_count() == 3
	mut first_copy := group.first_pane()
	mut last_copy := group.last_pane()
	assert first_copy.get().id == 4
	assert last_copy.get().id == 3
	first_copy.drop()
	last_copy.drop()
	first.drop()
	second.drop()
	third.drop()
	fourth.drop()
	absent.drop()
	assert !tree_expired(&weak_first)
	assert !tree_expired(&weak_second)
	assert !tree_expired(&weak_third)
	assert !tree_expired(&weak_fourth)
	group.drop()
	assert tree_expired(&weak_first)
	assert tree_expired(&weak_second)
	assert tree_expired(&weak_third)
	assert tree_expired(&weak_fourth)
	for id in [u64(1), 2, 3, 4, 9] {
		assert tree_fixture.releases[id] == 1
	}
}

fn test_tree_remove_collapse_missing_and_border_moves() {
	first := tree_pane(1)
	second := tree_pane(2)
	third := tree_pane(3)
	absent := tree_pane(9)
	mut group := new(first.clone())
	assert !(group.remove(&absent) or { panic(err) })
	assert !(group.move_to_border(&absent, .left) or { panic(err) })
	group.split(&first, &second, .right)
	group.split(&second, &third, .down)
	assert group.find_pane_at_border(.right) == none
	assert (group.find_pane_at_border(.left) or { panic('left') }).get().id == 1
	assert group.move_to_border(&third, .right) or { panic(err) }
	assert pane_ids(&group) == [u64(1), 2, 3]
	assert group.root().axes[0].members.len == 3
	assert !(group.move_to_border(&third, .right) or { panic(err) })
	assert group.move_to_border(&first, .up) or { panic(err) }
	assert group.root().axes[0].axis == .vertical
	assert group.root().axes[0].members[1].kind == .axis
	assert group.full_height_column_count() == 2
	if _ := group.remove(&absent) {
		assert false
	} else {
		assert err.msg() == 'Pane not found'
	}
	assert group.remove(&third) or { panic(err) }
	assert pane_ids(&group) == [u64(1), 2]
	assert group.root().axes[0].members[1].kind == .pane
	assert group.remove(&second) or { panic(err) }
	assert group.root().kind == .pane
	assert pane_ids(&group) == [u64(1)]
	assert !(group.remove(&first) or { panic(err) })
}

fn test_tree_swap_invert_and_clone_share_flex_and_boxes() {
	reset_tree_fixture()
	mut first := tree_pane(1)
	mut second := tree_pane(2)
	weak_first := first.downgrade()
	weak_second := second.downgrade()
	mut group := new(first.clone())
	group.split(&first, &second, .right)
	mut cloned := group.clone()
	assert arc.ptr_eq(&group.root().axes[0].flexes, &cloned.root().axes[0].flexes)
	assert arc.ptr_eq(&group.root().axes[0].bounding_boxes, &cloned.root().axes[0].bounding_boxes)
	cloned.root().axes[0].flexes.get().set([f32(0.8), 1.2])
	assert group.root().axes[0].flexes.get().snapshot() == [f32(0.8), 1.2]
	cloned.root().axes[0].bounding_boxes.get().set([present(rect(0, 0, 80, 100)),
		present(rect(80, 0, 120, 100))])
	assert (group.bounding_box_for_pane(&second) or { panic('box') }) == rect(80, 0, 120, 100)
	cloned.swap(&first, &second)
	assert pane_ids(&cloned) == [u64(2), 1]
	assert pane_ids(&group) == [u64(1), 2]
	cloned.invert_axies()
	assert cloned.root().axes[0].axis == .vertical
	assert group.root().axes[0].axis == .horizontal
	cloned.reset_pane_sizes()
	assert group.root().axes[0].flexes.get().snapshot() == [f32(1), 1]
	flex_weak := group.root().axes[0].flexes.downgrade()
	boxes_weak := group.root().axes[0].bounding_boxes.downgrade()
	first.drop()
	second.drop()
	group.drop()
	assert !tree_expired(&weak_first)
	assert !tree_expired(&weak_second)
	cloned.drop()
	assert tree_expired(&weak_first)
	assert tree_expired(&weak_second)
	assert tree_flex_expired(&flex_weak)
	assert tree_boxes_expired(&boxes_weak)
	assert tree_fixture.releases[1] == 1
	assert tree_fixture.releases[2] == 1
}

fn test_tree_load_tolerance_nan_and_source_negative_flex_behavior() {
	first := tree_pane(1)
	second := tree_pane(2)
	valid := load_axis(.horizontal, [pane_member(first.clone()), pane_member(second.clone())], [
		f32(0.5),
		1.5,
	], true)
	assert valid.flexes.get().snapshot() == [f32(0.5), 1.5]
	wrong_count := load_axis(.horizontal, [pane_member(first.clone()), pane_member(second.clone())], [f32(2)], true)
	assert wrong_count.flexes.get().snapshot() == [f32(1), 1]
	wrong_sum := load_axis(.horizontal, [pane_member(first.clone()), pane_member(second.clone())], [
		f32(2),
		2,
	], true)
	assert wrong_sum.flexes.get().snapshot() == [f32(1), 1]
	no_saved := load_axis(.horizontal, [pane_member(first.clone()), pane_member(second.clone())], [
		f32(0),
		2,
	], false)
	assert no_saved.flexes.get().snapshot() == [f32(1), 1]
	negative := load_axis(.horizontal, [pane_member(first.clone()), pane_member(second.clone())], [
		f32(-1),
		3,
	], true)
	assert negative.flexes.get().snapshot() == [f32(-1), 3]
	nan_loaded := load_axis(.horizontal, [pane_member(first.clone()), pane_member(second.clone())], [
		f32(math.nan()),
		1,
	], true)
	nan_values := nan_loaded.flexes.get().snapshot()
	assert math.is_nan(nan_values[0])
	assert !flex_values_in_bounds(&nan_values)
}

fn test_tree_pixel_navigation_uses_cursor_or_center_and_half_open_bounds() {
	first := tree_pane(1)
	second := tree_pane(2)
	third := tree_pane(3)
	mut group := new(first.clone())
	assert (group.pane_at_pixel_position(Point{ x: -900, y: -900 }) or { panic('single') }).get().id == 1
	assert group.bounding_box_for_pane(&first) == none
	group.split(&first, &second, .right)
	group.split(&second, &third, .down)
	group.root().axes[0].bounding_boxes.get().set([present(rect(0, 0, 100, 300)),
		present(rect(100, 0, 100, 300))])
	group.root().axes[0].members[1].axes[0].bounding_boxes.get().set([
		present(rect(100, 0, 100, 200)),
		present(rect(100, 200, 100, 100)),
	])
	mut host := TreeHost{
		positions: {
			u64(1): Point{ x: 50, y: 250 }
		}
	}
	assert (group.find_pane_in_direction(&first, .right, &host) or { panic('cursor') }).get().id == 3
	host.positions[1] = Point{ x: -1, y: 250 }
	assert (group.find_pane_in_direction(&first, .right, &host) or { panic('center') }).get().id == 2
	assert (group.find_pane_in_direction(&second, .down, &host) or { panic('down') }).get().id == 3
	assert (group.find_pane_in_direction(&third, .up, &host) or { panic('up') }).get().id == 2
	assert (group.find_pane_in_direction(&third, .left, &host) or { panic('left') }).get().id == 1
	assert group.find_pane_in_direction(&third, .right, &host) == none
	assert (group.pane_at_pixel_position(Point{ x: 100, y: 200 }) or { panic('edge') }).get().id == 3
	assert group.pane_at_pixel_position(Point{ x: 200, y: 0 }) == none
}

fn test_tree_keyboard_resize_neighbor_minimum_and_last_pane() {
	first := tree_pane(1)
	second := tree_pane(2)
	mut axis := new_axis(.horizontal, [pane_member(first.clone()), pane_member(second.clone())])
	assert axis.resize(&first, .vertical, 100, rect(0, 0, 1000, 500)) == ?bool(false)
	assert axis.resize(&first, .horizontal, 100, rect(0, 0, 1000, 500)) == ?bool(true)
	mut values := axis.flexes.get().snapshot()
	assert approximately(values[0], 1.2) && approximately(values[1], 0.8)
	axis.flexes.get().reset(2)
	axis.resize(&second, .horizontal, 100, rect(0, 0, 1000, 500))
	values = axis.flexes.get().snapshot()
	assert approximately(values[0], 0.8) && approximately(values[1], 1.2)
	axis.flexes.get().reset(2)
	axis.resize(&first, .horizontal, 1000, rect(0, 0, 200, 500))
	values = axis.flexes.get().snapshot()
	assert approximately(values[0], 1.2) && approximately(values[1], 0.8)
	axis.flexes.get().reset(2)
	axis.resize(&first, .horizontal, 10, rect(0, 0, 140, 500))
	assert axis.flexes.get().snapshot() == [f32(1), 1]
	axis.resize(&first, .horizontal, -10, rect(0, 0, 158, 500))
	values = axis.flexes.get().snapshot()
	assert approximately(158 * values[0] / 2, 80)
	assert approximately(158 * values[1] / 2, 78)
	axis.flexes.get().reset(2)
	axis.bounding_boxes.get().set([present(rect(10, 20, 500, 200)), present(rect(510, 20, 500, 200))])
	axis.resize(&first, .horizontal, 100, rect(0, 0, 200, 100))
	values = axis.flexes.get().snapshot()
	assert approximately(values[0], 1.2) && approximately(values[1], 0.8)
	absent := tree_pane(9)
	assert axis.resize(&absent, .horizontal, 100, rect(0, 0, 1000, 500)) == none
}

fn test_tree_nested_resize_bubbles_to_matching_axis_and_reset() {
	first := tree_pane(1)
	second := tree_pane(2)
	third := tree_pane(3)
	mut group := with_root(axis_member(new_axis(.horizontal, [
		axis_member(new_axis(.vertical, [pane_member(first.clone()), pane_member(second.clone())])),
		pane_member(third.clone()),
	])))
	group.root().axes[0].bounding_boxes.get().set([present(rect(0, 0, 500, 600)),
		present(rect(500, 0, 500, 600))])
	group.root().axes[0].members[0].axes[0].bounding_boxes.get().set([
		present(rect(0, 0, 500, 300)),
		present(rect(0, 300, 500, 300)),
	])
	group.resize(&first, .horizontal, 100, rect(0, 0, 1000, 600))
	outer := group.root().axes[0].flexes.get().snapshot()
	assert approximately(outer[0], 1.2) && approximately(outer[1], 0.8)
	assert group.root().axes[0].members[0].axes[0].flexes.get().snapshot() == [f32(1), 1]
	group.resize(&first, .vertical, 100, rect(0, 0, 1000, 600))
	inner := group.root().axes[0].members[0].axes[0].flexes.get().snapshot()
	assert approximately(inner[0], 4.0 / 3) && approximately(inner[1], 2.0 / 3)
	assert group.root().axes[0].flexes.get().snapshot() == outer
	group.reset_pane_sizes()
	assert group.root().axes[0].flexes.get().snapshot() == [f32(1), 1]
	assert group.root().axes[0].members[0].axes[0].flexes.get().snapshot() == [f32(1), 1]
}

fn tree_flex_expired(weak &arc.Weak[Flexes]) bool {
	mut owner := weak.upgrade() or { return true }
	owner.drop()
	return false
}

fn tree_boxes_expired(weak &arc.Weak[Boxes]) bool {
	mut owner := weak.upgrade() or { return true }
	owner.drop()
	return false
}
