// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

import math

pub fn (self &Workspace) render_dock(position DockPosition, dock Dock, mut window Window, mut cx WorkspaceContext) ?Element {
	if self.zoomed_position == ?DockPosition(position) { return none }
	id := match position {
		.left { 'left-dock' }
		.right { 'right-dock' }
		.bottom { 'bottom-dock' }
	}
	label := match position {
		.left { 'Left dock' }
		.right { 'Right dock' }
		.bottom { 'Bottom dock' }
	}
	mut result := Element{ kind: 'dock_wrapper', id: id, properties: {
		'display':  'flex'
		'overflow': 'hidden'
		'flex':     'none'
	} }
	// Only open docks are landmark regions. Their wrapper takes focus only
	// when assistive technology is active, leaving mouse focus unchanged.
	if dock.open {
		result.properties['role'] = 'complementary'
		result.properties['aria_label'] = label
		if window.a11y_active {
			result.properties['focus_id'] = self.region_focus_handles.dock(position).str()
		}
	}
	result.children << Element{ kind: 'dock', id: dock.id.str() }
	if panel := dock.active_panel() {
		if border := leader_border_for_pane(self.follower_states, panel.pane_id, cx) {
			result.children << border
		}
	}
	// Closed docks remain mounted so toggle_panel_focus can focus their panel.
	// Sizing applies only to a currently visible panel.
	if dock.open {
		if panel := dock.active_panel() {
			if position != .bottom {
				mut grow := ?f64(none)
				if panel.flexible {
					grow = panel.size_state.flex
					if grow == none { grow = self.default_dock_flex(position) }
				}
				if flex := grow {
					result.properties['flex_grow'] = math.max(flex / self.center_full_height_column_count(), 0.001).str()
					result.properties['flex_shrink'] = '1'
					result.properties['flex_basis'] = '0%'
				} else {
					result.properties['width'] = (panel.size_state.size or { panel.default_size }).str()
					result.properties['flex_shrink'] = '1'
				}
				// Fixed-width panels may shrink when the sidebar uses space; the
				// stored width remains intact so they expand again when space returns.
				if minimum := panel.min_size { result.properties['min_width'] = minimum.str() }
			} else {
				result.properties['height'] = (panel.size_state.size or { panel.default_size }).str()
			}
		}
	}
	return result
}

// The wrapper exposes the editor as the Main landmark, and becomes a focus
// target only for a screen reader so it cannot intercept ordinary mouse input.
pub fn (self &Workspace) render_center(mut window Window, mut cx WorkspaceContext) Element {
	mut result := Element{ kind: 'editor_region', id: 'editor-region', properties: {
		'role':       'main'
		'aria_label': 'Editor'
		'size':       'full'
	} }
	if window.a11y_active { result.properties['focus_id'] = self.region_focus_handles.editor.str() }
	mut group := Element{ kind: 'pane_group', properties: {
		'active_pane_id': self.active_pane_id.str()
		'zoomed':         if id := self.zoomed { id.str() } else { '' }
		'maximized':      if id := self.maximized_pane { id.str() } else { '' }
	} }
	for id in self.center.pane_ids { group.children << Element{ kind: 'pane', id: id.str() } }
	result.children << group.clone()
	return result
}

fn render_centered_padding(size f32, side string) ?Element {
	if size <= 0 { return none }
	return Element{ kind: 'centered_padding', id: 'centered_${side}_padding', properties: {
		'height':         '100%'
		'relative_width': size.str()
		'background':     'theme.editor_background'
		'border_color':   'theme.pane_group_border'
		'border_side':    if side == 'left' { 'right' } else { 'left' }
	} }
}

fn padded_center(content &Element, enabled bool, cx &WorkspaceContext) Element {
	mut row := Element{ kind: 'row', properties: {
		'flex': '1'
	} }
	if enabled {
		if padding := render_centered_padding(adjust_padding(cx.centered_left_padding), 'left') {
			row.children << padding
		}
	}
	row.children << content.clone()
	if enabled {
		if padding := render_centered_padding(adjust_padding(cx.centered_right_padding), 'right') {
			row.children << padding
		}
	}
	return row
}

