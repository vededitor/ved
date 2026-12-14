module pathcomponents

fn forward(style PathStyle, text &string) []string {
	mut iterator := new_components(style, text)
	mut parts := []string{}
	for { component := iterator.next() or { break }; parts << component.as_os_str(style) }
	return parts
}

fn backward(style PathStyle, text &string) []string {
	mut iterator := new_components(style, text)
	mut parts := []string{}
	for { component := iterator.next_back() or { break }; parts << component.as_os_str(style) }
	return parts
}

fn test_unix_components_and_double_ended_iteration() {
	text := './a//./b/../c/'
	assert forward(.unix, &text) == ['.', 'a', 'b', '..', 'c']
	assert backward(.unix, &text) == ['c', '..', 'b', 'a', '.']
	rooted := '/a//b'
	mut iterator := new_components(.unix, &rooted)
	assert (iterator.next() or { panic('root') }).kind == .root_dir
	assert (iterator.next_back() or { panic('last') }).as_os_str(.unix) == 'b'
	assert *iterator.as_path() == 'a'
	assert (iterator.next() or { panic('middle') }).as_os_str(.unix) == 'a'
	assert iterator.next_back() == none
}

fn test_windows_disk_unc_and_verbatim() {
	disk := 'c:/a\\b'
	assert forward(.windows, &disk) == ['c:', '\\', 'a', 'b']
	assert backward(.windows, &disk) == ['b', 'a', '\\', 'c:']
	unc := '\\\\server\\share'
	assert forward(.windows, &unc) == ['\\\\server\\share', '\\']
	verbatim := '\\\\?\\C:\\a/b\\.\\..\\c'
	assert forward(.windows, &verbatim) == ['\\\\?\\C:', '\\', 'a/b', '.', '..', 'c']
	assert backward(.windows, &verbatim) == ['c', '..', '.', 'a/b', '\\', '\\\\?\\C:']
}

fn test_prefix_equality_normalizes_drive_case_but_preserves_raw() {
	upper := 'C:foo'
	lower := 'c:foo'
	mut a := new_components(.windows, &upper)
	mut b := new_components(.windows, &lower)
	first := a.next() or { panic('missing prefix') }
	second := b.next() or { panic('missing prefix') }
	assert first.equal(&second)
	assert first.as_os_str(.windows) != second.as_os_str(.windows)
	assert a.prefix_len() == 2
	assert !a.has_root()
	assert (a.prefix() or { panic('prefix') }).is_drive()
}

fn test_prefix_stripping_and_dot_splitting() {
	text := '/one/two/three'
	prefix := '/one/two'
	iterator := new_components(.unix, &text)
	head := new_components(.unix, &prefix)
	tail := iter_after(iterator, head) or { panic('prefix') }
	assert *tail.as_path() == 'three'
	file := 'archive.tar.gz'
	stem, extension := rsplit_file_at_dot(&file)
	assert *(stem or { panic('stem') }) == 'archive.tar'
	assert *(extension or { panic('extension') }) == 'gz'
	hidden := '.gitignore'
	before, after := rsplit_file_at_dot(&hidden)
	assert *(before or { panic('hidden') }) == hidden
	assert after == none
	plain := 'README'
	no_stem, whole := rsplit_file_at_dot(&plain)
	assert no_stem == none
	assert *(whole or { panic('whole') }) == plain
}

fn test_styled_push_preserves_windows_rules() {
	mut path := PathBuf{value: 'C:'}
	child := 'relative'
	path.styled_push(&child, .windows)
	assert path.value == 'C:relative'
	rooted := '\\Windows'
	path.styled_push(&rooted, .windows)
	assert path.value == 'C:\\Windows'
	other_drive := 'D:elsewhere'
	path.styled_push(&other_drive, .windows)
	assert path.value == 'D:elsewhere'
	mut verbatim := PathBuf{value: '\\\\?\\C:\\one\\two'}
	parent := '..\\.\\three'
	verbatim.styled_push(&parent, .windows)
	assert verbatim.value == '\\\\?\\C:\\one\\three'
}

fn test_non_utf8_and_empty_paths_are_byte_preserving() {
	bytes := [u8(0xff), `/`, 0xfe]
	path := bytes.bytestr()
	parts := forward(.unix, &path)
	assert parts.len == 2
	assert parts[0].bytes() == [u8(0xff)]
	assert parts[1].bytes() == [u8(0xfe)]
	empty := ''
	assert forward(.unix, &empty).len == 0
	assert backward(.windows, &empty).len == 0
}

fn retained_component() Component {
	path := '/retained'.to_owned()
	mut iterator := new_components(.unix, &path)
	_ = iterator.next()
	return iterator.next() or { panic('missing retained component') }
}

fn test_component_retains_storage_after_input_and_iterator_drop() {
	component := retained_component()
	assert *component.borrow() == 'retained'
	assert component.as_os_str(.unix) == 'retained'
}
