// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync
import sync.arc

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

pub enum StoreKind {
	local
	remote
}

struct PathEntry implements Owned {
	path ProjectPath
mut:
	buffer_id u64
}

struct EntryId implements Copy {
	entry_id u64
mut:
	buffer_id u64
}

struct BufferEntry implements Owned {
	id     u64
	buffer arc.Arc[bufferstore.Resource]
}

struct LoadingEntry implements Owned {
	path ProjectPath
	task SharedTask
}

struct ListenerEntry implements Owned {
	id u64
mut:
	senders []Sender
}

struct PendingShare implements Owned {
	id   u64
	task Task
}

struct Downstream implements Owned {
	client     arc.Arc[bufferstore.Resource]
	project_id u64
}

struct SharedBuffer implements Owned {
	id     u64
	buffer arc.Arc[bufferstore.Resource]
mut:
	lsp_handles []arc.Arc[bufferstore.Resource]
}

struct PeerBuffers implements Owned {
mut:
	peer_id u64
	buffers []SharedBuffer
}

struct SearchEntry implements Owned {
	handle u64
	sender SearchSender
}

struct OngoingSearch implements Owned {
	peer_id u64
	handle  u64
	task    Resource
}

struct OpenBuffer implements Owned {
	id       u64
	complete bool
mut:
	weak       []arc.Weak[bufferstore.Resource]
	operations []Operation
}

fn (buffer &OpenBuffer) upgrade() ?arc.Arc[bufferstore.Resource] {
	if buffer.complete && buffer.weak.len > 0 { return buffer.weak[0].upgrade() }
	return none
}

struct StoreData implements Owned {
mut:
	kind             StoreKind
	project_id       u64
	worktrees        arc.Arc[bufferstore.Resource]
	mode_worktrees   arc.Arc[bufferstore.Resource]
	upstream         []arc.Arc[bufferstore.Resource]
	loading          []LoadingEntry
	opened           []OpenBuffer
	paths            []PathEntry
	entries          []EntryId
	downstream       []Downstream
	peers            []PeerBuffers
	pending_shares   []PendingShare
	next_share_id    u64
	non_searchable   []u64
	shared_with_me   []arc.Arc[bufferstore.Resource]
	incomplete       []BufferEntry
	listeners        []ListenerEntry
	search_chunks    []SearchEntry
	next_search_id   u64
	ongoing_searches []OngoingSearch
	subscriptions    []Resource
}

pub struct StoreCell implements Owned {
pub:
	id   u64
	host Host
mut:
	mutex NativeMutex
	data  StoreData
}

struct StoreGuard['a] implements Owned, Drop {
mut:
	cell   &'a StoreCell
	data   &'a StoreData
	locked bool = true
}

fn (cell &'a StoreCell) borrow_mut['a]() StoreGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return StoreGuard{ cell: cell, data: &inner.data }
}

