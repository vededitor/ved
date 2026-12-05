// SPDX-License-Identifier: Apache-2.0
module gpuitext

import sync.arc

struct TooltipBuilderData {
	builder TooltipBuilder
}

pub struct InteractiveText {
mut:
	element_id       ElementId
	text             StyledText
	click_listeners  []ClickListener
	hover_listeners  []HoverListener
	tooltip_builders []arc.Arc[TooltipBuilderData]
	tooltip_id       ?u64
	clickable_ranges []IndexRange
}

pub fn new_interactive_text(id ElementId, text StyledText) InteractiveText {
	return InteractiveText{ element_id: id, text: text }
}

pub fn (text InteractiveText) on_click(ranges []IndexRange, listener ClickListener) InteractiveText {
	mut result := text
	result.click_listeners = [listener]
	result.clickable_ranges = ranges
	return result
}

pub fn (text InteractiveText) on_hover(listener HoverListener) InteractiveText {
	mut result := text
	result.hover_listeners = [listener]
	return result
}

pub fn (text InteractiveText) tooltip(builder TooltipBuilder) InteractiveText {
	mut result := text
	result.tooltip_builders = [arc.new(TooltipBuilderData{builder})]
	return result
}

pub fn (text &InteractiveText) id() ?ElementId { return text.element_id }

pub fn (_ &InteractiveText) source_location() ?string { return none }

pub fn (_ &InteractiveText) a11y_role() ?AccessibilityRole { return .label }

pub fn (text &InteractiveText) write_a11y_info(mut node AccessibilityNode) {
	node.value = text.text.text.str()
}

pub fn (mut text InteractiveText) request_layout(mut host TextHost) LayoutId {
	return text.text.request_layout(mut host)
}

pub fn (mut text InteractiveText) prepaint(global_id ?ElementId, bounds Bounds, mut host InteractionHost) Hitbox {
	if id := global_id {
		state := host.interactive_state(id)
		if text.tooltip_builders.len > 0 {
			text.tooltip_id = host.set_tooltip_on_window(&state)
		} else {
			core := state.cell.get()
			lock core.state {
				core.state.long_press = false
				core.state.active_tooltip.clear()
			}
		}
	}
	text.text.prepaint(bounds)
	return host.insert_hitbox(bounds)
}

struct MouseDownHandler {
	layout TextLayout
	state  InteractiveTextState
	hitbox Hitbox
}

fn (handler &MouseDownHandler) handle(event MouseEvent, phase DispatchPhase, mut host InteractionHost) {
	if phase == .bubble && host.is_hovered(handler.hitbox) {
		index := handler.layout.index_for_position(event.position)
		if index.inside {
			core := handler.state.cell.get()
			lock core.state {
				core.state.mouse_down = index.index
			}
			host.refresh()
		}
	}
}

struct MouseUpHandler {
	layout           TextLayout
	state            InteractiveTextState
	hitbox           Hitbox
	ranges           []IndexRange
	mouse_down_index int
	listener         ClickListener
}

fn (handler &MouseUpHandler) handle(event MouseEvent, phase DispatchPhase, mut host InteractionHost) {
	if phase == .bubble && host.is_hovered(handler.hitbox) {
		index := handler.layout.index_for_position(event.position)
		if index.inside {
			for range_index, range in handler.ranges {
				if in_range(range, handler.mouse_down_index) && in_range(range, index.index) {
					handler.listener.click(range_index, mut host)
				}
			}
		}
		core := handler.state.cell.get()
		lock core.state {
			core.state.mouse_down = none
		}
		host.refresh()
	}
}

struct MouseMoveHandler {
	layout       TextLayout
	state        InteractiveTextState
	hitbox       Hitbox
	current_view u64
	listeners    []HoverListener
}

