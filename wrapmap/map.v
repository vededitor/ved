// SPDX-License-Identifier: GPL-3.0-or-later
module wrapmap

import sync.arc

pub struct WrapMap implements Owned {
	services arc.Arc[Services]
mut:
	snapshot           WrapSnapshot
	pending_edits      []PendingEdit
	interpolated_edits WrapPatch
	edits_since_sync   WrapPatch
	wrap_width         ?f32
	soft_wrap_indent   SoftWrapIndent = .same
	background_task    []Task
	font               Font
	font_size          f32
}

pub struct SyncResult implements Owned {
pub:
	snapshot WrapSnapshot
	edits    WrapPatch
}

pub fn new_map(tab TabSnapshot, font Font, font_size f32, width ?f32, services arc.Arc[Services]) !(WrapMap, WrapSnapshot) {
	mut state := WrapMap{ snapshot: new_snapshot(tab), font: font, font_size: font_size, services: services }
	state.set_wrap_width(width)!
	state.edits_since_sync = WrapPatch{}
	snapshot := state.snapshot.clone()
	return state, snapshot
}

pub fn (state &WrapMap) is_rewrapping() bool {
	return state.background_task.len > 0 || (state.wrap_width != none && state.snapshot.interpolated)
}

pub fn (state &WrapMap) current_snapshot() WrapSnapshot { return state.snapshot.clone() }

pub fn (mut state WrapMap) sync(tab TabSnapshot, edits []TabEdit) !SyncResult {
	if state.wrap_width != none {
		state.pending_edits << PendingEdit{ snapshot: tab, edits: edits }
		state.flush_edits()!
	} else {
		change := state.snapshot.interpolate(tab, &edits)
		state.edits_since_sync = compose(state.services.get(), &state.edits_since_sync, &change)!
		state.snapshot.interpolated = false
	}
	assert state.background_task.len > 0 || state.wrap_width == none || !state.snapshot.interpolated
	result := SyncResult{ snapshot: state.snapshot.clone(), edits: state.edits_since_sync.clone() }
	state.edits_since_sync = WrapPatch{}
	return result
}

pub fn (mut state WrapMap) set_font_with_size(font Font, size f32) !bool {
	if font == state.font && size == state.font_size { return false }
	state.font = font
	state.font_size = size
	state.rewrap()!
	return true
}

pub fn (mut state WrapMap) set_wrap_width(width ?f32) !bool {
	if width == state.wrap_width { return false }
	state.wrap_width = width
	state.rewrap()!
	return true
}

pub fn (mut state WrapMap) set_soft_wrap_indent(indent SoftWrapIndent) !bool {
	if indent == state.soft_wrap_indent { return false }
	state.soft_wrap_indent = indent
	state.rewrap()!
	return true
}

pub fn (state &WrapMap) indent_adjustment(tab_size u32) IndentAdjustment {
	return indent_adjustment_for(state.soft_wrap_indent, tab_size)
}

pub fn (mut state WrapMap) rewrap() ! {
	state.background_task = []Task{}
	state.interpolated_edits = WrapPatch{}
	state.pending_edits = []PendingEdit{}
	if width := state.wrap_width {
		tab := state.snapshot.tab_snapshot.clone()
		range := PointRange{ end: tab.max_point() }
		rows := tab.max_point().row + 1
		mut work := Work{ snapshot: state.snapshot.clone(), pending: [PendingEdit{ snapshot: tab, edits: [TabEdit{ old: range, new: range }] }], width: width, indent: state.soft_wrap_indent, font: state.font.clone(), font_size: state.font_size, services: state.services.clone() }
		if rows < u32(wrap_yield_row_interval) {
			mut result := work.run()!
			defer { result.drop() }
			state.snapshot = result.snapshot.clone()
			state.edits_since_sync = compose(state.services.get(), &state.edits_since_sync, &result.edits)!
		} else {
			dispatch := state.services.get().dispatch(state.services.get().resource.get(), work, 5)!
			state.apply_dispatch(dispatch)!
		}
	} else {
		old_rows := state.snapshot.max_point().row() + 1
		summary := state.snapshot.tab_snapshot.text_summary()
		state.snapshot.transforms = []Transform{}
		if summary.lines != Point{} { state.snapshot.transforms << isomorphic(summary) }
		new_rows := state.snapshot.max_point().row() + 1
		state.snapshot.interpolated = false
		change := WrapPatch{ edits: [WrapEdit{ old: RowRange{ end: old_rows }, new: RowRange{ end: new_rows } }] }
		state.edits_since_sync = compose(state.services.get(), &state.edits_since_sync, &change)!
	}
}