@[markused]
fn (mut guard StoreGuard) drop() {
	if guard.locked {
		mut cell := unsafe { guard.cell }
		cell.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct StoreView['a] implements Owned {
	guard StoreGuard['a]
}

pub fn view(owner &'a arc.Arc[bufferstore.StoreCell]) StoreView['a] {
	return StoreView{ guard: owner.get().borrow_mut() }
}

pub fn (view &StoreView) as_local_mut() bool { return view.guard.data.kind == .local }

pub fn (view &StoreView) as_remote_mut() bool { return view.guard.data.kind == .remote }

pub fn (view &StoreView) as_remote() bool { return view.guard.data.kind == .remote }

pub fn (view &'a StoreView) buffer_id_for_project_path['a](path &ProjectPath) ?&'a u64 {
	for i := 0; i < view.guard.data.paths.len; i++ {
		if paths_equal(&view.guard.data.paths[i].path, path) {
			return &view.guard.data.paths[i].buffer_id
		}
	}
	return none
}

pub fn (view &StoreView) loading_count() int { return view.guard.data.loading.len }

pub fn (view &'a StoreView) loading_path['a](index int) ?&'a ProjectPath {
	if index < 0 || index >= view.guard.data.loading.len { return none }
	return &view.guard.data.loading[index].path
}

pub fn (view &StoreView) loading_task(index int) ?SharedTask {
	if index < 0 || index >= view.guard.data.loading.len { return none }
	return view.guard.data.loading[index].task.clone()
}

pub fn loading_buffers(owner &'a arc.Arc[bufferstore.StoreCell]) StoreView['a] {
	return view(owner)
}

pub struct TaskResult implements IClone {
pub:
	done        bool
	cancelled   bool
	buffers     []arc.Arc[bufferstore.Resource]
	transaction ProjectTransaction
	response    RpcResponse
	errors      []arc.Arc[bufferstore.ErrorInfo]
}

fn (result &TaskResult) clone() TaskResult {
	mut owners := []arc.Arc[bufferstore.Resource]{}
	for i := 0; i < result.buffers.len; i++ { owners << result.buffers[i].clone() }
	mut errors := []arc.Arc[bufferstore.ErrorInfo]{}
	for i := 0; i < result.errors.len; i++ { errors << result.errors[i].clone() }
	return TaskResult{ done: result.done, cancelled: result.cancelled, buffers: owners, transaction: result.transaction.clone(), response: result.response.clone(), errors: errors }
}

fn (result &TaskResult) ensure() ! {
	if result.errors.len > 0 { return result.errors[0].get().error_value() }
	if result.cancelled { return error('buffer task cancelled') }
}

fn failed_result(err IError) TaskResult {
	return TaskResult{ done: true, errors: [arc.new(error_info(err))] }
}

struct Control implements Owned {
mut:
	mutex     NativeMutex
	cancelled bool
	done      bool
	results   []TaskResult
}

struct ControlGuard['a] implements Owned, Drop {
mut:
	data   &'a Control
	locked bool = true
}

fn (cell &'a Control) borrow_mut['a]() ControlGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return ControlGuard{ data: inner }
}

@[markused]
fn (mut guard ControlGuard) drop() {
	if guard.locked {
		guard.data.mutex.value.unlock()
		guard.locked = false
	}
}

fn new_control() arc.Arc[bufferstore.Control] {
	owner := arc.new(Control{})
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

fn (control &Control) checkpoint() ! {
	guard := control.borrow_mut()
	cancelled := guard.data.cancelled
	drop_owned(guard)
	if cancelled { return error('buffer task cancelled') }
}

fn (control &Control) finish(result TaskResult) {
	mut guard := control.borrow_mut()
	guard.data.done = true
	guard.data.results << result
	drop_owned(guard)
}

fn (control &Control) finishing() {
	mut guard := control.borrow_mut()
	guard.data.done = true
	drop_owned(guard)
}

fn (control &Control) poll() TaskResult {
	guard := control.borrow_mut()
	if guard.data.results.len > 0 {
		result := guard.data.results[0].clone()
		drop_owned(guard)
		return result
	}
	result := TaskResult{ cancelled: guard.data.cancelled }
	drop_owned(guard)
	return result
}

struct TaskLease implements Owned, Drop {
	control arc.Arc[bufferstore.Control]
mut:
	native   Resource
	released bool
}

@[markused]
fn (mut lease TaskLease) drop() {
	if lease.released { return }
	lease.released = true
	{
		mut guard := lease.control.get().borrow_mut()
		if !guard.data.done { guard.data.cancelled = true }
		drop_owned(guard)
	}
	lease.native.drop()
	lease.control.drop()
}

pub struct Task implements Owned, Drop {
mut:
	lease    arc.Arc[bufferstore.TaskLease]
	released bool
}

@[markused]
fn (mut task Task) drop() {
	if !task.released {
		task.released = true
		task.lease.drop()
	}
}

pub struct SharedTask implements IClone, Drop {
mut:
	lease    arc.Arc[bufferstore.TaskLease]
	released bool
}

fn (task &SharedTask) clone() SharedTask { return SharedTask{ lease: task.lease.clone() } }

@[markused]
fn (mut task SharedTask) drop() {
	if !task.released {
		task.released = true
		task.lease.drop()
	}
}

fn (task &Task) shared() SharedTask { return SharedTask{ lease: task.lease.clone() } }

fn ready_task(result TaskResult) Task {
	control := new_control()
	control.get().finish(result)
	return Task{ lease: arc.new(TaskLease{ control: control }) }
}

fn failed_task(message string) Task { return ready_task(failed_result(error(message))) }

pub fn (task &Task) poll() TaskResult { return task.lease.get().control.get().poll() }

pub fn (task &Task) await_result(host &Host) !TaskResult {
	for {
		result := task.poll()
		if result.done {
			result.ensure()!
			return result
		}
		if result.cancelled { return error('buffer task cancelled') }
		drop_owned(result)
		host.wait_io()!
	}
	return error('unreachable task wait')
}

pub fn (task &SharedTask) await_result(host &Host) !TaskResult {
	for {
		result := task.lease.get().control.get().poll()
		if result.done {
			if result.errors.len > 0 {
				failure := result.errors[0].get()
				if !failure.rpc_internal { return error(failure.rpc_name.clone()) }
				return error(failure.message.clone())
			}
			result.ensure()!
			return result
		}
		if result.cancelled { return error('buffer task cancelled') }
		drop_owned(result)
		host.wait_io()!
	}
	return error('unreachable shared task wait')
}

struct Signal implements Owned {
mut:
	mutex           NativeMutex
	closed          bool
	receiver_closed bool
	results         []TaskResult
}

struct SignalGuard['a] implements Owned, Drop {
mut:
	data   &'a Signal
	locked bool = true
}

fn (cell &'a Signal) borrow_mut['a]() SignalGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return SignalGuard{ data: inner }
}

