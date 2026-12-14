module noderuntime

import sync

struct NativeMutex implements Drop { mut: value sync.Mutex initialized bool }
@[markused]
fn (mut mutex NativeMutex) drop() { if !mutex.initialized { return }; mutex.value.destroy(); mutex.initialized = false }
struct RuntimeGuard['a] implements Owned, Drop { mut: data &'a NodeRuntimeState cell &'a RuntimeCell released bool }
fn (cell &'a RuntimeCell) borrow_mut['a]() RuntimeGuard['a] {
	mut inner := unsafe { cell }
	assert inner.mutex.initialized
	inner.mutex.value.lock()
	return RuntimeGuard{data: &inner.data, cell: cell}
}
@[markused]
fn (mut guard RuntimeGuard) drop() { if guard.released { return }; mut cell := unsafe { guard.cell }; cell.mutex.value.unlock(); guard.released = true }
