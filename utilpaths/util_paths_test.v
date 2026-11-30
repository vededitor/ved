// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -enable-globals
module utilpaths

import sync.arc

struct Fixture {
mut:
	cumulative_acquired int
	cumulative_released int
	acquired            [256]int
	released            [256]int
	next_id             u64 = 10
	patterns            map[u64]string
	queries             []string
	hash_calls          []string
	compile_flags       []bool
	errors              []string
	fail_set            bool
	home_calls          int
	cwd_calls           int
}

__global fixture = Fixture{}

fn reset_fixture() {
	for id in 0 .. 256 {
		assert fixture.acquired[id] == fixture.released[id], 'native lease ${id} not released'
		fixture.acquired[id] = 0
		fixture.released[id] = 0
	}
	fixture.hash_calls.clear()
	fixture.patterns.clear()
	fixture.queries.clear()
	fixture.compile_flags.clear()
	fixture.errors.clear()
	fixture.next_id = 10
	fixture.fail_set = false
	fixture.home_calls = 0
	fixture.cwd_calls = 0
}

fn release_fixture(id u64) {
	fixture.cumulative_released++
	fixture.released[int(id)]++
	assert fixture.released[int(id)] == fixture.acquired[int(id)]
}

fn fixture_owner(id u64) arc.Arc[NativeLease] {
	fixture.cumulative_acquired++
	fixture.acquired[int(id)]++
	return native_lease(id, release_fixture)
}

fn fixture_home(_ &NativeLease, platform Platform) !Path {
	fixture.home_calls++
	return path(if platform == .windows { 'C:\\Users\\real' } else { '/home/real' }, if platform == .windows {
		.windows
	} else {
		.unix
	})
}

fn fixture_cwd(_ &NativeLease, style PathStyle) !Path {
	fixture.cwd_calls++
	return path('/work', style)
}

fn fixture_canonical(_ &NativeLease, value &Path) !Path {
	if value.raw == 'literal:22' { return path('/real/literal:22', value.style) }
	if value.raw == '/work/existing' { return path('/canonical/existing', value.style) }
	if value.raw == '/' { return path('/', value.style) }
	return error('not found')
}

fn fixture_simplify(_ &NativeLease, value &Path) !Path {
	if value.raw.starts_with('\\\\?\\C:\\') { return path(value.raw[4..], value.style) }
	return clone_path(value)
}

fn fixture_quote(_ &NativeLease, kind ShellKind, text &string) !string {
	if kind == .other { return error('unsupported') }
	return "'" + *text + "'"
}

fn make_context(platform Platform, crate_test bool) Context {
	return new_context(platform, crate_test, fixture_owner(1), PathHooks{ home: fixture_home, current_dir: fixture_cwd, canonicalize: fixture_canonical, simplify: fixture_simplify, quote: fixture_quote })
}

fn unicode_lower(value &string) string {
	return match *value {
		'É' { 'é'.clone() }
		'é' { 'é'.clone() }
		'i\u0307' { 'i\u0307'.clone() }
		'İ' { 'i\u0307'.clone() }
		'Σ' { 'σ'.clone() }
		'ΟΣ' { 'ος'.clone() }
		else { panic('unexpected Unicode fixture ${*value}') }
	}
}

fn unicode_lowercase(value rune) bool {
	assert value in [`é`, `É`, `İ`]
	return value == `é`
}

fn unicode_uppercase(value rune) bool {
	assert value in [`é`, `É`, `İ`]
	return value in [`É`, `İ`]
}

fn unicode_digit(value rune) bool { return value >= `٠` && value <= `٩` }

fn unicode_fixture() UnicodeHooks {
	return UnicodeHooks{ lowercase: unicode_lower, is_lowercase: unicode_lowercase, is_uppercase: unicode_uppercase, is_decimal_digit: unicode_digit }
}

fn assert_position(input string, expected string, row ?u32, column ?u32, style PathStyle) {
	got := parse_position(&input, style, unicode_fixture())
	assert got.path.raw == expected, '${input}: ${got.path.raw} != ${expected}'
	assert got.row == row, '${input}: row ${got.row} != ${row}'
	assert got.column == column, '${input}: col ${got.column} != ${column}'
}

fn test_position_original_path_preservation() {
	eprintln('RUN test_position_original_path_preservation')
	for input in ['', '/', 'thf/', '/test/cool/', '/test/Ῥόδος/', 'parent//file.rs',
		'parent/./file.rs', 'parent/file.rs/.', 'parent:12:3/file.rs/', 'file.rs:invalid/',
		' parent/file.rs ', 'ab\ncd', 'main (1).log', 'C:\\test\\cool\\'] {
		assert_position(input.clone(), input.clone(), none, none, .unix)
	}
}

