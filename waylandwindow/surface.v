// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

import math

pub enum SurfaceKind {
	xdg
	layer_shell
	popup
}

pub struct WaylandXdgSurfaceState implements Owned {
mut:
	xdg_surface XdgSurface
	toplevel    Toplevel
	decoration  []Decoration
	dialog      []Dialog
}

pub struct WaylandLayerSurfaceState implements Owned {
mut:
	layer_surface LayerSurface
	anchor        Anchor
}

pub struct WaylandPopupSurfaceState implements Owned {
mut:
	xdg_surface           XdgSurface
	xdg_popup             Popup
	options               PopupOptions
	next_reposition_token u32
}

pub struct WaylandSurfaceState implements Owned, Drop {
	api Api
pub:
	kind SurfaceKind
mut:
	xdg                  []WaylandXdgSurfaceState
	layer                []WaylandLayerSurfaceState
	popup                []WaylandPopupSurfaceState
	decoration_destroyed bool
	destroyed            bool
}

pub fn new_surface_state(surface &Surface, globals &Globals, params &WindowParams, parent ?&WaylandWindowStatePtr, popup_grab ?&PopupGrab, target_output ?&OutputHandle) !WaylandSurfaceState {
	api := globals.api.get()
	if params.kind == .layer_shell {
		if !globals.layer_shell { return error('layer shell is not supported') }
		layer := api.get_layer_surface(surface, target_output, params.layer.layer, &params.layer.namespace)
		api.layer_set_size(&layer, unsigned_integer(params.bounds.size.width), unsigned_integer(params.bounds.size.height))
		api.layer_set_anchor(&layer, params.layer.anchor)
		api.layer_set_keyboard_interactivity(&layer, params.layer.keyboard_interactivity)
		if margin := params.layer.margin {
			api.layer_set_margin(&layer, integer(margin.top), integer(margin.right), integer(margin.bottom), integer(margin.left))
		}
		if zone := params.layer.exclusive_zone {
			api.layer_set_exclusive_zone(&layer, integer(zone))
		}
		if edge := params.layer.exclusive_edge {
			apply_exclusive_edge(&globals.api, &layer, params.layer.anchor, edge)
		}
		return WaylandSurfaceState{ api: globals.api.clone(), kind: .layer_shell, layer: [WaylandLayerSurfaceState{ layer_surface: layer, anchor: params.layer.anchor }] }
	}
	if params.kind == .anchored_popup {
		parent_window := parent or { return error('popup parent window not found') }
		positioner := build_popup_positioner(globals, &params.popup, params.bounds.size, parent_window.window_geometry())
		xdg := api.get_xdg_surface(surface)
		value := popup_for_parent(api, &xdg, &positioner, parent_window)
		api.positioner_destroy(&positioner)
		release_owned[Positioner](positioner)
		if grab := popup_grab { api.popup_grab(&value, &grab.seat, grab.serial) }
		parent_window.add_child(surface.id(), false)
		return WaylandSurfaceState{ api: globals.api.clone(), kind: .popup, popup: [WaylandPopupSurfaceState{ xdg_surface: xdg, xdg_popup: value, options: params.popup }] }
	}
	xdg := api.get_xdg_surface(surface)
	toplevel := api.get_toplevel(&xdg)
	if params.kind == .floating || params.kind == .dialog {
		mut parent_top := []Toplevel{}
		if parent_window := parent {
			if value := parent_window.toplevel() { parent_top << value }
		}
		set_toplevel_parent(api, &toplevel, &parent_top)
		release_owned[[]Toplevel](parent_top)
	}
	mut dialogs := []Dialog{}
	if params.kind == .dialog {
		if globals.dialog {
			dialog := api.get_dialog(&toplevel)
			api.dialog_set_modal(&dialog)
			dialogs << dialog
		}
		if parent_window := parent { parent_window.add_child(surface.id(), true) }
	}
	if size := params.window_min_size {
		api.toplevel_set_min_size(&toplevel, IntSize{ width: integer(size.width), height: integer(size.height) })
	}
	mut decorations := []Decoration{}
	if globals.decoration_manager { decorations << api.get_decoration(&toplevel) }
	return WaylandSurfaceState{ api: globals.api.clone(), kind: .xdg, xdg: [WaylandXdgSurfaceState{ xdg_surface: xdg, toplevel: toplevel, decoration: decorations, dialog: dialogs }] }
}