pub fn (mut self Workspace) render(mut window Window, mut cx WorkspaceContext) Element {
	if cx.first_paint {
		cx.first_paint = false
		cx.logs << 'Rendered first frame'
	}
	pad_center := self.centered_layout && self.center.pane_ids.len == 1 && self.follow_active_item() != none
	pad_zoomed := self.centered_layout && self.zoomed != none && self.zoomed_position == none
	mut root := &Element{ kind: 'column', id: 'workspace-root', properties: {
		'position':             'relative'
		'size':                 'full'
		'font':                 'theme.ui_font'
		'text_color':           'theme.text'
		'gap':                  '0'
		'justify':              'start'
		'align':                'start'
		'overflow':             'hidden'
		'on_modifiers_changed': 'notify_notifications'
	} }
	// ARIA toolbar controls form a tab group. Region navigation focuses its
	// first control; arrow keys stay inside; Tab moves through and out of it.
	if titlebar := self.titlebar_item {
		root.children << Element{ kind: 'toolbar', id: 'titlebar-region', children: [Element{ kind: 'view', id: titlebar.str() }], properties: {
			'focus_id':    self.titlebar_focus_handle.str()
			'tab_group':   'true'
			'role':        'toolbar'
			'aria_label':  'Title bar'
			'width':       '100%'
			'on_key_down': 'titlebar_arrow'
		} }
	}
	if tabs := self.window_tabs_item { root.children << Element{ kind: 'view', id: tabs.str() } }
	mut outer := Element{ kind: 'column', properties: {
		'position': 'relative'
		'size':     'full'
		'flex':     '1'
	} }
	mut body := Element{ kind: 'column', id: 'workspace', properties: {
		'background':    'theme.background'
		'position':      'relative'
		'flex':          '1'
		'width':         '100%'
		'overflow':      'hidden'
		'border_top':    '1'
		'border_bottom': '1'
		'border_color':  'theme.border'
	} }
	body.children << Element{ kind: 'canvas', id: 'workspace-bounds', properties: {
		'position':  'absolute'
		'size':      'full'
		'on_layout': 'workspace_bounds'
	} }
	if self.zoomed == none { body.properties['on_drag_move'] = 'resize_dragged_dock' }
	center := padded_center(self.render_center(mut window, mut cx), pad_center, cx)
	mut left := Element{ kind: 'empty' }
	mut right := Element{ kind: 'empty' }
	mut bottom := Element{ kind: 'empty' }
	for dock in self.docks {
		if rendered := self.render_dock(dock.position, dock.clone(), mut window, mut cx) {
			match dock.position {
				.left { left = rendered }
				.right { right = rendered }
				.bottom { bottom = rendered }
			}
		}
	}
	mut layout := Element{}
	match cx.bottom_dock_layout {
		.full {
			layout = Element{ kind: 'column', properties: {
				'height': '100%'
			}, children: [
				Element{ kind: 'row', properties: {
					'flex':     '1'
					'overflow': 'hidden'
				}, children: [left.clone(),
					Element{ kind: 'column', properties: {
						'flex':     '1'
						'overflow': 'hidden'
					}, children: [center.clone()] }, right.clone()] },
				Element{ kind: 'row', properties: {
					'width': '100%'
				}, children: [bottom.clone()] },
			] }
		}
		.left_aligned {
			layout = Element{ kind: 'row', properties: {
				'height': '100%'
			}, children: [
				Element{ kind: 'column', properties: {
					'flex':   '1'
					'height': '100%'
				}, children: [
					Element{ kind: 'row', properties: {
						'flex': '1'
					}, children: [left.clone(), center.clone()] },
					bottom.clone(),
				] },
				right.clone(),
			] }
		}
		.right_aligned {
			layout = Element{ kind: 'row', properties: {
				'height': '100%'
			}, children: [left.clone(),
				Element{ kind: 'column', properties: {
					'flex':   '1'
					'height': '100%'
				}, children: [
					Element{ kind: 'row', properties: {
						'flex': '1'
					}, children: [center.clone(), right.clone()] },
					bottom.clone(),
				] }] }
		}
		.contained {
			layout = Element{ kind: 'row', properties: {
				'height': '100%'
			}, children: [left.clone(),
				Element{ kind: 'column', properties: {
					'flex':     '1'
					'overflow': 'hidden'
				}, children: [center.clone(), bottom.clone()] }, right.clone()] }
		}
	}
	body.children << layout
	if zoomed := self.zoomed {
		if zoomed !in cx.released_view_ids {
			content := Element{ kind: 'view', id: zoomed.str(), properties: {
				'size':           'full'
				'debug_selector': 'zoomed_centered_layout_content'
			} }
			mut overlay := Element{ kind: 'zoom_overlay', properties: {
				'occlude':      'true'
				'position':     'absolute'
				'overflow':     'hidden'
				'border_color': 'theme.border'
				'background':   'theme.background'
				'inset':        '0'
				'shadow':       'large'
			}, children: [padded_center(content, pad_zoomed, cx)] }
			if cx.zoomed_padding {
				if position := self.zoomed_position {
					match position {
						.left {
							overlay.properties['right'] = '8'
							overlay.properties['border_right'] = '1'
						}
						.right {
							overlay.properties['left'] = '8'
							overlay.properties['border_left'] = '1'
						}
						.bottom {
							overlay.properties['top'] = '8'
							overlay.properties['border_top'] = '1'
						}
					}
				} else {
					overlay.properties['inset'] = '8'
					overlay.properties['border'] = '1'
				}
			}
			body.children << overlay.clone()
		}
	}
	if notifications := self.render_notifications() { body.children << notifications }
	outer.children << body.clone()
	if self.status_bar_visible(cx) {
		outer.children << Element{ kind: 'status_bar', id: self.status_bar_id.str() }
	}
	outer.children << Element{ kind: 'toast_layer', id: self.toast_layer_id.str() }
	root.children << outer.clone()
	return root.clone()
}

