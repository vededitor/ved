// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

import sync.arc

pub struct WindowCreateInfo implements Owned {
pub:
	handle                       u64
	client                       arc.Weak[x11window.Resource]
	executor                     arc.Arc[x11window.Resource]
	gpu_context                  arc.Arc[x11window.Resource]
	compositor_gpu               []arc.Arc[x11window.Resource]
	params                       WindowParams
	client_decorations_supported bool
	main_screen_index            int
	window_id                    u32
	atoms                        Atoms
	scale_factor                 f32 = 1
	appearance                   Appearance
	parents                      []WindowPtr
	supports_xinput_gestures     bool
	is_bgr                       bool
}

pub fn find_visuals(host &Host, connection &arc.Arc[x11window.Resource], screen_index int) !VisualSet {
	screen := host.screen(connection, screen_index)!
	defer { drop_owned(screen) }
	mut set := VisualSet{ inherit: Visual{ id: screen.root_visual, colormap: screen.default_colormap, depth: screen.root_depth }, root: screen.root, black_pixel: screen.black_pixel }
	for i := 0; i < screen.allowed_depths.len; i++ {
		depth := &screen.allowed_depths[i]
		for j := 0; j < depth.visuals.len; j++ {
			visual_type := &depth.visuals[j]
			visual := Visual{ id: visual_type.id, depth: depth.depth }
			host.log_message(.debug, 'Visual id: ${visual_type.id}, class: ${visual_type.class}, depth: ${depth.depth}, bits_per_value: ${visual_type.bits_per_rgb}, masks: 0x${visual_type.red_mask:x} 0x${visual_type.green_mask:x} 0x${visual_type.blue_mask:x}')
			if visual_type.red_mask != 0xff0000 || visual_type.green_mask != 0xff00 || visual_type.blue_mask != 0xff {
				continue
			}
			color_mask := visual_type.red_mask | visual_type.green_mask | visual_type.blue_mask
			alpha_mask := u64(color_mask) ^ ((u64(1) << depth.depth) - 1)
			if alpha_mask == 0 {
				if set.opaque == none { set.opaque = visual }
			} else if set.transparent == none {
				set.transparent = visual
			}
		}
	}
	return set
}

pub fn new_state(info &WindowCreateInfo, connection &arc.Arc[x11window.Resource], host &Host) !WindowState {
	// Native popups are not implemented on X11 yet. Rejecting lets callers fall back to
	// gpui's in-window popovers.
	if info.params.kind == .anchored_popup {
		return PopupNotSupportedError{}
	}
	screen_index := if id := info.params.display_id { int(id) } else { info.main_screen_index }
	visuals := find_visuals(host, connection, screen_index)!
	visual := visuals.transparent or {
		host.log_message(.warning, 'Unable to find a transparent visual')
		visuals.inherit
	}
	host.log_message(.info, 'Using visual ${visual.id}, colormap ${visual.colormap}, depth ${visual.depth}')
	mut colormap := visual.colormap
	if colormap == 0 {
		colormap = host.generate_id(connection)!
		host.log_message(.info, 'Creating colormap ${colormap}')
		check_reply(host, connection, 'X11 CreateColormap failed. id: ${colormap}', XRequest{ kind: .create_colormap, colormap: colormap, root: visuals.root, visual: visual.id })!
	}
	mut bounds := device_bounds(info.params.bounds, info.scale_factor)
	if bounds.size.width == 0 || bounds.size.height == 0 {
		host.log_message(.warning, 'Window bounds contain a zero value. height=${bounds.size.height}, width=${bounds.size.width}. Falling back to defaults.')
		bounds = IntBounds{ origin: bounds.origin, size: IntSize{ width: 800, height: 600 } }
	}
	check_reply(host, connection, 'X11 CreateWindow failed. depth: ${visual.depth}, x_window: ${info.window_id}, visual_set.root: ${visuals.root}, bounds.origin.x.0: ${bounds.origin.x + 2}, bounds.origin.y.0: ${bounds.origin.y}, bounds.size.width.0: ${bounds.size.width}, bounds.size.height.0: ${bounds.size.height}', XRequest{
		kind:       .create_window
		window:     info.window_id
		root:       visuals.root
		depth:      visual.depth
		visual:     visual.id
		position:   IntPoint{ x: i16(bounds.origin.x + 2), y: i16(bounds.origin.y) }
		size:       IntSize{ width: u16(bounds.size.width), height: u16(bounds.size.height) }
		attributes: WindowAttributes{
			// https://stackoverflow.com/questions/43218127/x11-xlib-xcb-creating-a-window-requires-border-pixel-if-specifying-colormap-wh
			border_pixel:      visuals.black_pixel
			colormap:          colormap
			override_redirect: info.params.kind == .popup
			event_mask:        creation_event_mask
		}
	})!
	// Collect errors during setup, so that window can be destroyed on failure.
	return setup_window(info, connection, host, screen_index, &visuals, visual, bounds) or {
		failure := err.msg()
		check_reply(host, connection, 'X11 DestroyWindow failed while cleaning it up after setup failure.', XRequest{ kind: .destroy_window, window: info.window_id })!
		xcb_flush(host, connection)
		return error(failure)
	}
}