fn test_position_formats_and_regex_order() {
	eprintln('RUN test_position_formats_and_regex_order')
	assert_position('test_file.rs:22:', 'test_file.rs', u32(22), none, .unix)
	assert_position('test_file.rs:1:2:3', 'test_file.rs:1', u32(2), u32(3), .unix)
	assert_position('test_file.rs::1:2', 'test_file.rs', u32(1), u32(2), .unix)
	assert_position('test_file.rs:1::2', 'test_file.rs:1', u32(2), none, .unix)
	assert_position('foo/bar.rs:1902:::15:', 'foo/bar.rs:1902', u32(15), none, .unix)
	assert_position('Types.hs:(617,9)-(670,28):', 'Types.hs', u32(617), u32(9), .unix)
	assert_position('parent/a(b).rs(12,3)', 'parent/a(b).rs', u32(12), u32(3), .unix)
	assert_position('parent/a(b).rs:(12,3)', 'parent/a(b).rs', u32(12), u32(3), .unix)
	assert_position('x:(2)trailing:3', 'x', u32(2), none, .unix)
	assert_position('x(a:(2):4', 'x(a:(2)', u32(4), none, .unix)
	assert_position('file.rs:', 'file.rs', none, none, .unix)
}

fn test_position_unicode_whitespace_overflow_and_original_fallback() {
	eprintln('RUN test_position_unicode_whitespace_overflow_and_original_fallback')
	assert_position('\u2003foo.rs:4:5\u00a0', 'foo.rs', u32(4), u32(5), .unix)
	assert_position(' parent/file.rs:4:in ', ' parent/file.rs', u32(4), none, .unix)
	assert_position('f:4294967296:2', 'f', none, u32(2), .unix)
	assert_position('f:٠١:2', 'f', none, u32(2), .unix)
	assert_position('f:+12:in', 'f', u32(12), none, .unix)
	assert_position('f:a:b', 'f:a:b', none, none, .unix)
}

fn test_position_separator_replacement_and_windows() {
	eprintln('RUN test_position_separator_replacement_and_windows')
	for style in [PathStyle.unix, .windows] {
		assert_position('parent//file.rs:49/.', 'parent//file.rs', u32(49), none, style)
		assert_position('file.rs/file.rs:12:3', 'file.rs/file.rs', u32(12), u32(3), style)
		assert_position('parent/😀.rs:49', 'parent/😀.rs', u32(49), none, style)
		assert_position('C:\\Users\\someone\\test_file.rs(1902,13):', 'C:\\Users\\someone\\test_file.rs', u32(1902), u32(13), style)
	}
}

fn test_position_canonicalization_existing_literal_and_missing_children() {
	eprintln('RUN test_position_canonicalization_existing_literal_and_missing_children')
	reset_fixture()
	{
		context := make_context(.linux, false)
		literal_1 := '/real/literal:22'
		literal_2 := 'literal:22'
		assert parse_path_with_position(literal_2, &context, UnicodeHooks{})! == literal_1
		assert fixture.cwd_calls == 0
		literal_3 := '/work/missing/new.rs:9:2'
		literal_4 := 'missing/new.rs:9:2'
		assert parse_path_with_position(literal_4, &context, UnicodeHooks{})! == literal_3
		literal_5 := '/canonical/existing/new.rs:9'
		literal_6 := '/work/existing/new.rs:9'
		assert parse_path_with_position(literal_6, &context, UnicodeHooks{})! == literal_5
		assert fixture.cwd_calls == 2
	}
	reset_fixture()
}

fn mapped_path(value Path) !Path {
	if value.raw == 'bad' { return error('mapping failed') }
	return path('/mapped/' + value.raw, value.style)
}

fn test_position_consuming_mapping_and_rendering() {
	eprintln('RUN test_position_consuming_mapping_and_rendering')
	literal_7 := 'file.rs:5:6'
	p := parse_position(literal_7, .unix, UnicodeHooks{})
	mapped := position_map_path(p, mapped_path)!
	assert position_to_string(&mapped, path_lossy) == '/mapped/file.rs:5:6'
	bad := position_from_path(path('bad', .unix))
	if _ := position_map_path(bad, mapped_path) {
		assert false
	}
}

fn test_normalization_and_subtree_grants() {
	eprintln('RUN test_normalization_and_subtree_grants')
	for pair in [['a/b/../c', 'a/c'], ['/a/../../b', '/b'], ['../../a', 'a'], ['./a/..', '']] {
		p := path(pair[0].clone(), .unix)
		assert normalize_path(&p).raw == pair[1]
	}
	for pair in [['a/b/../c', 'a/c'], ['./a/..', '.'], ['/a/..', '/'], ['a/..', '']] {
		p := path(pair[0].clone(), .unix)
		assert normalize_lexically(&p)!.raw == pair[1]
	}
	for text in ['..', '../a', '/..', 'a/../..', './..'] {
		p := path(text.clone(), .unix)
		if _ := normalize_lexically(&p) {
			assert false
		} else {
			assert err.msg() == 'parent reference `..` points outside of base directory'
		}
	}
	mut grants := Paths{}
	insert_subtree(mut grants, path('/a/b', .unix))
	insert_subtree(mut grants, path('/a/c', .unix))
	insert_subtree(mut grants, path('/a', .unix))
	insert_subtree(mut grants, path('/a/d', .unix))
	assert grants.values.len == 1 && grants.values[0].raw == '/a'
	x := path('/a/d', .unix)
	y := path('/ab/d', .unix)
	assert path_within_subtree(&x, &grants) && !path_within_subtree(&y, &grants)
}

