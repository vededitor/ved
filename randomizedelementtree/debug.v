// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

// The native numeric leaf must use Rust std::fmt::Debug for the pinned source ABI.
// Variant names, field order, options, tuples and recursive tree shape stay in V.
pub struct DebugFormat implements Owned {
pub:
	owner   Native
	float32 fn (u64, f32) !string = missing_debug_f32
	float64 fn (u64, f64) !string = missing_debug_f64
}

struct DebugParts implements Owned {
	values []string
}

fn missing_debug_f32(_ u64, _ f32) !string { return error('Rust f32 Debug adapter is required') }

fn missing_debug_f64(_ u64, _ f64) !string { return error('Rust f64 Debug adapter is required') }

fn d32(format &DebugFormat, value f32) string {
	return format.float32(format.owner.id, value) or { panic(err) }
}

fn d64(format &DebugFormat, value f64) string {
	return format.float64(format.owner.id, value) or { panic(err) }
}

fn debug_record(name string, parts DebugParts) string {
	return name + ' { ' + parts.values.join(', ') + ' }'
}

fn debug_list(parts DebugParts) string { return '[' + parts.values.join(', ') + ']' }

fn debug_f32_option(value ?f32, format &DebugFormat) string {
	if x := value { return 'Some(' + d32(format, x) + ')' }
	return 'None'
}

fn debug_int_option(value ?int) string {
	if x := value { return 'Some(${x})' }
	return 'None'
}

fn debug_u64_option(value ?u64) string {
	if x := value { return 'Some(${x})' }
	return 'None'
}

fn debug_pair_option(value ?Pair16) string {
	if x := value { return 'Some((${x.first}, ${x.second}))' }
	return 'None'
}

fn debug_point_option(value ?Point, format &DebugFormat) string {
	if x := value { return 'Some((' + d32(format, x.x) + ', ' + d32(format, x.y) + '))' }
	return 'None'
}

fn alignment_debug(value Alignment) string {
	return match value {
		.flex_start { 'FlexStart' }
		.center { 'Center' }
		.flex_end { 'FlexEnd' }
		.stretch { 'Stretch' }
		.space_between { 'SpaceBetween' }
	}
}

fn debug_align_option(value ?Alignment) string {
	if x := value { return 'Some(' + alignment_debug(x) + ')' }
	return 'None'
}

fn overflow_debug(value ?TextOverflow) string {
	if x := value {
		name := match x {
			.truncate { 'Truncate' }
			.truncate_start { 'TruncateStart' }
			.truncate_middle { 'TruncateMiddle' }
		}
		return 'Some(' + name + '("..."))'
	}
	return 'None'
}

fn white_space_debug(value WhiteSpace) string {
	return if value == .normal { 'Normal' } else { 'Nowrap' }
}

fn text_align_debug(value TextAlign) string {
	return match value {
		.left { 'Left' }
		.center { 'Center' }
		.right { 'Right' }
	}
}

pub fn topology_debug(value Topology) string {
	return match value {
		.wide { 'Wide' }
		.deep { 'Deep' }
		.mixed { 'Mixed' }
		.narrow { 'Narrow' }
	}
}

pub fn text_kind_debug(value TextKind) string {
	return match value {
		.plain { 'Plain' }
		.styled_runs { 'StyledRuns' }
		.interactive { 'Interactive' }
	}
}

pub fn locality_debug(value ChangeLocality) string {
	return if value == .localized { 'Localized' } else { 'Spread' }
}

pub fn work_counters_debug(_ WorkCounters) string { return 'RandomizedElementTreeWorkCounters' }

pub fn color_debug(value Color, format &DebugFormat) string {
	return debug_record('Hsla', DebugParts{
		values: ['h: ' + d32(format, value.h), 's: ' + d32(format, value.s),
			'l: ' + d32(format, value.l), 'a: ' + d32(format, value.a)]
	})
}

pub fn config_debug(value Config, format &DebugFormat) string {
	return debug_record('RandomizedElementTreeConfig', DebugParts{
		values: [
			'seed: ' + '${value.seed}',
			'element_count: ' + '${value.element_count}',
			'topology: ' + topology_debug(value.topology),
			'entity_density: ' + d64(format, value.entity_density),
			'handler_density: ' + d64(format, value.handler_density),
			'animation_density: ' + d64(format, value.animation_density),
			'cached_views: ' + '${value.cached_views}',
			'hover_styles: ' + '${value.hover_styles}',
			'paths: ' + '${value.paths}',
		]
	})
}

