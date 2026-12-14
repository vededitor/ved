// SPDX-License-Identifier: GPL-3.0-or-later
module lspbutton

import sync
import sync.arc

// Mutexes are initialized after their Arc has reached its final address.
// Only the mutex wrapper has a custom Drop; normal recursive destruction must
// still release every owning field of LanguageServerState/ProcessMemoryCache.
struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut mutex NativeMutex) drop() {
	if mutex.initialized {
		mutex.value.destroy()
		mutex.initialized = false
	}
}

pub fn new_state_cell(data LanguageServerState) arc.Arc[StateCell] {
	owner := arc.new(StateCell{ data: data })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

pub fn new_process_memory_cell(data ProcessMemoryCache) arc.Arc[ProcessMemoryCell] {
	owner := arc.new(ProcessMemoryCell{ data: data })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

// These module-private guards cannot be cloned or outlive the borrowed Arc
// payload. Mutable access to that payload is the single interior-mutability
// boundary: a guard exclusively owns the lock and releases it on every exit.
struct StateGuard['a] implements Owned, Drop {
mut:
	data   &'a LanguageServerState
	cell   &'a StateCell
	locked bool = true
}

fn (cell &'a StateCell) borrow_mut['a]() StateGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return StateGuard{ data: &inner.data, cell: cell }
}

@[markused]
fn (mut guard StateGuard) drop() {
	if !guard.locked { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.locked = false
}

struct MemoryGuard['a] implements Owned, Drop {
mut:
	data   &'a ProcessMemoryCache
	cell   &'a ProcessMemoryCell
	locked bool = true
}

fn (cell &'a ProcessMemoryCell) borrow_mut['a]() MemoryGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return MemoryGuard{ data: &inner.data, cell: cell }
}

@[markused]
fn (mut guard MemoryGuard) drop() {
	if !guard.locked { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.locked = false
}

fn (cell &ProcessMemoryCell) memory_usage(pid u32, host &Host) u64 {
	mut guard := cell.borrow_mut()
	result := guard.data.get_memory_usage(pid, host)
	drop_owned(guard)
	return result
}

fn (cell &StateCell) store_weak() arc.Weak[lspbutton.Resource] {
	guard := cell.borrow_mut()
	result := guard.data.lsp_store.clone()
	drop_owned(guard)
	return result
}