fn test_windows_component_prefix_equality_and_lexical_boundaries() {
	eprintln('RUN test_windows_component_prefix_equality_and_lexical_boundaries')
	for pair in [['C:\\foo', 'c:/foo'], ['\\\\server\\share\\x', '//server/share/x'],
		['\\\\.\\COM42\\x', '//./COM42/x'], ['\\\\?\\C:\\foo', '\\\\?\\c:\\foo']] {
		a := path(pair[0].clone(), .windows)
		b := path(pair[1].clone(), .windows)
		assert path_equal(&a, &b), '${pair}'
	}
	a := path('C:\\Foo', .windows)
	b := path('c:\\foo', .windows)
	assert !path_equal(&a, &b)
	u := path('\\\\Server\\Share', .windows)
	v := path('\\\\server\\Share', .windows)
	assert !path_equal(&u, &v)
	drive := path('C:foo', .windows)
	root := path('\\foo', .windows)
	absolute := path('C:\\foo', .windows)
	assert !is_absolute(&drive) && !is_absolute(&root) && is_absolute(&absolute)
	verb := path('\\\\?\\C:foo\\..\\bar', .windows)
	assert components(&verb).prefix_kind == .verbatim
	assert normalize_lexically(&absolute)!.raw == 'C:\\foo'
}

fn test_extensions_hidden_names_and_byte_encodings() {
	eprintln('RUN test_extensions_hidden_names_and_byte_encodings')
	for pair in [['.gitignore', 'gitignore'], ['.config.json', 'config.json'], ['file.tar.gz',
		'gz'], ['file', 'file'], ['file.', '']] {
		p := path(pair[0].clone(), .unix)
		answer := extension_or_hidden_file_name(&p)
		assert answer.found && answer.text == pair[1]
	}
	p := path('/a/file.stories.tsx', .unix)
	assert multiple_extensions(&p).text == 'stories.tsx'
	invalid := [u8(0xff), 65]
	unix := try_from_bytes(&invalid, .linux)!
	assert unix.raw.bytes() == invalid
	assert !extension_or_hidden_file_name(&unix).found
	if _ := try_from_bytes(&invalid, .wasm) {
		assert false
	}
	if _ := try_from_bytes(&invalid, .windows) {
		assert false
	}
	wtf := [u8(0xed), 0xa0, 0x80]
	windows := try_from_bytes(&wtf, .windows)!
	assert windows.raw.bytes() == wtf
	pair := [u8(0xed), 0xa0, 0x80, 0xed, 0xb0, 0x80]
	if _ := try_from_bytes(&pair, .windows) {
		assert false
	}
}

fn test_suffix_is_byte_exact_and_requires_component_boundary() {
	eprintln('RUN test_suffix_is_byte_exact_and_requires_component_boundary')
	base := path('/a/b/long.app.tar.gz', .unix)
	good := path('b/long.app.tar.gz', .unix)
	bad := path('app.tar.gz', .unix)
	assert strip_path_suffix(&base, &good).path.raw == '/a'
	assert !strip_path_suffix(&base, &bad).found
	assert strip_path_suffix(&base, &base).path.raw == ''
	root := path('/file', .unix)
	leaf := path('file', .unix)
	assert strip_path_suffix(&root, &leaf).path.raw == ''
}

fn test_home_cache_compact_platforms_and_shell_errors() {
	eprintln('RUN test_home_cache_compact_platforms_and_shell_errors')
	reset_fixture()
	home_cache_scope1()!
	reset_fixture()
	home_cache_scope2()!
	reset_fixture()
}

fn home_cache_scope1() ! {
	context := make_context(.linux, false)
	p := path('/home/real/project', .unix)
	assert compact(&p, &context).raw == '~/project'
	copy := clone_context(&context)
	assert home_dir(&copy).raw == '/home/real' && fixture.home_calls == 1
	assert try_shell_safe(&p, .posix, &context)! == "'/home/real/project'"
	if _ := try_shell_safe(&p, .other, &context) {
		assert false
	} else {
		assert err.msg().starts_with('Failed to quote path')
	}
	bad := path([u8(0xff)].bytestr(), .unix)
	if _ := try_shell_safe(&bad, .posix, &context) {
		assert false
	} else {
		assert err.msg() == 'Path contains invalid UTF-8'
	}
}

fn home_cache_scope2() ! {
	context := make_context(.macos, true)
	assert home_dir(&context).raw == '/Users/zed' && fixture.home_calls == 0
}

fn shared_scope() arc.Weak[PathStorage] {
	value := shared_path(path('/a', .unix))
	copy := clone_shared_path(&value)
	assert value.storage.strong_count() == 2
	return copy.storage.downgrade()
}

fn test_shared_sanitized_paths_preserve_owners_and_windows_rewrite() {
	eprintln('RUN test_shared_sanitized_paths_preserve_owners_and_windows_rewrite')
	reset_fixture()
	sanitized_scope1()!
	reset_fixture()
	sanitized_scope2()!
	reset_fixture()
	weak := shared_scope()
	assert weak.upgrade() == none
}

