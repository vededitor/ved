module mermaid

import sync

// Only this mutex wrapper has a custom destructor. The cell's ordinary owned
// payload is recursively destroyed, including every nested Arc and string.
struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

fn (mut mutex NativeMutex) drop() {
	if !mutex.initialized { return }
	mutex.value.destroy()
	mutex.initialized = false
}

// This non-cloneable guard exclusively owns the lock. Its payload borrow
// cannot outlive the cell; narrow unsafe aliases implement interior mutability.
// Guards are confined to blocks before returns and external callbacks.
// drop_owned explicitly ends each borrow because current upstream V can omit
// a guard destructor at a lexical block boundary. Drop remains idempotent.
struct RenderGuard['a] implements Owned, Drop {
mut:
	data     &'a CellData
	cell     &'a RenderCell
	released bool
}

fn (cell &'a RenderCell) borrow_mut['a]() RenderGuard['a] {
	mut inner := unsafe { cell }
	assert inner.mutex.initialized
	inner.mutex.value.lock()
	return RenderGuard{ data: &inner.data, cell: cell }
}

fn (mut guard RenderGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}
