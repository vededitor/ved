// SPDX-License-Identifier: Apache-2.0
module macoswindow

import json2

pub struct ViewFrameDebug {
pub:
	kind     string = 'CADisplayLink'
	attached bool
	active   bool
	paused   bool
	woken    bool
}

pub struct LayerDebug {
pub:
	drawable_size  []f64
	contents_scale f64
}

pub fn debug_state(window &WindowRef) !string {
	core := window.core.get()
	id := window_id(window)
	frame := native_rect(&core.runtime, id, 'frame')!
	window_number := native_integer(&core.runtime, id, 'windowNumber')!
	occlusion := native_boolean(&core.runtime, id, 'occlusionState.Visible')!
	visible := native_boolean(&core.runtime, id, 'isVisible')!
	key := native_boolean(&core.runtime, id, 'isKeyWindow')!
	main := native_boolean(&core.runtime, id, 'isMainWindow')!
	miniaturized := native_boolean(&core.runtime, id, 'isMiniaturized')!
	active_space := native_boolean(&core.runtime, id, 'isOnActiveSpace')!
	backing_scale := native_number(&core.runtime, id, 'backingScaleFactor')!
	display_ids := display(window)!
	mut screen_json := 'null'
	if display_ids.len > 0 { screen_json = display_ids[0].str() }
	layer_json := debug_layer_json(make_backing_layer(window)!, &core.runtime)!
	mut kind := FrameKind.display_link
	mut installed := false
	mut activated := false
	mut cursor := CursorStyle.arrow
	mut cursor_visible := true
	mut last_visibility := ?WindowVisibility(none)
	rlock core.state {
		kind = core.state.frame_kind
		installed = core.state.callbacks[int(CallbackKind.request_frame)].values.len > 0
		activated = core.state.activated_least_once
		cursor = core.state.cursor
		if core.state.cursor_visible.len > 0 {
			cursor_visible = core.state.cursor_visible[0].load()
		}
		last_visibility = core.state.last_visibility
	}
	source_json := debug_frame_source_json(frame_owners(window), window, kind)!
	transaction := renderer_call(window, 'presents_with_transaction', []bool{}, Size{})!
	mut visibility_json := 'null'
	if last := last_visibility {
		visibility_json = json2.encode(if last == .visible { 'Visible' } else { 'Hidden' })
	}
	frame_json := json2.encode([frame.origin.x, frame.origin.y, frame.size.width, frame.size.height])
	cursor_json := json2.encode(cursor.str())
	return '{"window_number":${window_number},"occlusion_state_visible":${occlusion},"is_visible":${visible},"is_key_window":${key},"is_main_window":${main},"is_miniaturized":${miniaturized},"is_on_active_space":${active_space},"screen_display_id":${screen_json},"frame":${frame_json},"backing_scale_factor":${backing_scale},"frame_source":${source_json},"renderer":{"presents_with_transaction":${transaction.boolean},"layer":${layer_json}},"request_frame_callback_installed":${installed},"last_reported_visibility":${visibility_json},"activated_at_least_once":${activated},"cursor":{"cached_style":${cursor_json},"cached_visible":${cursor_visible}}}'
}

fn debug_layer_json(layers []NativeHandle, runtime &Runtime) !string {
	defer { drop_owned(layers) }
	if layers.len == 0 { return 'null' }
	drawable := host_call(runtime, NativeCall{ target: layers[0].id, name: 'drawableSize' })!
	contents_scale := native_number(runtime, layers[0].id, 'contentsScale')!
	return json2.encode(LayerDebug{
		drawable_size:  [drawable.size.width, drawable.size.height]
		contents_scale: contents_scale
	})
}

fn debug_frame_source_json(frames []NativeHandle, window &WindowRef, kind FrameKind) !string {
	defer { drop_owned(frames) }
	if frames.len == 0 { return '{"kind":"CVDisplayLink","attached":false}' }
	debug := invoke(window, NativeCall{ domain: .display_link, target: frames[0].id, name: 'debug_state' })!
	if kind == .view {
		if debug.flags.len != 4 {
			return error('view display-link debug adapter must provide attached/active/paused/woken')
		}
		return json2.encode(ViewFrameDebug{ attached: debug.flags[0], active: debug.flags[1], paused: debug.flags[2], woken: debug.flags[3] })
	}
	return debug.text.clone()
}
