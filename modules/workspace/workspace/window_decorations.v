// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

import strconv

pub fn parse_pixel_size_env_var(value string) ?Size {
	parts := value.split(',')
	if parts.len < 2 { return none }
	width := strconv.parse_uint(parts[0], 10, 64) or { return none }
	height := strconv.parse_uint(parts[1], 10, 64) or { return none }
	return Size{ width: f32(width), height: f32(height) }
}

pub fn window_bounds_env_override(cx &WorkspaceContext) ?Bounds {
	position := parse_pixel_position_env_var(cx.window_position_env) or { return none }
	size := parse_pixel_size_env_var(cx.window_size_env) or { return none }
	return Bounds{ x: position.x, y: position.y, width: size.width, height: size.height }
}

// Add client-side rounded corners, shadows and resize handlers when required.
pub fn client_side_decorations(content Element, mut window Window, mut cx WorkspaceContext) Element {
	return client_side_decorations_with_rounded_corners(content, Corners{}, mut window, mut cx)
}

pub fn client_side_decorations_with_rounded_corners(content Element, corners Corners, mut window Window, mut cx WorkspaceContext) Element {
	tiling := if window.client_decorations { window.tiling } else { Tiling{} }
	radii := CornerRadii{ top_left: if corners.top_left && !tiling.top && !tiling.left {
		f32(10)
	} else {
		f32(0)
	}, top_right: if corners.top_right && !tiling.top && !tiling.right { f32(10) } else { f32(0) }, bottom_left: if corners.bottom_left && !tiling.bottom && !tiling.left {
		f32(10)
	} else {
		f32(0)
	}, bottom_right: if corners.bottom_right && !tiling.bottom && !tiling.right {
		f32(10)
	} else {
		f32(0)
	} }
	window.client_inset = if window.client_decorations { f32(10) } else { f32(0) }
	window.client_corner_radii = if window.client_decorations { radii } else { CornerRadii{} }
	mut backdrop := &Element{ kind: 'window_backdrop', id: 'window-backdrop', properties: {
		'background': 'transparent'
		'size':       'full'
	} }
	mut inner := Element{ kind: 'window_content', properties: {
		'cursor':        'arrow'
		'size':          'full'
		'on_mouse_move': 'stop_propagation'
	}, children: [content.clone()] }
	if window.client_decorations {
		decorated := with_corner_radii(backdrop, radii)
		backdrop.properties = decorated.properties.clone()
		inner = with_corner_radii(inner, radii)
		inner.properties['border_color'] = 'theme.border'
		for side, tiled in {
			'top':    tiling.top
			'right':  tiling.right
			'bottom': tiling.bottom
			'left':   tiling.left
		} {
			if !tiled {
				backdrop.properties['padding_${side}'] = '10'
				inner.properties['border_${side}'] = '1'
			}
		}
		if !tiling.top && !tiling.right && !tiling.bottom && !tiling.left {
			inner.properties['shadow'] = '0 0 5 rgba(0,0,0,0.4)'
		}
		if window.resizable {
			backdrop.properties['on_mouse_move'] = 'resize_hover'
			backdrop.properties['on_left_mouse_down'] = 'start_window_resize'
		}
	}
	backdrop.children << inner.clone()
	if window.client_decorations && window.resizable {
		backdrop.children << Element{ kind: 'canvas', id: 'resize-hitbox', properties: {
			'size':     'full'
			'position': 'absolute'
			'hitbox':   'normal'
			'on_paint': 'resize_cursor'
		} }
		// The host calls paint_resize_cursor at the canvas paint phase.
	}
	return backdrop.clone()
}

pub fn with_corner_radii(content &Element, radii CornerRadii) Element {
	mut result := content.clone()
	result.properties['radius_top_left'] = radii.top_left.str()
	result.properties['radius_top_right'] = radii.top_right.str()
	result.properties['radius_bottom_left'] = radii.bottom_left.str()
	result.properties['radius_bottom_right'] = radii.bottom_right.str()
	return result
}

pub fn resize_edge(position Point, shadow f32, size Size, tiling Tiling) ?ResizeEdge {
	corner := shadow * 1.5
	if (Bounds{ x: corner, y: corner, width: size.width - 2 * corner, height: size.height - 2 * corner }).contains(position) {
		return none
	}
	if !tiling.top && (Bounds{ width: corner, height: corner }).contains(position) {
		return .top_left
	}
	if !tiling.top && (Bounds{ x: size.width - corner, width: corner, height: corner }).contains(position) {
		return .top_right
	}
	if !tiling.bottom && (Bounds{ y: size.height - corner, width: corner, height: corner }).contains(position) {
		return .bottom_left
	}
	if !tiling.bottom && (Bounds{ x: size.width - corner, y: size.height - corner, width: corner, height: corner }).contains(position) {
		return .bottom_right
	}
	if !tiling.top && position.y < shadow { return .top }
	if !tiling.bottom && position.y > size.height - shadow { return .bottom }
	if !tiling.left && position.x < shadow { return .left }
	if !tiling.right && position.x > size.width - shadow { return .right }
	return none
}

pub fn handle_decoration_mouse_move(position Point, mut window Window, mut cx WorkspaceContext) {
	if !window.client_decorations || !window.resizable { return }
	edge := resize_edge(position, 10, Size{ width: window.bounds.width, height: window.bounds.height }, window.tiling)
	if edge != cx.resize_edge { cx.notify() }
}

pub fn handle_decoration_mouse_down(position Point, mut window Window, mut cx WorkspaceContext) {
	if !window.client_decorations || !window.resizable { return }
	edge := resize_edge(position, 10, Size{ width: window.bounds.width, height: window.bounds.height }, window.tiling) or { return }
	window.resize_edge = edge
	cx.emit('window.start_resize', window.id, {
		'edge': edge.str()
	})
}

pub fn paint_resize_cursor(mut window Window, mut cx WorkspaceContext) {
	edge := resize_edge(window.mouse_position, 10, Size{ width: window.bounds.width, height: window.bounds.height }, window.tiling) or { return }
	cx.resize_edge = edge
	window.cursor_style = match edge {
		.top, .bottom { 'resize_up_down' }
		.left, .right { 'resize_left_right' }
		.top_left, .bottom_right { 'resize_up_left_down_right' }
		.top_right, .bottom_left { 'resize_up_right_down_left' }
	}
}