pub fn bounds_debug(value &TreeBounds, format &DebugFormat) string {
	mut names := []string{}
	for topology in value.topologies { names << topology_debug(topology) }
	return debug_record('RandomizedElementTreeBounds', DebugParts{
		values: [
			'topologies: ' + debug_list(DebugParts{ values: names }),
			'element_count: ${value.element_count.start}..=${value.element_count.end}',
			'entity_density: ' + d64(format, value.entity_density.start) + '..=' + d64(format, value.entity_density.end),
			'handler_density: ' + d64(format, value.handler_density.start) + '..=' + d64(format, value.handler_density.end),
		]
	})
}

pub fn render_options_debug(value RenderOptions) string {
	return debug_record('RenderOptions', DebugParts{
		values: [
			'cached_views: ' + '${value.cached_views}',
			'hover_styles: ' + '${value.hover_styles}',
			'paths: ' + '${value.paths}',
			'id_generation: ' + '${value.id_generation}',
			'root_scope: ' + '${value.root_scope}',
		]
	})
}

pub fn features_debug(value Features) string {
	return debug_record('RandomizedElementFeatures', DebugParts{
		values: [
			'action_handler: ' + '${value.action_handler}',
			'click_handler: ' + '${value.click_handler}',
			'key_context: ' + '${value.key_context}',
			'animated: ' + '${value.animated}',
		]
	})
}

pub fn recolored_debug(value RecoloredChildren) string {
	return debug_record('RecoloredChildren', DebugParts{
		values: [
			'recolored: ' + '${value.recolored}',
			'notified: ' + '${value.notified}',
		]
	})
}

pub fn popup_debug(value Popup, format &DebugFormat) string {
	return debug_record('RandomizedPopup', DebugParts{
		values: [
			'priority: ' + '${value.priority}',
			'offset_x: ' + d32(format, value.offset_x),
			'offset_y: ' + d32(format, value.offset_y),
			'width: ' + d32(format, value.width),
			'height: ' + d32(format, value.height),
			'label: ' + '${value.label}',
			'color: ' + color_debug(value.color, format),
		]
	})
}

pub fn text_debug(value TextStyle, format &DebugFormat) string {
	return debug_record('RandomizedTextStyle', DebugParts{
		values: [
			'color: ' + color_debug(value.color, format),
			'highlight_color: ' + color_debug(value.highlight_color, format),
			'highlight_bg: ' + color_debug(value.highlight_bg, format),
			'size_in_rems: ' + '${value.size_in_rems}',
			'font_size: ' + d32(format, value.font_size),
			'line_height_relative: ' + '${value.line_height_relative}',
			'line_height: ' + d32(format, value.line_height),
			'white_space: ' + white_space_debug(value.white_space),
			'text_overflow: ' + overflow_debug(value.text_overflow),
			'line_clamp: ' + debug_int_option(value.line_clamp),
			'text_align: ' + text_align_debug(value.text_align),
			'kind: ' + text_kind_debug(value.kind),
		]
	})
}

pub fn rich_debug(value RichLayout, format &DebugFormat) string {
	return debug_record('RandomizedRichLayout', DebugParts{
		values: [
			'display_none: ' + '${value.display_none}',
			'grid: ' + debug_pair_option(value.grid),
			'grid_span: ' + debug_pair_option(value.grid_span),
			'absolute_inset: ' + debug_point_option(value.absolute_inset, format),
			'auto_width: ' + '${value.auto_width}',
			'auto_height: ' + '${value.auto_height}',
			'min_width: ' + debug_f32_option(value.min_width, format),
			'max_width: ' + debug_f32_option(value.max_width, format),
			'min_height: ' + debug_f32_option(value.min_height, format),
			'max_height: ' + debug_f32_option(value.max_height, format),
			'rem_sized: ' + '${value.rem_sized}',
			'rem_size_override: ' + debug_f32_option(value.rem_size_override, format),
			'margin: ' + d32(format, value.margin),
			'flex_basis: ' + debug_f32_option(value.flex_basis, format),
			'flex_grow: ' + d32(format, value.flex_grow),
			'flex_shrink: ' + d32(format, value.flex_shrink),
			'scrollbar_width: ' + debug_f32_option(value.scrollbar_width, format),
			'align_items: ' + debug_align_option(value.align_items),
			'align_self: ' + debug_align_option(value.align_self),
			'align_content: ' + debug_align_option(value.align_content),
			'justify_content: ' + debug_align_option(value.justify_content),
			'aspect_ratio: ' + debug_f32_option(value.aspect_ratio, format),
			'unkeyed: ' + '${value.unkeyed}',
			'text_override: ' + '${value.text_override}',
			'text: ' + text_debug(value.text, format),
			'measured: ' + measured_debug(value.measured, format),
			'popup: ' + debug_popup_option(value.popup, format),
			'list_version: ' + '${value.list_version}',
		]
	})
}

