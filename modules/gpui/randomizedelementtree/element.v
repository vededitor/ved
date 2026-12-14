// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

pub fn rem_scope_id(_ &RemSizeScope) ?ElementId { return none }

pub fn rem_scope_source_location(_ &RemSizeScope) ?string { return none }

pub fn rem_scope_request_layout(scope &RemSizeScope, host &Host) u64 {
	return host_child_phase(host, &scope.child, HostRequest{ op: .request_layout, rem_size: scope.rem_size }).layout_id
}

pub fn rem_scope_prepaint(scope &RemSizeScope, host &Host) {
	host_child_phase(host, &scope.child, HostRequest{ op: .prepaint, rem_size: scope.rem_size })
}

pub fn rem_scope_paint(scope &RemSizeScope, host &Host) {
	host_child_phase(host, &scope.child, HostRequest{ op: .paint, rem_size: scope.rem_size })
}

pub fn measured_leaf_id(_ MeasuredLeaf) ?ElementId { return none }

pub fn measured_leaf_source_location(_ MeasuredLeaf) ?string { return none }

pub fn measured_leaf_request_layout(leaf MeasuredLeaf, host &Host) u64 {
	return host_call(host, HostRequest{ op: .request_layout, keyed: leaf.keyed, intrinsic: Size{leaf.width, leaf.height} }).layout_id
}

pub fn measured_leaf_measure(leaf MeasuredLeaf, known KnownSize, available AvailableSize) Size {
	width := known.width or {
		match available.width.kind {
			.definite { fmin(leaf.width, available.width.value) }
			.min_content { leaf.width * 0.5 }
			.max_content { leaf.width }
		}
	}
	height := known.height or {
		match available.height.kind {
			.definite { fmin(leaf.height, available.height.value) }
			.min_content, .max_content { leaf.height }
		}
	}
	return Size{width, height}
}

pub fn measured_leaf_prepaint(_ MeasuredLeaf) {}

pub fn measured_leaf_paint(leaf MeasuredLeaf, bounds Rect, host &Host) {
	host_call(host, HostRequest{ op: .paint_quad, bounds: bounds, color: leaf.color })
}