pub fn build_popup_positioner(globals &Globals, options &PopupOptions, size Size, parent_geometry Bounds) Positioner {
	api := globals.api.get()
	positioner := api.create_positioner()
	api.positioner_set_size(&positioner, IntSize{ width: integer(math.max(size.width, f32(1))), height: integer(math.max(size.height, f32(1))) })
	origin := Point{ x: options.anchor_rect.origin.x - parent_geometry.origin.x, y: options.anchor_rect.origin.y - parent_geometry.origin.y }
	top_left := Point{ x: math.max(math.min(origin.x, parent_geometry.size.width - 1), f32(0)), y: math.max(math.min(origin.y, parent_geometry.size.height - 1), f32(0)) }
	bottom_right := Point{ x: math.max(math.min(origin.x + options.anchor_rect.size.width, parent_geometry.size.width), top_left.x + 1), y: math.max(math.min(origin.y + options.anchor_rect.size.height, parent_geometry.size.height), top_left.y + 1) }
	api.positioner_set_anchor_rect(&positioner, IntBounds{ origin: IntPoint{ x: integer(top_left.x), y: integer(top_left.y) }, size: IntSize{ width: integer(bottom_right.x - top_left.x), height: integer(bottom_right.y - top_left.y) } })
	api.positioner_set_anchor(&positioner, options.anchor)
	api.positioner_set_gravity(&positioner, options.gravity)
	api.positioner_set_constraint_adjustment(&positioner, options.constraint_adjustment)
	api.positioner_set_offset(&positioner, IntPoint{ x: integer(options.offset.x), y: integer(options.offset.y) })
	return positioner
}

pub fn (state &WaylandSurfaceState) ack_configure(serial u32) {
	match state.kind {
		.xdg { state.api.get().xdg_ack_configure(&state.xdg[0].xdg_surface, serial) }
		.layer_shell { state.api.get().layer_ack_configure(&state.layer[0].layer_surface, serial) }
		.popup { state.api.get().xdg_ack_configure(&state.popup[0].xdg_surface, serial) }
	}
}

pub fn (state &'a WaylandSurfaceState) decoration['a]() ?&'a Decoration {
	if state.kind != .xdg || state.xdg.len == 0 || state.xdg[0].decoration.len == 0 { return none }
	return &state.xdg[0].decoration[0]
}

pub fn (state &'a WaylandSurfaceState) toplevel['a]() ?&'a Toplevel {
	if state.kind != .xdg { return none }
	return &state.xdg[0].toplevel
}

pub fn (state &'a WaylandSurfaceState) xdg_surface['a]() ?&'a XdgSurface {
	return match state.kind {
		.xdg { &state.xdg[0].xdg_surface }
		.popup { &state.popup[0].xdg_surface }
		.layer_shell { none }
	}
}

pub fn (state &'a WaylandSurfaceState) layer_surface['a]() ?&'a LayerSurface {
	if state.kind != .layer_shell { return none }
	return &state.layer[0].layer_surface
}

pub fn (state &WaylandSurfaceState) set_geometry(area IntBounds) {
	match state.kind {
		.xdg { state.api.get().xdg_set_geometry(&state.xdg[0].xdg_surface, area) }
		.layer_shell {
			state.api.get().layer_set_size(&state.layer[0].layer_surface, u32(area.size.width), u32(area.size.height))
		}
		.popup { state.api.get().xdg_set_geometry(&state.popup[0].xdg_surface, area) }
	}
}

