// vtest vflags: -ownership
module filterlanguages

import os

fn test_embedded_and_dynamic_configs_skip_invalid_and_lowercase_suffixes() {
	files := [
		EmbeddedConfig{ path: 'rust/config.toml', content: 'name = "Rust"\npath_suffixes = ["RS"]' }
		EmbeddedConfig{ path: 'shell/config.toml', content: 'name = "Shell Script"\npath_suffixes = ["PKGBUILD", "ebuild"]' }
		EmbeddedConfig{ path: 'env/config.toml', content: 'name = "Env"\npath_suffixes = [".env"]' }
		EmbeddedConfig{ path: 'bad/config.toml', content: 'name = 23\npath_suffixes = ["bad"]' }
		EmbeddedConfig{ path: 'wrong/README', content: 'name = "Wrong"\npath_suffixes = ["rs"]' }
	]
	result := build_extension_to_language_map(&files)
	assert result.len == 4
	assert result['rs'] == 'Rust' && result['.env'] == 'Env'
	root := os.join_path(os.temp_dir(), 'filterlanguages-config-${os.getpid()}')
	os.mkdir_all(os.join_path(root, 'rust'))!
	defer { os.rmdir_all(root) or {} }
	os.write_file(os.join_path(root, 'rust', 'config.toml'), 'name = "Rust"\npath_suffixes = ["rs"]')!
	dynamic := build_extension_to_language_map_dynamic(&root)
	assert dynamic['rs'] == 'Rust'
	missing := os.join_path(root, 'absent')
	assert build_extension_to_language_map_dynamic(&missing).len == 0
}

fn test_detection_prefers_extension_then_full_filename_and_keeps_input() {
	mapping := {
		'rs':       'Rust'
		'pkgbuild': 'Shell Script'
		'.env':     'Env'
		'ebuild':   'Shell Script'
		'main.rs':  'Other'
	}
	paths := ['src/main.RS', 'project/PKGBUILD', '.env', 'app-editors/zed-1.5.4.ebuild']
	expected := ['Rust', 'Shell Script', 'Env', 'Shell Script']
	for index in 0 .. paths.len {
		assert detect_language(&paths[index], &mapping)? == expected[index]
	}
	unknown := 'file.unknown'
	assert detect_language(&unknown, &mapping) == none
	hidden := '.env'
	assert get_extension(&hidden)? == '.env'
	suffix := 'file.'
	assert get_extension(&suffix)? == ''
	parent := '/path/..'
	assert get_extension(&parent) == none
	root := '/'
	assert get_extension(&root) == none
	assert mapping['rs'] == 'Rust'
}

fn test_language_listing_order_and_cursor_json_types() {
	mapping := {
		'rs':  'Rust'
		'pyw': 'Python'
		'py':  'Python'
		'go':  'Go'
	}
	languages := get_all_languages(&mapping)
	assert languages[0].name == 'Go'
	assert languages[1].name == 'Python' && languages[1].extensions == ['py', 'pyw']
	line := '{"cursor_path":"src/main.rs","data":null}'
	assert get_cursor_path(&line)? == 'src/main.rs'
	for value in ['{}', 'not json', '{"cursor_path":3}', '{"cursor_path":null}', '[]'] {
		assert get_cursor_path(&value) == none
	}
}

fn test_filter_includes_language_or_extension_and_counts_unknown_branches() {
	args := FilterLanguagesArgs{ languages: ['RUST'], extensions: ['..TXT'], include_unknown: true }
	mapping := {
		'rs': 'Rust'
		'py': 'Python'
	}
	languages, extensions := allowed_filters(&args)!
	mut report := FilterReport{}
	lines := [
		'{"cursor_path":"a.rs"}'
		'{"cursor_path":"a.TXT"}'
		'{"cursor_path":"a.xyz"}'
		'{"cursor_path":"a.py"}'
		'{"missing":1}'
		'not json'
		' \t '
		'\u2003\u00a0'
	]
	mut included := 0
	for line in lines {
		if report.include_line(&args, &line, &mapping, &languages, &extensions) { included++ }
	}
	assert included == 5
	assert report.total_count == 6 && report.included_count == 5
	// Explicit extension matches are included before the unknown counter branch.
	assert report.unknown_count == 3
	assert report.excluded_extensions['py'] == 1
}

fn test_absent_filter_rejected_but_present_empty_filter_is_valid() {
	if _, _ := allowed_filters(&FilterLanguagesArgs{}) {
		assert false
	}
	languages, extensions := allowed_filters(&FilterLanguagesArgs{ languages: []string{} })!
	assert languages.len == 0 && extensions.len == 0
}

fn test_stream_crlf_final_line_and_utf8_errors() {
	root := os.join_path(os.temp_dir(), 'filterlanguages-stream-${os.getpid()}')
	os.mkdir_all(root)!
	defer { os.rmdir_all(root) or {} }
	path := os.join_path(root, 'lines.txt')
	os.write_file(path, '\nfirst\r\ncafé\nlast\r')!
	mut reader := read_lines_streaming(&path)!
	first := reader.next()!
	assert first.has_line && first.line == ''
	assert reader.next()!.line == 'first'
	assert reader.next()!.line == 'café'
	assert reader.next()!.line == 'last\r'
	assert !reader.next()!.has_line
	bad_path := os.join_path(root, 'bad.txt')
	os.write_file(bad_path, '\xff\n')!
	mut bad_reader := read_lines_streaming(&bad_path)!
	if _ := bad_reader.next() {
		assert false
	}
	missing := os.join_path(root, 'absent')
	if _ := read_lines_streaming(&missing) {
		assert false
	}
}

