// SPDX-License-Identifier: GPL-3.0-or-later
module uiscrollbar

import math

pub struct Scrollbars implements Owned {
mut:
	element_id          string
	has_id              bool
	get_visibility      fn (&Host) ShowScrollbar = auto_visibility
	notify_content_flag bool
	notify_entity       ?u64
	handles             []ScrollHandle
	visibility          ReservedAxes
	style_value         ScrollbarStyle
	reveal_policy_value RevealPolicy
	track_color         ?Color
	border              bool
}

fn auto_visibility(_ &Host) ShowScrollbar { return .auto }

fn always_visibility(_ &Host) ShowScrollbar { return .always }

pub fn (config &Scrollbars) visibility_setting(host &Host) ShowScrollbar {
	return config.get_visibility(host)
}

pub fn new_scrollbars(axes ScrollAxes) Scrollbars { return new_with_setting(axes, auto_visibility) }

pub fn always_visible(axes ScrollAxes) Scrollbars {
	return new_with_setting(axes, always_visibility)
}

pub fn for_settings(get_visibility fn (&Host) ShowScrollbar) Scrollbars {
	return new_with_setting(.both, get_visibility)
}

pub fn new_with_setting(axes ScrollAxes, get_visibility fn (&Host) ShowScrollbar) Scrollbars {
	return Scrollbars{ get_visibility: get_visibility, visibility: axes.apply_to(ReservedAxes{}, .thumb) }
}

pub fn (mut config Scrollbars) id(id string) {
	config.element_id = id
	config.has_id = true
}

pub fn (mut config Scrollbars) ensure_id(id string) { if !config.has_id { config.id(id) } }

pub fn (mut config Scrollbars) notify_content() {
	config.notify_content_flag = true
	config.notify_entity = none
}

pub fn (mut config Scrollbars) tracked_entity(id u64) {
	config.notify_content_flag = true
	config.notify_entity = id
}

pub fn (mut config Scrollbars) tracked_scroll_handle(handle &ScrollHandle) {
	for config.handles.len > 0 { drop_owned(config.handles.pop()) }
	config.handles << handle.clone()
}

pub fn (mut config Scrollbars) show_along(axes ScrollAxes) {
	config.visibility = axes.apply_to(config.visibility, .thumb)
}

pub fn (mut config Scrollbars) style(style ScrollbarStyle) { config.style_value = style }

pub fn (mut config Scrollbars) reveal_policy(policy RevealPolicy) {
	config.reveal_policy_value = policy
}

pub fn (mut config Scrollbars) with_track_along(axes ScrollAxes, color Color) {
	config.visibility = axes.apply_to(config.visibility, .track)
	config.track_color = color
}

pub fn (mut config Scrollbars) with_stable_track_along(axes ScrollAxes, color Color) {
	config.visibility = axes.apply_to(config.visibility, .stable_track)
	config.track_color = color
	config.border = true
}

pub struct CacheEntry implements Owned {
	key   string
	state State
}

pub struct StateCache implements Owned {
mut:
	entries []CacheEntry
}

pub fn (mut cache StateCache) clear() {
	for cache.entries.len > 0 { drop_owned(cache.entries.pop()) }
}

pub fn get_scrollbar_state(mut cache StateCache, config Scrollbars, parent &ParentStyle, caller &string, rem f32, host &HostOwner) State {
	key := if config.has_id { config.element_id.clone() } else { caller.clone() }
	radii := inner_corner_radii(parent, rem, host.get())
	for i in 0 .. cache.entries.len {
		if cache.entries[i].key == key {
			state := cache.entries[i].state.clone()
			mut guard := state.owner.get().borrow_mut()
			guard.data.update_colors(config.track_color, config.border)
			guard.data.track_corner_radii = radii
			guard.data.reveal_policy = config.reveal_policy_value
			drop_owned(guard)
			drop_owned(config)
			return state
		}
	}
	state := new_from_config(config, radii, host)
	cache.entries << CacheEntry{ key: key, state: state.clone() }
	return state
}

pub fn inner_corner_radii(style &ParentStyle, rem f32, host &Host) Corners {
	top := style.borders[0].pixels(rem)
	right := style.borders[1].pixels(rem)
	bottom := style.borders[2].pixels(rem)
	left := style.borders[3].pixels(rem)
	return Corners{host.inner_corner_radius(style.radii[0].pixels(rem), f32(math.max(top, left)), 0, 0), host.inner_corner_radius(style.radii[1].pixels(rem), f32(math.max(top, right)), 0, 0), host.inner_corner_radius(style.radii[2].pixels(rem), f32(math.max(bottom, right)), 0, 0), host.inner_corner_radius(style.radii[3].pixels(rem), f32(math.max(bottom, left)), 0, 0)}
}

pub struct Div implements Owned {
pub:
	id       string
	style    ParentStyle
	stateful bool
}

pub struct DivPlan implements Owned {
pub:
	div            Div
	child          ScrollbarElement
	track_handles  []ScrollHandle
	overflow       ?ScrollAxes
	padding_bottom ?f32
	padding_right  ?f32
}

pub fn custom_scrollbars(mut cache StateCache, div Div, config Scrollbars, caller &string, rem f32, host &HostOwner) DivPlan {
	state := get_scrollbar_state(mut cache, config, &div.style, caller, rem, host)
	defer { drop_owned(state) }
	if div.stateful { return render_scrollbar(&state, div) }
	// We know this ID stays consistent as long as the element is rendered for
	// consecutive frames, which is sufficient for our use case here
	return render_scrollbar(&state, Div{ id: 'track-scroll-${state.wrapper_id}', style: div.style, stateful: true })
}

pub fn vertical_scrollbar_for(mut cache StateCache, div Div, handle &ScrollHandle, caller &string, rem f32, host &HostOwner) DivPlan {
	mut config := new_scrollbars(.vertical)
	config.tracked_scroll_handle(handle)
	config.ensure_id(caller.clone())
	return custom_scrollbars(mut cache, div, config, caller, rem, host)
}

pub fn render_scrollbar(state &State, div Div) DivPlan {
	handle := state.scroll_handle()
	defer { drop_owned(handle) }
	max_offset := handle.max_offset()
	guard := state.owner.get().borrow_mut()
	mut tracked := []ScrollHandle{}
	mut overflow := ?ScrollAxes(none)
	if !guard.data.manually_added {
		tracked << handle.clone()
		overflow = guard.data.visible_axes()
	}
	bottom := guard.data.space_to_reserve_for(.horizontal, max_offset)
	right := guard.data.space_to_reserve_for(.vertical, max_offset)
	drop_owned(guard)
	return DivPlan{ div: div, child: state.render(), track_handles: tracked, overflow: overflow, padding_bottom: bottom, padding_right: right }
}
