// SPDX-License-Identifier: Apache-2.0
module x11client

import math

pub fn mode_refresh_rate(mode ModeInfo) u64 { return mode_refresh_rate_logged(mode, &Host{}) }

fn mode_refresh_rate_logged(mode ModeInfo, h &Host) u64 {
	if mode.dot_clock == 0 || mode.htotal == 0 || mode.vtotal == 0 { return 16_000 }
	millihertz := u64(mode.dot_clock) * 1000 / (u64(mode.htotal) * u64(mode.vtotal))
	if millihertz == 0 { panic('attempt to divide by zero in X11 mode_refresh_rate') }
	micros := 1_000_000_000 / millihertz
	h.log(.info, 'Refreshing every ' + (micros / 1000).str() + 'ms')
	return micros
}

pub fn fp3232_to_f32(value Fp3232) f32 {
	return f32(value.integral) + f32(value.frac) / f32(u32(0xffffffff))
}

pub fn is_pointer_device(t DeviceType) bool { return t == .slave_pointer }

pub fn scroll_data_to_axis_state(data ScrollData, old ?ScrollAxisState) ScrollAxisState {
	mut previous := ?f32(none)
	if value := old { previous = value.scroll_value }
	return ScrollAxisState{ valuator_number: data.number, multiplier: scroll_lines / fp3232_to_f32(data.increment), scroll_value: previous }
}

pub fn current_pointer_device_states(connection &Native, h &Host, preserve &map[u16]PointerDeviceState) Pointers {
	reply := query(h, Request{ op: .query_devices, handles: [clone_native(connection)], ids: [u64(xinput_all_devices)] }) or {
		h.log(.error, 'Failed to query XInput devices: ' + err.msg())
		return Pointers{}
	}
	mut values := map[u16]PointerDeviceState{}
	for info in reply.devices {
		if !is_pointer_device(info.device_type) { continue }
		mut horizontal := ?ScrollData(none)
		mut vertical := ?ScrollData(none)
		for i := info.scroll.len - 1; i >= 0; i-- {
			data := info.scroll[i]
			if data.horizontal {
				if horizontal == none { horizontal = data }
			} else {
				if vertical == none { vertical = data }
			}
		}
		if horizontal == none && vertical == none { continue }
		mut old_h := ?ScrollAxisState(none)
		mut old_v := ?ScrollAxisState(none)
		if info.device_id in preserve {
			old := preserve[info.device_id]
			old_h = old.horizontal
			old_v = old.vertical
		}
		mut pointer := PointerDeviceState{}
		if data := horizontal { pointer.horizontal = scroll_data_to_axis_state(data, old_h) }
		if data := vertical { pointer.vertical = scroll_data_to_axis_state(data, old_v) }
		values[info.device_id] = pointer
	}
	if values.len == 0 { h.log(.error, 'Found no xinput mouse pointers.') }
	return Pointers{ values: values, valid: true }
}

pub fn reset_all_pointer_device_scroll_positions(mut state State) {
	for id, ptr in state.pointers {
		mut p := ptr
		reset_pointer_device_scroll_positions(mut p)
		state.pointers[id] = p
	}
}

pub fn reset_pointer_device_scroll_positions(mut p PointerDeviceState) {
	p.horizontal.scroll_value = none
	p.vertical.scroll_value = none
}

pub fn get_axis_scroll_delta_and_update_state(event &Event, mut axis ScrollAxisState, h &Host) ?f32 {
	number := axis.valuator_number or { return none }
	index := valuator_axis_index(&event.valuator_mask, number) or { return none }
	if index >= event.axis_values.len {
		h.log(.error, 'Encountered invalid XInput valuator_mask, scrolling may not work properly.')
		return none
	}
	new_scroll := fp3232_to_f32(event.axis_values[index])
	mut delta := ?f32(none)
	if old := axis.scroll_value { delta = (old - new_scroll) * axis.multiplier }
	axis.scroll_value = new_scroll
	return delta
}

// Dependency helper get_valuator_axis_index is small enough to retain locally.
pub fn valuator_axis_index(mask &[]u32, number u16) ?int {
	word := int(number) / 32
	bit := int(number) % 32
	if word >= mask.len || mask[word] & (u32(1) << bit) == 0 { return none }
	mut result := 0
	for i := 0; i < int(number); i++ { if mask[i / 32] & (u32(1) << (i % 32)) != 0 { result++ } }
	return result
}

pub fn get_scroll_delta_and_update_state(mut pointer PointerDeviceState, event &Event, h &Host) ?Point {
	x := get_axis_scroll_delta_and_update_state(event, mut pointer.horizontal, h)
	y := get_axis_scroll_delta_and_update_state(event, mut pointer.vertical, h)
	if x != none || y != none { return Point{ x: x or { f32(0) }, y: y or { f32(0) } } }
	return none
}

pub fn make_scroll_wheel_event(position Point, delta Point, modifiers Modifiers) Input {
	return Input{
		kind:      .scroll
		position:  position
		delta:     if modifiers.shift {
			Point{ x: delta.y, y: 0 }
		} else {
			delta
		}
		modifiers: modifiers
		phase:     .moved
	}
}

