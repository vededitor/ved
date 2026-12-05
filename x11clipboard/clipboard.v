// SPDX-License-Identifier: Apache-2.0 OR MIT
module x11clipboard

import sync.arc

struct GlobalClipboard implements Owned, Drop {
mut:
	inner         arc.Arc[Inner] @[required]
	server_handle NativeHandle   @[required]
}

fn (mut global GlobalClipboard) drop() {
	global.server_handle.drop()
	global.inner.drop()
}

struct ProcessData {
mut:
	global    []GlobalClipboard
	handovers []NativeHandle
}

struct ProcessState implements Owned, Drop {
mut:
	host arc.Arc[Host] @[required]
	data shared ProcessData
}

fn (mut state ProcessState) drop() {
	lock state.data {
		for state.data.global.len > 0 {
			mut item := state.data.global.pop()
			item.drop()
		}
		for state.data.handovers.len > 0 {
			mut item := state.data.handovers.pop()
			item.drop()
		}
		state.data.global = []GlobalClipboard{}
		state.data.handovers = []NativeHandle{}
	}
	state.host.drop()
}

// The application owns one process registry, replacing Rust's two process statics.
// Its clones are the same registry; independently created registries model processes.
pub struct ClipboardProcess implements Owned, IClone, Drop {
mut:
	owner arc.Arc[ProcessState] @[required]
}

pub fn new_process(runtime NativeHandle, api NativeApi) ClipboardProcess {
	return ClipboardProcess{ owner: arc.new(ProcessState{ host: arc.new(Host{ native: runtime, api: api }), data: ProcessData{} }) }
}

pub fn (process &ClipboardProcess) clone() ClipboardProcess {
	return ClipboardProcess{ owner: process.owner.clone() }
}

pub fn (mut process ClipboardProcess) drop() { process.owner.drop() }

pub struct Clipboard implements Owned, IClone, Drop {
mut:
	inner    arc.Arc[Inner]        @[required]
	process  arc.Arc[ProcessState] @[required]
	released bool
}

pub fn (process &ClipboardProcess) clipboard(display string) !Clipboard {
	state := process.owner.get()
	lock state.data {
		if state.data.global.len > 0 {
			return Clipboard{ inner: state.data.global[0].inner.clone(), process: process.owner.clone() }
		}
		mut context := new_inner(state.host.clone(), &display)!
		defer { context.drop() }
		host := state.host.get()
		join := host.api.spawn_server(&host.native, new_server_task(context.clone())) or { panic(err.msg()) }
		state.data.global << GlobalClipboard{ inner: context.clone(), server_handle: join }
		return Clipboard{ inner: context.clone(), process: process.owner.clone() }
	}
}

pub fn (clipboard &Clipboard) clone() Clipboard {
	return Clipboard{ inner: clipboard.inner.clone(), process: clipboard.process.clone() }
}

pub fn (clipboard &'a Clipboard) server_lease['a]() &'a NativeLease {
	return clipboard.inner.get().server.connection.lease()
}

pub fn (clipboard &Clipboard) server_weak() NativeWeak {
	return clipboard.inner.get().server.connection.downgrade()
}

pub fn (clipboard &Clipboard) set_text(message string, selection ClipboardKind, wait WaitConfig) ! {
	inner := clipboard.inner.get()
	inner.write([ClipboardData{ bytes: message.bytes(), format: inner.atoms.utf8_string }], selection, wait)!
}

pub fn (clipboard &Clipboard) image_format_atom(format ImageFormat) u32 {
	atoms := clipboard.inner.get().atoms
	return match format {
		.png { atoms.png_mime }
		.jpeg { atoms.jpeg_mime }
		.webp { atoms.webp_mime }
		.gif { atoms.gif_mime }
		.svg { atoms.svg_mime }
		.bmp { atoms.bmp_mime }
		.tiff { atoms.tiff_mime }
		.ico { atoms.ico_mime }
		.pnm { atoms.pnm_mime }
	}
}

pub fn (clipboard &Clipboard) set_image(image Image, selection ClipboardKind, wait WaitConfig) ! {
	inner := clipboard.inner.get()
	// The pinned source computes this atom, then labels every image PNG. Preserve it.
	_ = clipboard.image_format_atom(image.format)
	inner.write([ClipboardData{ bytes: image.bytes.clone(), format: inner.atoms.png_mime }], selection, wait)!
}

