// SPDX-License-Identifier: Apache-2.0 OR MIT
module x11clipboard

import encoding.utf8

fn valid_utf8(bytes &[]u8) bool { return utf8.validate_str(bytes.bytestr()) }

pub fn parse_formats(bytes &[]u8) []u32 {
	mut formats := []u32{}
	for i := 0; i + 4 <= bytes.len; i += 4 {
		formats << u32((*bytes)[i]) | (u32((*bytes)[i + 1]) << 8) | (u32((*bytes)[i + 2]) << 16) | (u32((*bytes)[i + 3]) << 24)
	}
	return formats
}

fn (inner &Inner) read(formats &[]u32, selection ClipboardKind) !ClipboardData {
	if inner.is_owner(selection)! {
		index := inner.selection_of(selection)
		rlock inner.data {
			if inner.data.selections[index].present {
				for data in inner.data.selections[index].data {
					for format in *formats { if format == data.format { return data.clone() } }
				}
			}
		}
		return content_unavailable()
	}
	h := inner.host.get()
	mut reader := new_context(h, &inner.display)!
	defer { reader.drop() }
	mut preferred := ?u32(none)
	if result := inner.read_single(&reader, selection, inner.atoms.targets) {
		if result.format == inner.atoms.atom {
			available := parse_formats(&result.bytes)
			for format in *formats {
				if format in available {
					preferred = format
					break
				}
			}
		} else {
			inner.log(.trace, 'Unexpected clipboard TARGETS format ${inner.atom_name(result.format)}')
		}
	} else {
		debug := if err is ClipboardError { err.debug() } else { err.msg() }
		inner.log(.trace, 'Clipboard TARGETS query failed with ${debug}')
	}
	if format := preferred {
		data := inner.read_single(&reader, selection, format)!
		if data.format !in *formats {
			inner.log(.trace, 'Conversion to ${inner.atom_name(format)} responded with ${inner.atom_name(data.format)} which is not supported')
			return conversion_failure()
		}
		return data
	}
	inner.log(.trace, 'Falling back on attempting to convert clipboard to each format.')
	for format in *formats {
		if data := inner.read_single(&reader, selection, format) {
			if data.format in *formats { return data }
			inner.log(.trace, 'Conversion to ${inner.atom_name(format)} responded with ${inner.atom_name(data.format)} which is not supported')
			continue
		} else {
			if err is ClipboardError {
				if err.kind == .content_not_available { continue }
			}
			inner.log(.trace, 'Conversion to ${inner.atom_name(format)} failed: ${err.msg()}')
			return err
		}
	}
	inner.log(.trace, 'All conversions to supported formats failed.')
	return content_unavailable()
}

struct ReadProgress implements Owned {
mut:
	using_incr  bool
	incr_data   []u8
	timeout_end i64
}

enum ReadNotifyKind {
	got_data
	incr_started
	event_not_recognized
}

struct ReadNotify implements Owned {
pub:
	kind ReadNotifyKind
	data []ClipboardData
}

fn (inner &Inner) read_single(reader &XContext, selection ClipboardKind, target_format u32) !ClipboardData {
	h := inner.host.get()
	h.api.delete_property(&h.native, &reader.connection, reader.win_id, inner.atoms.arboard_clipboard) or { return into_unknown(err) }
	h.api.convert_selection(&h.native, &reader.connection, reader.win_id, inner.atom_of(selection), target_format, inner.atoms.arboard_clipboard, 0) or { return into_unknown(err) }
	h.api.sync_connection(&h.native, &reader.connection) or { return into_unknown(err) }
	inner.log(.trace, 'Finished `convert_selection`')
	mut progress := ReadProgress{ timeout_end: h.api.now_ms(&h.native) + long_timeout_ms }
	for h.api.now_ms(&h.native) < progress.timeout_end {
		maybe_event := h.api.poll_event(&h.native, &reader.connection) or { return into_unknown(err) }
		if !maybe_event.present {
			h.api.sleep_ms(&h.native, 1)
			continue
		}
		event := maybe_event.event
		match event.kind {
			.selection_notify {
				inner.log(.trace, 'Read SelectionNotify')
				result := inner.handle_read_selection_notify(reader, target_format, mut progress, event)!
				match result.kind {
					.got_data { return result.data[0].clone() }
					.incr_started { progress.timeout_end += short_timeout_ms }
					.event_not_recognized {}
				}
			}
			.property_notify {
				if inner.handle_read_property_notify(reader, target_format, mut progress, event)! {
					return ClipboardData{ bytes: progress.incr_data.clone(), format: target_format }
				}
			}
			else {
				inner.log(.trace, 'An unexpected event arrived while reading the clipboard: ${event.debug_text}')
			}
		}
	}
	inner.log(.info, 'Time-out hit while reading the clipboard.')
	return content_unavailable()
}

fn (inner &Inner) handle_read_selection_notify(reader &XContext, target_format u32, mut progress ReadProgress, event Event) !ReadNotify {
	if event.property == 0 || event.target != target_format { return content_unavailable() }
	if _ := inner.kind_of(event.selection) {
	} else {
		inner.log(.info, 'Received a SelectionNotify for a selection other than CLIPBOARD, PRIMARY or SECONDARY. This is unexpected.')
		return ReadNotify{ kind: .event_not_recognized }
	}
	if progress.using_incr {
		inner.log(.warning, 'Received a SelectionNotify while already expecting INCR segments.')
		return ReadNotify{ kind: .event_not_recognized }
	}
	h := inner.host.get()
	mut reply := h.api.get_property(&h.native, &reader.connection, PropertyQuery{ window: event.requestor, property: event.property, type_atom: 0 }) or { return into_unknown(err) }
	if reply.type_atom == inner.atoms.incr {
		reply = h.api.get_property(&h.native, &reader.connection, PropertyQuery{ window: event.requestor, property: event.property, type_atom: inner.atoms.incr }) or { return into_unknown(err) }
		inner.log(.trace, 'Receiving INCR segments')
		progress.using_incr = true
		if reply.value_len == 4 && reply.format == 32 {
			values := parse_formats(&reply.value)
			min_data_len := if values.len > 0 { values[0] } else { u32(0) }
			// Rust reserve is a capacity hint; length and bytes remain unchanged.
			if min_data_len > 0 {
				progress.incr_data = reserve_bytes(&progress.incr_data, int(min_data_len))
			}
		}
		return ReadNotify{ kind: .incr_started }
	}
	return ReadNotify{ kind: .got_data, data: [ClipboardData{ bytes: reply.value.clone(), format: reply.type_atom }] }
}

fn reserve_bytes(bytes &[]u8, additional int) []u8 {
	mut result := []u8{cap: bytes.len + additional}
	result << *bytes
	return result
}

fn (inner &Inner) handle_read_property_notify(reader &XContext, target_format u32, mut progress ReadProgress, event Event) !bool {
	if event.atom != inner.atoms.arboard_clipboard || event.state != .new_value { return false }
	if !progress.using_incr { return false }
	h := inner.host.get()
	expected := if target_format == inner.atoms.targets { inner.atoms.atom } else { target_format }
	reply := h.api.get_property(&h.native, &reader.connection, PropertyQuery{ window: event.window, property: event.atom, type_atom: expected }) or { return into_unknown(err) }
	if reply.value_len == 0 { return true }
	progress.incr_data << reply.value
	progress.timeout_end = h.api.now_ms(&h.native) + short_timeout_ms
	return false
}
