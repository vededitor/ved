// vtest vflags: -ownership
module relpath

import sync.arc

fn test_normalizes_platform_paths_and_rejects_absolute_or_parent_escape() {
	unix := 'a//b/./c/../d/'
	assert new_path(&unix, .unix)!.into_owned().text() == 'a/b/d'
	windows := '.\\foo\\bar\\..\\baz\\'
	assert new_path(&windows, .windows)!.into_owned().text() == 'foo/baz'
	for input in ['/a', '../a', 'a/../../b'] {
		if _ := new_path(&input, .unix) {
			assert false
		}
	}
	for input in ['C:\\a', '\\a', '\\\\server\\share'] {
		if _ := new_path(&input, .windows) {
			assert false
		}
	}
	relative_drive := 'C:relative'
	assert new_path(&relative_drive, .windows)!.text() == 'C:relative'
}

fn test_borrowed_fast_path_and_strict_unix_conversion() {
	source := './a/b/'
	cow := new_path(&source, .unix)!
	assert !cow.is_owned()
	assert cow.text() == 'a/b'
	path := from_unix_str(&source)!
	assert path.text() == 'a/b'
	not_normalized := 'a/../b'
	if _ := from_unix_str(&not_normalized) {
		assert false
	}
	assert source == './a/b/'
}

fn test_components_and_ancestors_are_double_ended_borrowed_views() {
	borrowed_literal_1 := 'a/b/c'
	buffer := buffer_from_str(&borrowed_literal_1)!
	path := buffer.as_rel_path()
	mut components := path.components()
	assert components.next()?.text() == 'a'
	assert components.next_back()?.text() == 'c'
	assert components.rest().text() == 'b'
	assert components.next()?.text() == 'b'
	assert components.next_back() == none
	mut ancestors := path.ancestors()
	assert ancestors.next()?.text() == 'a/b/c'
	assert ancestors.next_back()?.text() == ''
	assert ancestors.next_back()?.text() == 'a'
	assert ancestors.next()?.text() == 'a/b'
	assert ancestors.next() == none && ancestors.next_back() == none
}

fn test_file_parent_prefix_suffix_and_component_count() {
	borrowed_literal_2 := 'a/b/file.tar.gz'
	buffer := buffer_from_str(&borrowed_literal_2)!
	path := buffer.as_rel_path()
	assert path.file_name()?.text() == 'file.tar.gz'
	assert path.file_stem()?.text() == 'file.tar'
	assert path.extension()?.text() == 'gz'
	assert path.parent()?.text() == 'a/b'
	assert path.len() == 3
	assert path.last_n_components(2)?.text() == 'b/file.tar.gz'
	assert path.last_n_components(0)?.is_empty()
	assert path.last_n_components(4) == none
	borrowed_literal_3 := 'a/b'
	prefix_buffer := buffer_from_str(&borrowed_literal_3)!
	prefix := prefix_buffer.as_rel_path()
	assert path.starts_with(&prefix) && path.is_descendant_of(&prefix)
	assert path.strip_prefix(&prefix)!.text() == 'file.tar.gz'
	assert !prefix.is_descendant_of(&prefix)
	borrowed_literal_4 := 'b/file.tar.gz'
	suffix_buffer := buffer_from_str(&borrowed_literal_4)!
	suffix := suffix_buffer.as_rel_path()
	assert path.ends_with(&suffix)
}

fn test_dotfile_extension_and_buffer_updates() {
	borrowed_literal_5 := '.hidden'
	mut buffer := buffer_from_str(&borrowed_literal_5)!
	assert buffer.as_rel_path().file_stem()?.text() == '.hidden'
	assert buffer.as_rel_path().extension() == none
	borrowed_literal_6 := 'txt'
	assert buffer.set_extension(&borrowed_literal_6)
	assert buffer.text() == '.hidden.txt'
	borrowed_literal_7 := ''
	assert buffer.set_extension(&borrowed_literal_7)
	assert buffer.text() == '.hidden'
	borrowed_literal_8 := 'child'
	buffer.push_component(&borrowed_literal_8)!
	assert buffer.text() == '.hidden/child'
	assert buffer.pop() && buffer.pop() && !buffer.pop()
	borrowed_literal_9 := 'txt'
	assert !buffer.set_extension(&borrowed_literal_9)
	for input in ['', '.', '..', 'a/b'] {
		if _ := buffer.push_component(&input) {
			assert false
		}
	}
}

fn test_component_ordering_and_style_display() {
	borrowed_literal_10 := 'a/b'
	a := buffer_from_str(&borrowed_literal_10)!
	borrowed_literal_11 := 'a-b'
	b := buffer_from_str(&borrowed_literal_11)!
	borrowed_literal_12 := 'a'
	c := buffer_from_str(&borrowed_literal_12)!
	assert a.cmp(&b) < 0 && a.cmp(&c) > 0 && a.partial_cmp(&a)? == 0
	assert a.as_rel_path().display(.windows) == 'a\\b'
	assert a.as_rel_path().display(.unix) == 'a/b'
	assert a.as_rel_path().absolutize(&AbsPathBuf{'/tmp'}).path == '/tmp/a/b'
	c_view := c.as_rel_path()
	assert a.as_rel_path().join(&c_view).text() == 'a/b/a'
}

fn test_arc_ownership_and_cached_empty_identity() {
	first := empty_arc()
	second := empty_arc()
	assert arc.ptr_eq(&first, &second)
	borrowed_literal_13 := 'a/b'
	owner := arc_from_buffer(buffer_from_str(&borrowed_literal_13)!)
	clone := owner.clone()
	assert arc.ptr_eq(&owner, &clone)
	assert clone.get().text() == 'a/b'
	assert owner.strong_count() == 2
}

fn test_serialization_and_utf8_validation() {
	borrowed_literal_14 := '"a/./b"'
	assert deserialize(&borrowed_literal_14)!.text() == 'a/b'
	borrowed_literal_15 := '"../a"'
	if _ := deserialize(&borrowed_literal_15) {
		assert false
	}
	invalid := [u8(0xff)].bytestr()
	if _ := new_path(&invalid, .unix) {
		assert false
	}
	borrowed_literal_16 := '目录/é'
	unicode_path := buffer_from_str(&borrowed_literal_16)!
	assert unicode_path.as_rel_path().len() == 2
}

fn test_owned_cow_inspection_preserves_value_for_transfer() {
	input := 'a/../b'
	normalized := new_path(&input, .unix)!
	assert normalized.is_owned()
	assert normalized.text() == 'b'
	assert normalized.text() == 'b'
	owned := normalized.into_owned()
	assert owned.text() == 'b'
}
