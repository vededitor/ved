// SPDX-License-Identifier: GPL-3.0-or-later
module terminalelement

import sync.arc

pub fn new_native(id u64, release fn (u64)) Native {
	$if !ownership ? {
		$compile_error('terminalelement requires V -ownership')
	}
	shared state := NativeParents{}
	return Native{ id: id, core: arc.new(NativeCore{ id: id, release: release, state: state }) }
}

pub fn native_with_parent(id u64, release fn (u64), parent &Native) Native {
	native := new_native(id, release)
	return retain_native(native, parent)
}

pub fn clone_native(value &Native) Native {
	return Native{ id: value.id, core: value.core.clone() }
}

pub fn (value &Native) clone() Native { return clone_native(value) }

@[markused]
pub fn (mut value Native) drop() { value.core.drop() }

@[markused]
fn (mut value NativeCore) drop() {
	release_native_core(mut value)
}

fn release_native_core(mut value NativeCore) {
	value.release(value.id)
	mut retained := Natives{}
	lock value.state {
		retained.values = value.state.keepers.clone()
		value.state.keepers.clear()
	}
}

pub fn native_strong_count(value &Native) u64 { return value.core.strong_count() }

pub fn downgrade_native(value &Native) WeakNative {
	return WeakNative{ id: value.id, core: value.core.downgrade() }
}

pub fn (value &WeakNative) clone() WeakNative {
	return WeakNative{ id: value.id, core: value.core.clone() }
}

@[markused]
pub fn (mut value WeakNative) drop() { value.core.drop() }

pub fn upgrade_native(value &WeakNative) Natives {
	if core := value.core.upgrade() {
		return Natives{ values: [Native{ id: value.id, core: core }] }
	}
	return Natives{}
}

// Attach dependencies to the original Arc allocation, preserving WeakEntity identity.
fn retain_native(value Native, parent &Native) Native {
	if !arc.ptr_eq(&value.core, &parent.core) {
		core := value.core.get()
		lock core.state {
			mut present := false
			for keeper in core.state.keepers {
				if arc.ptr_eq(&keeper.core, &parent.core) { present = true }
			}
			if !present { core.state.keepers << clone_native(parent) }
		}
	}
	return clone_native(&value)
}

pub fn clone_host(host &Host) Host {
	return Host{
		owner:      clone_native(&host.owner)
		snapshot:   host.snapshot
		call:       host.call
		create:     host.create
		shape:      host.shape
		contrast:   host.contrast
		palette:    host.palette
		bind:       host.bind
		bind_input: host.bind_input
		debug:      host.debug
	}
}

pub fn (host &Host) clone() Host { return clone_host(host) }

fn snapshot(host &Host, kind SnapshotKind, target u64, focus u64, hitbox u64) Snapshot {
	return host.snapshot(host.owner.id, SnapshotRequest{ kind: kind, target: target, focus: focus, hitbox: hitbox }) or { panic(err) }
}

fn call(host &Host, command Command) Reply {
	return host.call(host.owner.id, &command) or { panic(err) }
}

fn create(host &Host, request CreateRequest) Native {
	value := host.create(host.owner.id, &request) or { panic(err) }
	return retain_native(value, &host.owner)
}

fn shape_line(host &Host, request ShapeRequest) ShapedLine {
	value := host.shape(host.owner.id, &request) or { panic(err) }
	return ShapedLine{ owner: retain_native(clone_native(&value.owner), &host.owner), width: value.width }
}

fn bind(host &Host, callback Callback) { host.bind(host.owner.id, callback) or { panic(err) } }

fn bind_input(host &Host, focus u64, handler TerminalInputHandler) {
	host.bind_input(host.owner.id, focus, handler) or { panic(err) }
}

fn native_debug(host &Host, request DebugRequest) string {
	return host.debug(host.owner.id, &request) or { panic(err) }
}

fn render_block(host &Host, block &BlockProperties, dimensions TerminalBounds) Native {
	value := block.render(block.owner.id, host.owner.id, dimensions) or { panic(err) }
	with_block := retain_native(value, &block.owner)
	return retain_native(with_block, &host.owner)
}

fn missing_release(_ u64) { panic('terminalelement native release adapter is required') }

fn missing_snapshot(_ u64, _ SnapshotRequest) !Snapshot {
	return error('terminalelement native snapshot adapter is required')
}

fn missing_call(_ u64, _ &Command) !Reply {
	return error('terminalelement GPUI/terminal operation adapter is required')
}

fn missing_create(_ u64, _ &CreateRequest) !Native {
	return error('terminalelement GPUI native factory adapter is required')
}

fn missing_shape(_ u64, _ &ShapeRequest) !ShapedLine {
	return error('terminalelement text-system shape_line adapter is required')
}

fn missing_contrast(_ u64, _ Hsla, _ Hsla, _ f32) !Hsla {
	return error('terminalelement ensure_minimum_contrast adapter is required')
}

fn missing_palette(_ u64, _ Color, _ Theme) !Hsla {
	return error('terminalelement terminal RGB/indexed-color adapter is required')
}

fn missing_bind(_ u64, _ Callback) ! {
	return error('terminalelement GPUI callback registrar adapter is required')
}

fn missing_bind_input(_ u64, _ u64, _ TerminalInputHandler) ! {
	return error('terminalelement GPUI input-handler registrar adapter is required')
}

fn missing_debug(_ u64, _ &DebugRequest) !string {
	return error('terminalelement dependency Rust Debug adapter is required')
}

fn missing_render(_ u64, _ u64, _ TerminalBounds) !Native {
	return error('terminalelement captured BlockProperties render adapter is required')
}

pub fn indexed_cell_point(value &IndexedCell) GridPoint { return value.point }

pub fn indexed_cell_cell(value &IndexedCell) Cell { return value.cell.clone() }

pub fn (value &IndexedCell) point() GridPoint { return indexed_cell_point(value) }

pub fn (value &IndexedCell) cell() Cell { return indexed_cell_cell(value) }

pub fn borrowed_indexed_cell_point(value &BorrowedIndexedCell) GridPoint {
	return value.value.point
}

pub fn borrowed_indexed_cell_cell(value &BorrowedIndexedCell) Cell {
	return value.value.cell.clone()
}

pub fn (value &BorrowedIndexedCell) point() GridPoint { return borrowed_indexed_cell_point(value) }

pub fn (value &BorrowedIndexedCell) cell() Cell { return borrowed_indexed_cell_cell(value) }

pub fn example_summary() string {
	return 'Terminal element: owned terminal/view/focus captures, grid batching, viewport layout, IME and native painting'.to_owned()
}
