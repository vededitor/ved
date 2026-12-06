// vtest vflags: -ownership
module pathcore

fn test_lexical_normalization_and_roots() {
	unix := PathStyle.unix
	for input, expected in {
		'a/./b/../c': 'a/c'
		'/../a':      '/a'
		'a/..':       '.'
		'../../a':    '../../a'
		'':           ''
	} {
		assert unix.normalize_lexically(&input) == expected
	}
	windows := PathStyle.windows
	drive := 'C:\\a\\..\\b'
	assert windows.normalize_lexically(&drive) == 'C:\\b'
	rooted := '\\folder'
	assert windows.has_root(&rooted) && !windows.is_absolute(&rooted)
	assert windows.is_absolute(&drive)
}

fn test_borrowed_name_parent_stem_extension() {
	style := PathStyle.unix
	path := new_path('/dir/file.tar.gz/'.to_owned())
	assert (path.file_name(style) or { panic('name') }).text() == 'file.tar.gz'
	assert (path.parent(style) or { panic('parent') }).text() == '/dir'
	assert (path.file_stem(style) or { panic('stem') }).text() == 'file.tar'
	assert (path.extension(style) or { panic('extension') }).text() == 'gz'
	hidden := new_path('.gitignore'.to_owned())
	assert hidden.extension(style) == none
}

fn test_prefix_boundaries_and_relative_paths() {
	style := PathStyle.unix
	path := '/a/a/b/'
	prefix := '/a'
	assert style.starts_with(&path, &prefix)
	assert ((new_path(path.clone())).strip_prefix(style, &prefix) or { panic(err) }).text() == 'a/b'
	wrong := '/ab'
	assert !style.starts_with(&path, &wrong)
	relative := './a/../b//c/'
	result := to_rel_path_buf(&relative, style) or { panic(err) }
	assert result.text() == 'b/c'
	invalid := '../escape'
	if _ := to_rel_path_buf(&invalid, style) {
		assert false
	}
}

fn test_verbatim_and_joins() {
	style := PathStyle.windows
	path := '\\\\?\\C:\\a/b'
	assert style.normalize_separators(&path) == path
	left := 'C:\\a'
	right := '\\b'
	assert style.join(&left, &right) == 'C:\\b'
}

fn test_borrowed_raw_unix_path_and_wtf8() {
	bytes := [u8(0xff), `a`]
	$if !windows && !wasm32 && !wasm32_emscripten {
		owner := new_bytes(bytes.clone())
		view := try_from_bytes(&owner) or { panic(err) }
		assert view.as_bytes().len == 2
	}
	surrogate := [u8(0xed), 0xa0, 0x80]
	assert valid_wtf8(&surrogate)
	overlong := [u8(0xc0), 0x80]
	assert !valid_wtf8(&overlong)
}

fn consume_path(path PathBuffer) {}

fn consume_path_view(view PathView) {}

fn consume_bytes(bytes ByteBuffer) {}

fn consume_bytes_view(view BytesPath) {}

fn test_retained_views_keep_and_release_original_storage() {
	owner := new_path('/dir/file.txt'.to_owned())
	weak := owner.storage.downgrade()
	view := owner.file_name(.unix) or { panic('name') }
	assert owner.storage.strong_count() == 2
	consume_path(owner)
	assert view.text() == 'file.txt'
	if strong := weak.upgrade() {
		assert strong.strong_count() == 2
	} else {
		assert false
	}
	consume_path_view(view)
	assert weak.upgrade() == none
	bytes := new_bytes([u8(0xff), `a`])
	byte_weak := bytes.storage.downgrade()
	$if !windows && !wasm32 && !wasm32_emscripten {
		byte_view := try_from_bytes(&bytes) or { panic(err) }
		consume_bytes(bytes)
		assert byte_view.as_bytes() == [u8(0xff), `a`]
		consume_bytes_view(byte_view)
		assert byte_weak.upgrade() == none
	}
}