fn sanitized_scope1() ! {
	context := make_context(.linux, false)
	original := shared_path(path('/a', .unix))
	keep := clone_shared_path(&original)
	sanitized := sanitized_from_arc(original, &context)!
	assert keep.storage.strong_count() == 2
	assert arc.ptr_eq(&keep.storage, &sanitized.shared.storage)
	cast := sanitized_cast_arc(sanitized)
	assert arc.ptr_eq(&cast.storage, &keep.storage)
}

fn sanitized_scope2() ! {
	context := make_context(.windows, false)
	original := shared_path(path('\\\\?\\UNC\\server\\share\\file', .windows))
	sanitized := sanitized_from_arc(original, &context)!
	assert sanitized_display(&sanitized) == '\\\\server\\share\\file'
}

fn test_remote_path_consumes_proto_and_keeps_style() {
	eprintln('RUN test_remote_path_consumes_proto_and_keeps_style')
	remote := remote_path_new('C:\\hello'.clone(), .windows)
	assert remote_path_style(&remote) == .windows
	assert remote_path_display(&remote) == 'C:\\hello'
	assert remote_path_to_proto(remote) == 'C:\\hello'
}

fn test_numeric_overflow_leading_zeros_and_natural_tiebreaks() {
	eprintln('RUN test_numeric_overflow_leading_zeros_and_natural_tiebreaks')
	literal_8 := '10'
	literal_9 := '9'
	assert compare_numeric_segments(literal_9, literal_8) < 0
	literal_10 := '2'
	literal_11 := '002'
	assert compare_numeric_segments(literal_11, literal_10) > 0
	literal_12 := '0340282366920938463463374607431768211455'
	literal_13 := '340282366920938463463374607431768211455'
	assert compare_numeric_segments(literal_13, literal_12) < 0
	literal_14 := '1000000000000000000000000000000000000000000000'
	literal_15 := '999999999999999999999999999999999999999999999'
	assert compare_numeric_segments(literal_15, literal_14) > 0
	literal_16 := 'aA'
	literal_17 := 'aa'
	literal_18 := 'file02'
	literal_19 := 'file2'
	literal_20 := '文10'
	literal_21 := '文2'
	literal_22 := 'A'
	literal_23 := 'a'
	literal_24 := 'file10'
	literal_25 := 'file2'
	for pair in [[literal_25, literal_24], [literal_23, literal_22], [literal_21, literal_20],
		[literal_19, literal_18], [literal_17, literal_16]] {
		assert natural_sort(&pair[0], &pair[1]) < 0
	}
	literal_26 := 'é'
	literal_27 := 'É'
	assert natural_sort(literal_27, literal_26) < 0
	literal_28 := 'file'
	literal_29 := 'File'
	assert natural_sort_no_tiebreak(literal_29, literal_28) == 0
}

fn test_sort_modes_mixed_extension_transitivity_and_unicode() {
	eprintln('RUN test_sort_modes_mixed_extension_transitivity_and_unicode')
	hooks := unicode_fixture()
	literal_30 := 'a.txt'
	literal_31 := 'z'
	assert compare_rel_paths_by(literal_31, false, literal_30, true, .directories_first, .default_order, hooks) < 0
	literal_32 := 'a.txt'
	literal_33 := 'z'
	assert compare_rel_paths_by(literal_33, false, literal_32, true, .files_first, .default_order, hooks) > 0
	literal_34 := 'hello'
	literal_35 := 'Hello.txt'
	assert compare_rel_paths_by(literal_35, true, literal_34, false, .mixed, .default_order, hooks) > 0
	literal_36 := 'readme.txt'
	literal_37 := 'README.md'
	assert compare_rel_paths_by(literal_37, true, literal_36, true, .mixed, .default_order, hooks) < 0
	literal_38 := 'b.rs'
	literal_39 := 'a.RS'
	assert compare_rel_paths_by(literal_39, true, literal_38, true, .mixed, .extension, hooks) < 0
	literal_40 := 'a.rs'
	literal_41 := 'z'
	assert compare_rel_paths_by(literal_41, false, literal_40, true, .mixed, .extension, hooks) < 0
	literal_42 := 'b.é'
	literal_43 := 'a.É'
	assert compare_rel_paths_by(literal_43, true, literal_42, true, .mixed, .extension, hooks) < 0
	literal_44 := 'a.i\u0307'
	literal_45 := 'a.İ'
	assert compare_rel_paths_by(literal_45, true, literal_44, true, .mixed, .extension, hooks) > 0
	literal_46 := 'é'
	literal_47 := 'É'
	assert compare_rel_paths_by(literal_47, false, literal_46, false, .mixed, .upper, hooks) < 0
	literal_48 := 'é'
	literal_49 := 'É'
	assert compare_rel_paths_by(literal_49, false, literal_48, false, .mixed, .lower, hooks) > 0
	literal_50 := 'file2'
	literal_51 := 'file10'
	assert compare_rel_paths_by(literal_51, true, literal_50, true, .mixed, .unicode, hooks) < 0
	for mode in [SortMode.directories_first, .mixed, .files_first] {
		for order in [SortOrder.default_order, .upper, .lower, .unicode, .extension] {
			for a in ['src', 'src/a.rs', 'src/B.txt', '.gitignore', 'file2', 'file10'] {
				for b in ['src', 'src/a.rs', 'src/B.txt', '.gitignore', 'file2', 'file10'] {
					literal_52 := 'src'
					literal_53 := 'src'
					ab := compare_rel_paths_by(&a, a != literal_53, &b, b != literal_52, mode, order, hooks)
					literal_54 := 'src'
					literal_55 := 'src'
					ba := compare_rel_paths_by(&b, b != literal_55, &a, a != literal_54, mode, order, hooks)
					assert ab == -ba
				}
			}
		}
	}
}