fn test_file_filter_creates_output_parent_preserves_lines_and_reports_stats() {
	root := os.join_path(os.temp_dir(), 'filterlanguages-run-${os.getpid()}')
	os.mkdir_all(root)!
	defer { os.rmdir_all(root) or {} }
	input := os.join_path(root, 'input.jsonl')
	output := os.join_path(root, 'nested', 'output.jsonl')
	os.write_file(input, '{"cursor_path":"a.rs", "keep":true}\n{"cursor_path":"a.py"}\n{"cursor_path":"a.TXT"}\n{bad}\n\n')!
	mapping := {
		'rs': 'Rust'
		'py': 'Python'
	}
	args := FilterLanguagesArgs{ languages: ['Rust', 'UnknownLanguage'], extensions: ['txt'], show_top_excluded: 2 }
	report := run_filter_languages(&args, &[input.clone(), 'ignored-input'], &output, &mapping)!
	assert report.total_count == 4 && report.included_count == 2
	assert report.excluded_extensions['py'] == 1 && report.warnings.len == 1
	assert os.read_file(output)! == '{"cursor_path":"a.rs", "keep":true}\n{"cursor_path":"a.TXT"}\n'
	stats := run_stats(&input, &mapping)!
	assert stats.total_count == 4 && stats.language_counts['Rust'] == 1
	assert stats.language_counts['Python'] == 1 && stats.language_counts['<no cursor_path>'] == 1
	assert stats.language_counts['<unknown>'] == 1 && stats.unknown_extensions['TXT'] == 1
}

fn test_stats_requires_file_and_list_precedes_filter_requirements() {
	mapping := {
		'rs': 'Rust'
	}
	if _ := run_filter_languages(&FilterLanguagesArgs{ stats: true }, &[]string{}, none, &mapping) {
		assert false
	}
	result := run_filter_languages(&FilterLanguagesArgs{ list: true }, &[]string{}, none, &mapping)!
	assert result.total_count == 0
}

#include <fcntl.h>

fn C.fileno(&C.FILE) int
fn C.fcntl(int, int, ...int) int

fn reader_descriptor_after_return(path &string) !int {
	mut reader := read_lines_streaming(path)!
	descriptor := C.fileno(reader.stream)
	assert C.fcntl(descriptor, C.F_GETFD) != -1
	assert reader.next()!.line == 'owned'
	return descriptor
}

fn test_owned_file_reader_closes_at_scope_exit() {
	$if !windows {
		root := os.join_path(os.temp_dir(), 'filterlanguages-drop-${os.getpid()}')
		os.write_file(root, 'owned\n')!
		defer { os.rm(root) or {} }
		descriptor := reader_descriptor_after_return(&root)!
		assert C.fcntl(descriptor, C.F_GETFD) == -1
		mut reader := read_lines_streaming(&root)!
		opened := C.fileno(reader.stream)
		reader.close()
		reader.close()
		assert C.fcntl(opened, C.F_GETFD) == -1
		if _ := reader.next() {
			assert false
		}
	}
}

fn write_line_and_return_descriptor(path &string) !int {
	mut writer := open_writer(path)!
	descriptor := C.fileno(writer.stream)
	line := 'owned café'
	writer.write_line(&line)!
	writer.flush()!
	return descriptor
}

fn test_file_writer_parent_path_survives_ownership_cleanup() {
	root := os.join_path(os.temp_dir(), 'filterlanguages-writer-${os.getpid()}')
	defer { os.rmdir_all(root) or {} }
	path := os.join_path(root, 'nested', 'output.txt')
	descriptor := write_line_and_return_descriptor(&path)!
	$if !windows {
		assert C.fcntl(descriptor, C.F_GETFD) == -1
	}
	assert os.read_file(path)! == 'owned café\n'
	assert path.ends_with('output.txt')
}

fn test_unicode_full_lowercase_expansion_final_sigma_and_whitespace() {
	files := [EmbeddedConfig{ path: 'unicode/config.toml', content: 'name = "ΟΣ"\npath_suffixes = ["İ", "ΟΣ"]' }]
	mapping := build_extension_to_language_map(&files)
	assert mapping['i\u0307'] == 'ΟΣ'
	assert mapping['ος'] == 'ΟΣ'
	dotted := 'name.İ'
	sigma := 'name.ΟΣ'
	assert detect_language(&dotted, &mapping)? == 'ΟΣ'
	assert detect_language(&sigma, &mapping)? == 'ΟΣ'
	args := FilterLanguagesArgs{ languages: ['οσ', 'ος'], extensions: ['.İ'] }
	languages, extensions := allowed_filters(&args)!
	assert 'i\u0307' in extensions && 'ος' in languages
	line := '{"cursor_path":"name.ΟΣ"}'
	mut report := FilterReport{}
	assert report.include_line(&args, &line, &mapping, &languages, &extensions)
	blank := '\u2003\u00a0'
	assert !report.include_line(&args, &blank, &mapping, &languages, &extensions)
	assert report.total_count == 1
}

fn test_json_validates_ignored_fields_unicode_escapes_and_duplicate_cursor_keys() {
	line := '{"cursor_path":"first","cursor_path":"last","unknown":{"numbers":[0,-1.5,1e2]}}'
	assert get_cursor_path(&line)? == 'last'
	surrogate := '{"cursor_path":"\\ud83d\\ude00.rs"}'
	assert get_cursor_path(&surrogate)? == '😀.rs'
	for raw in ['{"cursor_path":"valid","ignored":"\x01"}',
		'{"cursor_path":"valid","ignored":"\\ud800\\u0000"}', '{"cursor_path":"valid","ignored":01}',
		'{"cursor_path":"valid","ignored":1_0}', '{"cursor_path":"valid","ignored":truex}',
		'{"cursor_path":"valid"} trailing'] {
		assert get_cursor_path(&raw) == none
	}
}
