// SPDX-License-Identifier: GPL-3.0-or-later
module uiindentguides

import sync.arc

/// Represents the colors used for different states of indent guides.
pub struct IndentGuideColors implements Copy {
pub:
	/// The color of the indent guide when it's neither active nor hovered.
	default Hsla
	/// The color of the indent guide when it's hovered.
	hover Hsla
	/// The color of the indent guide when it's active.
	active Hsla
}

/// Returns the indent guide colors that should be used for panels.
pub fn panel(theme &ThemeColors) IndentGuideColors {
	return IndentGuideColors{theme.panel_indent_guide, theme.panel_indent_guide_hover, theme.panel_indent_guide_active}
}

/// Horizontal offset that lines an indent guide up with the icon column of a
/// standard [`ListItem`](crate::ListItem)-based row.
pub const list_item_indent_guide_left_offset = f32(15)

pub struct IndentGuides implements Owned {
	colors      IndentGuideColors
	indent_size f32
mut:
	left_offset      f32
	compute_callback ComputeProvider = MissingProviders{}
	render_callback  RenderProvider  = MissingProviders{}
	click            arc.Arc[ClickCallback] = arc.new(ClickCallback(MissingProviders{}))
	has_compute      bool
	has_render       bool
	has_click        bool
}

pub fn indent_guides(indent_size f32, colors IndentGuideColors) IndentGuides {
	return IndentGuides{ colors: colors, indent_size: indent_size }
}

/// Sets a horizontal offset applied to every guide, used to line the guides
/// up with the icon column of the list's rows. Ignored when a custom render
/// function is set via [`Self::with_render_fn`], which is responsible for its
/// own positioning.
pub fn (guides IndentGuides) with_left_offset(left_offset f32) IndentGuides {
	mut owned := guides
	owned.left_offset = left_offset
	return owned
}

/// Sets the callback that will be called when the user clicks on an indent guide.
pub fn (guides IndentGuides) on_click(callback ClickCallback) IndentGuides {
	mut owned := guides
	owned.click = arc.new(callback)
	owned.has_click = true
	return owned
}

/// Sets the function that computes indents for uniform list decoration.
pub fn (guides IndentGuides) with_compute_indents_fn[T](entity Entity[T], callback ComputeEntityCallback[T]) IndentGuides {
	mut owned := guides
	owned.compute_callback = EntityComputer[T]{entity, callback}
	owned.has_compute = true
	return owned
}

/// Sets a custom callback that will be called when the indent guides need to be rendered.
pub fn (guides IndentGuides) with_render_fn[T](entity Entity[T], callback RenderEntityCallback[T]) IndentGuides {
	mut owned := guides
	owned.render_callback = EntityRenderer[T]{entity, callback}
	owned.has_render = true
	return owned
}

pub fn (guides &IndentGuides) render_from_layout(layouts []IndentGuideLayout, bounds Bounds, item_height f32, window &Window) IndentGuidesElement {
	mut rendered := []RenderedIndentGuide{}
	if guides.has_render {
		rendered = guides.render_callback.render(RenderIndentGuideParams{layouts, guides.indent_size, item_height}, window)
	} else {
		for layout in layouts {
			rendered << RenderedIndentGuide{
				bounds:    Bounds{Point{f32(layout.offset.x) * guides.indent_size + guides.left_offset, f32(layout.offset.y) * item_height}, Size{1, f32(layout.length) * item_height}}
				layout:    layout
				is_active: false
			}
		}
	}
	for mut guide in rendered {
		guide.bounds = Bounds{Point{guide.bounds.origin.x + bounds.origin.x, guide.bounds.origin.y + bounds.origin.y}, guide.bounds.size}
		if hitbox := guide.hitbox {
			guide.hitbox = Bounds{Point{hitbox.origin.x + bounds.origin.x, hitbox.origin.y + bounds.origin.y}, hitbox.size}
		}
	}
	click := guides.click.clone()
	return IndentGuidesElement{
		colors:      guides.colors
		storage:     arc.new(GuideStorage{rendered})
		click:       click
		interactive: guides.has_click
	}
}

