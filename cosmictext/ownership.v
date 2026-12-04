module cosmictext

import sync
import sync.arc

struct NativeMutex implements Drop { mut: value sync.Mutex initialized bool }
@[markused]
fn (mut mutex NativeMutex) drop() { if !mutex.initialized { return }; mutex.value.destroy(); mutex.initialized = false }
struct StateCell { mut: data State mutex NativeMutex }
struct StateGuard['a] implements Owned, Drop { mut: data &'a State cell &'a StateCell released bool }
fn new_state_cell(state State) arc.Arc[cosmictext.StateCell] {
	owner := arc.new(StateCell{data: state})
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}
fn (cell &'a StateCell) borrow_mut['a]() StateGuard['a] {
	mut inner := unsafe { cell }
	assert inner.mutex.initialized
	inner.mutex.value.lock()
	return StateGuard{data: &inner.data, cell: cell}
}
@[markused]
fn (mut guard StateGuard) drop() { if guard.released { return }; mut cell := unsafe { guard.cell }; cell.mutex.value.unlock(); guard.released = true }