fn test_standard_path_sort_keeps_extension_case_sensitivity() {
	eprintln('RUN test_standard_path_sort_keeps_extension_case_sensitivity')
	a := path('dir/file.RS', .unix)
	b := path('dir/file.rs', .unix)
	assert compare_paths(&a, true, &b, true) < 0
	folder := path('dir/sub/a', .unix)
	file := path('dir/a', .unix)
	assert compare_paths(&folder, true, &file, true) < 0
}

fn compile_fixture(_ &NativeLease, pattern &string, escape bool) !arc.Arc[NativeLease] {
	fixture.compile_flags << escape
	if *pattern == 'INVALID' { return error('invalid glob') }
	id := fixture.next_id
	fixture.next_id++
	fixture.patterns[id] = pattern.clone()
	return fixture_owner(id)
}

fn combine_fixture(_ &NativeLease, globs &[]CompiledGlob) !arc.Arc[NativeLease] {
	if fixture.fail_set { return error('combined set failed') }
	mut patterns := []string{}
	for glob in globs { patterns << glob.pattern.clone() }
	id := fixture.next_id
	fixture.next_id++
	fixture.patterns[id] = patterns.join('\n')
	return fixture_owner(id)
}

fn matches_fixture(_ &NativeLease, set &NativeLease, other &Path) bool {
	fixture.queries << other.raw.clone()
	for pattern in fixture.patterns[set.id].split('\n') {
		if pattern == '**/*.rs' && other.raw.ends_with('.rs') { return true }
		if pattern == '**/target/' && other.raw.ends_with('/target/') { return true }
		if pattern == '**\\target\\' && other.raw.ends_with('\\target\\') { return true }
	}
	return false
}

fn on_glob_error(message string) { fixture.errors << message.clone() }

fn glob_service() GlobService {
	return GlobService{ owner: fixture_owner(2), hooks: GlobHooks{ compile: compile_fixture, combine: combine_fixture, matches: matches_fixture } }
}

fn matcher_scope() ! {
	service := glob_service()
	patterns := Texts{ values: ['target', '**/*.rs', '**/target/'] }
	matcher := matcher_new(&patterns, .unix, &service)!
	literal_56 := 'src/a.rs'
	assert matcher_is_match(&matcher, literal_56)
	literal_57 := 'target/child'
	assert matcher_is_match(&matcher, literal_57)
	literal_58 := 'nested/target'
	assert matcher_is_match(&matcher, literal_58)
	fixture.queries.clear()
	standard := path('nested/deep/target', .unix)
	// A literal source makes target a suffix fast-path; isolate the trailing glob.
	trailing_patterns := Texts{ values: ['**/target/'] }
	trailing := matcher_new(&trailing_patterns, .unix, &service)!
	literal_59 := 'nested/deep/target'
	assert matcher_is_match(&trailing, literal_59)
	assert fixture.queries.last() == 'nested/deep/target/'
	fixture.queries.clear()
	assert !matcher_is_match_std_path(&trailing, &standard)
	assert fixture.queries == ['nested/deep/target']
	copy := clone_matcher(&matcher)
	assert matcher_equal(&copy, &matcher)
	assert matcher.sets[0].strong_count() == 2
	assert matcher_sources(&matcher).values == patterns.values
	assert matcher_debug(&matcher, UnicodeHooks{}).contains('Unix')
}

fn test_glob_local_selection_separator_fallback_and_owned_clones() {
	eprintln('RUN test_glob_local_selection_separator_fallback_and_owned_clones')
	reset_fixture()
	matcher_scope()!
	reset_fixture()
}

fn test_glob_lenient_failures_release_all_native_handles() {
	eprintln('RUN test_glob_lenient_failures_release_all_native_handles')
	reset_fixture()
	{
		service := glob_service()
		patterns := Texts{ values: ['**/*.rs', 'INVALID', 'target'] }
		matcher := matcher_new_lenient(&patterns, .unix, &service, on_glob_error)
		assert fixture.errors == ['invalid glob']
		assert matcher.sources.len == 2
		literal_60 := 'src/main.rs'
		assert matcher_is_match(&matcher, literal_60)
		fixture.fail_set = true
		failed := matcher_new_lenient(&patterns, .windows, &service, on_glob_error)
		literal_61 := 'src/main.rs'
		assert failed.sources.len == 0 && !matcher_is_match(&failed, literal_61)
		assert fixture.errors == ['invalid glob', 'invalid glob', 'combined set failed']
		assert fixture.compile_flags == [true, true, true, false, false, false]
	}
	reset_fixture()
}

