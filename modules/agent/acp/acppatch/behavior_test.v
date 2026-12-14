module acppatch

fn must_parse(text string) []PatchFile { return parse_patch(&text) or { panic(err) } }
fn test_sparse_multi_file_hunks_preserve_order_ranges_and_text() {
	text := 'diff --git a//project/one.rs b//project/one.rs\nindex abc..def 100644\n--- a//project/one.rs\n+++ b//project/one.rs\n@@ -100,2 +100,3 @@ function\n context\n-old\n+new\n+added\n@@ -900,1 +901,1 @@\n-before\n+after\ndiff --git /project/two.rs /project/two.rs\n--- /project/two.rs\n+++ /project/two.rs\n@@ -1 +1 @@\n-old\n+new\n'
	files := must_parse(text)
	assert files.len == 2
	assert files[0].old_path or { panic('missing path') } == '/project/one.rs'
	assert files[0].hunks[0].old_start == 100 && files[0].hunks[0].new_count == 3
	assert files[0].hunks[0].old_text == 'context\nold\n' && files[0].hunks[0].new_text == 'context\nnew\nadded\n'
	assert files[0].hunks[1].new_start == 901
	assert files[1].new_path or { panic('missing path') } == '/project/two.rs'
}
fn test_add_delete_and_missing_newline() {
	files := must_parse('diff --git a//new b//new\nnew file mode 100644\n--- /dev/null\n+++ b//new\n@@ -0,0 +1 @@\n+added\n\\ No newline at end of file\ndiff --git a//old b//old\ndeleted file mode 100644\n--- a//old\n+++ /dev/null\n@@ -1 +0,0 @@\n-deleted\n\\ No newline at end of file\n')
	assert files.len == 2 && files[0].old_path == none && files[1].new_path == none
	assert files[0].hunks[0].old_text == '' && files[0].hunks[0].new_text == 'added'
	assert files[1].hunks[0].old_text == 'deleted' && files[1].hunks[0].new_text == ''
}
fn test_git_quoted_spaced_octal_paths_and_header_like_hunk_text() {
	files := must_parse('diff --git "a//project/a\\tfile" "b//project/a\\tfile"\n--- "a//project/a\\tfile"\n+++ "b//project/a\\tfile"\n@@ -1 +1 @@\n-old\n+new\ndiff --git a//project/a file b//project/a file\n--- a//project/a file\n+++ b//project/a file\n@@ -1 +1 @@\n-old\n+new\ndiff --git "/project/\\303\\251t\\303\\251.rs" "/project/\\346\\226\\260.rs"\nsimilarity index 75%\nrename from ignored\nrename to ignored\n--- "/project/\\303\\251t\\303\\251.rs"\n+++ "/project/\\346\\226\\260.rs"\n@@ -1 +1 @@\n-old\n+new\ndiff --git /project/source /project/copy\nsimilarity index 75%\ncopy from /project/source\ncopy to /project/copy\n--- /project/source\n+++ /project/copy\n@@ -1 +1 @@\n--- "this is hunk text, not a filename"\n+new\ndiff --git a/src/file.rs b/src/file.rs\n--- a/src/file.rs\n+++ b/src/file.rs\n@@ -1 +1 @@\n-old\n+new\n')
	assert files.len == 5
	assert files[0].old_path or { panic('path') } == '/project/a\tfile'
	assert files[1].old_path or { panic('path') } == '/project/a file'
	assert files[2].old_path or { panic('path') } == '/project/été.rs'
	assert files[2].new_path or { panic('path') } == '/project/新.rs'
	assert files[3].old_path or { panic('path') } == '/project/source'
	assert files[3].hunks[0].old_text == '-- "this is hunk text, not a filename"\n'
	assert files[4].old_path or { panic('path') } == 'src/file.rs'
	assert files[4].new_path or { panic('path') } == 'src/file.rs'
}
fn test_all_git_filename_escapes_match_octal_byte_equivalents() {
	text := 'diff --git ignored ignored\n--- "/project/\\a\\b\\f\\n\\r\\t\\v\\\\\\"\\303\\251"\n+++ "/project/\\007\\010\\014\\012\\015\\011\\013\\134\\042\\303\\251"\n@@ -1 +1 @@\n-old\n+new\n'
	files := must_parse(text)
	expected := '/project/\x07\x08\x0c\n\r\t\x0b\\"é'
	assert files[0].old_path or { panic('path') } == expected
	assert files[0].new_path == files[0].old_path
}
fn test_nontext_operations_remain_structured_changes() {
	files := must_parse('diff --git /old /new\nsimilarity index 100%\nrename from /old\nrename to /new\ndiff --git /source /copy\nsimilarity index 100%\ncopy from /source\ncopy to /copy\ndiff --git a//image b//image\nBinary files a//image and b//image differ\n')
	assert files.len == 0
	assert must_parse('diff --git /one /one\nunrecognized preamble\n').len == 0
}
fn test_unified_and_bare_hunks_and_normalization_borrowed_case() {
	files := must_parse('--- /file\n+++ /file\n@@ -10 +10 @@\n-before\n+after\n')
	assert files[0].old_path or { panic('path') } == '/file'
	assert files[0].hunks[0].new_text == 'after\n'
	bare := '@@ -10 +10 @@\n-before\n+after\n'.to_owned()
	bare_files := parse_patch(&bare) or { panic(err) }
	assert bare_files[0].old_path == none && bare_files[0].new_path == none
	assert bare_files[0].hunks[0].old_start == 10
	normalized := normalize_quoted_paths(&bare) or { panic(err) }
	assert normalized.owned.len == 0 && *normalized.source == bare
	assert must_parse('@@ -1 +1 @@\n--- "not a header"\n+after\n')[0].hunks[0].old_text == '-- "not a header"\n'
}
fn test_unicode_input_and_diffy_section_boundaries() {
	text := '--- /été.rs\n+++ /été.rs\n@@ -1 +1 @@\n-été 🦀\n+新しい 🦀\n'.to_owned()
	files := parse_patch(&text) or { panic(err) }
	assert files[0].old_path or { panic('path') } == '/été.rs'
	assert files[0].hunks[0].old_text == 'été 🦀\n' && files[0].hunks[0].new_text == '新しい 🦀\n'
	repeated := text.repeat(2)
	if _ := parse_patch(&repeated) { assert false } else { assert err.msg() == 'invalid Git patch' }
	partial := '--- /one\n@@ -1 +1 @@\n-old\n+new\n'
	if _ := parse_patch(&partial) { assert false } else { assert err.msg() == 'missing patch filename' }
}
fn test_source_malformed_or_unsupported_text_patches_are_rejected() {
	for text in [
		'commit abc\ndiff --git /old /new\n',
		'diff --git /old /new\n--- /old\n+++ /new\n@@ -1,2 +1 @@\n-old\n+new\n',
		'diff --git /old /new\n--- /old\n+++ /new\n@@ -2 +2 @@\n-a\n+b\n@@ -1 +1 @@\n-c\n+d\n',
		'diff --git a/../relative b/../relative\n--- a/../relative\n+++ b/../relative\n@@ -1 +1 @@\n-a\n+b\n',
		'diff --git /old /new\n--- /old\n+++ /new\n@@ -1 +1 @@\n-a\n+b\ntrailing garbage\n',
		'diff --git /old /new\n--- /old\n+++ /new\n@@ -18446744073709551615 +1 @@\n-a\n+b\n@@ -2 +2 @@\n-c\n+d\n',
		'diff --git /old /new\n--- /old\n+++ /new\n@@ -0 +0 @@\n-a\n+b\n',
		'diff --git /old /new\n--- "a//\\377"\n+++ /new\n@@ -1 +1 @@\n-a\n+b\n',
		'diff --git /old /new\n--- "a//\\777"\n+++ /new\n@@ -1 +1 @@\n-a\n+b\n',
		'diff --git /old /new\n--- "a//\\30"\n+++ /new\n@@ -1 +1 @@\n-a\n+b\n',
		'diff --git /old /new\n--- "a//\\000"\n+++ /new\n@@ -1 +1 @@\n-a\n+b\n'
	] { if _ := parse_patch(&text) { assert false, text } }
}
struct FailureCase { text string; expected string }
fn test_filename_normalization_errors_and_path_validation_are_exact() {
	for failure in [
		FailureCase{text:'--- "a/open\n+++ b/ok\n@@ -0,0 +0,0 @@\n',expected:'unterminated quoted patch filename'},
		FailureCase{text:'--- "a/\\"\n+++ b/ok\n@@ -0,0 +0,0 @@\n',expected:'unterminated patch filename escape'},
		FailureCase{text:'--- "a/\\38x"\n+++ b/ok\n@@ -0,0 +0,0 @@\n',expected:'invalid octal patch filename escape'},
		FailureCase{text:'--- "a/\\400"\n+++ b/ok\n@@ -0,0 +0,0 @@\n',expected:'octal patch filename escape exceeds one byte'},
		FailureCase{text:'--- "a/\\q"\n+++ b/ok\n@@ -0,0 +0,0 @@\n',expected:'invalid patch filename escape'},
		FailureCase{text:'--- /dev/null\n+++ /dev/null\n@@ -0,0 +0,0 @@\n',expected:'both patch paths are /dev/null'},
		FailureCase{text:'--- a/\n+++ b/ok\n@@ -0,0 +0,0 @@\n',expected:'empty patch path or parent traversal'},
		FailureCase{text:'--- "a/..\\\\parent"\n+++ b/ok\n@@ -0,0 +0,0 @@\n',expected:'empty patch path or parent traversal'}
	] {
		if _ := parse_patch(&failure.text) { assert false } else { assert err.msg() == failure.expected }
	}
	valid := must_parse('--- a/a/file\n+++ b/b/file\n@@ -0,0 +0,0 @@\n')
	assert valid[0].old_path or { panic('path') } == 'a/file'
	assert valid[0].new_path or { panic('path') } == 'b/file'
}
fn test_u32_bounds_checked_before_parser_arithmetic() {
	assert must_parse('@@ -4294967295,0 +4294967295,0 @@\n')[0].hunks[0].old_start == u32(4294967295)
	for failure in [
		FailureCase{text:'@@ -4294967295,1 +1 @@\n',expected:'hunk coordinate overflow'},
		FailureCase{text:'@@ -4294967296,0 +1 @@\n',expected:'invalid hunk start'},
		FailureCase{text:'@@ -1,4294967296 +1 @@\n',expected:'invalid hunk length'},
		FailureCase{text:'@@ -0,1 +0,1 @@\n',expected:'nonempty hunk starts at line zero'}
	] { if _ := parse_patch(&failure.text) { assert false } else { assert err.msg() == failure.expected } }
	unicode_space := '@@ -4294967295,1\u2003+1 @@\n'
	if _ := check_coordinate_bounds(&unicode_space) { assert false } else { assert err.msg() == 'hunk coordinate overflow' }
}
fn test_diffy_marker_order_and_empty_context_rules() {
	files := must_parse('@@ -1,2 +1,2 @@\n\n-old\n+new\n')
	assert files[0].hunks[0].old_text == '\nold\n' && files[0].hunks[0].new_text == '\nnew\n'
	context := must_parse('@@ -1 +1 @@\n same\n\\ No newline at end of file\n')
	assert context[0].hunks[0].old_text == 'same' && context[0].hunks[0].new_text == 'same'
	for text in [
		'@@ -1 +1 @@\n\\ No newline at end of file\n',
		'@@ -1 +1 @@\n same\n\\ No newline at end of file\n+extra\n',
		'@@ -2,2 +2,0 @@\n-a\n\\ No newline at end of file\n-b\n',
		'@@ -2,0 +2,2 @@\n+a\n\\ No newline at end of file\n+b\n',
		'@@ -1 +1 @@\n-a\n+b\n@bad header\n',
		'--- /file\n--- /other\n+++ /file\n@@ -1 +1 @@\n-a\n+b\n'
	] { if _ := parse_patch(&text) { assert false } else {
		assert err.msg() == 'invalid Git patch'
		if err is PatchError { assert err.reason.starts_with('error parsing patch: ') } else { assert false }
	} }
}
fn owned_output_scope() []PatchFile {
	input := '--- "a/owned\\tpath"\n+++ "b/owned\\tpath"\n@@ -1 +1 @@\n-before owned\n+after owned\n'.to_owned()
	return parse_patch(&input) or { panic(err) }
}
fn test_output_paths_and_hunk_text_outlive_owned_input() {
	files := owned_output_scope()
	assert files[0].old_path or { panic('path') } == 'owned\tpath'
	assert files[0].new_path or { panic('path') } == 'owned\tpath'
	assert files[0].hunks[0].old_text == 'before owned\n'
	assert files[0].hunks[0].new_text == 'after owned\n'
}
