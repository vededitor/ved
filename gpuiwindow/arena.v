// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

// This runtime belongs to one native UI thread and can contain several App
// arenas. A host interleaving Apps must carry this same thread runtime between
// those contexts; it must not create an independent current pointer per App.
pub struct ArenaRuntime implements IClone {
pub mut:
	tls_available     bool = true
	current_arena     ?u64
	fallback_arena_id u64
	records           map[u64]ArenaState
}

pub struct ArenaState {
pub mut:
	id             u64
	scope_depth    int
	deferred_clear bool
	clear_requests u64
}

pub fn (runtime &ArenaRuntime) arena(id u64) ?ArenaState { return runtime.records[id] or { none } }

pub fn draw_in_progress(cx &App) bool {
	assert cx.models.arenas.tls_available, 'cannot access a Thread Local Storage value during or after destruction'
	return cx.models.arenas.current_arena != none
}

pub fn with_element_arena[T](callback fn (u64, mut App) T, mut cx App) T {
	assert cx.models.arenas.tls_available, 'cannot access a Thread Local Storage value during or after destruction'
	id := cx.models.arenas.current_arena or { cx.models.arenas.fallback_arena_id }
	assert id != 0, 'element arena has not been initialized'
	// The callback owns its result and is invoked exactly once. Allocating the
	// actual element storage remains the external Arena module's operation.
	return callback(id, mut cx)
}

pub fn with_element_arena_erased(callback fn (u64, mut App), mut cx App) ! {
	if !cx.models.arenas.tls_available {
		return error('cannot access a Thread Local Storage value during or after destruction')
	}
	id := cx.models.arenas.current_arena or { cx.models.arenas.fallback_arena_id }
	if id == 0 { return error('element arena has not been initialized') }
	callback(id, mut cx)
}

pub struct ElementArenaScope implements Owned {
pub mut:
	entered  u64
	previous ?u64
	exited   bool
	closed   bool
}

pub fn ElementArenaScope.enter(arena_id u64, mut cx App) ElementArenaScope {
	assert cx.models.arenas.tls_available, 'cannot access a Thread Local Storage value during or after destruction'
	mut arena := cx.models.arenas.arena(arena_id) or { panic('element arena does not exist') }
	arena.scope_depth++
	cx.models.arenas.records[arena_id] = arena
	cx.emit(HostEffect{ kind: 'arena.begin_scope', entity_id: arena_id })
	previous := cx.models.arenas.current_arena
	cx.models.arenas.current_arena = arena_id
	return ElementArenaScope{ entered: arena_id, previous: previous }
}

pub fn (mut scope ElementArenaScope) exit(arena_id u64, mut cx App) ArenaClearNeeded {
	assert scope.entered == arena_id, 'ElementArenaScope::exit called with a different arena than was entered'
	assert !scope.closed, 'element arena scope already ended'
	scope.exited = true
	scope.drop(mut cx, false)
	return ArenaClearNeeded.new(arena_id)
}

// Call from a V defer on every draw path. The unwinding flag corresponds to
// Rust std::thread::panicking: error cleanup must balance scopes first.
pub fn (mut scope ElementArenaScope) drop(mut cx App, unwinding bool) {
	if scope.closed { return }
	assert cx.models.arenas.tls_available, 'cannot access a Thread Local Storage value during or after destruction'
	cx.models.arenas.current_arena = scope.previous
	mut arena := cx.models.arenas.arena(scope.entered) or { panic('element arena does not exist') }
	assert arena.scope_depth > 0, 'unbalanced element arena scope'
	arena.scope_depth--
	cx.models.arenas.records[scope.entered] = arena
	cx.emit(HostEffect{ kind: 'arena.end_scope', entity_id: scope.entered })
	scope.closed = true
	if !scope.exited && !unwinding {
		if cx.core.debug_assertions {
			assert false, 'ElementArenaScope dropped without calling exit()'
		}
		cx.log_error('ElementArenaScope dropped without calling exit(); the arena clear for this draw was never requested')
	}
}

pub struct ArenaClearNeeded implements Owned {
pub mut:
	arena_id u64
	consumed bool
}

fn ArenaClearNeeded.new(arena_id u64) ArenaClearNeeded {
	return ArenaClearNeeded{ arena_id: arena_id }
}

pub fn (mut needed ArenaClearNeeded) clear(mut cx App) {
	assert !needed.consumed, 'arena clear token already consumed'
	assert needed.arena_id == cx.models.app_arena_id, 'ArenaClearNeeded::clear called with a different App than the draw ran against'
	mut arena := cx.models.arenas.arena(needed.arena_id) or { panic('element arena does not exist') }
	arena.clear_requests++
	arena.deferred_clear = arena.scope_depth > 0
	cx.models.arenas.records[needed.arena_id] = arena
	// Physical arena allocation and deferred clearing are external. The host
	// must execute this after the ordered begin/end-scope effects above.
	cx.emit(HostEffect{ kind: 'arena.clear', entity_id: needed.arena_id })
	needed.consumed = true
}
