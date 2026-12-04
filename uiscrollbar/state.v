// SPDX-License-Identifier: GPL-3.0-or-later
module uiscrollbar

import math
import sync
import sync.arc

struct StateData implements Owned {
mut:
	thumb_state           ThumbState
	notify_id             ?u64
	manually_added        bool
	scroll_handle         ScrollHandle
	show_behavior         ShowBehavior
	get_visibility        fn (&Host) ShowScrollbar = auto_visibility
	visibility            ReservedAxes
	track_color           ?TrackColors
	track_corner_radii    Corners
	reveal_policy         RevealPolicy
	show_state            VisibilityState
	style                 ScrollbarStyle
	mouse_in_parent       bool = true
	last_prepaint         []PrepaintState
	auto_hide             []Resource
	settings_subscription []Resource
	hide_pending          bool
	hide_generation       u64
}

enum EffectKind {
	notify_self
	notify_parent
	schedule
	offset
	drag_start
	drag_end
	cancel
}

struct Effect implements Owned {
	kind       EffectKind
	generation u64
	point      Point
	entity     u64
mut:
	resources []Resource
}

struct Effects implements Owned {
mut:
	items []Effect
}

fn take_config_handle(mut config Scrollbars, host &Host) ScrollHandle {
	if config.handles.len > 0 { return config.handles.pop() }
	return host.create_handle(&host.native)
}

pub fn new_from_config(config Scrollbars, radii Corners, host &HostOwner) State {
	mut config_owner := config
	h := host.get()
	wrapper_id := h.entity_id(&h.native)
	id := h.entity_id(&h.native)
	manual := config_owner.handles.len > 0
	handle := take_config_handle(mut config_owner, h)
	behavior := show_behavior_from_setting(config_owner.visibility_setting(h), h.system_auto_hide(&h.native))
	mut notify_id := ?u64(none)
	if config_owner.notify_content_flag { notify_id = config_owner.notify_entity or { wrapper_id } }
	mut colors := ?TrackColors(none)
	if color := config_owner.track_color { colors = TrackColors{color, config_owner.border} }
	owner := arc.new(StateCell{
		host: host.clone()
		data: StateData{
			notify_id:          notify_id
			manually_added:     manual
			scroll_handle:      handle
			show_behavior:      behavior
			get_visibility:     config_owner.get_visibility
			visibility:         config_owner.visibility
			track_color:        colors
			track_corner_radii: radii
			reveal_policy:      config_owner.reveal_policy_value
			show_state:         visibility_from_behavior(behavior)
			style:              config_owner.style_value
		}
	})
	mut cell := unsafe { owner.get() }
	cell.mutex.value = sync.new_mutex()
	cell.mutex.initialized = true
	state := State{ id: id, wrapper_id: wrapper_id, owner: owner }
	subscription := h.observe_settings(&h.native, SettingsCallback{ state: state.owner.downgrade(), id: id, wrapper_id: wrapper_id })
	mut guard := state.owner.get().borrow_mut()
	guard.data.settings_subscription << subscription
	drop_owned(guard)
	return state
}

fn (mut data StateData) set_visibility(visibility VisibilityState, mut effects Effects) {
	if data.show_state != visibility {
		data.show_state = visibility
		effects.items << Effect{ kind: .notify_self }
	}
}

fn (mut data StateData) cancel_hide(mut effects Effects) {
	data.hide_pending = false
	data.hide_generation++
	if data.auto_hide.len > 0 {
		mut values := []Resource{}
		values << data.auto_hide.pop()
		effects.items << Effect{ kind: .cancel, resources: values }
	}
}

fn (mut data StateData) schedule_auto_hide(mut effects Effects) {
	if !data.hide_pending && data.visible() && data.show_behavior == .autohide {
		data.hide_pending = true
		data.hide_generation++
		effects.items << Effect{ kind: .schedule, generation: data.hide_generation }
	}
}

fn (mut data StateData) restart_auto_hide(mut effects Effects) {
	data.cancel_hide(mut effects)
	data.schedule_auto_hide(mut effects)
}

fn (mut data StateData) show_scrollbars(mut effects Effects) {
	data.set_visibility(data.show_state.toggle_visible(data.show_behavior), mut effects)
	data.restart_auto_hide(mut effects)
}

