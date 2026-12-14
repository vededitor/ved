// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

import sync
import sync.arc

// Imported native handles own their release/cancellation action. They are never
// duplicated by copying an integer; shared entity handles live in real Arcs.
pub struct Resource implements Owned, Drop {
mut:
	id      u64
	release fn (u64) = empty_release
}

fn empty_release(_ u64) {}

pub fn resource(id u64, release fn (u64)) Resource { return Resource{ id: id, release: release } }

pub fn (value &Resource) id() u64 { return value.id }

@[markused]
fn (mut value Resource) drop() {
	if value.id != 0 {
		value.release(value.id)
		value.id = 0
	}
}

pub enum EntityKind {
	pane
	workspace
	editor
	search_bar
}

pub struct Entity implements Owned, Drop {
pub:
	kind EntityKind
pub mut:
	native Resource
}

@[markused]
fn (mut value Entity) drop() { value.native.drop() }

pub fn entity(kind EntityKind, native Resource) arc.Arc[vimsearch.Entity] {
	return arc.new(Entity{ kind: kind, native: native })
}

pub struct Snapshot implements Owned, Drop {
pub:
	selection OffsetRange
pub mut:
	native     Resource
	characters []Character
}

@[markused]
fn (mut snapshot Snapshot) drop() {
	snapshot.native.drop()
	release_characters(mut snapshot.characters)
}

fn release_characters(mut values []Character) { drop_owned(values) }

struct NativeMutex implements Owned, Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut value NativeMutex) drop() {
	if value.initialized {
		value.value.destroy()
		value.initialized = false
	}
}

struct VimData implements Owned {
mut:
	mode           Mode
	temp_mode      bool
	operator_stack []Operator
	search         []SearchState
}

pub struct VimCell implements Owned, Drop {
pub:
	host Host
mut:
	native Resource
	mutex  NativeMutex
	states []VimData
}

pub fn new_vim(native Resource, host Host, init VimInit) arc.Arc[vimsearch.VimCell] {
	mut incoming := init
	mut operators := []Operator{}
	take_operators(mut incoming.operator_stack, mut operators)
	owner := arc.new(VimCell{ native: native, host: host, states: [VimData{ mode: incoming.mode, temp_mode: incoming.temp_mode, operator_stack: operators, search: [SearchState{}] }] })
	// Native mutex addresses become stable only after the Arc allocation exists.
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	return owner
}

fn take_operators(mut source []Operator, mut target []Operator) {
	for source.len > 0 { target << source.pop() }
	target.reverse_in_place()
}

@[markused]
fn (mut cell VimCell) drop() {
	for cell.states.len > 0 { drop_owned(cell.states.pop()) }
	release_states(mut cell.states)
	cell.native.drop()
	cell.mutex.drop()
}

fn release_states(mut values []VimData) { drop_owned(values) }

struct Guard['a] implements Owned, Drop {
mut:
	cell   &'a VimCell
	data   &'a VimData
	locked bool = true
}

fn (cell &'a VimCell) borrow_mut['a]() Guard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return Guard{ cell: cell, data: unsafe { &inner.states[0] } }
}

@[markused]
fn (mut guard Guard) drop() {
	if guard.locked {
		guard.cell.mutex.value.unlock()
		guard.locked = false
	}
}

pub fn native_resource['a](owner &'a arc.Arc[vimsearch.VimCell]) &'a Resource {
	return &owner.get().native
}

pub struct SearchSnapshot implements Owned {
pub:
	mode                 Mode
	temp_mode            bool
	direction            Direction
	count                u64
	cmd_f_search         bool
	prior_selections     []AnchorRange
	prior_mode           Mode
	helix_select         bool
	prior_operator_count int
	operator_count       int
	subscription_count   int
}

pub fn inspect(owner &arc.Arc[vimsearch.VimCell]) SearchSnapshot {
	guard := owner.get().borrow_mut()
	result := SearchSnapshot{ mode: guard.data.mode, temp_mode: guard.data.temp_mode, direction: guard.data.search[0].direction, count: guard.data.search[0].count, cmd_f_search: guard.data.search[0].cmd_f_search, prior_selections: guard.data.search[0].prior_selections.clone(), prior_mode: guard.data.search[0].prior_mode, helix_select: guard.data.search[0].helix_select, prior_operator_count: guard.data.search[0].prior_operator.len, operator_count: guard.data.operator_stack.len, subscription_count: guard.data.search[0].dismiss_subscription.len }
	drop_owned(guard)
	return result
}

pub fn set_search_state(owner &arc.Arc[vimsearch.VimCell], state SearchState) {
	mut guard := owner.get().borrow_mut()
	replace_search(mut guard.data, state)
	drop_owned(guard)
}

fn replace_search(mut data VimData, state SearchState) {
	for data.search.len > 0 { drop_owned(data.search.pop()) }
	data.search << state
}

fn take_ranges(mut source []AnchorRange, mut target []AnchorRange) {
	for source.len > 0 { target << source.pop() }
	target.reverse_in_place()
}

pub struct DismissHandler implements Owned {
pub:
	vim arc.Weak[vimsearch.VimCell]
}

pub fn dismissed(handler &DismissHandler) {
	owner := handler.vim.upgrade() or { return }
	mut guard := owner.get().borrow_mut()
	if guard.data.search[0].prior_selections.len > 0 {
		mut prior := []AnchorRange{}
		take_ranges(mut guard.data.search[0].prior_selections, mut prior)
		owner.get().host.restore_selections(&owner.get().native, prior)
	}
	drop_owned(guard)
	drop_owned(owner)
}
