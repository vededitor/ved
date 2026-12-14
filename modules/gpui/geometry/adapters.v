// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc.
module geometry

// External GPUI display access returns copied geometry, never a borrowed native
// pointer. The caller owns the App implementation for the synchronous call.
pub struct DisplaySnapshot {
pub:
	bounds         Bounds[Pixels]
	visible_bounds Bounds[Pixels]
}

pub interface DisplaySource {
	find_display(id u64) ?DisplaySnapshot
	primary_display() ?DisplaySnapshot
}

pub struct MissingDisplays {}

pub fn (source &MissingDisplays) find_display(id u64) ?DisplaySnapshot {
	panic('missing GPUI App.find_display adapter')
}

pub fn (source &MissingDisplays) primary_display() ?DisplaySnapshot {
	panic('missing GPUI App.primary_display adapter')
}

fn select_display(id ?u64, source &DisplaySource) ?DisplaySnapshot {
	if selected := id {
		if display := source.find_display(selected) { return display }
	}
	return source.primary_display()
}

// BEGIN GENERATED GEOMETRY DOCS 740
// Generate a centered bounds for the given display or primary display if none is provided
// END GENERATED GEOMETRY DOCS
pub fn bounds_centered(display_id ?u64, dimensions Size[Pixels], source &DisplaySource) Bounds[Pixels] {
	if display := select_display(display_id, source) {
		visible := display.visible_bounds
		return bounds_centered_at(visible.center(), dimensions.min(&visible.size))
	}
	return bounds(point(px(0), px(0)), dimensions)
}

// BEGIN GENERATED GEOMETRY DOCS 757
// Generate maximized bounds for the given display or primary display if none is provided
// END GENERATED GEOMETRY DOCS
pub fn bounds_maximized(display_id ?u64, source &DisplaySource) Bounds[Pixels] {
	if display := select_display(display_id, source) { return display.bounds }
	return bounds(point(px(0), px(0)), size(px(1024), px(768)))
}

pub interface RemSizeSource {
	rem_size() Pixels
}

pub struct MissingWindow {}

pub fn (window &MissingWindow) rem_size() Pixels {
	panic('missing GPUI Window.rem_size adapter')
}

// BEGIN GENERATED GEOMETRY DOCS 3358
// Convert from pixels to Rem
// END GENERATED GEOMETRY DOCS
pub fn rems_from_pixels(length Pixels, window &RemSizeSource) Rems {
	return rems(length.ratio(window.rem_size()))
}

// Native layout constructors are external functions in Rust. The V boundary
// preserves which constructor is called, including the signed i16 line and u16
// span. An implementation decides native line-index normalization.
pub struct TaffyGridPlacement {
pub:
	kind GridPlacementKind
	line i16
	span u16
}

pub interface GridPlacementFactory {
	from_line_index(index i16) !TaffyGridPlacement
	from_span(span u16) !TaffyGridPlacement
}

pub struct MissingGridPlacementFactory {}

pub fn (factory &MissingGridPlacementFactory) from_line_index(index i16) !TaffyGridPlacement {
	return error('missing taffy::GridPlacement::from_line_index adapter')
}

pub fn (factory &MissingGridPlacementFactory) from_span(span u16) !TaffyGridPlacement {
	return error('missing taffy::GridPlacement::from_span adapter')
}

pub fn grid_line(index i16) GridPlacement { return GridPlacement{ kind: .line, line: index } }

pub fn grid_span(span u16) GridPlacement { return GridPlacement{ kind: .span, span: span } }

pub fn grid_auto() GridPlacement { return GridPlacement{} }

// BEGIN GENERATED GEOMETRY DOCS 3902
// A location in a grid layout.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3905
// The rows this item uses within the grid.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3907
// The columns this item uses within the grid.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3911
// The placement of an item within a grid layout's column or row.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3914
// The grid line index to place this item.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3916
// The number of grid lines to span.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3918
// Automatically determine the placement, equivalent to Span(1)
// END GENERATED GEOMETRY DOCS
pub fn (placement GridPlacement) to_taffy(factory &GridPlacementFactory) !TaffyGridPlacement {
	return match placement.kind {
		.line { factory.from_line_index(placement.line)! }
		.span { factory.from_span(placement.span)! }
		.auto { TaffyGridPlacement{ kind: .auto } }
	}
}
