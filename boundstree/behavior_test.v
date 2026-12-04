// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership
module boundstree

import math

fn test_ordering_and_clearing() {
	mut tree := new_bounds_tree[int]()
	rect := Bounds[int]{ x: 0, y: 0, width: 10, height: 10 }
	assert tree.insert(rect, PrimitiveKind(2), PrimitiveKind(0)) == 1
	assert tree.insert(rect, PrimitiveKind(3), PrimitiveKind(2)) == 1
	assert tree.insert(rect, PrimitiveKind(0), PrimitiveKind(2)) == 2
	assert tree.insert(Bounds[int]{ x: 10, y: 0, width: 2, height: 2 }, PrimitiveKind(3), PrimitiveKind(0)) == 1
	assert tree.insert(Bounds[int]{ x: 9, y: 0, width: 2, height: 2 }, PrimitiveKind(1), PrimitiveKind(0)) == 2
	tree.clear()
	assert tree.nodes.len == 0 && tree.insert_path.len == 0 && tree.search_stack.len == 0
	assert tree.insert(rect, PrimitiveKind(0), PrimitiveKind(0)) == 1
	mut children := new_node_children()
	children.push(4)
	children.push(7)
	borrowed := children.as_slice()
	assert borrowed.len == 2 && (*borrowed)[0] == 4 && (*borrowed)[1] == 7
}

fn test_rtree_matches_linear_oracle_and_keeps_max_child_last() {
	mut tree := new_bounds_tree[f64]()
	mut bounds := []NodeBounds[f64]{}
	mut keys := []Key{}
	mut state := u32(0x12345678)
	for _ in 0 .. 1400 {
		state = state * u32(1664525) + u32(1013904223)
		x := f64(int(state % 601) - 300)
		state = state * u32(1664525) + u32(1013904223)
		y := f64(int(state % 601) - 300)
		state = state * u32(1664525) + u32(1013904223)
		width := f64(int(state % 110) - 10)
		state = state * u32(1664525) + u32(1013904223)
		height := f64(int(state % 110) - 10)
		kind := PrimitiveKind(state % 7)
		shared := PrimitiveKind((state >> 8) % 7)
		rect := Bounds[f64]{ x: x, y: y, width: width, height: height }
		corners := node_bounds_from_bounds(&rect)
		mut expected := u32(1)
		mut found := ?Key(none)
		for i, old in bounds {
			if corners.intersects(&old) {
				if previous := found {
					found = max_key(previous, keys[i])
				} else {
					found = keys[i]
				}
			}
		}
		if previous := found {
			expected = previous.ordering + if previous.kind > shared { u32(1) } else { u32(0) }
		}
		assert tree.insert(rect, kind, shared) == expected
		bounds << corners
		keys << Key{ ordering: expected, kind: kind }
		for node in tree.nodes {
			if !node.is_leaf {
				assert node.children.len() >= 2 && node.children.len() <= max_children
				last := node.children.indices[node.children.len() - 1]
				assert tree.nodes[last].max_key == node.max_key
				for pos in 0 .. node.children.len() {
					child := node.children.indices[pos]
					assert !node.max_key.less(tree.nodes[child].max_key)
				}
			}
		}
	}
}

fn test_nan_infinity_negative_sizes_and_rounded_far_corners() {
	mut tree := new_bounds_tree[f32]()
	items := [
		Bounds[f32]{ x: f32(math.nan()), y: 0, width: 5, height: 5 },
		Bounds[f32]{ x: 0, y: 0, width: 5, height: 5 },
		Bounds[f32]{ x: 100, y: 100, width: -5, height: 5 },
		Bounds[f32]{ x: f32(math.inf(-1)), y: 0, width: f32(math.inf(1)), height: 5 },
		Bounds[f32]{ x: -0.0, y: 0, width: 0, height: 5 },
		Bounds[f32]{ x: 16777216, y: 1, width: 3, height: 10 },
		Bounds[f32]{ x: 16777218, y: 1, width: 5, height: 10 },
		Bounds[f32]{ x: 1, y: 1, width: 2, height: 2 },
		Bounds[f32]{ x: -10000, y: -100, width: 100000000, height: 200 },
	]
	mut seen := []NodeBounds[f32]{}
	mut keys := []Key{}
	for i, item in items {
		query := node_bounds_from_bounds(&item)
		mut expected := u32(1)
		for j, old in seen {
			if query.intersects(&old) && expected <= keys[j].ordering {
				expected = keys[j].ordering + 1
			}
		}
		assert tree.insert(item, PrimitiveKind(i % 4 + 1), PrimitiveKind(0)) == expected
		seen << query
		keys << Key{ ordering: expected, kind: PrimitiveKind(i % 4 + 1) }
	}
	nan := f32(math.nan())
	assert min_value(nan, f32(7)) == 7
	assert min_value(f32(7), nan) == 7
	assert max_value(nan, f32(7)) == 7
	assert max_value(f32(7), nan) == 7
}
