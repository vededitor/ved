// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

// Tooltip timers hold a Weak owner, so disappearing elements cancel pending
// work without retaining the tooltip through its own timer callback.
pub fn (state &TooltipState) phase() TooltipPhase {
	mut core := state.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		return core.state.phase }
}
fn clear_tooltip_without_refresh(state &TooltipState) bool {
	mut core := state.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		visible := core.state.phase in [.visible, .waiting_for_hide]
		core.state.generation++
		core.state.phase = .empty
		core.state.long_press = false
		core.state.task.clear()
		core.state.view.clear()
		core.state.pending.clear()
		return visible
	}
}
pub fn clear_active_tooltip(state &TooltipState, mut window Window) {
	if clear_tooltip_without_refresh(state) { window.refresh() }
}
pub fn clear_active_tooltip_if_not_hoverable(state &TooltipState, mut window Window) {
	mut core := state.cell()
	mut clear := false
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		clear = core.state.phase == .visible && !core.state.hoverable }
	if clear { clear_active_tooltip(state, mut window) }
}
pub fn set_tooltip_on_window(state &TooltipState, mut window Window) ?u64 {
	mut core := state.cell()
	mut views := []HostResource{}
	mut position := Point{}
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		if core.state.phase !in [.visible, .waiting_for_hide] || core.state.view.len == 0 { return none }
		views = [core.state.view[0].clone()]
		position = core.state.mouse_position
	}
	return window.hooks.set_tooltip(&window.owner, &views[0], position, state.downgrade())
}
fn tooltip_is_hovered(id ?u64, window &Window) bool {
	if value := id { return window.hooks.tooltip_hovered(&window.owner, value) }
	return false
}
pub fn show_tooltip(state &TooltipState, builder &TooltipBuilder, pending &PendingState, bounds Bounds, long_press bool, mut window Window, mut app App) bool {
	view := builder.builder.call(&builder.builder.owner, mut window, mut app)
	assert view.len <= 1
	shown := view.len > 0
	mut core := state.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		core.state.task.clear()
		core.state.view = view
		core.state.phase = if shown { .visible } else { .empty }
		core.state.hoverable = builder.hoverable
		core.state.mouse_position = window.mouse_position
		core.state.source_bounds = bounds
		core.state.pending = [pending.clone()]
		core.state.long_press = long_press && shown
		core.state.generation++
	}
	window.refresh()
	return shown
}
pub fn handle_tooltip_mouse_move(state &TooltipState, builder &TooltipBuilder, pending &PendingState, hitbox Hitbox, tooltip_id ?u64, current_view u64, phase DispatchPhase, delay_ms i64, mut window Window, mut app App) {
	hovered := !pending.has_mouse_down() && hitbox.is_hovered(window)
	mut core := state.cell()
	mut action := 0
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		match core.state.phase {
			.empty { if hovered && phase == .bubble { action = 1 } }
			.waiting_for_show { if !hovered { action = 2 } }
			.visible {
				if phase == .capture && !hovered && (!core.state.hoverable || !tooltip_is_hovered(tooltip_id, window)) { action = 3 }
			}
			.waiting_for_hide {
				if phase == .capture && (hovered || tooltip_is_hovered(tooltip_id, window)) { action = 3 }
			}
		}
	}
	match action {
		1 {
			mut generation := u64(0)
			{
		core.mutex.lock()
		defer { core.mutex.unlock() }
				core.state.generation++
				generation = core.state.generation
				core.state.phase = .waiting_for_show
			}
			timer := TooltipTimer{ state: state.downgrade(), generation: generation, show: true, builder: [builder.clone()], source_bounds: hitbox.bounds, pending: pending.clone() }
			task := window.hooks.schedule_tooltip(&window.owner, delay_ms, timer)
			{
		core.mutex.lock()
		defer { core.mutex.unlock() }
				if core.state.generation == generation && core.state.phase == .waiting_for_show { core.state.task = [task] }
			}
		}
		2 { clear_tooltip_without_refresh(state) }
		3 { window.notify(current_view) }
		else {}
	}
}
pub fn (timer &TooltipTimer) complete(mut window Window, mut app App) {
	owners := timer.state.upgrade()
	if owners.len == 0 { return }
	state := &owners[0]
	mut core := state.cell()
	mut current := false
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		current = core.state.generation == timer.generation &&
			core.state.phase == if timer.show { TooltipPhase.waiting_for_show } else { TooltipPhase.waiting_for_hide }
	}
	if !current { return }
	if timer.show && timer.builder.len > 0 {
		show_tooltip(state, &timer.builder[0], &timer.pending, timer.source_bounds, false, mut window, mut app)
	} else { clear_active_tooltip(state, mut window) }
}
pub fn handle_tooltip_check_visible_and_update(state &TooltipState, tooltip_bounds Bounds, mut window Window, mut app App) bool {
	mut core := state.cell()
	mut action := 0
	mut generation := u64(0)
	mut pending := []PendingState{}
	mut source_bounds := Bounds{}
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		if core.state.long_press { return true }
		source_bounds = core.state.source_bounds
		origin_hovered := !window.last_input_keyboard && source_bounds.contains(window.mouse_position) &&
			(core.state.pending.len == 0 || !core.state.pending[0].has_mouse_down())
		hovered := origin_hovered || (core.state.hoverable && tooltip_bounds.contains(window.mouse_position))
		if core.state.phase == .visible && !hovered {
			action = if core.state.hoverable { 1 } else { 2 }
		} else if core.state.phase == .waiting_for_hide && hovered { action = 3 }
		if core.state.pending.len > 0 { pending = [core.state.pending[0].clone()] }
	}
	if action == 1 && pending.len > 0 {
		{
		core.mutex.lock()
		defer { core.mutex.unlock() }
			core.state.generation++
			generation = core.state.generation
			core.state.phase = .waiting_for_hide
		}
		timer := TooltipTimer{ state: state.downgrade(), generation: generation, show: false, source_bounds: source_bounds, pending: pending[0].clone() }
		task := window.hooks.schedule_tooltip(&window.owner, hoverable_tooltip_hide_delay_ms, timer)
		{
		core.mutex.lock()
		defer { core.mutex.unlock() }
			if core.state.generation == generation && core.state.phase == .waiting_for_hide { core.state.task = [task] }
		}
	} else if action == 2 {
		clear_active_tooltip(state, mut window)
	} else if action == 3 {
		{
		core.mutex.lock()
		defer { core.mutex.unlock() }
			core.state.generation++
			core.state.task.clear()
			core.state.phase = .visible
			core.state.hoverable = true
		}
	}
	return state.phase() != .empty
}
pub fn (weak &WeakTooltipState) check_visible(bounds Bounds, mut window Window, mut app App) bool {
	owners := weak.upgrade()
	if owners.len == 0 { return false }
	return handle_tooltip_check_visible_and_update(&owners[0], bounds, mut window, mut app)
}
pub fn register_tooltip_mouse_handlers(binding &PaintedBindings, event &Event, mut window Window, mut app App) {
	if binding.state.len == 0 || binding.tooltip_builder.len == 0 { return }
	state := &binding.state[0].tooltip
	pending := binding.state[0].pending_state()
	builder := &binding.tooltip_builder[0]
	match event.kind {
		.mouse_move {
			handle_tooltip_mouse_move(state, builder, &pending, binding.hitbox, binding.tooltip_id, binding.current_view, event.phase, binding.tooltip_show_delay, mut window, mut app)
		}
		.mouse_down, .scroll {
			if !tooltip_is_hovered(binding.tooltip_id, window) { clear_active_tooltip_if_not_hoverable(state, mut window) }
		}
		.long_press {
			if event.phase != .bubble { return }
			mut core := state.cell()
			if event.touch_phase == .started && !window.default_prevented && !pending.has_mouse_down() && binding.hitbox.is_hovered(window) {
				if show_tooltip(state, builder, &pending, binding.hitbox.bounds, true, mut window, mut app) {
					window.default_prevented = true
					app.propagation_stopped = true
				}
			} else if event.touch_phase in [.ended, .cancelled] {
				mut was_long_press := false
				{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		was_long_press = core.state.long_press
					core.state.long_press = false }
				if was_long_press { clear_active_tooltip(state, mut window)
					app.propagation_stopped = true }
			}
		}
		else {}
	}
}
