// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

import math

// Rust derives compare logical tree content, independent of the V arena's storage order.
pub fn snapshot_equal(a &Snapshot, b &Snapshot) bool {
	if !style_equal(a.root, b.root) || a.roots != b.roots || a.next_element_id != b.next_element_id || a.render_options != b.render_options || a.nodes.len != b.nodes.len || a.paths_by_element_id.len != b.paths_by_element_id.len {
		return false
	}
	for i in 0 .. a.nodes.len {
		j := find_node(b, a.nodes[i].id) or { return false }
		if !node_equal(&a.nodes[i], &b.nodes[j]) { return false }
	}
	for id in a.paths_by_element_id.keys() {
		if id !in b.paths_by_element_id { return false }
		ap := a.paths_by_element_id[id].clone()
		bp := b.paths_by_element_id[id].clone()
		if ap.indices != bp.indices { return false }
	}
	return true
}

pub fn node_equal(a &Node, b &Node) bool {
	return a.id == b.id && style_equal(a.style, b.style) && a.is_entity == b.is_entity && a.features == b.features && a.children == b.children
}

pub fn bounds_equal(a &TreeBounds, b &TreeBounds) bool {
	return a.topologies == b.topologies && a.element_count == b.element_count && a.entity_density == b.entity_density && a.handler_density == b.handler_density
}

pub fn config_clone(value Config) Config { return value }

pub fn config_equal(a Config, b Config) bool { return a == b }

pub fn work_counters_default() WorkCounters { return WorkCounters{} }

pub fn work_counters_clone(_ WorkCounters) WorkCounters { return WorkCounters{} }

pub fn work_counters_equal(_ WorkCounters, _ WorkCounters) bool { return true }

pub fn mutation_clone(value Mutation) Mutation { return value }

pub fn mutation_equal(a Mutation, b Mutation) bool {
	if a.kind != b.kind { return false }
	return match a.kind {
		.root_color, .root_opacity, .root_border, .root_bounds, .root_clipping, .root_visibility,
		.root_text_style, .root_scope {
			true
		}
		.reordered {
			a.element_id == b.element_id && a.parent_id == b.parent_id && a.old_index == b.old_index && a.new_index == b.new_index
		}
		.inserted {
			a.element_id == b.element_id && a.parent_id == b.parent_id && a.index == b.index
		}
		.removed {
			a.element_id == b.element_id && a.parent_id == b.parent_id && a.index == b.index && a.removed_element_count == b.removed_element_count
		}
		else { a.element_id == b.element_id }
	}
}

pub fn features_clone(value Features) Features { return value }

pub fn features_equal(a Features, b Features) bool { return a == b }

pub fn style_clone(value ElementStyle) ElementStyle { return value }

pub fn style_equal(a ElementStyle, b ElementStyle) bool {
	return color_equal(a.background, b.background) && color_equal(a.border_color, b.border_color) && a.opacity == b.opacity && a.border_width == b.border_width && a.corner_radius == b.corner_radius && a.width == b.width && a.height == b.height && a.padding == b.padding && a.gap == b.gap && a.clipped == b.clipped && a.visible == b.visible && a.vertical == b.vertical && a.wrap == b.wrap && a.label == b.label && rich_equal(a.rich, b.rich)
}

pub fn rich_clone(value RichLayout) RichLayout { return value }

pub fn rich_equal(a RichLayout, b RichLayout) bool {
	return a.display_none == b.display_none && a.grid == b.grid && a.grid_span == b.grid_span && a.absolute_inset == b.absolute_inset && a.auto_width == b.auto_width && a.auto_height == b.auto_height && a.min_width == b.min_width && a.max_width == b.max_width && a.min_height == b.min_height && a.max_height == b.max_height && a.rem_sized == b.rem_sized && a.rem_size_override == b.rem_size_override && a.margin == b.margin && a.flex_basis == b.flex_basis && a.flex_grow == b.flex_grow && a.flex_shrink == b.flex_shrink && a.scrollbar_width == b.scrollbar_width && a.align_items == b.align_items && a.align_self == b.align_self && a.align_content == b.align_content && a.justify_content == b.justify_content && a.aspect_ratio == b.aspect_ratio && a.unkeyed == b.unkeyed && a.text_override == b.text_override && text_equal(a.text, b.text) && popup_option_equal(a.popup, b.popup) && a.list_version == b.list_version && measured_equal(a.measured, b.measured)
}

pub fn popup_clone(value Popup) Popup { return value }

pub fn popup_equal(a Popup, b Popup) bool {
	return a.priority == b.priority && a.offset_x == b.offset_x && a.offset_y == b.offset_y && a.width == b.width && a.height == b.height && a.label == b.label && color_equal(a.color, b.color)
}

pub fn text_clone(value TextStyle) TextStyle { return value }

pub fn text_equal(a TextStyle, b TextStyle) bool {
	return color_equal(a.color, b.color) && color_equal(a.highlight_color, b.highlight_color) && color_equal(a.highlight_bg, b.highlight_bg) && a.size_in_rems == b.size_in_rems && a.font_size == b.font_size && a.line_height_relative == b.line_height_relative && a.line_height == b.line_height && a.white_space == b.white_space && a.text_overflow == b.text_overflow && a.line_clamp == b.line_clamp && a.text_align == b.text_align && a.kind == b.kind
}

pub fn measured_clone(value MeasuredContent) MeasuredContent { return value }

pub fn measured_equal(a MeasuredContent, b MeasuredContent) bool {
	if a.kind != b.kind { return false }
	return match a.kind {
		.none { true }
		.keyed_leaf, .unkeyed_leaf {
			a.width == b.width && a.height == b.height && color_equal(a.color, b.color)
		}
		.uniform_list {
			a.item_count == b.item_count && a.item_width == b.item_width && a.item_height == b.item_height && a.scroll_offset == b.scroll_offset && color_equal(a.color, b.color)
		}
		.list {
			a.item_count == b.item_count && a.item_width == b.item_width && a.item_height == b.item_height && a.scroll_index == b.scroll_index && color_equal(a.color, b.color)
		}
	}
}

pub fn render_options_clone(value RenderOptions) RenderOptions { return value }

pub fn render_options_equal(a RenderOptions, b RenderOptions) bool { return a == b }

pub fn mutation_kind_clone(value MutationKind) MutationKind { return value }

pub fn mutation_kind_equal(a MutationKind, b MutationKind) bool { return a == b }

pub fn locality_clone(value ChangeLocality) ChangeLocality { return value }

pub fn locality_equal(a ChangeLocality, b ChangeLocality) bool { return a == b }

pub fn recolored_clone(value RecoloredChildren) RecoloredChildren { return value }

pub fn recolored_equal(a RecoloredChildren, b RecoloredChildren) bool { return a == b }

pub fn text_kind_clone(value TextKind) TextKind { return value }

pub fn text_kind_equal(a TextKind, b TextKind) bool { return a == b }

fn child_mutation_clone(value ChildMutation) ChildMutation { return value }

pub fn topology_clone(value Topology) Topology { return value }

pub fn topology_equal(a Topology, b Topology) bool { return a == b }

pub fn color_equal(a Color, b Color) bool {
	return math.f32_bits(a.h) == math.f32_bits(b.h) && math.f32_bits(a.s) == math.f32_bits(b.s) && math.f32_bits(a.l) == math.f32_bits(b.l) && math.f32_bits(a.a) == math.f32_bits(b.a)
}

fn popup_option_equal(a ?Popup, b ?Popup) bool {
	if x := a {
		if y := b { return popup_equal(x, y) }
		return false
	}
	return b == none
}
