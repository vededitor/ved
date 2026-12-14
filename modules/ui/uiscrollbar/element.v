// SPDX-License-Identifier: GPL-3.0-or-later
module uiscrollbar

import math

pub struct ScrollbarElement implements Owned {
pub:
	origin Point
	state  State
}

pub struct LayoutRequest {
pub:
	absolute    bool
	full_width  bool
	full_height bool
	inset       Edges
}

pub enum PaintKind {
	push_mask
	pop_mask
	quad
	cursor
	window_cursor
}

pub struct PaintOp {
pub:
	kind         PaintKind
	bounds       Bounds
	corners      Corners
	background   Color
	borders      Edges
	border_color Color
	hitbox       u64
}

pub struct PaintPlan implements Owned {
pub:
	ops      []PaintOp
	handlers []EventHandler
}

pub fn (state &State) render() ScrollbarElement { return ScrollbarElement{ state: state.clone() } }

pub fn (state &State) compute(scroll_offset Point) ScrollbarElement {
	return ScrollbarElement{ origin: scroll_offset.negated(), state: state.clone() }
}

pub fn (element &ScrollbarElement) id() string { return 'scrollbar_animation-${element.state.id}' }

pub fn (element &ScrollbarElement) source_location() ?string { return none }

pub fn (element &ScrollbarElement) request_layout() u64 {
	host := element.state.owner.get().host.get()
	return host.request_layout(&host.native, LayoutRequest{ absolute: true, full_width: true, full_height: true })
}

pub fn (element &ScrollbarElement) prepaint(bounds Bounds, input &FrameInput) ?PrepaintFrame {
	state := &element.state
	first := state.owner.get().borrow_mut()
	disabled := first.data.disabled()
	drop_owned(first)
	if disabled { return none }
	host := state.owner.get().host.get()
	handle := state.scroll_handle()
	defer { drop_owned(handle) }
	max_offset := handle.max_offset()
	offset := handle.offset()
	viewport := handle.viewport()
	guard := state.owner.get().borrow_mut()
	visibility := guard.data.visibility
	style := guard.data.style
	track_color := guard.data.track_color
	drop_owned(guard)
	ranges := thumb_ranges(visibility, max_offset, viewport.size, offset)
	width := style.to_pixels()
	additional_padding := if ranges.len == 2 { width } else { f32(0) }
	mut thumbs := []ScrollbarLayout{}
	for range in ranges {
		axis := range.axis
		thickness := width + if style == .regular { 2 * scrollbar_padding } else { f32(0) }
		track_size := bounds.size.with_along(axis.inverse(), thickness)
		track_origin := if axis == .horizontal {
			Point{bounds.origin.x, bounds.origin.y + bounds.size.height - track_size.height}
		} else {
			Point{bounds.origin.x + bounds.size.width - track_size.width, bounds.origin.y}
		}
		track := Bounds{ origin: element.origin.add(track_origin), size: track_size }
		has_border := if colors := track_color { colors.has_border } else { false }
		// Rounded style needs a bit of padding, whereas for editor scrollbars,
		// we want the full length of the track
		container := if style == .regular {
			track.dilate(-scrollbar_padding)
		} else if has_border {
			track.extend(if axis == .horizontal {
				Edges{ top: -border_width }
			} else {
				Edges{ left: -border_width }
			})
		} else {
			track
		}
		space := container.size.along(axis) - additional_padding
		thumb_offset := range.start * space
		thumb_end := range.end * space
		thumb := Bounds{ origin: container.origin.with_along(axis, container.origin.along(axis) + thumb_offset), size: container.size.with_along(axis, thumb_end - thumb_offset) }
		needs_track := range.reserved.needs_scroll_track()
		hit_bounds := if needs_track {
			if has_border && style == .editor { track } else { container }
		} else {
			thumb
		}
		hit := Hitbox{ id: host.insert_hitbox(&host.native, hit_bounds, .block_mouse_except_scroll), bounds: hit_bounds }
		mut config := ?TrackConfig(none)
		if colors := track_color {
			if needs_track { config = TrackConfig{track, colors} }
		}
		thumbs << ScrollbarLayout{ thumb_bounds: thumb, track_bounds: container, cursor_hitbox: hit, reserved_space: range.reserved, track_config: config, axis: axis }
	}
	prepaint := PrepaintState{ thumbs: thumbs, position: Position{offset, max_offset}, parent_bounds_hitbox: Hitbox{ id: host.insert_hitbox(&host.native, bounds, .normal), bounds: bounds } }
	mut effects := Effects{}
	mut next := state.owner.get().borrow_mut()
	if prepaint.should_show_scrollbars(&next.data.last_prepaint, next.data.reveal_policy) {
		next.data.show_scrollbars(mut effects)
	}
	drop_owned(next)
	state.execute(effects)
	animation_guard := state.owner.get().borrow_mut()
	animation := animation_guard.data.show_state.animation_state()
	keep_track := if color := animation_guard.data.track_color { color.has_border } else { false }
	drop_owned(animation_guard)
	mut fade := ?f32(none)
	mut next_time := ?f64(none)
	mut request_animation := false
	if animate := animation {
		if animate.stale {
			fade = f32(1)
		} else {
			if input.reduce_motion {
				mut update := state.owner.get().borrow_mut()
				update.data.show_state = update.data.show_state.set_delta(1, keep_track)
				drop_owned(update)
				fade = if animate.showing { f32(0) } else { f32(1) }
			} else {
				previous := input.previous_animation_ms or { input.now_ms }
				delta := f32(math.min(1, f64(animate.current_delta) + (input.now_ms - previous) / animate.duration_ms))
				mut update := state.owner.get().borrow_mut()
				update.data.show_state = update.data.show_state.set_delta(delta, keep_track)
				drop_owned(update)
				host.request_animation(&host.native)
				request_animation = true
				fade = host.ease_in_out(if animate.showing {
					1 - animate.current_delta
				} else {
					animate.current_delta
				})
				next_time = input.now_ms
			}
		}
	}
	return PrepaintFrame{ state: prepaint, fade: fade, next_animation_ms: next_time, request_animation: request_animation }
}

