// SPDX-License-Identifier: Apache-2.0
// crates/gpui_windows/src/clipboard.rs at 1ee5d079e0c70319134f3579db345be210b808bb, rank 824.
module windowsclipboard

import encoding.utf16
import sync.arc

pub const cf_unicode_text = u32(13)
pub const cf_dib = u32(8)
pub const cf_hdrop = u32(15)
pub const dragdrop_get_files_count = u32(0xffffffff)
pub enum ImageFormat { png jpeg webp gif bmp tiff svg other }
pub struct ClipboardString { pub: text string metadata []string }
pub struct Image { pub: format ImageFormat bytes []u8 id u64 }
pub struct ExternalPaths { pub: paths []string }
pub type ClipboardEntry = ClipboardString | Image | ExternalPaths
pub struct ClipboardItem { pub: entries []ClipboardEntry }
pub struct Formats { pub: hash u32 metadata u32 svg u32 gif u32 png u32 jpg u32 }
pub struct ReadLock { pub: bytes []u8 view u64 }
@[noinit]
pub struct DecodedImage implements Drop { pub: id u64 release fn (u64) @[required] }
pub fn (mut image DecodedImage) drop() { image.release(image.id) }

// Windows and image-codec APIs are external to this source. The ui2 Windows
// host supplies them; callback captures are retained by the owning Arc.
pub struct NativeApi {
pub:
	register_format fn (string) u32 = missing_register
	open fn () ! = missing_void
	close fn () ! = missing_void
	empty fn () ! = missing_void
	count_formats fn () int = missing_count
	enum_format fn (u32) u32 = missing_enum
	format_name fn (u32) []u16 = missing_format_name
	get_data fn (u32) !u64 = missing_get
	global_size fn (u64) int = missing_size
	lock_read fn (u64, int) !ReadLock = missing_read
	unlock fn (u64) ! = missing_handle
	allocate fn (int) !u64 = missing_allocate
	free_global fn (u64) = missing_free
	lock_write fn (u64) ! = missing_handle
	write_global fn (u64, &[]u8) ! = missing_write
	set_data fn (u32, u64) ! = missing_set
	file_count fn (u64) int = missing_size
	file_name_length fn (u64, int) int = missing_length
	file_name fn (u64, int, int) ![]u16 = missing_name
	decode_image fn (&[]u8, ImageFormat) !DecodedImage = missing_decode
	encode_png fn (&DecodedImage) ![]u8 = missing_encode
	text_hash fn (&string) u64 = missing_text_hash
	image_hash fn (&[]u8) u64 = missing_image_hash
	log fn (string, string) = log_stderr
}
pub struct Clipboard { api arc.Arc[NativeApi] pub: formats Formats }
pub fn new_clipboard(api NativeApi) Clipboard {
	owner := arc.new(api)
	return Clipboard{api: owner.clone(), formats: Formats{
		hash: register_clipboard_format(&owner, 'GPUI internal text hash')
		metadata: register_clipboard_format(&owner, 'GPUI internal metadata')
		svg: register_clipboard_format(&owner, 'image/svg+xml')
		gif: register_clipboard_format(&owner, 'GIF')
		png: register_clipboard_format(&owner, 'PNG')
		jpg: register_clipboard_format(&owner, 'JFIF')
	}}
}
pub fn register_clipboard_format(api &arc.Arc[NativeApi], name string) u32 {
	value := api.get().register_format(name.clone())
	if value == 0 { panic('Error when registering clipboard format: ${name}') }
	api.get().log('debug', 'Registered clipboard format ${name} as ${value}')
	return value
}

pub struct ClipboardGuard implements Drop { api arc.Arc[NativeApi] }
pub fn open(api &arc.Arc[NativeApi]) ?ClipboardGuard {
	api.get().open() or { api.get().log('error', 'Failed to open clipboard: ${err}'); return none }
	return ClipboardGuard{api: api.clone()}
}
pub fn (mut guard ClipboardGuard) drop() { guard.api.get().close() or { guard.api.get().log('error', 'Failed to close clipboard: ${err}') }; guard.api.drop() }
pub struct LockedGlobal implements Drop { api arc.Arc[NativeApi] global u64 view u64 mut: bytes []u8 }
pub fn lock(api &arc.Arc[NativeApi], global u64) ?LockedGlobal {
	size := api.get().global_size(global)
	read := api.get().lock_read(global, size) or { return none }
	return LockedGlobal{api: api.clone(), global: global, view: read.view, bytes: read.bytes}
}
pub fn (value &'a LockedGlobal) as_bytes['a]() &'a []u8 { return &value.bytes }
pub fn (mut value LockedGlobal) drop() { value.api.get().unlock(value.global) or {}; value.bytes = []; value.api.drop() }
pub fn (clipboard &Clipboard) get_clipboard_data(format u32) ?LockedGlobal { return clipboard_get_clipboard_data(clipboard, format) }
fn clipboard_get_clipboard_data(clipboard &Clipboard, format u32) ?LockedGlobal {
	global := clipboard.api.get().get_data(format) or { return none }
	return lock(&clipboard.api, global)
}
struct GlobalAllocation implements Drop { api arc.Arc[NativeApi] handle u64 mut: transferred bool }
fn (mut value GlobalAllocation) drop() { if !value.transferred { value.api.get().free_global(value.handle) }; value.api.drop() }