pub enum WorkspaceRenderEventKind {
	titlebar_key
	modifiers_changed
	bounds_changed
	dock_drag
}

pub struct WorkspaceRenderEvent {
pub mut:
	kind               WorkspaceRenderEventKind
	key                string
	modifiers_modified bool
	bounds             Bounds
	position           Point
	dock_position      DockPosition
}

// GPUI callback bodies are explicit entry points in the host-independent port.
pub fn (mut self Workspace) handle_render_event(event WorkspaceRenderEvent, mut window Window, mut cx WorkspaceContext) {
	match event.kind {
		.titlebar_key {
			if event.modifiers_modified { return }
			if event.key in ['left', 'right'] {
				self.move_titlebar_item_focus(event.key == 'right', mut window, mut cx)
				cx.propagation_stopped = true
			}
		}
		.modifiers_changed {
			for notification in self.notifications {
				cx.emit('ui.notify_entity', notification.view_id, {})
			}
		}
		.bounds_changed {
			changed := self.bounds != event.bounds
			self.bounds = event.bounds
			if changed {
				for mut dock in self.docks {
					maximum := if dock.position == .bottom {
						f64(event.bounds.height)
					} else {
						f64(event.bounds.width)
					}
					limit := math.abs(maximum - 6)
					mut clamped := false
					for mut panel in dock.panels {
						if dock.position != .bottom && panel.flexible { continue }
						size := panel.size_state.size or { panel.default_size }
						if size > limit {
							panel.size_state.size = math.max(limit, 6)
							clamped = true
						}
					}
					if clamped { cx.notify() }
					cx.emit('dock.clamp_panel_size', dock.id, {
						'maximum': maximum.str()
					})
				}
			}
		}
		.dock_drag {
			if self.zoomed != none || self.previous_dock_drag_coordinates == ?Point(event.position) {
				return
			}
			self.previous_dock_drag_coordinates = event.position
			size := match event.dock_position {
				.left { event.position.x - self.bounds.x }
				.right { self.bounds.x + self.bounds.width - event.position.x }
				.bottom { self.bounds.y + self.bounds.height - event.position.y }
			}
			self.resize_dock(event.dock_position, size, mut window, mut cx)
			self.serialize_workspace(mut window, mut cx)
		}
	}
}