pub fn (element &ScrollbarElement) paint(bounds Bounds, frame PrepaintFrame, theme Theme) PaintPlan {
	defer { drop_owned(frame) }
	state := &element.state
	host := state.owner.get().host.get()
	guard := state.owner.get().borrow_mut()
	visible := guard.data.visible()
	thumb_state := guard.data.thumb_state
	style := guard.data.style
	radii := guard.data.track_corner_radii
	drop_owned(guard)
	phase := if visible && thumb_state.is_dragging() {
		DispatchPhase.capture
	} else {
		DispatchPhase.bubble
	}
	mut ops := []PaintOp{}
	ops << PaintOp{ kind: .push_mask, bounds: Bounds{element.origin.add(bounds.origin), bounds.size} }
	if visible {
		for i in 0 .. frame.state.thumbs.len {
			layout := &frame.state.thumbs[i]
			hovered := thumb_state.kind == .hover && thumb_state.axis == layout.axis
			base := if thumb_state.kind == .dragging && thumb_state.axis == layout.axis {
				theme.thumb_active
			} else if hovered {
				theme.thumb_hover
			} else {
				theme.thumb
			}
			blend := if config := layout.track_config {
				config.colors.background
			} else {
				theme.surface
			}
			blending := if hovered || layout.reserved_space.needs_scroll_track() {
				blend
			} else {
				host.color_min(blend, blend.alpha(0.7))
			}
			mut thumb_color := host.color_blend(blending, base)
			if !hovered {
				if fade := frame.fade { thumb_color = thumb_color.faded(fade) }
			}
			if track := layout.track_config {
				mut track_color := track.colors.background
				if fade := frame.fade {
					if !track.colors.has_border { track_color = track_color.faded(fade) }
				}
				corners := if layout.axis == .horizontal {
					Corners{ bottom_left: radii.bottom_left, bottom_right: radii.bottom_right }
				} else {
					Corners{ top_right: radii.top_right, bottom_right: radii.bottom_right }
				}
				// Quad radii are clamped to half the quad's size, so a thin track
				// can't follow a larger parent curve. Paint a quad thick enough
				// to hold the full radii and crop it back to the track.
				extension := f32(math.max(corners.largest() * 2 - track.bounds.size.along(layout.axis.inverse()), 0))
				painted := track.bounds.extend(if layout.axis == .horizontal {
					Edges{ top: extension }
				} else {
					Edges{ left: extension }
				})
				ops << PaintOp{ kind: .push_mask, bounds: track.bounds }
				ops << PaintOp{ kind: .quad, bounds: painted, corners: corners.clamped(painted.size), background: track_color }
				ops << PaintOp{ kind: .pop_mask }
				// Painted separately because the crop would remove a border on the extended quad.
				if track.colors.has_border {
					ops << PaintOp{
						kind:         .quad
						bounds:       track.bounds
						borders:      if layout.axis == .horizontal {
							Edges{ top: border_width }
						} else {
							Edges{ left: border_width }
						}
						border_color: theme.border_variant.opacity(0.6)
					}
				}
			}
			corners := if style == .regular {
				half := f32(math.min(layout.thumb_bounds.size.width, layout.thumb_bounds.size.height)) / 2
				Corners{half, half, half, half}
			} else {
				Corners{}
			}
			ops << PaintOp{ kind: .quad, bounds: layout.thumb_bounds, corners: corners, background: thumb_color }
			ops << PaintOp{ kind: if thumb_state.is_dragging() { .window_cursor } else { .cursor }, hitbox: layout.cursor_hitbox.id }
		}
	}
	mut update := state.owner.get().borrow_mut()
	for update.data.last_prepaint.len > 0 { drop_owned(update.data.last_prepaint.pop()) }
	update.data.last_prepaint << frame.state.clone()
	drop_owned(update)
	mut handlers := []EventHandler{}
	for kind in [EventKind.mouse_down, .scroll, .mouse_move, .mouse_up] {
		handlers << EventHandler{ state: state.clone(), kind: kind, capture_phase: phase }
	}
	ops << PaintOp{ kind: .pop_mask }
	return PaintPlan{ ops: ops, handlers: handlers }
}