fn debug_popup_option(value ?Popup, format &DebugFormat) string {
	if popup := value { return 'Some(' + popup_debug(popup, format) + ')' }
	return 'None'
}

pub fn style_debug(value ElementStyle, format &DebugFormat) string {
	return debug_record('RandomizedElementStyle', DebugParts{
		values: [
			'background: ' + color_debug(value.background, format),
			'border_color: ' + color_debug(value.border_color, format),
			'opacity: ' + d32(format, value.opacity),
			'border_width: ' + d32(format, value.border_width),
			'corner_radius: ' + d32(format, value.corner_radius),
			'width: ' + d32(format, value.width),
			'height: ' + d32(format, value.height),
			'padding: ' + d32(format, value.padding),
			'gap: ' + d32(format, value.gap),
			'clipped: ' + '${value.clipped}',
			'visible: ' + '${value.visible}',
			'vertical: ' + '${value.vertical}',
			'wrap: ' + '${value.wrap}',
			'label: ' + '${value.label}',
			'rich: ' + rich_debug(value.rich, format),
		]
	})
}

pub fn measured_debug(value MeasuredContent, format &DebugFormat) string {
	match value.kind {
		.none { return 'None' }
		.keyed_leaf {
			return debug_record('KeyedLeaf', DebugParts{
				values: [
					'width: ' + d32(format, value.width),
					'height: ' + d32(format, value.height),
					'color: ' + color_debug(value.color, format),
				]
			})
		}
		.unkeyed_leaf {
			return debug_record('UnkeyedLeaf', DebugParts{
				values: [
					'width: ' + d32(format, value.width),
					'height: ' + d32(format, value.height),
					'color: ' + color_debug(value.color, format),
				]
			})
		}
		.uniform_list {
			return debug_record('UniformList', DebugParts{
				values: [
					'item_count: ' + '${value.item_count}',
					'item_width: ' + d32(format, value.item_width),
					'item_height: ' + d32(format, value.item_height),
					'scroll_offset: ' + d32(format, value.scroll_offset),
					'color: ' + color_debug(value.color, format),
				]
			})
		}
		.list {
			return debug_record('List', DebugParts{
				values: [
					'item_count: ' + '${value.item_count}',
					'item_width: ' + d32(format, value.item_width),
					'item_height: ' + d32(format, value.item_height),
					'scroll_index: ' + '${value.scroll_index}',
					'color: ' + color_debug(value.color, format),
				]
			})
		}
	}
}

pub fn mutation_kind_debug(value MutationKind) string {
	return match value {
		.root_color { 'RootColor' }
		.root_opacity { 'RootOpacity' }
		.root_border { 'RootBorder' }
		.root_bounds { 'RootBounds' }
		.root_clipping { 'RootClipping' }
		.root_visibility { 'RootVisibility' }
		.root_text_style { 'RootTextStyle' }
		.root_scope { 'RootScope' }
		.child_color { 'ChildColor' }
		.child_opacity { 'ChildOpacity' }
		.child_border { 'ChildBorder' }
		.child_bounds { 'ChildBounds' }
		.child_clipping { 'ChildClipping' }
		.child_visibility { 'ChildVisibility' }
		.child_text { 'ChildText' }
		.child_display { 'ChildDisplay' }
		.child_layout { 'ChildLayout' }
		.child_text_style { 'ChildTextStyle' }
		.child_measured_content { 'ChildMeasuredContent' }
		.child_popup { 'ChildPopup' }
		.reorder { 'Reorder' }
		.insert { 'Insert' }
		.remove { 'Remove' }
		.remove_leaf { 'RemoveLeaf' }
	}
}