pub fn (clipboard &Clipboard) write_to_clipboard(item ClipboardItem) { clipboard_write_to_clipboard(clipboard, item) }
fn clipboard_write_to_clipboard(clipboard &Clipboard, item ClipboardItem) {
	guard := open(&clipboard.api) or { return }; _ = &guard
	clipboard.write_entries(&item) or { clipboard.api.get().log('error', 'Failed to write to clipboard: ${err}') }
}
fn (clipboard &Clipboard) write_entries(item &ClipboardItem) ! { clipboard_write_entries(clipboard, item)! }
fn clipboard_write_entries(clipboard &Clipboard, item &ClipboardItem) ! {
	clipboard.api.get().empty()!
	for entry in item.entries {
		match entry { ClipboardString { clipboard.write_string(&entry)! } Image { clipboard.write_image(&entry)! } ExternalPaths {} }
	}
}
pub fn (clipboard &Clipboard) read_from_clipboard() ?ClipboardItem { return clipboard_read_from_clipboard(clipboard) }
fn clipboard_read_from_clipboard(clipboard &Clipboard) ?ClipboardItem {
	guard := open(&clipboard.api) or { return none }; _ = &guard
	mut entries := []ClipboardEntry{}
	mut have_text := false; mut have_image := false; mut have_files := false
	count := clipboard.api.get().count_formats()
	mut format := u32(0)
	for _ in 0 .. count {
		format = clipboard.api.get().enum_format(format)
		if !have_text && format == cf_unicode_text {
			if entry := clipboard.read_string() { entries << entry; have_text = true }
		} else if !have_image && clipboard.is_image_format(format) {
			if entry := clipboard.read_image(format) { entries << entry; have_image = true }
		} else if !have_files && format == cf_hdrop {
			if entry := clipboard.read_files() { entries << entry; have_files = true }
		}
	}
	if entries.len == 0 { clipboard.log_unsupported_clipboard_formats(); return none }
	return ClipboardItem{entries: entries}
}
pub interface FileNameSink { mut: add(name string) }
struct FileNames { mut: names []string }
fn (mut sink FileNames) add(name string) { sink.names << name }
pub fn (clipboard &Clipboard) with_file_names(view u64, mut callback FileNameSink) { clipboard_with_file_names(clipboard, view, mut callback) }
fn clipboard_with_file_names(clipboard &Clipboard, view u64, mut callback FileNameSink) {
	count := clipboard.api.get().file_count(view)
	for index in 0 .. count {
		length := clipboard.api.get().file_name_length(view, index)
		buffer := clipboard.api.get().file_name(view, index, length + 1) or { clipboard.api.get().log('error', 'unable to read file name of dragged file'); continue }
		if buffer.len < length { clipboard.api.get().log('error', 'unable to read file name of dragged file'); continue }
		name := utf16.decode_strict(buffer[..length]) or { clipboard.api.get().log('error', 'dragged file name is not UTF-16: ${err}'); continue }
		callback.add(name)
	}
}
pub fn (clipboard &Clipboard) set_clipboard_bytes(data &[]u8, format u32) ! { clipboard_set_clipboard_bytes(clipboard, data, format)! }
fn clipboard_set_clipboard_bytes(clipboard &Clipboard, data &[]u8, format u32) ! {
	handle := clipboard.api.get().allocate(data.len)!
	mut global := GlobalAllocation{api: clipboard.api.clone(), handle: handle}
	clipboard.api.get().lock_write(handle)!
	clipboard.api.get().write_global(handle, data) or { clipboard.api.get().unlock(handle) or {}; return err }
	clipboard.api.get().unlock(handle) or {}
	clipboard.api.get().set_data(format, handle)!
	// SetClipboardData succeeded — the system now owns the memory.
	global.transferred = true
}
pub fn (clipboard &Clipboard) get_clipboard_string(format u32) ?string { return clipboard_get_clipboard_string(clipboard, format) }
fn clipboard_get_clipboard_string(clipboard &Clipboard, format u32) ?string {
	locked := clipboard.get_clipboard_data(format) or { return none }
	bytes := locked.as_bytes()
	mut words := []u16{}
	for index := 0; index + 1 < bytes.len; index += 2 {
		word := u16((*bytes)[index]) | (u16((*bytes)[index + 1]) << 8)
		if word == 0 { break }; words << word
	}
	return utf16.decode(words)
}
pub fn (clipboard &Clipboard) is_image_format(format u32) bool { return clipboard_is_image_format(clipboard, format) }
fn clipboard_is_image_format(clipboard &Clipboard, format u32) bool { return format == cf_dib || format in [clipboard.formats.png, clipboard.formats.gif, clipboard.formats.jpg, clipboard.formats.svg] }
fn little_u64(value u64) []u8 { mut result := []u8{cap: 8}; for shift in 0 .. 8 { result << u8(value >> (shift * 8)) }; return result }
fn wide_bytes(text &string) []u8 { mut bytes := utf16.encode_le(text.clone()); bytes << [u8(0), 0]; return bytes }
pub fn (clipboard &Clipboard) write_string(item &ClipboardString) ! { clipboard_write_string(clipboard, item)! }
fn clipboard_write_string(clipboard &Clipboard, item &ClipboardString) ! {
	// CF_UNICODETEXT is null-terminated, so replace embedded NUL characters with spaces.
	text := item.text.replace('\x00', ' ').replace('\r\n', '\n')
	// Windows applications expect CRLF line endings in CF_UNICODETEXT.
	crlf := text.replace('\n', '\r\n')
	wide := wide_bytes(&crlf)
	clipboard.set_clipboard_bytes(&wide, cf_unicode_text)!
	if item.metadata.len > 0 {
		hash_bytes := little_u64(clipboard.api.get().text_hash(&text))
		clipboard.set_clipboard_bytes(&hash_bytes, clipboard.formats.hash)!
		metadata := wide_bytes(&item.metadata[0])
		clipboard.set_clipboard_bytes(&metadata, clipboard.formats.metadata)!
	}
}
pub fn (clipboard &Clipboard) write_image(item &Image) ! { clipboard_write_image(clipboard, item)! }
fn clipboard_write_image(clipboard &Clipboard, item &Image) ! {
	native_format := match item.format { .svg { clipboard.formats.svg } .gif { clipboard.formats.gif } .png { clipboard.formats.png } .jpeg { clipboard.formats.jpg } else { u32(0) } }
	if native_format != 0 { clipboard.set_clipboard_bytes(&item.bytes, native_format)! }
	// Also provide a PNG copy for broad compatibility.
	// SVG can't be rasterized by the image crate, so skip it.
	if item.format != .svg && native_format != clipboard.formats.png {
		if png := clipboard.convert_to_png(&item.bytes, item.format) { clipboard.set_clipboard_bytes(&png, clipboard.formats.png)! }
	}
}
pub fn (clipboard &Clipboard) convert_to_png(bytes &[]u8, format ImageFormat) ?[]u8 { return clipboard_convert_to_png(clipboard, bytes, format) }
fn clipboard_convert_to_png(clipboard &Clipboard, bytes &[]u8, format ImageFormat) ?[]u8 {
	codec := clipboard.gpui_to_image_format(format) or { return none }
	decoded := clipboard.api.get().decode_image(bytes, codec) or { clipboard.api.get().log('warn', 'Failed to decode image for PNG conversion: ${err}'); return none }
	return clipboard.api.get().encode_png(&decoded) or { clipboard.api.get().log('warn', 'Failed to encode PNG: ${err}'); return none }
}
pub fn (clipboard &Clipboard) read_string() ?ClipboardEntry { return clipboard_read_string(clipboard) }
fn clipboard_read_string(clipboard &Clipboard) ?ClipboardEntry {
	// Normalize to LF so that apps the same line endings on every platform.
	raw := clipboard.get_clipboard_string(cf_unicode_text) or { return none }
	text := raw.replace('\r\n', '\n')
	metadata := clipboard.read_clipboard_metadata(&text)
	return ClipboardEntry(ClipboardString{text: text, metadata: metadata})
}
pub fn (clipboard &Clipboard) read_clipboard_metadata(text &string) []string { return clipboard_read_clipboard_metadata(clipboard, text) }
fn clipboard_read_clipboard_metadata(clipboard &Clipboard, text &string) []string {
	locked := clipboard.get_clipboard_data(clipboard.formats.hash) or { return []string{} }
	bytes := locked.as_bytes()
	if bytes.len < 8 { return []string{} }
	mut hash_value := u64(0)
	for shift in 0 .. 8 { hash_value |= u64((*bytes)[shift]) << (shift * 8) }
	if hash_value != clipboard.api.get().text_hash(text) { return []string{} }
	if metadata := clipboard.get_clipboard_string(clipboard.formats.metadata) { return [metadata] }
	return []string{}
}
fn (clipboard &Clipboard) image_format(format u32) ?ImageFormat { return clipboard_image_format(clipboard, format) }
fn clipboard_image_format(clipboard &Clipboard, format u32) ?ImageFormat {
	if format == clipboard.formats.png { return .png }
	if format == clipboard.formats.gif { return .gif }
	if format == clipboard.formats.jpg { return .jpeg }
	if format == clipboard.formats.svg { return .svg }
	return none
}
pub fn (clipboard &Clipboard) read_image(format u32) ?ClipboardEntry { return clipboard_read_image(clipboard, format) }
fn clipboard_read_image(clipboard &Clipboard, format u32) ?ClipboardEntry {
	locked := clipboard.get_clipboard_data(format) or { return none }
	bytes := if format == cf_dib { convert_dib_to_bmp(locked.as_bytes()) or { return none } } else { locked.as_bytes().clone() }
	image_format := if format == cf_dib { ImageFormat.bmp } else { clipboard.image_format(format) or { return none } }
	id := clipboard.api.get().image_hash(&bytes)
	return ClipboardEntry(Image{format: image_format, bytes: bytes, id: id})
}
pub fn (clipboard &Clipboard) read_files() ?ClipboardEntry { return clipboard_read_files(clipboard) }
fn clipboard_read_files(clipboard &Clipboard) ?ClipboardEntry {
	locked := clipboard.get_clipboard_data(cf_hdrop) or { return none }
	mut filenames := FileNames{}
	clipboard.with_file_names(locked.view, mut filenames)
	return ClipboardEntry(ExternalPaths{paths: filenames.names})
}
fn read_u32(bytes &[]u8, offset int) u32 { return u32(bytes[offset]) | (u32(bytes[offset + 1]) << 8) | (u32(bytes[offset + 2]) << 16) | (u32(bytes[offset + 3]) << 24) }
fn append_u32(mut bytes []u8, value u32) { for shift in 0 .. 4 { bytes << u8(value >> (shift * 8)) } }
/// DIB is BMP without the 14-byte BITMAPFILEHEADER. Prepend one.
pub fn convert_dib_to_bmp(dib &[]u8) ?[]u8 {
	if dib.len < 40 { return none }
	header_size := read_u32(dib, 0)
	bit_count := u16(dib[14]) | (u16(dib[15]) << 8)
	compression := read_u32(dib, 16)
	color_table_size := if bit_count <= 8 { used := read_u32(dib, 32); (if used == 0 { u32(1) << bit_count } else { used }) * 4 } else if compression == 3 { u32(12) /* BI_BITFIELDS */ } else { u32(0) }
	pixel_offset := u32(14) + header_size + color_table_size
	file_size := u32(14) + u32(dib.len)
	mut bmp := []u8{cap: int(file_size)}
	bmp << [u8(`B`), `M`]
	append_u32(mut bmp, file_size)
	bmp << [u8(0), 0, 0, 0] // reserved
	append_u32(mut bmp, pixel_offset)
	bmp << *dib
	return bmp
}
pub fn (clipboard &Clipboard) log_unsupported_clipboard_formats() { clipboard_log_unsupported_clipboard_formats(clipboard) }
fn clipboard_log_unsupported_clipboard_formats(clipboard &Clipboard) {
	count := clipboard.api.get().count_formats(); mut format := u32(0)
	for _ in 0 .. count { format = clipboard.api.get().enum_format(format); name := utf16.decode(clipboard.api.get().format_name(format)); clipboard.api.get().log('warn', 'Try to paste with unsupported clipboard format: ${format}, ${name}.') }
}
pub fn (clipboard &Clipboard) gpui_to_image_format(format ImageFormat) ?ImageFormat { return clipboard_gpui_to_image_format(clipboard, format) }
fn clipboard_gpui_to_image_format(clipboard &Clipboard, format ImageFormat) ?ImageFormat {
	if format in [.png, .jpeg, .webp, .gif, .bmp, .tiff] { return format }
	clipboard.api.get().log('warn', 'No image crate equivalent for format: ${format}')
	return none
}