fn (mut state WrapMap) apply_dispatch(dispatch Dispatch) ! {
	mut owned := dispatch
	defer { owned.drop() }
	assert (owned.results.len == 1 && owned.tasks.len == 0) || (owned.results.len == 0 && owned.tasks.len == 1)
	if owned.results.len == 1 {
		state.snapshot = owned.results[0].snapshot.clone()
		state.edits_since_sync = compose(state.services.get(), &state.edits_since_sync, &owned.results[0].edits)!
	} else {
		state.background_task << owned.tasks.pop()
	}
}

pub fn (mut state WrapMap) flush_edits() ! {
	if !state.snapshot.interpolated {
		mut count := 0
		for i in 0 .. state.pending_edits.len {
			if state.pending_edits[i].snapshot.version <= state.snapshot.tab_snapshot.version {
				count++
			} else {
				break
			}
		}
		if count > 0 { state.discard_pending(count) }
	}
	if state.pending_edits.len == 0 { return }
	if width := state.wrap_width {
		if state.background_task.len == 0 {
			mut rows := u64(0)
			for i in 0 .. state.pending_edits.len {
				for e in state.pending_edits[i].edits {
					rows += u64(saturating_sub(e.new.end.row, e.new.start.row) + 1)
				}
			}
			mut work := Work{ snapshot: state.snapshot.clone(), pending: state.pending_edits.clone(), width: width, indent: state.soft_wrap_indent, font: state.font.clone(), font_size: state.font_size, services: state.services.clone() }
			if u64(state.pending_edits.len) + rows < u64(wrap_yield_row_interval) {
				mut result := work.run()!
				defer { result.drop() }
				state.snapshot = result.snapshot.clone()
				state.edits_since_sync = compose(state.services.get(), &state.edits_since_sync, &result.edits)!
			} else {
				dispatch := state.services.get().dispatch(state.services.get().resource.get(), work, 1)!
				state.apply_dispatch(dispatch)!
			}
		}
	}
	was_interpolated := state.snapshot.interpolated
	mut count := 0
	for i in 0 .. state.pending_edits.len {
		if state.pending_edits[i].snapshot.version <= state.snapshot.tab_snapshot.version {
			count++
		} else {
			change := state.snapshot.interpolate(state.pending_edits[i].snapshot.clone(), &state.pending_edits[i].edits)
			state.edits_since_sync = compose(state.services.get(), &state.edits_since_sync, &change)!
			state.interpolated_edits = compose(state.services.get(), &state.interpolated_edits, &change)!
		}
	}
	if !was_interpolated && count > 0 { state.discard_pending(count) }
}

// Native executor completion applies the source's owned continuation. Dropping
// the state cancels its unique task; no callback holds a borrowed state pointer.
pub fn (mut state WrapMap) poll() !bool {
	if state.background_task.len == 0 { return false }
	mut result := state.services.get().poll_task(state.services.get().resource.get(), &state.background_task[0])!
	defer { result.drop() }
	if result.results.len == 0 { return false }
	assert result.results.len == 1
	state.snapshot = result.results[0].snapshot.clone()
	inverse := state.interpolated_edits.invert()
	state.interpolated_edits = WrapPatch{}
	restored := compose(state.services.get(), &state.edits_since_sync, &inverse)!
	state.edits_since_sync = compose(state.services.get(), &restored, &result.results[0].edits)!
	state.background_task = []Task{}
	state.flush_edits()!
	state.services.get().notify(state.services.get().resource.get())!
	return true
}

fn (mut state WrapMap) discard_pending(count int) {
	for i in 0 .. count { state.pending_edits[i].drop() }
	state.pending_edits.delete_many(0, count)
}