pub fn (clipboard &Clipboard) get_any(selection ClipboardKind) !ClipboardItem {
	inner := clipboard.inner.get()
	image_formats := [ImageFormat.png, .jpeg, .webp, .gif, .svg, .bmp, .tiff, .ico, .pnm]
	mut format_atoms := []u32{}
	for format in image_formats { format_atoms << clipboard.image_format_atom(format) }
	format_atoms << [inner.atoms.utf8_string, inner.atoms.utf8_mime_0, inner.atoms.utf8_mime_1,
		inner.atoms.string_atom, inner.atoms.text, inner.atoms.text_mime_unknown]
	result := inner.read(&format_atoms, selection)!
	atom_name := inner.atom_name(result.format)
	inner.log(.trace, 'read clipboard as format ${rust_debug_string(&atom_name)}')
	for format in image_formats {
		if result.format == clipboard.image_format_atom(format) {
			h := inner.host.get()
			id := h.api.hash_bytes(&h.native, &result.bytes)
			return ClipboardItem{ kind: .image, images: [Image{ id: id, format: format, bytes: result.bytes.clone() }] }
		}
	}
	mut text := ''
	if result.format == inner.atoms.string_atom {
		mut chars := []rune{}
		for byte in result.bytes { chars << rune(byte) }
		text = chars.string()
	} else {
		if !valid_utf8(&result.bytes) { return conversion_failure() }
		text = result.bytes.bytestr()
	}
	return ClipboardItem{ kind: .text, text: text }
}

pub fn (clipboard &Clipboard) is_owner(selection ClipboardKind) bool {
	return clipboard.inner.get().is_owner(selection) or { false }
}

pub fn (mut clipboard Clipboard) drop() {
	if clipboard.released { return }
	clipboard.released = true
	state := clipboard.process.get()
	lock state.data {
		if clipboard.inner.strong_count() == 3 && state.data.global.len > 0 {
			global := state.data.global.pop()
			task := HandoverTask{ contexts: [clipboard.inner.clone()], globals: [global] }
			h := state.host.get()
			if handover := h.api.spawn_handover(&h.native, task) {
				state.data.handovers << handover
			} else {
				clipboard.inner.get().log(.error, 'Failed to hand the clipboard over to the clipboard manager: ${err.msg()}')
			}
		}
	}
	clipboard.inner.drop()
	clipboard.process.drop()
}

pub struct HandoverTask implements Owned, Drop {
mut:
	contexts []arc.Arc[Inner]
	globals  []GlobalClipboard
}

pub fn (mut task HandoverTask) drop() {
	for task.globals.len > 0 {
		mut global := task.globals.pop()
		global.drop()
	}
	for task.contexts.len > 0 {
		mut context := task.contexts.pop()
		context.drop()
	}
	task.globals = []GlobalClipboard{}
	task.contexts = []arc.Arc[Inner]{}
}

pub fn shut_down(task HandoverTask) {
	mut owned := task
	defer { owned.drop() }
	if owned.contexts.len == 0 || owned.globals.len == 0 { return }
	inner := owned.contexts[0].get()
	h := inner.host.get()
	inner.ask_clipboard_manager_to_request_our_data() or { inner.log(.error, 'Could not hand the clipboard data over to the clipboard manager: ${err.msg()}') }
	h.api.destroy_window(&h.native, &inner.server.connection, inner.server.win_id) or {
		inner.log(.error, 'Failed to destroy the clipboard window. Error: ${err.msg()}')
		return
	}
	h.api.flush(&h.native, &inner.server.connection) or {
		inner.log(.error, 'Failed to flush the clipboard window. Error: ${err.msg()}')
		return
	}
	result := h.api.join_thread(&h.native, &owned.globals[0].server_handle)
	report_server_join(inner, &result)
}

fn report_server_join(inner &Inner, result &JoinResult) {
	if result.panicked {
		if message := result.message {
			inner.log(.error, "The clipboard server thread panicked. Panic message: '${message}'")
		} else {
			inner.log(.error, 'The clipboard server thread panicked.')
		}
	}
}

pub fn (process &ClipboardProcess) wait_for_clipboard_handovers() {
	state := process.owner.get()
	mut handovers := []NativeHandle{}
	lock state.data {
		for state.data.handovers.len > 0 { handovers << state.data.handovers.pop_left() }
	}
	h := state.host.get()
	for handovers.len > 0 {
		mut join_handle := handovers.pop_left()
		result := h.api.join_thread(&h.native, &join_handle)
		if result.panicked {
			message := 'The clipboard handover thread panicked.'
			h.api.log(&h.native, .error, &message)
		}
		join_handle.drop()
	}
}