fn test_strict_glob_failure_does_not_leak_prior_compilations() {
	eprintln('RUN test_strict_glob_failure_does_not_leak_prior_compilations')
	reset_fixture()
	strict_glob_failure_scope()
	reset_fixture()
}

fn strict_glob_failure_scope() {
	service := glob_service()
	patterns := Texts{ values: ['target', 'INVALID', 'unreached'] }
	if _ := matcher_new(&patterns, .unix, &service) {
		assert false
	}
	assert fixture.compile_flags.len == 2
	assert fixture.released[10] == 1
}

fn test_relative_path_normalization_and_source_filtering() {
	eprintln('RUN test_relative_path_normalization_and_source_filtering')
	literal_62 := 'foo/b'
	literal_63 := './foo//a/../b/'
	assert relative_path(literal_63, .unix)! == literal_62
	literal_64 := 'foo/b'
	literal_65 := '.\\foo\\a\\..\\b\\'
	assert relative_path(literal_65, .windows)! == literal_64
	literal_66 := 'a/../../up'
	literal_67 := '../up'
	literal_68 := '/root'
	for text in [literal_68, literal_67, literal_66] {
		if _ := relative_path(&text, .unix) {
			assert false
		}
	}
	reset_fixture()
	relative_source_scope()!
	reset_fixture()
}

fn relative_source_scope() ! {
	service := glob_service()
	patterns := Texts{ values: ['/absolute/*', '../invalid', 'relative/'] }
	matcher := matcher_new(&patterns, .unix, &service)!
	assert matcher.sources.len == 1 && matcher.sources[0].pattern == 'relative/'
	assert matcher.sources[0].trailing_separator
	literal_69 := 'relative/file'
	assert matcher_is_match(&matcher, literal_69)
}

fn test_wsl_network_drive_and_verbatim_paths() {
	eprintln('RUN test_wsl_network_drive_and_verbatim_paths')
	for pair in [['C:\\Users\\name', '/mnt/c/Users/name'], ['c:relative', '/mnt/c/relative'],
		['/usr/bin', '/usr/bin']] {
		p := path(pair[0].clone(), .windows)
		assert local_to_wsl(&p, UnicodeHooks{}).path.raw == pair[1]
	}
	share := path('\\\\server\\share\\file', .windows)
	assert !local_to_wsl(&share, UnicodeHooks{}).found
	for pair in [['\\\\wsl.localhost\\Ubuntu\\home\\user', '/home/user'], ['\\\\wsl$\\Ubuntu\\',
		'/'], ['\\\\?\\UNC\\wsl.localhost\\Ubuntu\\home\\..\\user', '/home/../user']] {
		p := path(pair[0].clone(), .windows)
		result := wsl_path_from_path(&p, .windows)
		assert result.found && result.value.distro == 'Ubuntu' && result.value.path == pair[1]
		assert !wsl_path_from_path(&p, .linux).found
	}
	assert !wsl_path_from_path(&share, .windows).found
}

fn url_snapshot(scheme string, host string, segments []string) Url {
	return Url{
		text:                  scheme + '://' + host + '/' + segments.join('/')
		scheme:                scheme.clone()
		host_present:          host.len > 0
		host:                  host.clone()
		host_is_domain:        true
		path_segments_present: true
		reserve:               reserve_fixture
		segments:              segments.clone()
	}
}

fn test_url_posix_decoding_hosts_and_drive_suffix() {
	eprintln('RUN test_url_posix_decoding_hosts_and_drive_suffix')
	url := url_snapshot('file', '', ['home', 'user', 'space%20name', '%E6%96%87.rs'])
	assert url_to_file_path_ext(&url, .unix)!.raw == '/home/user/space name/文.rs'
	localhost := url_snapshot('file', 'localhost', ['tmp', 'a'])
	assert url_to_file_path_ext(&localhost, .unix)!.raw == '/tmp/a'
	remote := url_snapshot('file', 'server', ['share', 'a'])
	if _ := url_to_file_path_ext(&remote, .unix) {
		assert false
	}
	drive := url_snapshot('file', '', ['C:'])
	assert url_to_file_path_ext(&drive, .unix)!.raw == '/C:/'
	invalid := url_snapshot('file', '', ['%FF'])
	if _ := url_to_file_path_ext(&invalid, .unix) {
		assert false
	}
	nul := url_snapshot('file', '', ['a%00b'])
	assert url_to_file_path_ext(&nul, .unix)!.raw.bytes() == [u8(`/`), `a`, 0, `b`]
}

