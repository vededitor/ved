// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

import math

struct RegionSink['a] {
	api    &'a Api
	region &'a Region
}

fn (mut sink RegionSink['a]) add_rectangle['a](area IntBounds) {
	sink.api.get().region_add(sink.region, area)
}

fn update_window(mut state WaylandWindowState) {
	opaque := !state.is_transparent()
	if state.renderer.len > 0 { state.renderer[0].values[0].update_transparency(!opaque) }
	geometry := integer_bounds(inset_by_tiling(local_bounds(state.bounds), state.inset(), state.tiling))
	area := IntBounds{ origin: geometry.origin, size: IntSize{ width: math.max(geometry.size.width, 0), height: math.max(geometry.size.height, 0) } }
	mut region := state.globals.api.get().create_region()
	if state.background_appearance == .opaque && state.decorations == .server {
		state.globals.api.get().region_add(&region, area)
		state.globals.api.get().surface_set_opaque_region(&state.surface, &region)
	} else {
		state.globals.api.get().surface_set_opaque_region(&state.surface, none)
	}
	if state.globals.background_effects_manager {
		if state.background_appearance == .blurred {
			if state.background_effects.len == 0 {
				message := 'Using ext-background-effect protocol'
				state.globals.api.get().log_debug(&message)
				state.background_effects << state.globals.api.get().get_background_effect(&state.surface)
			}
			mut sink := RegionSink{ api: &state.globals.api, region: &region }
			add_rounded_rect(area, state.client_corner_radii, mut sink)
			state.globals.api.get().background_set_blur_region(&state.background_effects[0], &region)
		} else if state.background_effects.len > 0 {
			state.globals.api.get().background_destroy(&state.background_effects[0])
			state.background_effects = []BackgroundEffect{}
		}
	} else if state.globals.kde_blur_manager {
		if state.background_appearance == .blurred {
			if state.kde_blur.len == 0 {
				message := 'Using kde-blur protocol'
				state.globals.api.get().log_debug(&message)
				state.kde_blur << state.globals.api.get().create_blur(&state.surface)
			}
			state.globals.api.get().blur_commit(&state.kde_blur[0])
		} else {
			state.globals.api.get().blur_unset(&state.surface)
			if state.kde_blur.len > 0 {
				state.globals.api.get().blur_release(&state.kde_blur[0])
				state.kde_blur = []Blur{}
			}
		}
	}
	state.globals.api.get().region_destroy(&region)
	region.drop()
}
