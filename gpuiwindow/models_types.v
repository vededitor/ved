// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub struct FrameDirtyAccumulator {
pub mut:
	dirty_at_ns   ?i64
	invalidations u64
}

pub struct WindowInvalidatorInner implements IClone {
pub mut:
	window_id      u64
	dirty          bool = true
	draw_phase     DrawPhase
	dirty_views    map[u64]bool
	update_count   u64
	frame_dirty    FrameDirtyAccumulator
	platform_waker ?u64
}

pub struct WindowInvalidator {
pub mut:
	id u64
}

pub struct FocusRef {
pub mut:
	ref_count u64
	tab_index i64
	tab_stop  bool
}

pub struct FocusMap implements IClone {
pub mut:
	registry_id     u64
	alive           bool = true
	handles         map[u64]FocusRef
	dropped_handles []u64
}

pub struct ModelsContext implements IClone {
pub mut:
	focus_map    FocusMap
	invalidators map[u64]WindowInvalidatorInner
	arenas       ArenaRuntime
	app_arena_id u64
}

pub fn initialize_models(mut cx App) {
	if cx.models.focus_map.registry_id == 0 {
		cx.models.focus_map.registry_id = cx.allocate_id()
	}
	if cx.models.arenas.fallback_arena_id == 0 {
		fallback := cx.allocate_id()
		cx.models.arenas.fallback_arena_id = fallback
		cx.models.arenas.records[fallback] = ArenaState{ id: fallback }
	}
	if cx.models.app_arena_id == 0 {
		arena := cx.allocate_id()
		cx.models.app_arena_id = arena
		cx.models.arenas.records[arena] = ArenaState{ id: arena }
	}
}

pub fn (models &ModelsContext) invalidator(id u64) ?WindowInvalidatorInner {
	if value := models.invalidators[id] { return value.clone() }
	return none
}

pub struct WindowFocusEvent implements IClone {
pub mut:
	previous_focus_path []u64
	current_focus_path  []u64
}

pub fn (event &WindowFocusEvent) is_focus_in(focus_id u64) bool {
	return focus_id !in event.previous_focus_path && focus_id in event.current_focus_path
}

pub fn (event &WindowFocusEvent) is_focus_out(focus_id u64) bool {
	return focus_id in event.previous_focus_path && focus_id !in event.current_focus_path
}

pub struct FocusOutEvent {
pub mut:
	blurred WeakFocusHandle
}

pub struct DismissEvent {}

pub enum WindowControlArea {
	drag
	close
	max
	min
}

pub struct HitboxId {
pub:
	value u64
}

pub struct HitTest implements IClone {
pub mut:
	ids                []u64
	hover_hitbox_count int
}

pub enum HitboxBehavior {
	normal
	block_mouse
	block_mouse_except_scroll
}

pub struct Hitbox {
pub mut:
	id           u64
	bounds       Bounds
	content_mask ContentMask
	behavior     HitboxBehavior
}

pub struct WindowControlHitbox {
pub mut:
	area   WindowControlArea
	hitbox Hitbox
}

pub struct TooltipId {
pub:
	value u64
}

pub struct CursorStyleRequest implements IClone {
pub mut:
	hitbox_id ?u64
	style     string
}