fn (handler &MouseMoveHandler) handle(event MouseEvent, phase DispatchPhase, mut host InteractionHost) {
	if phase == .bubble && host.is_hovered(handler.hitbox) {
		index := handler.layout.index_for_position(event.position)
		updated := if index.inside { ?int(index.index) } else { none }
		mut changed := false
		core := handler.state.cell.get()
		lock core.state {
			if core.state.hovered != updated {
				core.state.hovered = updated
				changed = true
			}
		}
		if changed {
			if handler.listeners.len > 0 { handler.listeners[0].hover(updated, event, mut host) }
			host.notify(handler.current_view)
		}
	}
}

pub struct TooltipResult {
pub:
	view      TooltipView
	hoverable bool
}

pub struct TooltipHandlers {
pub:
	tooltip_id ?u64
	state      InteractiveTextState
mut:
	builder arc.Arc[TooltipBuilderData]
	layout  TextLayout
	hitbox  Hitbox
}

pub fn (handlers &TooltipHandlers) build(mut host InteractionHost) ?TooltipResult {
	index := handlers.layout.index_for_position(host.mouse_position())
	if !index.inside { return none }
	view := handlers.builder.get().builder.build(index.index, mut host) or { return none }
	return TooltipResult{view, false}
}

pub fn (handlers &TooltipHandlers) hovered_during_prepaint(host &InteractionHost) bool {
	position := host.mouse_position()
	bounds := handlers.hitbox.bounds
	return handlers.layout.index_for_position(position).inside && position.x >= bounds.x && position.x <= bounds.x + bounds.width && position.y >= bounds.y && position.y <= bounds.y + bounds.height && handlers.state.mouse_down_index() == none
}

pub fn (handlers &TooltipHandlers) hovered(host &InteractionHost) bool {
	return handlers.layout.index_for_position(host.mouse_position()).inside && host.is_hovered(handlers.hitbox) && handlers.state.mouse_down_index() == none
}

pub fn (handlers &TooltipHandlers) set_long_press_active(active bool) {
	core := handlers.state.cell.get()
	lock core.state {
		core.state.long_press = active
	}
}

pub fn (handlers &TooltipHandlers) set_active_tooltip(view TooltipView) {
	core := handlers.state.cell.get()
	lock core.state {
		core.state.active_tooltip = [view]
	}
}

pub fn (mut text InteractiveText) paint(global_id ?ElementId, hitbox Hitbox, mut host InteractionHost, mut text_host TextHost) {
	id := global_id or { panic('InteractiveText requires a global element id') }
	current_view := host.current_view()
	layout := text.text.layout().clone()
	state := host.interactive_state(id)
	if text.click_listeners.len > 0 {
		listener := text.click_listeners.pop()
		index := layout.index_for_position(host.mouse_position())
		if index.inside {
			for range in text.clickable_ranges {
				if in_range(range, index.index) {
					host.set_cursor_pointing_hand(hitbox)
					break
				}
			}
		}
		if mouse_down := state.mouse_down_index() {
			ranges := text.clickable_ranges
			text.clickable_ranges = []IndexRange{}
			host.on_mouse_up(MouseUpHandler{layout.clone(), state.clone(), hitbox, ranges, mouse_down, listener})
		} else {
			host.on_mouse_down(MouseDownHandler{layout.clone(), state.clone(), hitbox})
			// The source drops this frame's click listener when only a down
			// handler is registered; a fresh listener arrives next frame.
			discard_click_listener(listener)
		}
	}
	mut listeners := []HoverListener{}
	if text.hover_listeners.len > 0 { listeners << text.hover_listeners.pop() }
	host.on_mouse_move(MouseMoveHandler{layout.clone(), state.clone(), hitbox, current_view, listeners})
	if text.tooltip_builders.len > 0 {
		host.register_tooltip(TooltipHandlers{ tooltip_id: text.tooltip_id, state: state.clone(), builder: text.tooltip_builders[0].clone(), layout: layout.clone(), hitbox: hitbox })
	}
	text.text.paint(mut text_host)
}

struct ClickOwner implements Owned {
	listener ClickListener
}

fn discard_click_listener(listener ClickListener) {
	owner := ClickOwner{listener}
	_ = owner
}
