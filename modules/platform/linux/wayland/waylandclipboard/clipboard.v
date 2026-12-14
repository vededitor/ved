// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui_linux/src/linux/wayland/clipboard.rs.
module waylandclipboard

import encoding.utf8
import modules.gpui.gpuiplatform
import modules.platform.linux.linuxplatform
import os

/// Text mime types that we'll offer to other programs.
pub const text_mime_types = ['text/plain;charset=utf-8', 'UTF8_STRING', 'text/plain']
pub const file_list_mime_type = 'text/uri-list'

/// Text mime types that we'll accept from other programs.
pub const allowed_text_mime_types = ['text/plain;charset=utf-8', 'UTF8_STRING']

pub enum Selection {
	regular
	primary
}

pub struct Pipe {
pub:
	reader linuxplatform.Resource
	writer linuxplatform.Resource
}

// The Wayland host retains protocol objects by ID and registers level-triggered
// writable sources. The writer is borrowed only during receive_data.
pub interface Host {
mut:
	pipe() !Pipe
	receive_data(selection Selection, offer u64, mime &string, writer &linuxplatform.NativeResource) !
	flush() !
	insert_writable(source PendingWrite) !
}

/// Wrapper for `WlDataOffer` and `ZwpPrimarySelectionOfferV1`, used to help track mime types.
pub struct DataOffer implements Owned {
	id u64
mut:
	mime_types []string
}

pub fn new_offer(id u64) DataOffer {
	return DataOffer{ id: id }
}

pub fn (mut offer DataOffer) add_mime_type(mime string) {
	offer.mime_types << mime
}

pub fn (offer &DataOffer) has_mime_type(mime &string) bool {
	return *mime in offer.mime_types
}

fn (offer &DataOffer) receive_data(selection Selection, mime &string, mut host Host) !linuxplatform.Resource {
	pipe := host.pipe()!
	mut writer := pipe.writer
	defer { writer.drop() }
	host.receive_data(selection, offer.id, mime, writer.get()) or {
		mut reader := pipe.reader
		reader.drop()
		return err
	}
	return pipe.reader
}

fn (offer &DataOffer) read_bytes(selection Selection, mime &string, platform &linuxplatform.Host, mut host Host) ![]u8 {
	mut reader := offer.receive_data(selection, mime, mut host)!
	host.flush() or {
		reader.drop()
		return err
	}
	timeout := linuxplatform.Duration{ seconds: linuxplatform.pipe_read_timeout_ms / 1000 }
	return linuxplatform.read_fd_with_timeout(reader, timeout, platform)
}

fn (offer &DataOffer) read_text(selection Selection, platform &linuxplatform.Host, mut host Host) ?gpuiplatform.ClipboardItem {
	for mime in offer.mime_types {
		if mime !in allowed_text_mime_types { continue }
		bytes := offer.read_bytes(selection, &mime, platform, mut host) or {
			platform.log(.error, 'error reading clipboard pipe: ${err.msg()}')
			return none
		}
		text := bytes.bytestr()
		if !utf8.validate_str(text) {
			platform.log(.error, 'Failed to convert clipboard content to UTF-8')
			return none
		}
		// Normalize the text to unix line endings, otherwise
		// copying from eg: firefox inserts a lot of blank
		// lines, and that is super annoying.
		return gpuiplatform.clipboard_string(text.replace('\r\n', '\n'))
	}
	return none
}

fn (offer &DataOffer) read_image(selection Selection, platform &linuxplatform.Host, mut host Host) ?gpuiplatform.ClipboardItem {
	for format in [gpuiplatform.ImageFormat.png, .jpeg, .webp, .gif, .svg, .bmp, .tiff, .ico, .pnm] {
		mime := format.mime_type()
		if !offer.has_mime_type(&mime) { continue }
		bytes := offer.read_bytes(selection, &mime, platform, mut host) or {
			platform.log(.error, 'error reading clipboard pipe: ${err.msg()}')
			continue
		}
		return gpuiplatform.clipboard_owned_image(gpuiplatform.image_from_bytes(format, bytes))
	}
	return none
}