pub fn get_dpi_factor(width_px u32, height_px u32, width_mm u64, height_mm u64) f32 {
	ppmm := math.sqrt(f64(width_px) * f64(height_px) / (f64(width_mm) * f64(height_mm)))
	quantized := math.round(ppmm * (12.0 * 25.4 / 96.0)) / 12.0
	// Rust f64::max selects its non-NaN argument.
	factor := if math.is_nan(quantized) || quantized < 1.0 { 1.0 } else { quantized }
	valid := if factor <= 20.0 { factor } else { 1.0 }
	if valid_scale_factor(f32(valid)) { return f32(valid) }
	default_log(.warn, 'Calculated DPI factor ' + valid.str() + ' is invalid, using 1.0')
	return 1
}

pub fn valid_scale_factor(value f32) bool {
	return value >= f32(1.1754943508222875e-38) && value <= f32(3.4028234663852886e38)
}

pub fn get_scale_factor(connection &Native, database &Native, screen_index int, h &Host) f32 {
	env := query(h, Request{ op: .env_var, texts: [gpui_x11_scale_factor_env] }) or { Reply{} }
	if env.texts.len > 0 {
		value := env.texts[0].clone()
		if value.to_lower() == 'randr' {
			if scale := get_randr_scale_factor(connection, screen_index, h) {
				h.log(.info, 'Using RandR scale factor from ' + gpui_x11_scale_factor_env + '=randr: ' + display_f32(scale, h))
				return scale
			}
			h.log(.warn, 'Failed to calculate RandR scale factor, falling back to default')
			return 1
		}
		if value.len > 0 {
			parsed := query(h, Request{ op: .parse_rust_f32, texts: [value.clone()] }) or { panic('missing Rust f32 parser: ' + err.msg()) }
			if !parsed.bool_value {
				panic('`' + gpui_x11_scale_factor_env + '` must be a positive number or `randr`. Got `' + value + '`')
			}
			scale := parsed.float_value
			if !valid_scale_factor(scale) {
				panic('`' + gpui_x11_scale_factor_env + '` must be a positive normal number or `randr`. Got `' + value + '`')
			}
			h.log(.info, 'Using scale factor from ' + gpui_x11_scale_factor_env + ': ' + display_f32(scale, h))
			return scale
		}
	}
	dpi := query(h, Request{
		op:      .resource_float
		handles: [clone_native(database)]
		texts:   [
			'Xft.dpi',
			'Xft.dpi',
		]
	}) or { Reply{} }
	if dpi.bool_value {
		scale := dpi.float_value / 96
		h.log(.info, 'Using scale factor from Xft.dpi: ' + display_f32(scale, h))
		return scale
	}
	if scale := get_randr_scale_factor(connection, screen_index, h) {
		h.log(.info, 'Using RandR scale factor: ' + display_f32(scale, h))
		return scale
	}
	h.log(.info, 'Using default scale factor: 1.0')
	return 1
}

pub fn get_randr_scale_factor(connection &Native, screen_index int, h &Host) ?f32 {
	setup := query(h, Request{ op: .setup, handles: [clone_native(connection)] }) or { return none }
	if screen_index < 0 || screen_index >= setup.screens.len { return none }
	root := setup.screens[screen_index].root
	version := query(h, Request{
		op:      .randr_version
		handles: [clone_native(connection)]
		ids:     [
			u64(1),
			6,
		]
	}) or { return none }
	if version.major < 1 || (version.major == 1 && version.minor < 5) {
		return legacy_get_randr_scale_factor(connection, root, h)
	}
	monitors := query(h, Request{ op: .randr_monitors, handles: [clone_native(connection)], ids: [u64(root)], bool_value: true }) or { return none }
	mut fallback := ?f32(none)
	for m in monitors.monitors {
		if m.width_mm == 0 || m.height_mm == 0 { continue }
		scale := get_dpi_factor(m.width, m.height, m.width_mm, m.height_mm)
		if m.primary { return scale }
		if fallback == none { fallback = scale }
	}
	return fallback
}

fn crtc_request(connection &Native, id u32, h &Host) !Native {
	return acquire(h, Request{
		op:      .randr_crtc_request
		handles: [clone_native(connection)]
		ids:     [
			u64(id),
			0,
		]
	})
}

fn crtc_reply(cookie &Native, h &Host) !CrtcInfo {
	r := query(h, Request{ op: .randr_crtc_reply, handles: [clone_native(cookie)] })!
	return r.crtc.clone()
}

fn output_request(connection &Native, id u32, h &Host) !Native {
	return acquire(h, Request{
		op:      .randr_output_request
		handles: [clone_native(connection)]
		ids:     [
			u64(id),
			0,
		]
	})
}

fn output_reply(cookie &Native, h &Host) !OutputInfo {
	r := query(h, Request{ op: .randr_output_reply, handles: [clone_native(cookie)] })!
	return r.output
}