pub fn mutation_debug(value Mutation) string {
	match value.kind {
		.root_color { return 'RootColor' }
		.root_opacity { return 'RootOpacity' }
		.root_border { return 'RootBorder' }
		.root_bounds { return 'RootBounds' }
		.root_clipping { return 'RootClipping' }
		.root_visibility { return 'RootVisibility' }
		.root_text_style { return 'RootTextStyle' }
		.root_scope { return 'RootScope' }
		.child_color { return 'ChildColor { element_id: ${value.element_id} }' }
		.child_opacity { return 'ChildOpacity { element_id: ${value.element_id} }' }
		.child_border { return 'ChildBorder { element_id: ${value.element_id} }' }
		.child_bounds { return 'ChildBounds { element_id: ${value.element_id} }' }
		.child_clipping { return 'ChildClipping { element_id: ${value.element_id} }' }
		.child_visibility { return 'ChildVisibility { element_id: ${value.element_id} }' }
		.child_text { return 'ChildText { element_id: ${value.element_id} }' }
		.child_display { return 'ChildDisplay { element_id: ${value.element_id} }' }
		.child_layout { return 'ChildLayout { element_id: ${value.element_id} }' }
		.child_text_style { return 'ChildTextStyle { element_id: ${value.element_id} }' }
		.child_measured_content {
			return 'ChildMeasuredContent { element_id: ${value.element_id} }'
		}
		.child_popup { return 'ChildPopup { element_id: ${value.element_id} }' }
		.reordered {
			return debug_record('Reordered', DebugParts{
				values: [
					'element_id: ' + '${value.element_id}',
					'parent_id: ' + debug_u64_option(value.parent_id),
					'old_index: ' + '${value.old_index}',
					'new_index: ' + '${value.new_index}',
				]
			})
		}
		.inserted {
			return debug_record('Inserted', DebugParts{
				values: [
					'element_id: ' + '${value.element_id}',
					'parent_id: ' + debug_u64_option(value.parent_id),
					'index: ' + '${value.index}',
				]
			})
		}
		.removed {
			return debug_record('Removed', DebugParts{
				values: [
					'element_id: ' + '${value.element_id}',
					'parent_id: ' + debug_u64_option(value.parent_id),
					'index: ' + '${value.index}',
					'removed_element_count: ' + '${value.removed_element_count}',
				]
			})
		}
	}
}

struct DebugNodes implements Owned {
	values map[u64]string
}

fn debug_nodes(snapshot &Snapshot, format &DebugFormat) DebugNodes {
	ids := snapshot_element_ids(snapshot)
	mut values := map[u64]string{}
	for i := ids.values.len - 1; i >= 0; i-- {
		n := find_node(snapshot, ids.values[i]) or { panic('snapshot child missing') }
		node := node_clone(&snapshot.nodes[n])
		mut children := []string{}
		for id in node.children { children << values[id].clone() }
		values[node.id] = debug_record('RandomizedElementNode', DebugParts{
			values: [
				'id: ${node.id}',
				'style: ' + style_debug(node.style, format),
				'is_entity: ${node.is_entity}',
				'features: ' + features_debug(node.features),
				'children: ' + debug_list(DebugParts{ values: children }),
			]
		})
	}
	return DebugNodes{ values: values }
}

pub fn node_debug(snapshot &Snapshot, node &Node, format &DebugFormat) string {
	values := debug_nodes(snapshot, format)
	if node.id !in values.values { panic('node must belong to snapshot') }
	return values.values[node.id].clone()
}

pub fn snapshot_debug(snapshot &Snapshot, format &DebugFormat) string {
	values := debug_nodes(snapshot, format)
	mut children := []string{}
	for id in snapshot.roots { children << values.values[id].clone() }
	mut ids := snapshot.paths_by_element_id.keys()
	ids.sort()
	mut paths := []string{}
	for id in ids {
		path := snapshot.paths_by_element_id[id].clone()
		paths << '${id}: ${path.indices}'
	}
	return debug_record('RandomizedElementTreeSnapshot', DebugParts{
		values: [
			'root: ' + style_debug(snapshot.root, format),
			'children: ' + debug_list(DebugParts{ values: children }),
			'next_element_id: ${snapshot.next_element_id}',
			'render_options: ' + render_options_debug(snapshot.render_options),
			'paths_by_element_id: {' + paths.join(', ') + '}',
		]
	})
}