fn (mut data StateData) set_show_behavior(behavior ShowBehavior, mut effects Effects) {
	if data.show_behavior != behavior {
		data.show_behavior = behavior
		visibility := if behavior == .autohide && data.visible() {
			data.show_state
		} else {
			visibility_from_behavior(behavior)
		}
		data.set_visibility(visibility, mut effects)
		data.restart_auto_hide(mut effects)
		effects.items << Effect{ kind: .notify_self }
	}
}

fn (state &State) execute(effects Effects) {
	mut pending := effects
	host := state.owner.get().host.get()
	for pending.items.len > 0 {
		mut effect := pending.items.pop_left()
		match effect.kind {
			.notify_self { host.notify(&host.native, state.id) }
			.notify_parent { host.notify(&host.native, effect.entity) }
			.offset {
				handle := state.scroll_handle()
				handle.set_offset(effect.point)
				drop_owned(handle)
			}
			.drag_start {
				handle := state.scroll_handle()
				handle.drag_started()
				drop_owned(handle)
			}
			.drag_end {
				handle := state.scroll_handle()
				handle.drag_ended()
				drop_owned(handle)
			}
			.cancel {
				for effect.resources.len > 0 { drop_owned(effect.resources.pop()) }
			}
			.schedule {
				mut tasks := []Resource{}
				tasks << host.schedule_hide(&host.native, hide_delay_ms, HideJob{ state: state.owner.downgrade(), host: state.owner.get().host.clone(), id: state.id, wrapper_id: state.wrapper_id, generation: effect.generation })
				mut guard := state.owner.get().borrow_mut()
				if guard.data.hide_pending && guard.data.hide_generation == effect.generation {
					guard.data.auto_hide << tasks.pop()
				}
				drop_owned(guard)
				drop_owned(tasks)
			}
		}
		drop_owned(effect)
	}
}

pub fn run_hide_job(job HideJob) {
	defer { drop_owned(job) }
	if owner := job.state.upgrade() {
		state := State{ id: job.id, wrapper_id: job.wrapper_id, owner: owner }
		mut effects := Effects{}
		mut guard := state.owner.get().borrow_mut()
		if guard.data.hide_pending && guard.data.hide_generation == job.generation {
			if guard.data.thumb_state.kind == .inactive {
				guard.data.set_visibility(visibility_for_autohide(), mut effects)
			}
			guard.data.cancel_hide(mut effects)
		}
		drop_owned(guard)
		state.execute(effects)
		drop_owned(state)
	} else {
		host := job.host.get()
		message := 'scrollbar entity was released before its timer completed'
		host.log_error(&host.native, &message)
	}
}

pub fn (state &State) settings_changed() {
	host := state.owner.get().host.get()
	guard := state.owner.get().borrow_mut()
	get_visibility := guard.data.get_visibility
	drop_owned(guard)
	behavior := show_behavior_from_setting(get_visibility(host), host.system_auto_hide(&host.native))
	state.set_show_behavior(behavior)
}

pub fn (state &State) set_show_behavior(behavior ShowBehavior) {
	mut effects := Effects{}
	mut guard := state.owner.get().borrow_mut()
	guard.data.set_show_behavior(behavior, mut effects)
	drop_owned(guard)
	state.execute(effects)
}

pub fn (state &State) show_scrollbars() {
	mut effects := Effects{}
	mut guard := state.owner.get().borrow_mut()
	guard.data.show_scrollbars(mut effects)
	drop_owned(guard)
	state.execute(effects)
}

pub fn (state &State) scroll_handle() ScrollHandle {
	guard := state.owner.get().borrow_mut()
	handle := guard.data.scroll_handle.clone()
	drop_owned(guard)
	return handle
}

fn (data &'a StateData) handle_to_track['a]() ?&'a ScrollHandle {
	if data.manually_added { return none }
	return &data.scroll_handle
}

fn (data &StateData) visible_axes() ?ScrollAxes {
	if data.visibility.x == .none {
		return if data.visibility.y == .none { ?ScrollAxes(none) } else { ScrollAxes.vertical }
	}
	return if data.visibility.y == .none { ScrollAxes.horizontal } else { ScrollAxes.both }
}