pub fn legacy_get_randr_scale_factor(connection &Native, root u32, h &Host) ?f32 {
	primary := query(h, Request{ op: .randr_output_primary, handles: [clone_native(connection)], ids: [u64(root)] }) or { return none }
	if primary.ids.len == 0 { return none }
	primary_id := u32(primary.ids[0])
	cookie := output_request(connection, primary_id, h) or { return none }
	info := output_reply(&cookie, h) or { return none }
	if info.connected && info.mm_width > 0 && info.mm_height > 0 && info.crtc != 0 {
		crtc_cookie := crtc_request(connection, info.crtc, h) or { return none }
		crtc := crtc_reply(&crtc_cookie, h) or { return none }
		if crtc.width > 0 && crtc.height > 0 {
			return get_dpi_factor(crtc.width, crtc.height, info.mm_width, info.mm_height)
		}
	}
	resources := query(h, Request{ op: .randr_resources, handles: [clone_native(connection)], ids: [u64(root)] }) or { return none }
	mut cookies := []Native{}
	for id in resources.ids {
		v := crtc_request(connection, u32(id), h) or { continue }
		cookies << v
	}
	mut crtcs := map[u32]CrtcInfo{}
	mut valid_outputs := []u32{}
	mut output_insertions := []u32{}
	mut output_batches := []int{}
	mut crtc_insertions := []u32{}
	for c in cookies {
		crtc := crtc_reply(&c, h) or { continue }
		if crtc.width == 0 || crtc.height == 0 || crtc.outputs.len == 0 { continue }
		output_batches << crtc.outputs.len
		output_insertions << crtc.outputs.clone()
		crtc_insertions << crtc.id
		for id in crtc.outputs { if id !in valid_outputs { valid_outputs << id } }
		crtcs[crtc.id] = crtc.clone()
	}
	if valid_outputs.len == 0 { return none }
	mut output_cookies := []Native{}
	output_order := rust_collection_order(&output_insertions, &output_batches, 'std::collections::HashSet<Output>', h)
	for id in output_order.values {
		v := output_request(connection, id, h) or { continue }
		output_cookies << v
	}
	mut outputs := map[u32]OutputInfo{}
	for c in output_cookies {
		r := output_reply(&c, h) or { continue }
		outputs[r.id] = r
	}
	mut fallback := ?f32(none)
	crtc_order := rust_collection_order(&crtc_insertions, &[]int{}, 'collections::FxHashMap<Crtc,GetCrtcInfoReply>', h)
	for crtc_id in crtc_order.values {
		crtc := crtcs[crtc_id].clone()
		for id in crtc.outputs {
			if id in outputs {
				out := outputs[id]
				if !out.connected || out.mm_width == 0 || out.mm_height == 0 { continue }
				scale := get_dpi_factor(crtc.width, crtc.height, out.mm_width, out.mm_height)
				if id != primary_id && fallback == none { fallback = scale }
			}
		}
	}
	return fallback
}

pub fn xkb_state_for_key_event(xkb &Native, event_state u16, h &Host) Native {
	r := query(h, Request{ op: .xkb_snapshot, handles: [clone_native(xkb)] }) or { panic(err.msg()) }
	created := acquire(h, Request{ op: .xkb_new_state, handles: [clone_native(xkb)] }) or { panic(err.msg()) }
	mask := r.masks
	depressed := u32(event_state & 0xff) & ~(mask.latched_mods | mask.locked_mods)
	logged_effect(h, Request{ op: .xkb_update_mask, handles: [clone_native(&created)], masks: XkbMasks{ depressed_mods: depressed, latched_mods: mask.latched_mods, locked_mods: mask.locked_mods, depressed_layout: mask.depressed_layout, latched_layout: mask.latched_layout, locked_layout: mask.locked_layout } }, 'XKB update mask')
	return clone_native(&created)
}

pub fn rust_f32_to_u32(value f32) u32 {
	if math.is_nan(value) || value <= 0 { return 0 }
	if f64(value) >= 4294967295.0 { return 0xffffffff }
	return u32(value)
}

fn spot(bounds Bounds) [2]i64 {
	return [i64(i16(rust_f32_to_u32(bounds.origin.x + bounds.width))),
		i64(i16(rust_f32_to_u32(bounds.origin.y + bounds.height)))]!
}

pub struct IdOrder implements Owned {
pub:
	values []u32
}

fn rust_collection_order(ids &[]u32, batches &[]int, kind string, h &Host) IdOrder {
	mut keys := []u64{}
	for id in ids { keys << u64(id) }
	mut groups := []i64{}
	for count in batches { groups << i64(count) }
	reply := query(h, Request{ op: .rust_collection_order, ids: keys.clone(), ints: groups.clone(), texts: [kind] }) or { panic('missing Rust collection iteration adapter: ' + err.msg()) }
	mut result := []u32{}
	for value in reply.ids {
		id := u32(value)
		if id !in ids || id in result { panic('invalid Rust collection iteration order') }
		result << id
	}
	mut unique := []u32{}
	for id in ids { if id !in unique { unique << id } }
	if result.len != unique.len { panic('incomplete Rust collection iteration order') }
	return IdOrder{ values: result }
}
