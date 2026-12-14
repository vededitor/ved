// SPDX-License-Identifier: GPL-3.0-or-later
module uiindentguides

import sync.arc

struct GuideStorage {
	values []RenderedIndentGuide
}

struct HitboxStorage {
	values []Hitbox
}

pub struct IndentGuidesElement implements Owned {
	colors      IndentGuideColors
	storage     arc.Arc[GuideStorage]
	click       arc.Arc[ClickCallback]
	interactive bool
}

pub struct PrepaintState implements Owned {
pub:
	interactive bool
mut:
	hitboxes arc.Arc[HitboxStorage] = arc.new(HitboxStorage{})
	click    arc.Arc[ClickCallback] = arc.new(ClickCallback(MissingProviders{}))
}

pub fn (element &'a IndentGuidesElement) guides['a]() &'a []RenderedIndentGuide {
	return &element.storage.get().values
}

pub fn (element &IndentGuidesElement) id() ?ElementId { return none }

pub fn (element &IndentGuidesElement) source_location() ?SourceLocation { return none }

pub fn (element &IndentGuidesElement) request_layout(window &Window) u64 {
	return window.api.get().request_layout(LayoutRequest{ default_style: true, children: []u64{} })
}

pub fn (element &IndentGuidesElement) prepaint(window &Window) PrepaintState {
	if !element.interactive { return PrepaintState{} }
	mut hitboxes := []Hitbox{}
	for guide in element.storage.get().values {
		bounds := guide.hitbox or { guide.bounds }
		hitboxes << window.api.get().insert_hitbox(bounds, .normal)
	}
	return PrepaintState{ interactive: true, hitboxes: arc.new(HitboxStorage{hitboxes}), click: element.click.clone() }
}

pub fn (state &PrepaintState) hitbox_count() int {
	return if state.interactive { state.hitboxes.get().values.len } else { 0 }
}

pub fn (element &IndentGuidesElement) paint(prepaint &PrepaintState, window &Window) {
	api := window.api.get()
	current_view := api.current_view()
	if !prepaint.interactive {
		for guide in element.storage.get().values {
			color := if guide.is_active { element.colors.active } else { element.colors.default }
			api.paint_quad(api.pixel_snap_bounds(guide.bounds), color)
		}
		return
	}
	api.on_mouse_down(MouseDownHandler{ hitboxes: prepaint.hitboxes.clone(), guides: element.storage.clone(), click: prepaint.click.clone() })
	mut hovered_id := ?u64(none)
	for i, hitbox in prepaint.hitboxes.get().values {
		api.set_cursor_style(.pointing_hand, hitbox)
		guide := &element.storage.get().values[i]
		mut color := element.colors.default
		if api.is_hovered(hitbox.id) {
			hovered_id = hitbox.id
			color = element.colors.hover
		} else if guide.is_active {
			color = element.colors.active
		}
		api.paint_quad(api.pixel_snap_bounds(guide.bounds), color)
	}
	api.on_mouse_move(MouseMoveHandler{
		previous_hovered: hovered_id
		hitboxes:         prepaint.hitboxes.clone()
		current_view:     current_view
	})
}

pub struct MouseDownHandler implements Owned {
	hitboxes arc.Arc[HitboxStorage] = arc.new(HitboxStorage{})
	guides   arc.Arc[GuideStorage] = arc.new(GuideStorage{})
	click    arc.Arc[ClickCallback] = arc.new(ClickCallback(MissingProviders{}))
}

pub fn (handler &MouseDownHandler) dispatch(event MouseDownEvent, phase DispatchPhase, window &Window) {
	if phase != .bubble || event.button != .left { return }
	api := window.api.get()
	mut active := ?int(none)
	for i, hitbox in handler.hitboxes.get().values {
		if api.is_hovered(hitbox.id) {
			active = i
			break
		}
	}
	index := active or { return }
	layout := &handler.guides.get().values[index].layout
	handler.click.get().click(layout, window)
	api.stop_propagation()
	api.prevent_default()
}

pub struct MouseMoveHandler implements Owned {
	previous_hovered ?u64
	hitboxes         arc.Arc[HitboxStorage] = arc.new(HitboxStorage{})
	current_view     u64
}

pub fn (handler &MouseMoveHandler) dispatch(_ MouseMoveEvent, phase DispatchPhase, window &Window) {
	api := window.api.get()
	mut hovered := ?u64(none)
	for hitbox in handler.hitboxes.get().values {
		if api.is_hovered(hitbox.id) {
			hovered = hitbox.id
			break
		}
	}
	if phase == .capture {
		// If the hovered hitbox has changed, we need to re-paint the indent guides.
		if previous := handler.previous_hovered {
			if current := hovered {
				if previous != current { api.notify(handler.current_view) }
			} else {
				api.notify(handler.current_view)
			}
		} else if hovered != none {
			api.notify(handler.current_view)
		}
	}
}
