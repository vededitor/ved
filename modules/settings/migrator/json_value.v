// SPDX-License-Identifier: GPL-3.0-or-later
module migrator

pub fn json_values_equal(left &JsonDocument, right &JsonDocument) bool {
	return json_nodes_equal(left, left.root, right, right.root, 0)
}

fn json_nodes_equal(left &JsonDocument, li int, right &JsonDocument, ri int, depth int) bool {
	if li < 0 || ri < 0 || li >= left.nodes.len || ri >= right.nodes.len || depth > left.nodes.len + right.nodes.len {
		return false
	}
	a := &left.nodes[li]
	b := &right.nodes[ri]
	if a.kind != b.kind { return false }
	match a.kind {
		.null_value { return true }
		.boolean { return a.boolean == b.boolean }
		.number {
			if a.number_kind != b.number_kind { return false }
			return match a.number_kind {
				.positive { a.positive == b.positive }
				.negative { a.negative == b.negative }
				.floating { a.floating == b.floating }
			}
		}
		.string_value { return a.text == b.text }
		.array {
			if a.children.len != b.children.len { return false }
			for i in 0 .. a.children.len {
				if !json_nodes_equal(left, a.children[i], right, b.children[i], depth + 1) {
					return false
				}
			}
			return true
		}
		.object {
			if a.keys.len != a.children.len || b.keys.len != b.children.len || a.keys.len != b.keys.len {
				return false
			}
			for i in 0 .. a.keys.len {
				j := b.keys.index(a.keys[i])
				if j < 0 || !json_nodes_equal(left, a.children[i], right, b.children[j], depth + 1) {
					return false
				}
			}
			return true
		}
	}
}
