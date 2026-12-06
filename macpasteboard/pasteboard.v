// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/gpui_macos/src/pasteboard.rs.
module macpasteboard

import encoding.utf8
import sync.arc

pub enum ImageFormat {
	png
	jpeg
	webp
	gif
	svg
	bmp
	tiff
	ico
	pnm
}

pub struct ClipboardString implements IClone {
pub:
	text     string
	metadata ?string
}

pub struct Image implements IClone {
pub:
	format ImageFormat
	bytes  []u8
	id     u64
}

pub struct ExternalPaths implements IClone {
pub:
	paths []string
}

pub type ClipboardEntry = ClipboardString | Image | ExternalPaths

pub struct ClipboardItem {
pub:
	entries []ClipboardEntry
}

// The native array's downcast and nullable UTF8String are represented separately.
// Bytes are copied before the native autorelease pool can end.
pub struct NativeFilename implements IClone {
pub:
	is_string     bool
	utf8_c_string ?[]u8
}

pub struct NativeApi {
pub:
	filenames fn (u64) ?[]NativeFilename = no_filenames
	types     fn (u64) ?[]string         = no_types
	data      fn (u64, &string) ?[]u8    = no_data
	clear     fn (u64)                   = no_clear
	set_data  fn (u64, &string, &[]u8)   = no_set_data
}

fn no_filenames(_ u64) ?[]NativeFilename { return none }

fn no_types(_ u64) ?[]string { return none }

fn no_data(_ u64, _ &string) ?[]u8 { return none }

fn no_clear(_ u64) { panic('NSPasteboard.clearContents adapter is not connected') }

fn no_set_data(_ u64, _ &string, _ &[]u8) { panic('NSPasteboard.setData adapter is not connected') }

pub struct NativeLease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct NativeBoard implements Drop {
	lease arc.Arc[NativeLease]
	api   NativeApi
}

pub fn native_board(id u64, release fn (u64), api NativeApi) NativeBoard {
	return NativeBoard{ lease: arc.new(NativeLease{id, release}), api: api }
}

pub fn (board &NativeBoard) clone() NativeBoard {
	return NativeBoard{ lease: board.lease.clone(), api: board.api }
}

pub fn (mut board NativeBoard) drop() { board.lease.drop() }

pub enum BoardKind {
	general
	find
}

pub struct Factory {
pub:
	acquire fn (BoardKind) ?NativeBoard = unavailable_board
}

fn unavailable_board(_ BoardKind) ?NativeBoard { return none }

pub struct Pasteboard implements Drop {
	inner          NativeBoard
	text_hash_type string
	metadata_type  string
}

pub fn general(factory &Factory) ?Pasteboard {
	return new(factory.acquire(.general)?)
}

pub fn find(factory &Factory) ?Pasteboard {
	return new(factory.acquire(.find)?)
}

pub fn new(inner NativeBoard) Pasteboard {
	// These constructors return autoreleased objects, but a Pasteboard can
	// outlive the autorelease pool in which it was created.
	return Pasteboard{ inner: inner, text_hash_type: 'zed-text-hash'.to_owned(), metadata_type: 'zed-metadata'.to_owned() }
}

pub fn (mut board Pasteboard) drop() {
	board.inner.drop()
	unsafe {
		board.text_hash_type.free()
		board.metadata_type.free()
	}
}

pub fn (board &Pasteboard) read() ?ClipboardItem {
	id := board.inner.lease.get().id
	// Check for file paths first
	if filenames := board.inner.api.filenames(id) {
		mut paths := []string{}
		for file in filenames {
			if !file.is_string { continue }
			bytes := file.utf8_c_string or { continue }
			mut end := 0
			for end < bytes.len && bytes[end] != 0 { end++ }
			prefix := bytes[..end]
			paths << lossy_utf8(&prefix)
		}
		if paths.len > 0 {
			mut entries := []ClipboardEntry{}
			entries << ClipboardEntry(ExternalPaths{ paths: paths })
			// Also include the string representation so text editors can
			// paste the path as text.
			if string_item := board.read_string_from_pasteboard() { entries << string_item }
			return ClipboardItem{ entries: entries }
		}
	}
	// Next, check for a plain string.
	if string_entry := board.read_string_from_pasteboard() {
		return ClipboardItem{ entries: [string_entry] }
	}
	// Finally, try the various supported image types.
	for format in [ImageFormat.png, .jpeg, .webp, .gif, .svg, .bmp, .tiff, .ico, .pnm] {
		if item := board.read_image(format) { return item }
	}
	return none
}

pub fn (board &Pasteboard) read_image(format ImageFormat) ?ClipboardItem {
	kind := ut_type_from(format)
	types := board.inner.api.types(board.inner.lease.get().id)?
	if kind.value !in types { return none }
	bytes := board.data_for_type(&kind.value)?
	id := image_bytes_hash(&bytes)
	return ClipboardItem{ entries: [ClipboardEntry(Image{ format: format, bytes: bytes, id: id })] }
}

