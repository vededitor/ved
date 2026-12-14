// SPDX-License-Identifier: Apache-2.0
// Modified from crates/path/src/path.rs at 1ee5d079.
// vtest vflags: -ownership
module pathcore

struct ParentRangeCase {
	style     PathStyle
	input     string
	has_value bool
	expected  string
}

struct PrefixRangeCase {
	style    PathStyle
	input    string
	prefix   string
	matches  bool
	expected string
}

fn consume_range_owner(owner PathBuffer) {}

fn test_retained_parent_ranges_match_pinned_source() {
	for row in [
		ParentRangeCase{.unix, '', false, ''}
		ParentRangeCase{.unix, '/foo/bar', true, '/foo'}
		ParentRangeCase{.unix, '/foo', true, '/'}
		ParentRangeCase{.unix, '/', false, ''}
		ParentRangeCase{.unix, '///foo///', true, '/'}
		ParentRangeCase{.unix, '///foo///bar', true, '///foo'}
		ParentRangeCase{.unix, 'foo/bar', true, 'foo'}
		ParentRangeCase{.unix, 'foo', true, ''}
		ParentRangeCase{.unix, 'foo/.', true, ''}
		ParentRangeCase{.unix, 'foo/./bar', true, 'foo'}
		ParentRangeCase{.unix, 'foo/../bar', true, 'foo/..'}
		ParentRangeCase{.unix, './a', true, '.'}
		ParentRangeCase{.unix, './.', true, ''}
		ParentRangeCase{.unix, '/..', true, '/'}
		ParentRangeCase{.unix, '.', true, ''}
		ParentRangeCase{.unix, '..', true, ''}
		ParentRangeCase{.windows, '', false, ''}
		ParentRangeCase{.windows, 'C:\\foo\\bar', true, 'C:\\foo'}
		ParentRangeCase{.windows, 'C:\\foo', true, 'C:\\'}
		ParentRangeCase{.windows, 'C:\\', false, ''}
		ParentRangeCase{.windows, 'C:foo', true, 'C:'}
		ParentRangeCase{.windows, 'C:', false, ''}
		ParentRangeCase{.windows, '\\foo', true, '\\'}
		ParentRangeCase{.windows, '\\', false, ''}
		ParentRangeCase{.windows, 'foo\\bar', true, 'foo'}
		ParentRangeCase{.windows, 'foo\\\\bar', true, 'foo'}
		ParentRangeCase{.windows, 'foo/bar', true, 'foo'}
		ParentRangeCase{.windows, 'foo', true, ''}
		ParentRangeCase{.windows, 'foo\\.', true, ''}
		ParentRangeCase{.windows, 'foo\\.\\bar', true, 'foo'}
		ParentRangeCase{.windows, 'foo\\..\\bar', true, 'foo\\..'}
		ParentRangeCase{.windows, '.\\a', true, '.'}
		ParentRangeCase{.windows, '.\\.', true, ''}
		ParentRangeCase{.windows, '\\\\server\\share', false, ''}
		ParentRangeCase{.windows, '\\\\server\\share\\foo.txt', true, '\\\\server\\share\\'}
		ParentRangeCase{.windows, '//server/share', false, ''}
		ParentRangeCase{.windows, '//server/share/foo.txt', true, '//server/share/'}
		ParentRangeCase{.windows, '\\\\?\\bar', false, ''}
		ParentRangeCase{.windows, '\\\\?\\bar\\foo.txt', true, '\\\\?\\bar\\'}
		ParentRangeCase{.windows, '\\\\?\\UNC\\server\\share\\foo.txt', true, '\\\\?\\UNC\\server\\share\\'}
		ParentRangeCase{.windows, '\\\\?\\C:\\foo.txt', true, '\\\\?\\C:\\'}
		ParentRangeCase{.windows, '\\\\?\\C:/foo/bar', false, ''}
		ParentRangeCase{.windows, '\\\\.\\device', false, ''}
		ParentRangeCase{.windows, '\\\\.\\device\\foo.txt', true, '\\\\.\\device\\'}
		ParentRangeCase{.windows, '.', true, ''}
		ParentRangeCase{.windows, '..', true, ''}
	] {
		owner := new_path(row.input.clone())
		if view := owner.parent(row.style) {
			assert row.has_value
			consume_range_owner(owner)
			assert view.text() == row.expected
		} else {
			assert !row.has_value
		}
	}
}