fn test_url_windows_drive_unc_and_non_file_scheme() {
	eprintln('RUN test_url_windows_drive_unc_and_non_file_scheme')
	for first in ['C:', 'C%3A', 'C%3a'] {
		url := url_snapshot('file', '', [first.clone(), 'Users', 'a%20b'])
		assert url_to_file_path_ext(&url, .windows)!.raw == 'C:\\Users\\a b'
	}
	unc := url_snapshot('file', 'server', ['share', 'a'])
	assert url_to_file_path_ext(&unc, .windows)!.raw == '\\\\server\\share\\a'
	for first in ['1:', 'C|', 'C%4A', 'abc'] {
		url := url_snapshot('file', '', [first.clone(), 'x'])
		if _ := url_to_file_path_ext(&url, .windows) {
			assert false
		}
	}
	ssh := url_snapshot('ssh', 'server', ['C:', 'x'])
	if _ := url_to_file_path_ext(&ssh, .windows) {
		assert false
	}
	nohost := url_snapshot('ssh', '', ['C:', 'x'])
	assert url_to_file_path_ext(&nohost, .windows)!.raw == 'C:\\x'
	opaque := Url{ text: 'mailto:a@b', scheme: 'mailto', path_segments_present: false }
	if _ := url_to_file_path_ext(&opaque, .unix) {
		assert false
	}
}

fn test_decoded_url_paths_strip_only_absolute_drive_path() {
	eprintln('RUN test_decoded_url_paths_strip_only_absolute_drive_path')
	literal_70 := 'C:/x'
	literal_71 := '/C:/x'
	assert url_path_to_path(literal_71, .windows) == literal_70
	literal_72 := '/a:12'
	literal_73 := '/a:12'
	assert url_path_to_path(literal_73, .windows) == literal_72
	literal_74 := '/C:relative'
	literal_75 := '/C:relative'
	assert url_path_to_path(literal_75, .windows) == literal_74
	literal_76 := '/a/b'
	literal_77 := '/a/b'
	assert url_path_to_path(literal_77, .windows) == literal_76
	literal_78 := '/C:/x'
	literal_79 := '/C:/x'
	assert url_path_to_path(literal_79, .unix) == literal_78
}

fn printable_fixture(r rune) bool { return r !in [rune(0xa0), rune(0x200b)] }

fn test_lossy_maximal_invalid_subsequences_and_os_debug() {
	eprintln('RUN test_lossy_maximal_invalid_subsequences_and_os_debug')
	truncated := [u8(0xe2), 0x82].bytestr()
	assert lossy(&truncated) == '�'
	interrupted := [u8(0xe2), 0x82, `A`].bytestr()
	assert lossy(&interrupted) == '�A'
	surrogate := [u8(0xed), 0xa0, 0x80].bytestr()
	assert lossy_os(&surrogate, .windows) == '�'
	assert lossy_os(&surrogate, .unix) == '���'
	hooks := UnicodeHooks{ is_printable: printable_fixture }
	assert debug_os_string(&truncated, .unix, hooks) == '"\\xE2\\x82"'
	assert debug_os_string(&surrogate, .windows, hooks) == '"\\u{d800}"'
	text := 'x\u0007\u00a0\u200b文'
	assert debug_os_string(&text, .unix, hooks) == '"x\\u{7}\\u{a0}\\u{200b}文"'
}

fn test_position_serde_shape_nullable_fields_and_strict_errors() {
	parsed := position_from_path(path('文.rs', .unix))
	encoded := position_serialize(&parsed)!
	assert encoded == '{"path":"文.rs","row":null,"column":null}'
	wire := '{"path":"a.rs","column":4,"ignored":{"row":"bad"}}'
	decoded := position_deserialize(&wire, .unix)!
	assert decoded.path.raw == 'a.rs' && decoded.row == none && (decoded.column or { 0 }) == 4
	for bad in ['{}', '{"path":null}', '{"path":42}', '{"path":"a","row":-1}',
		'{"path":"a","row":4294967296}', '{"path":"a","row":"2"}', '{"path":"a","row":1.5}',
		'{"path":"a","row":1.0}', '{"path":"a","row":1e0}', '{"path":"a","row":true}',
		'{"path":"a","row":1,"r\\u006fw":2}', '{"path":"a","path":"b"}'] {
		if _ := position_deserialize(&bad, .unix) {
			assert false, bad
		}
	}
	invalid := position_from_path(path([u8(0xff)].bytestr(), .unix))
	if _ := position_serialize(&invalid) {
		assert false
	}
}

fn test_drive_relative_current_component_and_mixed_case_boundary() {
	p := path('C:.\\foo', .windows)
	c := components(&p)
	assert c.values.len == 3 && c.values[1].kind == .current
	prefix := path('c:.', .windows)
	assert path_starts_with(&p, &prefix)
	assert local_to_wsl(&p, UnicodeHooks{}).path.raw == '/mnt/c/./foo'
	assert file_name(&prefix).found == false
}

fn reserve_fixture(capacity int) !ByteBuffer { return ByteBuffer{ data: []u8{cap: capacity} } }

fn reserve_failure(_ int) !ByteBuffer { return error('reservation failed') }

fn test_url_try_reserve_failure_propagates_before_decoding() {
	segments := ['C:', 'x']
	if _ := file_url_segments_to_pathbuf_posix(32, false, &segments, reserve_failure) {
		assert false
	} else {
		assert err.msg() == 'reservation failed'
	}
	host := ''
	if _ := file_url_segments_to_pathbuf_windows(32, false, &host, &segments, reserve_failure) {
		assert false
	} else {
		assert err.msg() == 'reservation failed'
	}
}