/// Parameters for rendering indent guides.
pub struct RenderIndentGuideParams {
pub:
	/// The calculated layouts for the indent guides to be rendered.
	indent_guides []IndentGuideLayout
	/// The size of each indentation level in pixels.
	indent_size f32
	/// The height of each item in pixels.
	item_height f32
}

/// Represents a rendered indent guide with its visual properties and interaction areas.
pub struct RenderedIndentGuide implements Copy {
pub:
	/// The layout information for the indent guide.
	layout IndentGuideLayout
	/// Indicates whether the indent guide is currently active.
	is_active bool
pub mut:
	/// The bounds of the rendered indent guide in pixels.
	bounds Bounds
	/// Can be used to customize the hitbox of the indent guide,
	/// if this is set to `None`, the bounds of the indent guide will be used.
	hitbox ?Bounds
}

/// Represents the layout information for an indent guide.
pub struct IndentGuideLayout implements Copy {
pub:
	/// The starting position of the indent guide, where x is the indentation level
	/// and y is the starting row.
	offset IndexPoint
pub mut:
	/// The length of the indent guide in rows.
	length u64
	/// Indicates whether the indent guide continues beyond the visible bounds.
	continues_offscreen bool
}

/// Implements the necessary functionality for rendering indent guides inside a uniform list.
pub fn (guides &IndentGuides) compute_uniform(visible_range IndexRange, bounds Bounds, _scroll_offset Point, item_height f32, item_count u64, window &Window) IndentGuidesElement {
	mut requested := visible_range
	includes_trailing_indent := requested.end < item_count
	// Check if we have entries after the visible range,
	// if so extend the visible range so we can fetch a trailing indent,
	// which is needed to compute indent guides correctly.
	if includes_trailing_indent { requested = IndexRange{requested.start, requested.end + 1} }
	if !guides.has_compute { panic('compute_indents_fn is required for UniformListDecoration') }
	entries := guides.compute_callback.compute(requested, window)
	layouts := compute_indent_guides(&entries, requested.start, includes_trailing_indent)
	return guides.render_from_layout(layouts, bounds, item_height, window)
}

/// Implements the necessary functionality for rendering indent guides inside a sticky items.
pub fn (guides &IndentGuides) compute_sticky(indents &[]u64, bounds Bounds, _scroll_offset Point, item_height f32, window &Window) IndentGuidesElement {
	return guides.render_from_layout(compute_indent_guides(indents, 0, false), bounds, item_height, window)
}

pub fn compute_indent_guides(indents &[]u64, offset u64, includes_trailing_indent bool) []IndentGuideLayout {
	mut guides := []IndentGuideLayout{}
	mut stack := []IndentGuideLayout{}
	mut min_depth := ~u64(0)
	for row in 0 .. indents.len {
		depth := u64(indents[row])
		if includes_trailing_indent && row == indents.len - 1 { continue }
		current_row := u64(row) + offset
		current_depth := u64(stack.len)
		if depth < min_depth { min_depth = depth }
		if depth < current_depth {
			for _ in 0 .. int(current_depth - depth) {
				if stack.len > 0 { guides << stack.pop() }
			}
		} else if depth > current_depth {
			for new_depth in current_depth .. depth {
				stack << IndentGuideLayout{ offset: IndexPoint{new_depth, current_row}, length: current_row }
			}
		}
		for mut guide in stack { guide.length = current_row - guide.offset.y + 1 }
	}
	guides << stack
	for mut guide in guides {
		if includes_trailing_indent && guide.offset.y + guide.length == offset + u64(if indents.len > 0 {
			indents.len - 1
		} else {
			0
		}) {
			guide.continues_offscreen = indents.len > 0 && guide.offset.x < indents[indents.len - 1]
		}
	}
	return guides
}