fn (data &StateData) space_to_reserve_for(axis Axis, max_offset Point) ?f32 {
	if !data.disabled() && data.visibility.along(axis).needs_space_reserved(max_offset.along(axis)) {
		return data.space_to_reserve()
	}
	return none
}

fn (data &StateData) space_to_reserve() f32 {
	return data.style.to_pixels() + 2 * scrollbar_padding
}

fn (mut data StateData) set_offset(offset Point, mut effects Effects) {
	effects.items << Effect{ kind: .offset, point: offset }
	data.notify_parent(mut effects)
	effects.items << Effect{ kind: .notify_self }
}

fn (data &StateData) is_dragging() bool { return data.thumb_state.is_dragging() }

fn (mut data StateData) set_dragging(axis Axis, offset f32, mut effects Effects) {
	data.set_thumb_state(ThumbState{ kind: .dragging, axis: axis, offset: offset }, mut effects)
	effects.items << Effect{ kind: .drag_start }
}

fn (mut data StateData) update_hovered_thumb(position Point, input &FrameInput, mut effects Effects) {
	mut thumb := ThumbState{}
	if data.last_prepaint.len > 0 {
		if layout := data.last_prepaint[0].thumb_for_position(position) {
			if input.hovered(layout.cursor_hitbox.id) {
				thumb = ThumbState{ kind: .hover, axis: layout.axis }
			}
		}
	}
	data.set_thumb_state(thumb, mut effects)
}

fn (mut data StateData) set_thumb_state(thumb ThumbState, mut effects Effects) {
	if data.thumb_state != thumb {
		if thumb.kind == .inactive {
			data.schedule_auto_hide(mut effects)
		} else {
			data.set_visibility(data.show_state.toggle_visible(data.show_behavior), mut effects)
			data.cancel_hide(mut effects)
		}
		data.thumb_state = thumb
		effects.items << Effect{ kind: .notify_self }
	}
}

fn (mut data StateData) update_parent_hovered(input &FrameInput) ParentHoverEvent {
	previous := data.mouse_in_parent
	data.mouse_in_parent = data.parent_hovered(input)
	return if data.mouse_in_parent {
		if previous { .within } else { .entered }
	} else {
		if previous { .exited } else { .outside }
	}
}

fn (mut data StateData) update_colors(color ?Color, border bool) {
	data.track_color = if c := color { TrackColors{c, border} } else { ?TrackColors(none) }
}

fn (data &StateData) parent_hovered(input &FrameInput) bool {
	return data.last_prepaint.len > 0 && input.hovered(data.last_prepaint[0].parent_bounds_hitbox.id)
}

fn (data &'a StateData) hit_for_position['a](position Point) ?&'a ScrollbarLayout {
	if data.last_prepaint.len == 0 { return none }
	return data.last_prepaint[0].hit_for_position(position)
}

fn (data &'a StateData) thumb_for_axis['a](axis Axis) ?&'a ScrollbarLayout {
	if data.last_prepaint.len > 0 {
		for i in 0 .. data.last_prepaint[0].thumbs.len {
			if data.last_prepaint[0].thumbs[i].axis == axis {
				return &data.last_prepaint[0].thumbs[i]
			}
		}
	}
	return none
}

pub fn thumb_ranges(visibility ReservedAxes, max_offset Point, viewport Size, current_offset Point) []ThumbRange {
	mut result := []ThumbRange{}
	for axis in [Axis.horizontal, .vertical] {
		if !visibility.along(axis).is_visible() { continue }
		max := max_offset.along(axis)
		size := viewport.along(axis)
		if max == 0 || size == 0 { continue }
		thumb_size := f32(math.max(25, size * (size / (size + max))))
		if thumb_size > size { continue }
		offset := f32(math.abs(math.clamp(current_offset.along(axis), -max, 0)))
		start := (offset / max) * (size - thumb_size)
		result << ThumbRange{ axis: axis, start: start / size, end: (start + thumb_size) / size, reserved: visibility.along(axis) }
	}
	return result
}

fn (data &StateData) visible() bool { return data.show_state.is_visible() }

fn (data &StateData) disabled() bool { return data.show_state.is_disabled() }

fn (data &StateData) notify_parent(mut effects Effects) {
	if id := data.notify_id { effects.items << Effect{ kind: .notify_parent, entity: id } }
}