struct Slot {
mut:
	// Internal clipboard
	contents ?gpuiplatform.ClipboardItem
	// External clipboard
	offer ?DataOffer
	cached ?gpuiplatform.ClipboardItem
}

pub struct Clipboard implements Owned {
	platform linuxplatform.Host
	marker string
mut:
	regular Slot
	primary Slot
}

pub fn new(platform linuxplatform.Host) Clipboard {
	return Clipboard{ platform: platform, marker: 'pid/${os.getpid()}' }
}

pub fn (mut cb Clipboard) set(item gpuiplatform.ClipboardItem) {
	cb.regular.contents = item
}

pub fn (mut cb Clipboard) set_primary(item gpuiplatform.ClipboardItem) {
	cb.primary.contents = item
}

pub fn (mut cb Clipboard) set_offer(offer ?DataOffer) {
	cb.regular.cached = none
	cb.regular.offer = offer
}

pub fn (mut cb Clipboard) set_primary_offer(offer ?DataOffer) {
	cb.primary.cached = none
	cb.primary.offer = offer
}

pub fn (cb &Clipboard) self_mime() string {
	return cb.marker.clone()
}

fn (mut slot Slot) read(selection Selection, marker &string, platform &linuxplatform.Host, mut host Host) ?gpuiplatform.ClipboardItem {
	if slot.offer == none { return none }
	if slot.cached != none { return slot.cached.clone() }
	if slot.offer.has_mime_type(marker) {
		if slot.contents != none { return slot.contents.clone() }
		return none
	}
	item := slot.offer.read_text(selection, platform, mut host) or {
		slot.offer.read_image(selection, platform, mut host)?
	}
	slot.cached = item.clone()
	return item
}

pub fn (mut cb Clipboard) read(mut host Host) ?gpuiplatform.ClipboardItem {
	return cb.regular.read(.regular, &cb.marker, &cb.platform, mut host)
}

pub fn (mut cb Clipboard) read_primary(mut host Host) ?gpuiplatform.ClipboardItem {
	return cb.primary.read(.primary, &cb.marker, &cb.platform, mut host)
}

fn (slot &Slot) text() ?string {
	if item := slot.contents { return gpuiplatform.clipboard_text(&item) }
	return none
}

pub fn (cb &Clipboard) send(_ string, fd linuxplatform.Resource, mut host Host) ! {
	text := cb.regular.text() or {
		mut unused := fd
		unused.drop()
		return
	}
	cb.send_bytes(fd, text.bytes(), mut host)!
}

pub fn (cb &Clipboard) send_primary(_ string, fd linuxplatform.Resource, mut host Host) ! {
	text := cb.primary.text() or {
		mut unused := fd
		unused.drop()
		return
	}
	cb.send_bytes(fd, text.bytes(), mut host)!
}

pub fn (_ &Clipboard) send_bytes(fd linuxplatform.Resource, bytes []u8, mut host Host) ! {
	host.insert_writable(PendingWrite{ fd: fd, bytes: bytes })!
}

pub struct PendingWrite implements Owned {
pub:
	fd linuxplatform.Resource
	bytes []u8
mut:
	written int
}

pub struct WriteResult {
pub:
	count int
	would_block bool
}

pub interface Writer {
mut:
	// Return the number of bytes written, or set would_block on WouldBlock.
	write(fd &linuxplatform.NativeResource, bytes &[]u8, offset int) !WriteResult
}

pub enum PostAction {
	keep
	remove
}

pub fn (mut source PendingWrite) writable(mut writer Writer) PostAction {
	for source.written < source.bytes.len {
		count := writer.write(source.fd.get(), &source.bytes, source.written) or { return .remove }
		if count.would_block { return .keep }
		n := count.count
		if n <= 0 || n > source.bytes.len - source.written { return .remove }
		source.written += n
	}
	return .remove
}