pub fn (mut state WaylandSurfaceState) reposition_popup(globals &Globals, size Size, parent_geometry Bounds) {
	if state.kind != .popup || state.popup[0].xdg_popup.version() < 3 { return }
	token := state.popup[0].next_reposition_token
	state.popup[0].next_reposition_token = token + u32(1)
	positioner := build_popup_positioner(globals, &state.popup[0].options, size, parent_geometry)
	state.api.get().popup_reposition(&state.popup[0].xdg_popup, &positioner, token)
	state.api.get().positioner_destroy(&positioner)
	release_owned[Positioner](positioner)
}

pub fn (state &WaylandSurfaceState) set_exclusive_zone(zone int) bool {
	if state.kind != .layer_shell { return false }
	state.api.get().layer_set_exclusive_zone(&state.layer[0].layer_surface, zone)
	return true
}

pub fn apply_exclusive_edge(api &Api, layer &LayerSurface, anchor Anchor, edge Anchor) bool {
	if edge.bits != 0 && (edge.bits & (edge.bits - u32(1))) == 0 && anchor.contains(edge) {
		api.get().layer_set_exclusive_edge(layer, edge)
		return true
	}
	message := 'ignoring exclusive edge ${edge.bits}: must be a single edge of the surface anchor ${anchor.bits}'
	api.get().log_warning(&message)
	return false
}

pub fn (state &WaylandSurfaceState) set_exclusive_edge(edge Anchor) bool {
	if state.kind != .layer_shell { return false }
	return apply_exclusive_edge(&state.api, &state.layer[0].layer_surface, state.layer[0].anchor, edge)
}

fn (mut state WaylandSurfaceState) destroy_decoration() {
	if state.decoration_destroyed { return }
	state.decoration_destroyed = true
	if value := state.decoration() { state.api.get().decoration_destroy(value) }
}

pub fn (mut state WaylandSurfaceState) destroy() {
	if state.destroyed { return }
	state.destroyed = true
	match state.kind {
		.xdg {
			if state.xdg.len == 0 { return }
			destroy_dialogs(state.api.get(), &state.xdg[0].dialog)
			state.api.get().toplevel_destroy(&state.xdg[0].toplevel)
			state.api.get().xdg_destroy(&state.xdg[0].xdg_surface)
		}
		.layer_shell {
			if state.layer.len > 0 { state.api.get().layer_destroy(&state.layer[0].layer_surface) }
		}
		.popup {
			if state.popup.len == 0 { return }
			state.api.get().popup_destroy(&state.popup[0].xdg_popup)
			state.api.get().xdg_destroy(&state.popup[0].xdg_surface)
		}
	}
}

@[markused]
pub fn (mut state WaylandSurfaceState) drop() {
	if !state.destroyed {
		state.destroy_decoration()
		state.destroy()
	}
	state.xdg = []WaylandXdgSurfaceState{}
	state.layer = []WaylandLayerSurfaceState{}
	state.popup = []WaylandPopupSurfaceState{}
	state.api.drop()
}

fn set_toplevel_parent(api &Protocol, toplevel &Toplevel, parents &[]Toplevel) {
	api.toplevel_set_parent(toplevel, first_borrowed(parents))
}

fn destroy_dialogs(api &Protocol, dialogs &[]Dialog) {
	for dialog in dialogs {
		api.dialog_destroy(dialog)
		break
	}
}

fn popup_for_parent(api &Protocol, xdg &XdgSurface, positioner &Positioner, parent &WaylandWindowStatePtr) Popup {
	if layer := parent.layer_surface() {
		value := api.get_popup(xdg, none, positioner)
		api.layer_get_popup(&layer, &value)
		release_owned[LayerSurface](layer)
		return value
	}
	if xdg_parent := parent.xdg_surface() {
		parents := [xdg_parent]
		value := api.get_popup(xdg, first_borrowed(&parents), positioner)
		release_owned[[]XdgSurface](parents)
		return value
	}
	return api.get_popup(xdg, none, positioner)
}