fn setup_window(info &WindowCreateInfo, connection &arc.Arc[x11window.Resource], host &Host, screen_index int, visuals &VisualSet, visual Visual, initial_bounds IntBounds) !WindowState {
	mut bounds := initial_bounds
	change_property32(host, connection, info.window_id, info.atoms.get(.net_wm_pid), info.atoms.get(.cardinal), [host.process_id()], 'X11 ChangeProperty for _NET_WM_PID failed.')!
	geometry := get_reply(host, connection, 'X11 GetGeometry failed.', XRequest{ kind: .get_geometry, window: info.window_id })!
	if geometry.geometry.x == 0 && geometry.geometry.y == 0 {
		bounds = IntBounds{ origin: IntPoint{ x: bounds.origin.x + 2, y: bounds.origin.y }, size: bounds.size }
		// Work around a bug where our rendered content appears
		// outside the window bounds when opened at the default position
		// (14px, 49px on X + Gnome + Ubuntu 22).
		check_reply(host, connection, 'X11 ConfigureWindow failed. x: ${bounds.origin.x}, y: ${bounds.origin.y}', XRequest{ kind: .configure_window, window: info.window_id, configure: Configure{ x: bounds.origin.x, y: bounds.origin.y } })!
	}
	drop_owned(geometry)
	if info.params.title.len > 0 {
		change_property8(host, connection, info.window_id, info.atoms.get(.wm_name), info.atoms.get(.string), info.params.title[0].bytes(), 'X11 ChangeProperty8 on WM_NAME failed.')!
		change_property8(host, connection, info.window_id, info.atoms.get(.net_wm_name), info.atoms.get(.utf8_string), info.params.title[0].bytes(), 'X11 ChangeProperty8 on _NET_WM_NAME failed.')!
	}
	if info.params.kind == .popup {
		change_property32(host, connection, info.window_id, info.atoms.get(.net_wm_window_type), info.atoms.get(.atom), [info.atoms.get(.net_wm_window_type_notification)], 'X11 ChangeProperty32 setting window type for pop-up failed.')!
	}
	if info.params.kind in [.floating, .dialog] && info.parents.len > 0 {
		// WM_TRANSIENT_FOR hint indicating the main application window. For floating windows, we set
		// a parent window (WM_TRANSIENT_FOR) such that the window manager knows where to
		// place the floating window in relation to the main window.
		// https://specifications.freedesktop.org/wm-spec/1.4/ar01s05.html
		change_property32(host, connection, info.window_id, info.atoms.get(.wm_transient_for), info.atoms.get(.window), [info.parents[0].window_id], 'X11 ChangeProperty32 setting WM_TRANSIENT_FOR for floating window failed.')!
	}
	mut parents := []WindowPtr{}
	if info.params.kind == .dialog && info.parents.len > 0 {
		info.parents[0].add_child(info.window_id)
		parents << info.parents[0].clone()
	}
	if info.params.kind == .dialog {
		// _NET_WM_WINDOW_TYPE_DIALOG indicates that this is a dialog (floating) window
		// https://specifications.freedesktop.org/wm-spec/1.4/ar01s05.html
		change_property32(host, connection, info.window_id, info.atoms.get(.net_wm_window_type), info.atoms.get(.atom), [info.atoms.get(.net_wm_window_type_dialog)], 'X11 ChangeProperty32 setting window type for dialog window failed.')!
		// We set the modal state for dialog windows, so that the window manager
		// can handle it appropriately (e.g., prevent interaction with the parent window
		// while the dialog is open).
		change_property32(host, connection, info.window_id, info.atoms.get(.net_wm_state), info.atoms.get(.atom), [info.atoms.get(.net_wm_state_modal)], 'X11 ChangeProperty32 setting modal state for dialog window failed.')!
	}
	change_property32(host, connection, info.window_id, info.atoms.get(.wm_protocols), info.atoms.get(.atom), [
		info.atoms.get(.wm_delete_window),
		info.atoms.get(.net_wm_sync_request),
	], 'X11 ChangeProperty32 setting protocols failed.')!
	initialized := get_reply(host, connection, 'X11 sync protocol initialize failed.', XRequest{ kind: .sync_initialize, protocol_major: 3, protocol_minor: 1 })!
	drop_owned(initialized)
	counter := host.generate_id(connection)!
	check_reply(host, connection, 'X11 sync CreateCounter failed.', XRequest{ kind: .sync_create_counter, counter: counter })!
	change_property32(host, connection, info.window_id, info.atoms.get(.net_wm_sync_request_counter), info.atoms.get(.cardinal), [counter], 'X11 ChangeProperty32 setting sync request counter failed.')!
	mut mask := pointer_event_mask
	if info.supports_xinput_gestures {
		// x11rb 0.13 doesn't define XIEventMask constants for gesture
		// events, so we construct them from the event opcodes (each
		// XInput event type N maps to mask bit N).
		mask |= gesture_event_mask
	}
	check_reply(host, connection, 'X11 XiSelectEvents failed.', XRequest{ kind: .select_xinput_events, window: info.window_id, device_id: xinput_all_device_groups, xinput_mask: mask })!
	check_reply(host, connection, 'X11 XiSelectEvents for device changes failed.', XRequest{ kind: .select_xinput_events, window: info.window_id, device_id: xinput_all_devices, xinput_mask: device_event_mask })!
	xcb_flush(host, connection)
	// Note: this has to be done after the GPU init, or otherwise
	// the sizes are immediately invalidated.
	render_extent := query_render_extent(host, connection, info.window_id)!
	// We set it to transparent by default, even if we have client-side
	// decorations, since those seem to work on X11 even without `true` here.
	// If the window appearance changes, then the renderer will get updated
	// too
	native_renderer := host.renderer_new(&info.gpu_context, RawIdentifiers{ connection: connection.get().raw_pointer, screen_id: screen_index, window_id: info.window_id, visual_id: visual.id }, RendererConfig{ size: render_extent, transparent: false }, &info.compositor_gpu)!
	renderer := arc.new(Renderer{ native: native_renderer, connection: connection.clone(), gpu_context: info.gpu_context.clone(), compositor_gpu: clone_resources(&info.compositor_gpu) })
	host.renderer_update(&renderer.get().native, RendererUpdate{ kind: .subpixel_layout, enabled: info.is_bgr })
	// Set max window size hints based on the GPU's maximum texture dimension.
	// This prevents the window from being resized larger than what the GPU can render.
	max_texture := host.renderer_max_texture_size(&renderer.get().native)
	min_size := if info.params.window_min_size.len > 0 {
		?IntSize(IntSize{ width: rust_i32(info.params.window_min_size[0].width), height: rust_i32(info.params.window_min_size[0].height) })
	} else {
		?IntSize(none)
	}
	check_reply(host, connection, 'X11 change of WM_SIZE_HINTS failed. max_size: ${max_texture}', XRequest{ kind: .set_size_hints, window: info.window_id, size_hints: SizeHints{ min_size: min_size, max_size: IntSize{ width: i32(max_texture), height: i32(max_texture) } } })!
	if info.params.icon.len > 0 {
		// https://specifications.freedesktop.org/wm-spec/1.4/ar01s05.html#id-1.6.13
		image := &info.params.icon[0]
		mut data := []u32{cap: 2 + int(image.width * image.height)}
		data << image.width
		data << image.height
		for pixel in image.pixels {
			data << u32(pixel[2]) | (u32(pixel[1]) << 8) | (u32(pixel[0]) << 16) | (u32(pixel[3]) << 24)
		}
		change_property32(host, connection, info.window_id, info.atoms.get(.net_wm_icon), info.atoms.get(.cardinal), data, 'X11 ChangeProperty32 for _NET_ICON_NAME failed.')!
	}
	display := arc.new(host.display_new(connection, info.scale_factor, screen_index)!)
	return WindowState{
		parents:                      parents
		client:                       info.client.clone()
		executor:                     info.executor.clone()
		atoms:                        info.atoms
		root_window:                  visuals.root
		screen_index:                 screen_index
		visual_id:                    visual.id
		counter_id:                   counter
		bounds:                       logical_bounds(bounds, info.scale_factor)
		scale_factor:                 info.scale_factor
		renderers:                    [renderer]
		display:                      DisplayOwner{ value: display }
		appearance:                   info.appearance
		handle:                       info.handle
		background:                   .opaque
		client_decorations_supported: info.client_decorations_supported
		decorations:                  .server
		// The window is not mapped until the client sees `MapNotify`.
		visibility:                   .hidden
	}
}

pub fn new_window(info WindowCreateInfo, connection &arc.Arc[x11window.Resource], host &Host) !X11Window {
	defer { drop_owned(info) }
	state := arc.new(StateCell{ host: *host, data: new_state(&info, connection, host)! })
	{
		mut value := unsafe { state.get() }
		value.mutex.value.init()
		value.mutex.initialized = true
	}
	owner := WindowPtr{ state: state, callbacks: new_callbacks(), connection: connection.clone(), window_id: info.window_id }
	owner.set_wm_properties() or {
		drop_owned(owner)
		return err
	}
	return X11Window{ owners: [owner] }
}

fn change_property32(host &Host, connection &arc.Arc[x11window.Resource], window u32, property u32, type_atom u32, value []u32, context string) ! {
	check_reply(host, connection, context, XRequest{ kind: .change_property, window: window, property: property, type_atom: type_atom, format: 32, value32: value })!
}

fn change_property8(host &Host, connection &arc.Arc[x11window.Resource], window u32, property u32, type_atom u32, value []u8, context string) ! {
	check_reply(host, connection, context, XRequest{ kind: .change_property, window: window, property: property, type_atom: type_atom, format: 8, value8: value })!
}
