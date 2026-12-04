// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

import sync.arc

pub fn (window &X11Window) draw(scene &Scene) {
	owner := window.inner()
	renderers := renderer_for(owner)
	defer { drop_owned(renderers) }
	if renderers.len == 0 { return }
	renderer := renderers[0].clone()
	defer { drop_owned(renderer) }
	host := owner.state.get().host
	if host.renderer_query(&renderer.get().native, .device_lost) {
		guard := owner.state.get().borrow_mut()
		raw := RawIdentifiers{ connection: owner.connection.get().raw_pointer, screen_id: guard.data.screen_index, window_id: owner.window_id, visual_id: guard.data.visual_id }
		drop_owned(guard)
		host.renderer_recover(&renderer.get().native, raw) or { host.log_message(.warning, 'GPU recovery failed, will retry on next frame: ${err.msg()}') }
		mut state := owner.state.get().borrow_mut()
		state.data.force_render_after_recovery = true
		drop_owned(state)
		return
	}
	host.renderer_draw(&renderer.get().native, scene)
	if host.renderer_query(&renderer.get().native, .needs_redraw) {
		mut state := owner.state.get().borrow_mut()
		state.data.force_render_after_recovery = true
		drop_owned(state)
	}
}

pub fn (window &X11Window) sprite_atlas() arc.Arc[x11window.Resource] {
	owner := window.inner()
	renderers := renderer_for(owner)
	defer { drop_owned(renderers) }
	if renderers.len == 0 { panic('the renderer is only taken when the window is dropped') }
	return owner.state.get().host.renderer_atlas(&renderers[0].get().native)
}

pub fn (window &X11Window) gpu_specs() ?GpuSpecs {
	owner := window.inner()
	renderers := renderer_for(owner)
	defer { drop_owned(renderers) }
	if renderers.len == 0 { return none }
	return owner.state.get().host.renderer_specs(&renderers[0].get().native)
}

pub fn (window &X11Window) window_decorations() Decorations {
	guard := window.inner().state.get().borrow_mut()
	defer { drop_owned(guard) }
	// Client window decorations require compositor support
	if !guard.data.client_decorations_supported || guard.data.decorations == .server {
		return Decorations{ kind: .server }
	}
	mut tiling := Tiling{}
	if guard.data.fullscreen {
		tiling = Tiling{ top: true, right: true, bottom: true, left: true }
	} else if constraints := guard.data.edge_constraints {
		tiling = constraints.to_tiling()
	} else {
		// https://source.chromium.org/chromium/chromium/src/+/main:ui/ozone/platform/x11/x11_window.cc;l=2519;drc=1f14cc876cc5bf899d13284a12c451498219bb2d
		tiling = Tiling{ top: guard.data.maximized_vertical, bottom: guard.data.maximized_vertical, left: guard.data.maximized_horizontal, right: guard.data.maximized_horizontal }
	}
	return Decorations{ kind: .client, tiling: tiling }
}

pub fn (window &X11Window) set_client_inset(inset f32) {
	owner := window.inner()
	mut guard := owner.state.get().borrow_mut()
	dp := rust_u32(inset * guard.data.scale_factor)
	mut insets := [4]u32{}
	if guard.data.fullscreen {
		insets = [u32(0), 0, 0, 0]!
	} else if constraints := guard.data.edge_constraints {
		insets = [if constraints.left_tiled { u32(0) } else { dp },
			if constraints.right_tiled { u32(0) } else { dp },
			if constraints.top_tiled { u32(0) } else { dp },
			if constraints.bottom_tiled { u32(0) } else { dp }]!
	} else {
		horizontal := if guard.data.maximized_horizontal { u32(0) } else { dp }
		vertical := if guard.data.maximized_vertical { u32(0) } else { dp }
		insets = [horizontal, horizontal, vertical, vertical]!
	}
	changed := guard.data.last_insets != insets
	if changed { guard.data.last_insets = insets }
	atoms := guard.data.atoms
	drop_owned(guard)
	if changed {
		change_property32(&owner.state.get().host, &owner.connection, owner.window_id, atoms.get(.gtk_frame_extents), atoms.get(.cardinal), [
			insets[0],
			insets[1],
			insets[2],
			insets[3],
		], 'X11 ChangeProperty for _GTK_FRAME_EXTENTS failed.') or { owner.state.get().host.log_message(.error, err.msg()) }
	}
}

