module picker

import sync
import sync.arc
import sync.stdatomic

struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut mutex NativeMutex) drop() {
	if !mutex.initialized { return }
	mutex.value.destroy()
	mutex.initialized = false
}

struct PickerCell {
	delegate Delegate
	tracks   BoundsTracker
mut:
	data    State
	mutex   NativeMutex
	backend Environment
}

struct PickerGuard['a] implements Owned, Drop {
mut:
	data     &'a State
	cell     &'a PickerCell
	released bool
}

fn (cell &'a PickerCell) borrow_mut['a]() PickerGuard['a] {
	mut alias := unsafe { cell }
	alias.mutex.value.lock()
	return PickerGuard{ data: &alias.data, cell: cell }
}

@[markused]
fn (mut guard PickerGuard) drop() {
	if guard.released { return }
	mut alias := unsafe { guard.cell }
	alias.mutex.value.unlock()
	guard.released = true
}

@[markused]
fn (mut view Picker) drop() { view.owner.drop() }

@[markused]
fn (mut view WeakPicker) drop() { view.owner.drop() }

pub fn (view &Picker) downgrade() WeakPicker { return WeakPicker{ owner: view.owner.downgrade() } }

pub fn (view &WeakPicker) upgrade() ?Picker {
	if owner := view.owner.upgrade() { return Picker{ owner: owner } }
	return none
}

pub fn (view &Picker) strong_count() uint { return view.owner.strong_count() }

pub fn (view &Picker) snapshot() Snapshot {
	guard := view.owner.get().borrow_mut()
	preview := if guard.data.previews.len == 0 {
		?PreviewLayout(none)
	} else {
		?PreviewLayout(guard.data.previews[0].layout)
	}
	value := Snapshot{
		head_kind:                     guard.data.head.kind
		container_kind:                guard.data.container.kind
		preview_layout:                preview
		pending_update:                guard.data.pending.len > 0
		confirm_on_update:             guard.data.confirm_on_update
		select_instead_of_open:        guard.data.select_instead_of_open
		shape:                         guard.data.shape
		default_shape:                 guard.data.default_shape
		size_bounds:                   guard.data.size_bounds
		show_scrollbar:                guard.data.show_scrollbar
		presentation:                  guard.data.presentation
		shape_loaded_from_persistence: guard.data.shape_loaded_from_persistence
		reopenable:                    guard.data.reopenable
	}
	drop_owned(guard)
	return value
}

struct BoundsData {
mut:
	view  ?Bounds
	items map[int]Bounds
}

struct BoundsCell {
mut:
	data  BoundsData
	mutex NativeMutex
}

pub struct BoundsTracker implements IClone, Drop {
	owner arc.Arc[picker.BoundsCell]
}

struct BoundsGuard['a] implements Owned, Drop {
mut:
	data     &'a BoundsData
	cell     &'a BoundsCell
	released bool
}

fn new_bounds_tracker() BoundsTracker {
	owner := arc.new(BoundsCell{})
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	return BoundsTracker{ owner: owner }
}

fn (cell &'a BoundsCell) borrow_mut['a]() BoundsGuard['a] {
	mut alias := unsafe { cell }
	alias.mutex.value.lock()
	return BoundsGuard{ data: &alias.data, cell: cell }
}

@[markused]
fn (mut guard BoundsGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}

@[markused]
fn (mut tracker BoundsTracker) drop() { tracker.owner.drop() }

pub fn (view &Picker) bounds_tracker() BoundsTracker { return view.owner.get().tracks.clone() }

pub fn (tracker &BoundsTracker) set_picker_bounds(bounds Bounds) {
	mut guard := tracker.owner.get().borrow_mut()
	guard.data.view = bounds
	drop_owned(guard)
}

pub fn (tracker &BoundsTracker) set_item_bounds(index int, bounds Bounds) {
	mut guard := tracker.owner.get().borrow_mut()
	guard.data.items[index] = bounds
	drop_owned(guard)
}

pub fn (tracker &BoundsTracker) picker_bounds() ?Bounds {
	guard := tracker.owner.get().borrow_mut()
	value := guard.data.view
	drop_owned(guard)
	return value
}

pub fn (tracker &BoundsTracker) item_bounds(index int) ?Bounds {
	guard := tracker.owner.get().borrow_mut()
	if index !in guard.data.items {
		drop_owned(guard)
		return none
	}
	value := guard.data.items[index]
	drop_owned(guard)
	return value
}

struct Cancellation {
	flag u64
}

fn (cancel &Cancellation) is_cancelled() bool { return stdatomic.load_u64(&cancel.flag) != 0 }

fn (cancel &Cancellation) cancel() { stdatomic.store_u64(&cancel.flag, 1) }

// Pending owns both the not-yet-awaited delegate task and the scheduling task.
// Cancelling it cannot leave the delegate task hidden inside a detached future.
struct PendingUpdate implements Owned, Drop {
mut:
	generation     u64
	delegate_tasks []Task
	runners        []RunnerTask
	cancel         arc.Arc[picker.Cancellation]
	released       bool
}

@[markused]
fn (mut pending PendingUpdate) drop() {
	if pending.released { return }
	pending.released = true
	pending.cancel.get().cancel()
	for pending.delegate_tasks.len > 0 { drop_owned(pending.delegate_tasks.pop()) }
	for pending.runners.len > 0 { drop_owned(pending.runners.pop()) }
	pending.cancel.drop()
}

struct RunnerTask implements Owned, Drop {
mut:
	job      MatchJob
	resource NativeResource
}

@[markused]
fn (mut runner RunnerTask) drop() {
	runner.job.cancel_tasks()
	runner.resource.drop()
	runner.job.drop()
}

enum JobPhase {
	scheduled
	waiting
	complete
}

struct JobData {
mut:
	tasks   []Task
	phase   JobPhase
	polling bool
}

struct MatchJobCell {
	view       WeakPicker
	cancel     arc.Arc[picker.Cancellation]
	generation u64
	scroll     ScrollBehavior
mut:
	data  JobData
	mutex NativeMutex
}

struct JobGuard['a] implements Owned, Drop {
mut:
	data     &'a JobData
	cell     &'a MatchJobCell
	released bool
}

fn (cell &'a MatchJobCell) borrow_mut['a]() JobGuard['a] {
	mut alias := unsafe { cell }
	alias.mutex.value.lock()
	return JobGuard{ data: &alias.data, cell: cell }
}

@[markused]
fn (mut guard JobGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}

@[markused]
fn (mut job MatchJob) drop() { job.owner.drop() }

@[markused]
fn (mut job WeakMatchJob) drop() { job.owner.drop() }

pub fn (job &MatchJob) downgrade() WeakMatchJob {
	return WeakMatchJob{ owner: job.owner.downgrade() }
}

pub fn (job &WeakMatchJob) upgrade() ?MatchJob {
	if owner := job.owner.upgrade() { return MatchJob{ owner: owner } }
	return none
}

fn new_match_job(view &Picker, cancellation arc.Arc[picker.Cancellation], generation u64, scroll ScrollBehavior) MatchJob {
	owner := arc.new(MatchJobCell{ view: view.downgrade(), cancel: cancellation, generation: generation, scroll: scroll })
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	return MatchJob{ owner: owner }
}
