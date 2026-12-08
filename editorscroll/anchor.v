module editorscroll

import sync
import sync.arc

pub fn new_scroll_anchor() ScrollAnchor { return ScrollAnchor{} }

pub fn (anchor ScrollAnchor) scroll_position(snapshot &SnapshotCore) FloatPoint {
	y := if anchor.anchor.kind == .minimum {
		f64(0)
	} else {
		float_max(0.0, anchor.offset.y + f64(snapshot.anchor_display_fn(snapshot, anchor.anchor).row))
	}
	return FloatPoint{anchor.offset.x, y}
}

pub fn (anchor ScrollAnchor) top_row(buffer &BufferSnapshot) u32 {
	return buffer.anchor_point_fn(buffer, anchor.anchor).row
}

pub fn (state SharedScrollAnchor) scroll_position(snapshot &DisplaySnapshot) FloatPoint {
	return state.scroll_anchor.scroll_position(snapshot.resolve_core(state.display_map_id))
}

pub fn (state SharedScrollAnchor) scroll_top_display_point(snapshot &DisplaySnapshot) DisplayPoint {
	core := snapshot.resolve_core(state.display_map_id)
	return core.anchor_display_fn(core, state.scroll_anchor.anchor)
}

pub fn new_active_scrollbar_state(axis Axis, thumb_state ScrollbarThumbState) ActiveScrollbarState {
	return ActiveScrollbarState{axis, thumb_state}
}

pub fn (state ActiveScrollbarState) thumb_state_for_axis(axis Axis) ?ScrollbarThumbState {
	return if state.axis == axis { ?ScrollbarThumbState(state.thumb_state) } else { none }
}

@[heap]
struct SharedAnchorCell {
mut:
	mutex &sync.Mutex
	value SharedScrollAnchor
}

// Only raw native allocations live in this Drop value. The Arc itself uses
// standard derived ownership cleanup; no owned descendants are hidden by Drop.
struct SharedAnchorStorage implements Drop {
	cell &SharedAnchorCell
}

fn (mut storage SharedAnchorStorage) drop() {
	mut cell := unsafe { storage.cell }
	cell.mutex.destroy()
	unsafe {
		free(cell.mutex)
		free(cell)
	}
}

pub struct SharedAnchorEntity implements IClone {
	owner arc.Arc[SharedAnchorStorage]
}

pub fn new_shared_anchor(value SharedScrollAnchor) SharedAnchorEntity {
	return SharedAnchorEntity{ owner: arc.new(SharedAnchorStorage{ cell: &SharedAnchorCell{ mutex: sync.new_mutex(), value: value } }) }
}

pub fn (entity &SharedAnchorEntity) clone() SharedAnchorEntity {
	return SharedAnchorEntity{ owner: entity.owner.clone() }
}

pub fn (entity &SharedAnchorEntity) read() SharedScrollAnchor {
	mut cell := unsafe { entity.owner.get().cell }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	return cell.value
}

pub fn (entity &SharedAnchorEntity) write(value SharedScrollAnchor) {
	mut cell := unsafe { entity.owner.get().cell }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	cell.value = value
}

pub fn (entity &SharedAnchorEntity) strong_count() u64 { return entity.owner.strong_count() }

pub struct WeakAnchorEntity {
	owner arc.Weak[SharedAnchorStorage]
}

pub fn (entity &SharedAnchorEntity) downgrade() WeakAnchorEntity {
	return WeakAnchorEntity{ owner: entity.owner.downgrade() }
}

pub fn (weak &WeakAnchorEntity) upgrade() ?SharedAnchorEntity {
	owner := weak.owner.upgrade() or { return none }
	return SharedAnchorEntity{ owner: owner }
}
