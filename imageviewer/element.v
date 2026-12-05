// SPDX-License-Identifier: GPL-3.0-or-later
module imageviewer

pub fn new_image_content(image_view Entity) ImageContentElement {
	return ImageContentElement{ image_view: image_view }
}

pub fn (_ &ImageContentElement) id() ?string { return none }

pub fn (_ &ImageContentElement) source_location() ?string { return none }

pub fn (_ &ImageContentElement) request_layout(mut host Host) u64 {
	return host.request_layout(1, 1)
}

pub fn (element &ImageContentElement) prepaint(mut view ImageView, bounds Bounds, mut host Host) ?PrepaintState {
	mut snapshot := host.image_snapshot(&view.image_item)
	defer { snapshot.drop() }
	first := view.container_bounds == none
	mut initial := ?f32(none)
	if first {
		if dimensions := view.image_size { initial = compute_fit_to_view_zoom(bounds, dimensions) }
	}
	zoom := initial or { view.zoom_level }
	pan := view.pan_offset
	dragging := view.is_dragging()
	mut left := f32(0)
	mut top := f32(0)
	mut width := f32(0)
	mut height := f32(0)
	if dimensions := view.image_size {
		width = f32(dimensions.width) * zoom
		height = f32(dimensions.height) * zoom
		left = bounds.size.width / 2 - width / 2 + pan.x
		top = bounds.size.height / 2 - height / 2 + pan.y
	}
	mut renders := host.use_render_image(&snapshot.image)
	view.update_displayed_image(&snapshot.image, mut renders, mut host)
	view.container_bounds = bounds
	if value := initial { view.zoom_level = value }
	mut settings := host.settings()
	defer { settings.drop() }
	root := Node{
		kind:       .div
		properties: {
			'position': 'relative'
			'size':     'full'
		}
		children:   [
			Node{
				kind:       .div
				properties: {
					'position': 'absolute'
					'left':     left.str()
					'top':      top.str()
					'width':    width.str()
					'height':   height.str()
				}
				children:   [
					Node{
						kind:       .div
						properties: {
							'size':         'full'
							'position':     'absolute'
							'top':          '0'
							'left':         '0'
							'border_width': '1'
							'border_color': settings.border.clone()
						}
						children:   [
							Node{ kind: .checkerboard, properties: {
								'size':        'full'
								'background':  settings.panel_background.clone()
								'square_size': (base_square_size * zoom).str()
							} },
						]
					},
					Node{ kind: .image, id: 'image-viewer-image:${element.image_view.id()}', properties: {
						'size': 'full'
					}, native: [snapshot.image.clone()] },
				]
			},
		]
	}
	host.prepaint_root(&root, bounds)
	return PrepaintState{ root: root, dragging: dragging }
}

pub fn (element &ImageContentElement) paint(mut state []PrepaintState, mut host Host) {
	if state.len == 0 { return }
	mut prepared := state.pop()
	defer { prepared.root = Node{} }
	if prepared.dragging {
		host.register_mouse_up(ViewBinding{ event: .mouse_up_any, target: element.image_view.downgrade(), mutation: ViewMutation{ action: .release_drag } })
	}
	host.paint(&prepared.root)
}

pub fn (view &ImageView) render(mut host Host) Node {
	mut settings := host.settings()
	defer { settings.drop() }
	mut bindings := []ViewBinding{}
	for action in [ViewAction.zoom_in, .zoom_out, .reset_zoom, .fit_to_view, .zoom_to_actual_size,
		.reveal_in_file_manager] {
		bindings << ViewBinding{ target: view.identity.clone(), mutation: ViewMutation{ action: action } }
	}
	mut input := []ViewBinding{}
	for action in [ViewAction.scroll, .pinch, .mouse_down_left, .mouse_down_middle, .mouse_up_left,
		.mouse_up_middle, .mouse_move] {
		input << ViewBinding{ event: input_event(action), target: view.identity.clone(), mutation: ViewMutation{ action: action } }
	}
	owner := view.identity.upgrade() or { return Node{} }
	return Node{
		kind:          .div
		properties:    {
			'track_focus': 'true'
			'key_context': 'ImageViewer'
			'size':        'full'
			'position':    'relative'
			'background':  settings.editor_background.clone()
		}
		native:        [view.focus.clone()]
		view_bindings: bindings
		children:      [
			Node{ kind: .div, id: 'image-container', properties: {
				'size':     'full'
				'overflow': 'hidden'
				'cursor':   if view.is_dragging() { 'closed_hand' } else { 'open_hand' }
			}, view_bindings: input, content: [new_image_content(owner)] },
		]
	}
}

fn input_event(action ViewAction) BindingEvent {
	return match action {
		.scroll { .scroll }
		.pinch { .pinch }
		.mouse_down_left { .mouse_down_left }
		.mouse_down_middle { .mouse_down_middle }
		.mouse_up_left { .mouse_up_left }
		.mouse_up_middle { .mouse_up_middle }
		.mouse_move { .mouse_move }
		else { .action }
	}
}