@[markused]
fn (mut guard SignalGuard) drop() {
	if guard.locked {
		guard.data.mutex.value.unlock()
		guard.locked = false
	}
}

struct Sender implements Owned, Drop {
mut:
	signal   arc.Arc[bufferstore.Signal]
	released bool
}

struct Receiver implements Owned, Drop {
mut:
	signal   arc.Arc[bufferstore.Signal]
	released bool
}

struct Channel implements Owned {
mut:
	senders   []Sender
	receivers []Receiver
}

fn channel() Channel {
	signal := arc.new(Signal{})
	{
		mut cell := unsafe { signal.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return Channel{ senders: [Sender{ signal: signal.clone() }], receivers: [Receiver{ signal: signal }] }
}

@[markused]
fn (mut sender Sender) drop() {
	if sender.released { return }
	sender.released = true
	{
		mut guard := sender.signal.get().borrow_mut()
		guard.data.closed = true
		drop_owned(guard)
	}
	sender.signal.drop()
}

@[markused]
fn (mut receiver Receiver) drop() {
	if receiver.released { return }
	receiver.released = true
	{
		mut guard := receiver.signal.get().borrow_mut()
		guard.data.receiver_closed = true
		drop_owned(guard)
	}
	receiver.signal.drop()
}

fn (sender &Sender) send(result TaskResult) {
	mut guard := sender.signal.get().borrow_mut()
	if !guard.data.receiver_closed && guard.data.results.len == 0 { guard.data.results << result }
	guard.data.closed = true
	drop_owned(guard)
}

fn (receiver &Receiver) poll() !TaskResult {
	guard := receiver.signal.get().borrow_mut()
	if guard.data.results.len > 0 {
		result := guard.data.results[0].clone()
		drop_owned(guard)
		return result
	}
	closed := guard.data.closed
	drop_owned(guard)
	if closed { return error('oneshot sender dropped') }
	return TaskResult{}
}

fn opened_index(data &StoreData, id u64) int {
	for i := 0; i < data.opened.len; i++ { if data.opened[i].id == id { return i } }
	return -1
}

fn path_index(data &StoreData, path &ProjectPath) int {
	for i := 0; i < data.paths.len; i++ { if paths_equal(&data.paths[i].path, path) { return i } }
	return -1
}

fn entry_index(data &StoreData, id u64) int {
	for i := 0; i < data.entries.len; i++ { if data.entries[i].entry_id == id { return i } }
	return -1
}

fn incomplete_index(data &StoreData, id u64) int {
	for i := 0; i < data.incomplete.len; i++ { if data.incomplete[i].id == id { return i } }
	return -1
}

fn listener_index(data &StoreData, id u64) int {
	for i := 0; i < data.listeners.len; i++ { if data.listeners[i].id == id { return i } }
	return -1
}

fn loading_index(data &StoreData, path &ProjectPath) int {
	for i := 0; i < data.loading.len; i++ {
		if paths_equal(&data.loading[i].path, path) { return i }
	}
	return -1
}

fn peer_index(data &StoreData, id u64) int {
	for i := 0; i < data.peers.len; i++ { if data.peers[i].peer_id == id { return i } }
	return -1
}

fn shared_index(peer &PeerBuffers, id u64) int {
	for i := 0; i < peer.buffers.len; i++ { if peer.buffers[i].id == id { return i } }
	return -1
}

fn set_path(mut data StoreData, path ProjectPath, id u64) {
	index := path_index(&data, &path)
	if index >= 0 {
		data.paths[index].buffer_id = id
		drop_owned(path)
	} else {
		data.paths << PathEntry{ path: path, buffer_id: id }
	}
}

fn set_entry(mut data StoreData, new_entry_id u64, id u64) {
	mut index := -1
	for i := 0; i < data.entries.len; i++ {
		if data.entries[i].entry_id == new_entry_id {
			index = i
			break
		}
	}
	if index >= 0 {
		data.entries[index].buffer_id = id
	} else {
		data.entries << EntryId{ entry_id: new_entry_id, buffer_id: id }
	}
}

fn remove_nonsearchable(mut data StoreData, id u64) {
	for i := data.non_searchable.len - 1; i >= 0; i-- {
		if data.non_searchable[i] == id { data.non_searchable.delete(i) }
	}
}

fn mark_nonsearchable(owner &arc.Arc[bufferstore.StoreCell], id u64) {
	mut guard := owner.get().borrow_mut()
	if id !in guard.data.non_searchable { guard.data.non_searchable << id }
	drop_owned(guard)
}

fn take_opened(mut data StoreData, index int) ?OpenBuffer {
	mut found := []OpenBuffer{}
	mut retained := []OpenBuffer{}
	for data.opened.len > 0 {
		position := data.opened.len - 1
		item := data.opened.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.opened = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn take_path(mut data StoreData, index int) ?PathEntry {
	mut found := []PathEntry{}
	mut retained := []PathEntry{}
	for data.paths.len > 0 {
		position := data.paths.len - 1
		item := data.paths.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.paths = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn take_incomplete(mut data StoreData, index int) ?BufferEntry {
	mut found := []BufferEntry{}
	mut retained := []BufferEntry{}
	for data.incomplete.len > 0 {
		position := data.incomplete.len - 1
		item := data.incomplete.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.incomplete = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn take_listeners(mut data StoreData, index int) ?ListenerEntry {
	mut found := []ListenerEntry{}
	mut retained := []ListenerEntry{}
	for data.listeners.len > 0 {
		position := data.listeners.len - 1
		item := data.listeners.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.listeners = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn take_loading(mut data StoreData, index int) ?LoadingEntry {
	mut found := []LoadingEntry{}
	mut retained := []LoadingEntry{}
	for data.loading.len > 0 {
		position := data.loading.len - 1
		item := data.loading.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.loading = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn take_peer(mut data StoreData, index int) ?PeerBuffers {
	mut found := []PeerBuffers{}
	mut retained := []PeerBuffers{}
	for data.peers.len > 0 {
		position := data.peers.len - 1
		item := data.peers.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.peers = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn take_pending(mut data StoreData, index int) ?PendingShare {
	mut found := []PendingShare{}
	mut retained := []PendingShare{}
	for data.pending_shares.len > 0 {
		position := data.pending_shares.len - 1
		item := data.pending_shares.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.pending_shares = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn take_search(mut data StoreData, index int) ?SearchEntry {
	mut found := []SearchEntry{}
	mut retained := []SearchEntry{}
	for data.search_chunks.len > 0 {
		position := data.search_chunks.len - 1
		item := data.search_chunks.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.search_chunks = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn take_ongoing(mut data StoreData, index int) ?OngoingSearch {
	mut found := []OngoingSearch{}
	mut retained := []OngoingSearch{}
	for data.ongoing_searches.len > 0 {
		position := data.ongoing_searches.len - 1
		item := data.ongoing_searches.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.ongoing_searches = retained
	if found.len == 0 { return none }
	return found.pop()
}