fn test_derived_path_equality_uses_components_not_raw_spelling() {
	a := position_from_path(path('C:/foo//bar', .windows))
	b := position_from_path(path('c:\\foo\\bar', .windows))
	assert position_equal(&a, &b)
	sa := sanitized_unchecked_new(&a.path)
	sb := sanitized_unchecked_new(&b.path)
	assert sanitized_equal(&sa, &sb)
}

fn compare_path_fixture(a &Path, b &Path) int {
	if path_equal(a, b) { return 0 }
	return compare_text(&a.raw, &b.raw)
}

fn hash_path_fixture(_ &NativeLease, value &Path) {
	c := components(value)
	mut parts := []string{}
	for part in c.values {
		if part.kind == .prefix && c.prefix_kind == .disk {
			parts << 'prefix:' + value.raw[..2].to_upper()
		} else if part.kind == .root {
			parts << 'root'
		} else {
			parts << '${part.kind}:' + value.raw[part.start..part.end]
		}
	}
	fixture.hash_calls << 'path:' + parts.join('|')
}

fn hash_option_fixture(_ &NativeLease, value ?u32) {
	if number := value {
		fixture.hash_calls << 'some:${number}'
	} else {
		fixture.hash_calls << 'none'
	}
}

fn derived_hash_scope() {
	fixture.cumulative_acquired++
	fixture.acquired[3]++
	mut hasher := Hasher{ owner: NativeLease{ id: 3, release: release_fixture }, hooks: HashHooks{ path: hash_path_fixture, option_u32: hash_option_fixture } }
	a := PathWithPosition{ path: path('C:/foo//bar', .windows), row: 8 }
	b := PathWithPosition{ path: path('c:\\foo\\bar', .windows), row: 8 }
	position_hash(&a, mut hasher)
	position_hash(&b, mut hasher)
	assert fixture.hash_calls.len == 6
	assert fixture.hash_calls[..3] == fixture.hash_calls[3..]
	assert fixture.hash_calls[1] == 'some:8' && fixture.hash_calls[2] == 'none'
	sa := sanitized_unchecked_new(&a.path)
	sb := sanitized_unchecked_new(&b.path)
	order := PathOrderHooks{ compare: compare_path_fixture }
	assert sanitized_compare(&sa, &sb, order) == 0
	assert (sanitized_partial_compare(&sa, &sb, order) or { 42 }) == 0
	sanitized_hash(&sa, mut hasher)
	assert fixture.hash_calls[6] == fixture.hash_calls[0]
}

fn test_derived_order_and_hash_delegate_with_component_values_and_source_field_order() {
	reset_fixture()
	derived_hash_scope()
	reset_fixture()
}

fn position_clone_scope() PathWithPosition {
	source := PathWithPosition{ path: path('a\n文.rs', .unix), row: 42 }
	return clone_position(&source)
}

fn test_derived_debug_clone_enum_defaults_and_os_string_equality() {
	hooks := UnicodeHooks{ is_printable: printable_fixture }
	position := position_clone_scope()
	assert position.path.raw == 'a\n文.rs' && (position.row or { 0 }) == 42
	assert position_debug(&position, hooks) == 'PathWithPosition { path: "a\\n文.rs", row: Some(42), column: None }'
	remote := remote_path_new('C:\\x'.clone(), .windows)
	copy := clone_remote_path(&remote)
	assert remote_path_debug(&copy, hooks) == 'RemotePathBuf { style: Windows, string: "C:\\\\x" }'
	error1 := NormalizeError{}
	error2 := NormalizeError{}
	assert normalize_error_equal(&error1, &error2)
	assert normalize_error_debug(&error1) == 'NormalizeError'
	assert sort_order_default() == .default_order
	for order, expected in {
		SortOrder.default_order: 'Default'
		.upper:                  'Upper'
		.lower:                  'Lower'
		.unicode:                'Unicode'
		.extension:              'Extension'
	} {
		assert sort_order_debug(order) == expected
	}
	assert sort_mode_default() == .directories_first
	assert sort_mode_debug(.directories_first) == 'DirectoriesFirst'
	assert sort_mode_debug(.mixed) == 'Mixed'
	assert sort_mode_debug(.files_first) == 'FilesFirst'
	wsl := WslPath{ distro: 'Ubuntu'.clone(), path: '/a//b'.clone() }
	wsl_copy := clone_wsl_path(&wsl)
	other := WslPath{ distro: 'Ubuntu'.clone(), path: '/a/b'.clone() }
	assert wsl_path_equal(&wsl, &wsl_copy)
	assert !wsl_path_equal(&wsl, &other)
	assert wsl_path_debug(&wsl_copy, .windows, hooks) == 'WslPath { distro: "Ubuntu", path: "/a//b" }'
}

fn test_final_native_acquisition_release_totals() {
	assert fixture.cumulative_acquired == 26
	assert fixture.cumulative_released == 26
	println('utilpaths native lifetimes: 26 acquisitions, 26 final releases, every ID released exactly once')
}
