// vtest vflags: -ownership
module macpasteboard

import sync.arc

struct MemoryBoard {
mut:
	values    map[string][]u8
	files     []NativeFilename
	file_list bool
	clears    int
	releases  int
}

fn memory_filenames(id u64) ?[]NativeFilename {
	state := unsafe { &MemoryBoard(voidptr(id)) }
	if !state.file_list { return none }
	return state.files.clone()
}

fn memory_types(id u64) ?[]string {
	state := unsafe { &MemoryBoard(voidptr(id)) }
	return state.values.keys()
}

fn memory_data(id u64, kind &string) ?[]u8 {
	state := unsafe { &MemoryBoard(voidptr(id)) }
	value := state.values[*kind] or { return none }
	return value.clone()
}

fn memory_clear(id u64) {
	mut state := unsafe { &MemoryBoard(voidptr(id)) }
	state.values.clear()
	state.clears++
}

fn memory_set(id u64, kind &string, data &[]u8) {
	mut state := unsafe { &MemoryBoard(voidptr(id)) }
	state.values[kind.clone()] = data.clone()
}

fn memory_release(id u64) {
	mut state := unsafe { &MemoryBoard(voidptr(id)) }
	state.releases++
}

fn memory_handle(state &MemoryBoard) NativeBoard {
	return native_board(u64(voidptr(state)), memory_release, NativeApi{
		filenames: memory_filenames
		types:     memory_types
		data:      memory_data
		clear:     memory_clear
		set_data:  memory_set
	})
}

fn test_text_metadata_round_trip_and_external_changes() {
	mut state := MemoryBoard{}
	board := new(memory_handle(&state))
	board.write(ClipboardItem{ entries: [ClipboardEntry(ClipboardString{ text: 'héllo', metadata: '{"ranges":2}' })] })
	assert state.clears == 1
	assert state.values['zed-text-hash'].len == 8
	entry := board.read_string_from_pasteboard() or { panic('text') }
	if entry is ClipboardString {
		assert entry.text == 'héllo' && (entry.metadata or { '' }) == '{"ranges":2}'
	} else {
		assert false
	}
	state.values['public.utf8-plain-text'] = 'changed'.bytes()
	changed := board.read_string_from_pasteboard() or { panic('changed') }
	if changed is ClipboardString {
		assert changed.metadata == none
	} else {
		assert false
	}
}

fn test_invalid_hash_metadata_utf8_and_lossy_text() {
	mut state := MemoryBoard{}
	board := new(memory_handle(&state))
	board.write_plaintext(&ClipboardString{ text: 'x', metadata: 'm' })
	state.values['zed-text-hash'] = [u8(1)]
	entry := board.read_string_from_pasteboard() or { panic('read') }
	if entry is ClipboardString {
		assert entry.metadata == none
	}
	board.write_plaintext(&ClipboardString{ text: 'x', metadata: 'm' })
	state.values['zed-metadata'] = [u8(0xff)]
	invalid := board.read_string_from_pasteboard() or { panic('invalid') }
	if invalid is ClipboardString {
		assert invalid.metadata == none
	}
	state.values['public.utf8-plain-text'] = [u8(0xe2), 0x82, `x`, 0xff]
	lossy := board.read_string_from_pasteboard() or { panic('lossy') }
	if lossy is ClipboardString {
		assert lossy.text == '\ufffdx\ufffd'
	}
}

fn test_file_priority_null_types_and_embedded_c_terminator() {
	mut state := MemoryBoard{
		file_list: true
		files:     [NativeFilename{ is_string: false, utf8_c_string: 'skip'.bytes() },
			NativeFilename{ is_string: true },
			NativeFilename{ is_string: true, utf8_c_string: '/tmp/a\x00ignored'.bytes() }]
		values:    {
			'public.utf8-plain-text': '/tmp/a'.bytes()
			'public.png':             [u8(1)]
		}
	}
	board := new(memory_handle(&state))
	item := board.read() or { panic('files') }
	assert item.entries.len == 2
	first := item.entries[0]
	if first is ExternalPaths {
		assert first.paths == ['/tmp/a']
	} else {
		assert false
	}
	second := item.entries[1]
	assert second is ClipboardString
}

fn test_images_order_hash_and_owned_copies() {
	mut state := MemoryBoard{ values: {
		'public.jpeg': [u8(2)]
		'public.png':  [u8(1), 3]
	} }
	board := new(memory_handle(&state))
	item := board.read() or { panic('image') }
	entry := item.entries[0]
	if entry is Image {
		assert entry.format == .png && entry.bytes == [u8(1), 3]
		assert entry.id == image_bytes_hash(&entry.bytes)
	} else {
		assert false
	}
	image := Image{ format: .webp, bytes: [u8(8), 9] }
	board.write_image(&image)
	assert state.clears == 1 && state.values.len == 1 && state.values['org.webmproject.webp'] == [
		u8(8),
		9,
	]
}

fn test_multi_entry_merge_first_metadata_and_empty_clear() {
	mut state := MemoryBoard{}
	board := new(memory_handle(&state))
	board.write(ClipboardItem{
		entries: [ClipboardEntry(ClipboardString{ text: 'one' }),
			ClipboardEntry(Image{ format: .png, bytes: [u8(1)] }),
			ClipboardEntry(ClipboardString{ text: 'two', metadata: 'first' }),
			ClipboardEntry(ClipboardString{ text: 'three', metadata: 'second' })]
	})
	entry := board.read_string_from_pasteboard() or { panic('merged') }
	if entry is ClipboardString {
		assert entry.text == 'onetwothree' && (entry.metadata or { '' }) == 'first'
	} else {
		assert false
	}
	board.write(ClipboardItem{ entries: [ClipboardEntry(ExternalPaths{ paths: ['/tmp/no-write'] })] })
	assert state.clears == 1
	board.write(ClipboardItem{})
	assert state.clears == 2 && state.values.len == 0
}

fn scoped_board(state &MemoryBoard) arc.Weak[NativeLease] {
	handle := memory_handle(state)
	weak := handle.lease.downgrade()
	board := new(handle)
	assert board.read() == none
	return weak
}

fn test_native_lease_released_once_and_unavailable_factories() {
	mut state := MemoryBoard{}
	weak := scoped_board(&state)
	assert weak.upgrade() == none && state.releases == 1
	factory := Factory{}
	assert general(&factory) == none && find(&factory) == none
	assert png().inner() == 'public.png' && jpeg().inner() == 'public.jpeg'
	assert gif().inner() == 'com.compuserve.gif' && webp().inner() == 'org.webmproject.webp'
	assert svg().inner() == 'public.svg-image' && bmp().inner() == 'com.microsoft.bmp'
	assert tiff().inner() == 'public.tiff' && ico().inner() == 'com.microsoft.ico'
	assert pnm().inner() == 'public.pbm'
}