fn test_retained_prefix_ranges_match_pinned_source() {
	for row in [
		PrefixRangeCase{.unix, '', '', true, ''}
		PrefixRangeCase{.unix, 'foo', '', true, 'foo'}
		PrefixRangeCase{.unix, '', 'foo', false, ''}
		PrefixRangeCase{.unix, 'foo', 'foo', true, ''}
		PrefixRangeCase{.unix, 'foo/', 'foo', true, ''}
		PrefixRangeCase{.unix, 'foo//', 'foo', true, ''}
		PrefixRangeCase{.unix, 'foo///', 'foo', true, ''}
		PrefixRangeCase{.unix, 'foo/.', 'foo', true, ''}
		PrefixRangeCase{.unix, 'foo/./bar', 'foo/bar', true, ''}
		PrefixRangeCase{.unix, 'foo/.//bar', 'foo/bar', true, ''}
		PrefixRangeCase{.unix, 'foo//./bar', 'foo/bar', true, ''}
		PrefixRangeCase{.unix, 'foo/bar', 'foo', true, 'bar'}
		PrefixRangeCase{.unix, 'foo/bar', 'foobar', false, ''}
		PrefixRangeCase{.unix, 'foo/bar/baz', 'foo/bar', true, 'baz'}
		PrefixRangeCase{.unix, 'foo/bar', 'foo/bar/baz', false, ''}
		PrefixRangeCase{.unix, './foo/bar/', '.', true, 'foo/bar'}
		PrefixRangeCase{.unix, '/etc/passwd', '/etc', true, 'passwd'}
		PrefixRangeCase{.unix, '/etc/passwd', '/etc/', true, 'passwd'}
		PrefixRangeCase{.unix, '/etc/passwd', '/etc/passwd', true, ''}
		PrefixRangeCase{.unix, '/etc/passwd', '/etc/passwd/', true, ''}
		PrefixRangeCase{.unix, '/etc/passwd', '/etc/passwd///', true, ''}
		PrefixRangeCase{.unix, '/etc/passwd', '/e', false, ''}
		PrefixRangeCase{.unix, '/etc/passwd', '/etc/passwd.txt', false, ''}
		PrefixRangeCase{.unix, '/etc/foo.rs', '/etc/foo', false, ''}
		PrefixRangeCase{.unix, '/foo/bar/baz', '/', true, 'foo/bar/baz'}
		PrefixRangeCase{.unix, '/foo/bar/baz', '', true, '/foo/bar/baz'}
		PrefixRangeCase{.unix, '/foo/bar//baz', '/foo/bar/', true, 'baz'}
		PrefixRangeCase{.unix, '/foo/barbaz', '/foo/bar', false, ''}
		PrefixRangeCase{.windows, 'C:\\src\\rust\\cargo-test\\test\\Cargo.toml', 'c:\\src\\rust\\cargo-test\\test', true, 'Cargo.toml'}
		PrefixRangeCase{.windows, 'C:\\foo\\.\\bar.txt', 'C:\\foo\\bar.txt', true, ''}
		PrefixRangeCase{.windows, 'C:\\foo\\.', 'C:\\foo', true, ''}
		PrefixRangeCase{.windows, '\\\\server\\share', '\\\\server', false, ''}
		PrefixRangeCase{.windows, '\\\\server\\share\\foo.txt', '\\\\server', false, ''}
		PrefixRangeCase{.windows, '\\\\server\\share\\foo.txt', '\\\\server\\share', true, 'foo.txt'}
		PrefixRangeCase{.windows, '\\\\server\\share\\foo.txt', '\\\\server\\share\\', true, 'foo.txt'}
		PrefixRangeCase{.windows, '\\\\server\\share\\foo.txt', '\\\\server\\share/', true, 'foo.txt'}
		PrefixRangeCase{.windows, '\\\\server\\share\\foo.txt', '\\\\server\\other', false, ''}
		PrefixRangeCase{.windows, '\\\\server\\share\\foo.txt', '\\\\SERVER\\share', false, ''}
		PrefixRangeCase{.windows, '\\\\?\\C:\\foo\\.\\bar.txt', '\\\\?\\C:\\foo\\bar.txt', false, ''}
		PrefixRangeCase{.windows, '\\\\?\\C:\\foo.txt', '\\\\?\\C:\\', true, 'foo.txt'}
		PrefixRangeCase{.windows, '\\\\?\\UNC\\server\\share\\foo.txt', '\\\\?\\UNC\\server\\share', true, '\\foo.txt'}
		PrefixRangeCase{.windows, '\\\\?\\UNC\\server\\share\\foo.txt', '\\\\?\\UNC\\server\\', false, ''}
		PrefixRangeCase{.windows, '\\\\?\\bar\\foo.txt', '\\\\?\\bar', true, '\\foo.txt'}
		PrefixRangeCase{.windows, '\\\\?\\C:\\foo/bar.txt', '\\\\?\\C:\\foo', false, ''}
		PrefixRangeCase{.windows, 'C:\\foo\\bar.txt', 'C:\\foo', true, 'bar.txt'}
		PrefixRangeCase{.windows, 'C:\\foo\\bar.txt', 'C:\\foo\\', true, 'bar.txt'}
		PrefixRangeCase{.windows, 'C:\\foo\\bar.txt', 'C:\\', true, 'foo\\bar.txt'}
		PrefixRangeCase{.windows, 'C:\\foo\\bar.txt', '', true, 'C:\\foo\\bar.txt'}
		PrefixRangeCase{.windows, 'C:\\foo\\\\bar.txt', 'C:\\foo\\', true, 'bar.txt'}
		PrefixRangeCase{.windows, 'C:\\foobar.txt', 'C:\\foo', false, ''}
		PrefixRangeCase{.windows, 'C:\\foo/bar.txt', 'C:\\foo', true, 'bar.txt'}
		PrefixRangeCase{.windows, 'C:\\foo/bar.txt', 'C:\\foo\\', true, 'bar.txt'}
		PrefixRangeCase{.windows, 'C:\\foo/bar.txt', 'C:\\foo/', true, 'bar.txt'}
	] {
		assert row.style.starts_with(&row.input, &row.prefix) == row.matches
		owner := new_path(row.input.clone())
		if view := owner.strip_prefix(row.style, &row.prefix) {
			assert row.matches
			consume_range_owner(owner)
			assert view.text() == row.expected
		} else {
			assert !row.matches
		}
	}
}

fn test_relative_root_checks_follow_prefix_and_suffix_trimming() {
	windows := PathStyle.windows
	for input in [
		'./C:\\a'
		'././C:/a'
		'.\\C:\\a'
		'.\\./.\\C:/a/'
		'.//a'
		'.\\\\a'
		'./\\\\server\\share/'
		'./\\\\?\\C:\\a'
	] {
		if _ := to_rel_path_buf(&input, windows) {
			assert false, input
		}
	}
	for input in ['.//a', './/', '././/', '/', '////'] {
		if _ := to_rel_path_buf(&input, .unix) {
			assert false, input
		}
	}
	for input, expected in {
		'././a//b/':     'a/b'
		'.\\.\\a\\b\\':  'a/b'
		'././':          ''
		'.\\.\\':        ''
		'./C:relative/': 'C:relative'
		'./C:/':         'C:'
		'./C:\\':        'C:'
	} {
		result := to_rel_path_buf(&input, windows) or { panic(err) }
		assert result.text() == expected
	}
	input := '.\\C:\\a'
	unix_result := to_rel_path_buf(&input, .unix) or { panic(err) }
	assert unix_result.text() == input
}
