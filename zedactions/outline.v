// SPDX-License-Identifier: GPL-3.0-or-later
module zedactions

import sync.arc

// The application's global adapter owns one slot for the Rust TOGGLE_OUTLINE
// static. It can be shared across threads; initialization succeeds only once.
pub type OutlineCallback = fn (u64, u64, u64)

struct OutlineState {
mut:
	callback ?OutlineCallback
}

struct OutlineCore {
mut:
	state shared OutlineState
}

pub struct OutlineToggleSlot implements Owned, IClone, Drop {
mut:
	core arc.Arc[OutlineCore]
}

pub fn new_outline_toggle_slot() OutlineToggleSlot {
	return OutlineToggleSlot{ core: arc.new(OutlineCore{ state: OutlineState{} }) }
}

pub fn (slot &OutlineToggleSlot) clone() OutlineToggleSlot {
	return OutlineToggleSlot{ core: slot.core.clone() }
}

pub fn (slot &OutlineToggleSlot) set_once(callback OutlineCallback) bool {
	mut core := slot.core.get()
	lock core.state {
		if core.state.callback != none { return false }
		core.state.callback = callback
	}
	return true
}

pub fn (slot &OutlineToggleSlot) toggle(any_view u64, window u64, app u64) ! {
	core := slot.core.get()
	mut handler := ?OutlineCallback(none)
	rlock core.state {
		handler = core.state.callback
	}
	callback := handler or { return error('outline toggle is not initialized') }
	callback(any_view, window, app)
}

@[markused]
pub fn (mut slot OutlineToggleSlot) drop() { slot.core.drop() }
