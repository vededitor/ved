// vtest vflags: -ownership -enable-globals
module windowsclipboard

struct Fixture { mut: buffers map[u64][]u8 formats map[u32]u64 order []u32 next u64 opens int closes int unlocks int frees int decoded_releases int fail_set bool logs int }
__global clipboard_fixture Fixture
fn fixture_reset() { clipboard_fixture = Fixture{next: 1} }
fn fixture_register(name string) u32 { return match name { 'GPUI internal text hash' { 101 } 'GPUI internal metadata' { 102 } 'image/svg+xml' { 103 } 'GIF' { 104 } 'PNG' { 105 } 'JFIF' { 106 } else { 0 } } }
fn fixture_open() ! { clipboard_fixture.opens++ }
fn fixture_close() ! { clipboard_fixture.closes++ }
fn fixture_empty() ! { clipboard_fixture.formats.clear(); clipboard_fixture.order.clear() }
fn fixture_count() int { return clipboard_fixture.order.len }
fn fixture_enum(previous u32) u32 { if previous == 0 { return clipboard_fixture.order[0] }; for index, id in clipboard_fixture.order { if id == previous && index + 1 < clipboard_fixture.order.len { return clipboard_fixture.order[index + 1] } }; return 0 }
fn fixture_format_name(_ u32) []u16 { return [u16(`x`)] }
fn fixture_get(format u32) !u64 { return clipboard_fixture.formats[format] or { return error('absent format') } }
fn fixture_size(handle u64) int { return clipboard_fixture.buffers[handle].len }
fn fixture_read(handle u64, _ int) !ReadLock { return ReadLock{view: handle, bytes: clipboard_fixture.buffers[handle].clone()} }
fn fixture_unlock(_ u64) ! { clipboard_fixture.unlocks++ }
fn fixture_allocate(size int) !u64 { handle := clipboard_fixture.next; clipboard_fixture.next++; clipboard_fixture.buffers[handle] = []u8{len: size}; return handle }
fn fixture_free(handle u64) { clipboard_fixture.frees++; clipboard_fixture.buffers.delete(handle) }
fn fixture_lock(_ u64) ! {}
fn fixture_write(handle u64, bytes &[]u8) ! { clipboard_fixture.buffers[handle] = bytes.clone() }
fn fixture_set(format u32, handle u64) ! { if clipboard_fixture.fail_set { return error('SetClipboardData failed') }; clipboard_fixture.formats[format] = handle; if format !in clipboard_fixture.order { clipboard_fixture.order << format } }
fn fixture_files(_ u64) int { return 3 }
fn fixture_length(_ u64, _ int) int { return 2 }
fn fixture_name(_ u64, index int, capacity int) ![]u16 { assert capacity == 3; return match index { 0 { [u16(0x0410), 0x0411, 0] } 1 { [u16(0xd800), 0, 0] } else { return error('DragQueryFileW failed') } } }
fn fixture_decoded_release(_ u64) { clipboard_fixture.decoded_releases++ }
fn fixture_decode(_ &[]u8, _ ImageFormat) !DecodedImage { return DecodedImage{id: 1, release: fixture_decoded_release} }
fn fixture_encode(_ &DecodedImage) ![]u8 { return [u8(1), 2, 3] }
fn fixture_text_hash(text &string) u64 { mut value := u64(7); for byte in *text { value = value * 31 + byte }; return value }
fn fixture_image_hash(bytes &[]u8) u64 { return u64(bytes.len) }
fn fixture_log(_ string, _ string) { clipboard_fixture.logs++ }
fn fixture_clipboard() Clipboard { return new_clipboard(NativeApi{register_format: fixture_register, open: fixture_open, close: fixture_close, empty: fixture_empty, count_formats: fixture_count, enum_format: fixture_enum, format_name: fixture_format_name, get_data: fixture_get, global_size: fixture_size, lock_read: fixture_read, unlock: fixture_unlock, allocate: fixture_allocate, free_global: fixture_free, lock_write: fixture_lock, write_global: fixture_write, set_data: fixture_set, file_count: fixture_files, file_name_length: fixture_length, file_name: fixture_name, decode_image: fixture_decode, encode_png: fixture_encode, text_hash: fixture_text_hash, image_hash: fixture_image_hash, log: fixture_log}) }

fn test_text_normalization_metadata_and_clipboard_guard() {
	fixture_reset()
	clipboard := fixture_clipboard()
	clipboard.write_to_clipboard(ClipboardItem{entries: [ClipboardEntry(ClipboardString{text: 'A\x00B\r\nC\nD', metadata: ['marker']})]})
	assert clipboard_fixture.frees == 0 && clipboard_fixture.opens == 1 && clipboard_fixture.closes == 1
	assert clipboard.get_clipboard_string(cf_unicode_text) or { panic('no text') } == 'A B\r\nC\r\nD'
	item := clipboard.read_from_clipboard() or { panic('no clipboard item') }
	assert item.entries.len == 1
	entry := item.entries[0]
	match entry { ClipboardString { assert entry.text == 'A B\nC\nD'; assert entry.metadata == ['marker'] } else { assert false } }
	assert clipboard_fixture.opens == 2 && clipboard_fixture.closes == 2
	changed := 'changed'
	assert clipboard.read_clipboard_metadata(&changed).len == 0
	assert clipboard.api.strong_count() == 1
}
fn test_failed_transfer_frees_allocation_and_unlocks_once() {
	fixture_reset(); clipboard := fixture_clipboard()
	clipboard_fixture.fail_set = true
	bytes := [u8(1), 2]
	clipboard.set_clipboard_bytes(&bytes, cf_unicode_text) or { assert err.msg() == 'SetClipboardData failed' }
	assert clipboard_fixture.frees == 1 && clipboard_fixture.unlocks == 1
	assert clipboard_fixture.buffers.len == 0
	assert clipboard.api.strong_count() == 1
}
fn test_dib_palette_and_bitfield_offsets() {
	mut dib := []u8{len: 40}
	dib[0] = 40; dib[14] = 8
	bmp := convert_dib_to_bmp(&dib) or { panic('DIB rejected') }
	assert bmp.len == 54 && bmp[..2] == [u8(`B`), `M`]
	assert read_u32(&bmp, 10) == 1078
	dib[14] = 32; dib[16] = 3
	bitfields := convert_dib_to_bmp(&dib) or { panic('DIB rejected') }
	assert read_u32(&bitfields, 10) == 66
	short := []u8{len: 39}
	assert convert_dib_to_bmp(&short) == none
}
fn test_images_fallback_and_file_names_reject_invalid_utf16() {
	fixture_reset(); clipboard := fixture_clipboard()
	clipboard.write_image(&Image{format: .jpeg, bytes: [u8(4)]}) or { panic(err) }
	assert clipboard_fixture.order == [u32(106), 105]
	assert clipboard_fixture.decoded_releases == 1
	image := clipboard.read_image(106) or { panic('image absent') }
	match image { Image { assert image.format == .jpeg && image.bytes == [u8(4)] } else { assert false } }
	mut names := FileNames{}
	clipboard.with_file_names(1, mut names)
	assert names.names == ['АБ']
	clipboard.set_clipboard_bytes(&[u8(0)], cf_hdrop) or { panic(err) }
	files := clipboard.read_files() or { panic('files absent') }
	match files { ExternalPaths { assert files.paths == ['АБ'] } else { assert false } }
	assert clipboard.api.strong_count() == 1
}
