// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc

// These adapters must be plain, noncapturing native functions. Retained owning
// environments are represented by Owned*Callback and never by V closure storage.
@[unsafe]
pub fn (mut app App) set_window_builder(builder fn (WindowHandle, WindowOptions, mut App) !Window) {
	app.window_new = builder
}

@[unsafe]
pub fn (mut app App) set_default_colors(factory fn () GlobalColors) { app.colors_default = factory }

struct TooltipCallbackCore implements Owned, Drop {
mut:
	callback []OwnedTooltipCallback
}

pub struct SharedTooltipCallback implements Owned, IClone, Drop {
	core arc.Arc[TooltipCallbackCore]
}

@[markused]
fn (mut core TooltipCallbackCore) drop() { core.callback.clear() }

@[markused]
pub fn (mut callback SharedTooltipCallback) drop() { callback.core.drop() }

pub fn (callback &SharedTooltipCallback) clone() SharedTooltipCallback {
	return SharedTooltipCallback{ core: callback.core.clone() }
}

pub fn new_tooltip(view Entity, mouse_position Point, callback OwnedTooltipCallback) AnyTooltip {
	return AnyTooltip{ view: view, mouse_position: mouse_position, shared_callback: [SharedTooltipCallback{ core: arc.new(TooltipCallbackCore{ callback: [callback] }) }] }
}

pub fn (tooltip &AnyTooltip) clone() AnyTooltip { return clone_tooltip(tooltip) }

pub fn (tooltip &AnyTooltip) check_visible(bounds Bounds, mut window Window, mut app App) bool {
	if tooltip.shared_callback.len == 0 {
		return tooltip.check_visible_and_update(bounds, mut window, mut app)
	}
	core := tooltip.shared_callback[0].core.get()
	return core.callback[0].invoke(bounds, mut window, mut app)
}

pub fn (drag &AnyDrag) external_payload(mut window Window, mut app App) ?string {
	if drag.owned_external_payload.len > 0 {
		return drag.owned_external_payload[0].invoke(mut window, mut app)
	}
	return drag.external_payload_source(mut window, mut app)
}

// The native adapter returns the complete Window diagnostic JSON object.
@[unsafe]
pub fn (mut app App) set_window_debug(debug fn (&Window) string) { app.window_debug = debug }