pub fn (board &Pasteboard) read_string_from_pasteboard() ?ClipboardEntry {
	types := board.inner.api.types(board.inner.lease.get().id)?
	string_type := 'public.utf8-plain-text'
	if string_type !in types { return none }
	bytes := board.data_for_type(&string_type)?
	text := lossy_utf8(&bytes)
	mut metadata := ?string(none)
	if hash_bytes := board.data_for_type(&board.text_hash_type) {
		if hash_bytes.len == 8 {
			mut expected := u64(0)
			for byte in hash_bytes { expected = (expected << 8) | u64(byte) }
			if metadata_bytes := board.data_for_type(&board.metadata_type) {
				if expected == clipboard_text_hash(&text) && utf8.validate(metadata_bytes.data, metadata_bytes.len) {
					metadata = metadata_bytes.bytestr()
				}
			}
		}
	}
	return ClipboardEntry(ClipboardString{ text: text, metadata: metadata })
}

pub fn (board &Pasteboard) data_for_type(kind &string) ?[]u8 {
	return board.inner.api.data(board.inner.lease.get().id, kind)
}

pub fn (board &Pasteboard) write(item ClipboardItem) {
	if item.entries.len == 0 {
		// Writing an empty list of entries just clears the clipboard.
		board.inner.api.clear(board.inner.lease.get().id)
		return
	}
	if item.entries.len == 1 {
		entry := item.entries[0]
		match entry {
			ClipboardString { board.write_plaintext(&entry) }
			Image { board.write_image(&entry) }
			ExternalPaths {}
		}
		return
	}
	// Agus NB: We're currently only writing string entries to the clipboard when we have more than one.
	//
	// This was the existing behavior before I refactored the outer clipboard code:
	// https://github.com/zed-industries/zed/blob/65f7412a0265552b06ce122655369d6cc7381dd6/crates/gpui/src/platform/mac/platform.rs#L1060-L1110
	//
	// Note how `any_images` is always `false`. We should fix that, but that's orthogonal to the refactor.
	mut text := ''
	mut metadata := ?string(none)
	for entry in item.entries {
		if entry is ClipboardString {
			text += entry.text
			if metadata == none {
				if value := entry.metadata { metadata = value.clone() }
			}
		}
	}
	combined := ClipboardString{ text: text, metadata: metadata }
	board.write_plaintext(&combined)
}

pub fn (board &Pasteboard) write_plaintext(value &ClipboardString) {
	id := board.inner.lease.get().id
	board.inner.api.clear(id)
	kind := 'public.utf8-plain-text'
	bytes := value.text.bytes()
	board.inner.api.set_data(id, &kind, &bytes)
	if metadata := value.metadata {
		hash := clipboard_text_hash(&value.text)
		mut hash_bytes := []u8{len: 8}
		for i in 0 .. 8 { hash_bytes[i] = u8(hash >> ((7 - i) * 8)) }
		board.inner.api.set_data(id, &board.text_hash_type, &hash_bytes)
		metadata_bytes := metadata.bytes()
		board.inner.api.set_data(id, &board.metadata_type, &metadata_bytes)
	}
}

pub fn (board &Pasteboard) write_image(image &Image) {
	id := board.inner.lease.get().id
	board.inner.api.clear(id)
	kind := ut_type_from(image.format)
	board.inner.api.set_data(id, &kind.value, &image.bytes)
}

// See https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/
pub struct UTType implements IClone {
	value string
}

pub fn ut_type_from(format ImageFormat) UTType {
	return match format {
		.png { png() }
		.jpeg { jpeg() }
		.tiff { tiff() }
		.webp { webp() }
		.gif { gif() }
		.bmp { bmp() }
		.svg { svg() }
		.ico { ico() }
		.pnm { pnm() }
	}
}

pub fn png() UTType { return UTType{'public.png'.to_owned()} }

pub fn jpeg() UTType { return UTType{'public.jpeg'.to_owned()} }

pub fn gif() UTType { return UTType{'com.compuserve.gif'.to_owned()} }

pub fn webp() UTType { return UTType{'org.webmproject.webp'.to_owned()} }

pub fn bmp() UTType { return UTType{'com.microsoft.bmp'.to_owned()} }

pub fn svg() UTType { return UTType{'public.svg-image'.to_owned()} }

pub fn ico() UTType { return UTType{'com.microsoft.ico'.to_owned()} }

pub fn tiff() UTType { return UTType{'public.tiff'.to_owned()} }

pub fn pnm() UTType { return UTType{'public.pbm'.to_owned()} }

pub fn (kind &UTType) inner() string { return kind.value.clone() }
