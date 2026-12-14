// vtest vflags: -ownership
module hostfilesystemlocation

import os

struct PathPresentationCase {
	raw     string
	display string
	debug   string
}

fn test_path_debug_matches_rust_scalar_escaping() {
	cases := [
		PathPresentationCase{'', '', '""'},
		PathPresentationCase{'plain/é/Ж/水/🦀', 'plain/é/Ж/水/🦀', '"plain/é/Ж/水/🦀"'},
		PathPresentationCase{"it's", "it's", '"it\'s"'},
		PathPresentationCase{'a"b\\c\n\r\t\x00\x07\x1b\x7f', 'a"b\\c\n\r\t\x00\x07\x1b\x7f', r'"a\"b\\c\n\r\t\0\u{7}\u{1b}\u{7f}"'},
		PathPresentationCase{'e\u0301\u00a0\u200d\ue000\u0378\ufe0fﾞ界', 'e\u0301\u00a0\u200d\ue000\u0378\ufe0fﾞ界', r'"e\u{301}\u{a0}\u{200d}\u{e000}\u{378}\u{fe0f}ﾞ界"'},
		PathPresentationCase{'\xc2\x80\xf4\x8f\xbf\xbf', '\xc2\x80\xf4\x8f\xbf\xbf', r'"\u{80}\u{10ffff}"'},
	]
	for item in &cases {
		path := DisplayPath{item.raw.clone()}
		assert path.str() == item.display
		assert rust_path_debug(&item.raw) == item.debug
		assert path_display_with_encoding(&item.raw, .unix_bytes) == item.display
		assert path_debug_with_encoding(&item.raw, .unix_bytes) == item.debug
		assert path_display_with_encoding(&item.raw, .windows_wtf8) == item.display
		assert path_debug_with_encoding(&item.raw, .windows_wtf8) == item.debug
	}
}

fn test_unix_path_display_matches_rust_invalid_utf8_chunk_boundaries() {
	cases := [
		PathPresentationCase{'\x80\xbf\xc0\xc1\xf5\xff', '������', r'"\x80\xBF\xC0\xC1\xF5\xFF"'},
		PathPresentationCase{'\xc2', '�', r'"\xC2"'},
		PathPresentationCase{'\xc2A', '�A', r'"\xC2A"'},
		PathPresentationCase{'\xc2\xc2\xa2', '�¢', r'"\xC2¢"'},
		PathPresentationCase{'\xe1', '�', r'"\xE1"'},
		PathPresentationCase{'\xe1\x80', '�', r'"\xE1\x80"'},
		PathPresentationCase{'\xe1\x80A', '�A', r'"\xE1\x80A"'},
		PathPresentationCase{'\xe1A\x80', '�A�', r'"\xE1A\x80"'},
		PathPresentationCase{'\xe0\x80\x80', '���', r'"\xE0\x80\x80"'},
		PathPresentationCase{'\xed\xa0\x80', '���', r'"\xED\xA0\x80"'},
		PathPresentationCase{'\xf0', '�', r'"\xF0"'},
		PathPresentationCase{'\xf0\x90', '�', r'"\xF0\x90"'},
		PathPresentationCase{'\xf0\x90\x80', '�', r'"\xF0\x90\x80"'},
		PathPresentationCase{'\xf1\x80A', '�A', r'"\xF1\x80A"'},
		PathPresentationCase{'\xf1\x80\x80A', '�A', r'"\xF1\x80\x80A"'},
		PathPresentationCase{'\xf0\x80\x80\x80', '����', r'"\xF0\x80\x80\x80"'},
		PathPresentationCase{'\xf4\x90\x80\x80', '����', r'"\xF4\x90\x80\x80"'},
		PathPresentationCase{'\xf5\x80\x80\x80', '����', r'"\xF5\x80\x80\x80"'},
		PathPresentationCase{'\xe2\x82\xe2\x82\xac', '�€', r'"\xE2\x82€"'},
		PathPresentationCase{'foo\xf1\x80bar', 'foo�bar', r'"foo\xF1\x80bar"'},
	]
	for item in &cases {
		assert path_display_with_encoding(&item.raw, .unix_bytes) == item.display
		assert path_debug_with_encoding(&item.raw, .unix_bytes) == item.debug
		$if !windows {
			path := DisplayPath{item.raw.clone()}
			assert path.str() == item.display
			assert rust_path_debug(&item.raw) == item.debug
		}
	}
}

fn test_windows_path_display_and_debug_preserve_wtf8_surrogate_semantics() {
	cases := [
		PathPresentationCase{'\xed\xa0\x80/\xed\xaf\xbf/\xed\xb0\x80/\xed\xbf\xbf', '�/�/�/�', r'"\u{d800}/\u{dbff}/\u{dc00}/\u{dfff}"'},
		PathPresentationCase{'a\xed\xa0\x80\n🦀\xed\xbf\xbf"\\', 'a�\n🦀�"\\', r'"a\u{d800}\n🦀\u{dfff}\"\\"'},
	]
	for item in &cases {
		assert path_display_with_encoding(&item.raw, .windows_wtf8) == item.display
		assert path_debug_with_encoding(&item.raw, .windows_wtf8) == item.debug
		$if windows {
			path := DisplayPath{item.raw.clone()}
			assert path.str() == item.display
			assert rust_path_debug(&item.raw) == item.debug
		}
	}
}

fn test_non_utf8_presentation_preserves_native_identity_and_owned_snapshots() {
	$if linux {
		directory_path := os.join_path(os.temp_dir(), 'host-location-${os.getpid()}-non-utf8-display')
		os.mkdir_all(directory_path) or { panic(err) }
		root := os.real_path(directory_path)
		defer { os.rmdir_all(root) or {} }
		canonical := root + '/native-\xf1\x80'
		os.mkdir(canonical) or { panic(err) }
		raw := 'request/"quote"\\\n\xf1\x80'
		mut location := reopen(&raw, &canonical) or { panic(err) }
		mut retained := location.linux_fd()
		fd := retained.raw_fd()
		identity := retained.identity() or { panic('native identity') }
		disclosure := location.display()
		raw_snapshot := location.untrusted_raw_path()
		canonical_snapshot := location.linux_canonical_path()
		rebuilt := reopen(&raw_snapshot, &canonical_snapshot) or { panic(err) }
		assert raw_snapshot == raw
		assert canonical_snapshot == canonical
		assert disclosure.untrusted_raw_path.str() == 'request/"quote"\\\n�'
		assert disclosure.canonical_path.str() == root + '/native-�'
		assert location.untrusted_path_display().str() == 'request/"quote"\\\n�'
		assert location.str() == 'HostFilesystemLocation { untrusted_raw_path: ' + r'"request/\"quote\"\\\n\xF1\x80"' + ', .. }'
		assert rebuilt.equals(&location)
		location.drop()
		assert raw_snapshot == raw && canonical_snapshot == canonical
		assert disclosure.untrusted_raw_path.str() == 'request/"quote"\\\n�'
		assert disclosure.canonical_path.str() == root + '/native-�'
		assert (retained.identity() or { panic('retained native identity') }) == identity
		assert os.exists('/proc/self/fd/${fd}')
		retained.drop()
		assert !os.exists('/proc/self/fd/${fd}')
	}
}