pub fn (window &X11Window) request_decorations(requested WindowDecorations) {
	owner := window.inner()
	before := owner.state.get().borrow_mut()
	supported := before.data.client_decorations_supported
	atom := before.data.atoms.get(.motif_wm_hints)
	drop_owned(before)
	mut decorations := requested
	if requested == .client && !supported {
		owner.state.get().host.log_message(.info, 'x11: no compositor present, falling back to server-side window decorations')
		decorations = .server
	}
	// https://github.com/rust-windowing/winit/blob/master/src/platform_impl/linux/x11/util/hint.rs#L53-L87
	hints := [u32(1 << 1), 0, if decorations == .server { u32(1) } else { u32(0) }, 0, 0]
	change_property32(&owner.state.get().host, &owner.connection, owner.window_id, atom, atom, hints, 'X11 ChangeProperty for _MOTIF_WM_HINTS failed.') or {
		owner.state.get().host.log_message(.error, err.msg())
		return
	}
	mut state := owner.state.get().borrow_mut()
	state.data.decorations = decorations
	drop_owned(state)
	owner.update_transparency()
	notify_callback(owner, .appearance, CallbackEvent{ kind: .appearance })
}

fn accessibility_for(owner &WindowPtr) []arc.Arc[x11window.Resource] {
	guard := owner.state.get().borrow_mut()
	mut result := []arc.Arc[x11window.Resource]{}
	if guard.data.accessibility.len > 0 { result << guard.data.accessibility[0].clone() }
	drop_owned(guard)
	return result
}

fn take_accessibility(mut values []arc.Arc[x11window.Resource]) arc.Arc[x11window.Resource] {
	return values.pop()
}

pub fn (window &X11Window) a11y_init(handlers A11yHandlers) {
	owner := window.inner()
	adapter := arc.new(owner.state.get().host.a11y_new(handlers))
	mut guard := owner.state.get().borrow_mut()
	mut old := []arc.Arc[x11window.Resource]{}
	if guard.data.accessibility.len > 0 { old << take_accessibility(mut guard.data.accessibility) }
	guard.data.accessibility << adapter
	drop_owned(guard)
	drop_owned(old)
}

pub fn (window &X11Window) a11y_tree_update(update TreeUpdate) {
	owner := window.inner()
	adapters := accessibility_for(owner)
	if adapters.len > 0 {
		owner.state.get().host.a11y_update_if_active(adapters[0].get(), update)
	} else {
		drop_owned(update)
	}
	drop_owned(adapters)
}

pub fn (window &X11Window) a11y_update_window_bounds() {
	owner := window.inner()
	guard := owner.state.get().borrow_mut()
	scale := guard.data.scale_factor
	bounds := guard.data.bounds
	insets := guard.data.last_insets
	drop_owned(guard)
	x := bounds.origin.x
	y := bounds.origin.y
	width := bounds.size.width
	height := bounds.size.height
	outer := Rect{ x0: f64(x * scale), y0: f64(y * scale), x1: f64((x + width) * scale), y1: f64((y + height) * scale) }
	inner := Rect{ x0: f64(x * scale) + f64(insets[0]), y0: f64(y * scale) + f64(insets[2]), x1: f64((x + width) * scale) - f64(insets[1]), y1: f64((y + height) * scale) - f64(insets[3]) }
	adapters := accessibility_for(owner)
	if adapters.len > 0 { owner.state.get().host.a11y_bounds(adapters[0].get(), outer, inner) }
	drop_owned(adapters)
}
