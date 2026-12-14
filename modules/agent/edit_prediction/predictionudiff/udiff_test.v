module predictionudiff

import sync.arc
import modules.agent.edit_prediction.unifieddiff

// Test adapter for a single contiguous sub-line change. The production code
// accepts arbitrary language::text_diff outputs, including multiple edits.
fn precise_change(old &string, new &string) []TextEdit {
	mut start := 0
	for start < old.len && start < new.len && (*old)[start] == (*new)[start] { start++ }
	mut end_old := old.len
	mut end_new := new.len
	for end_old > start && end_new > start && (*old)[end_old - 1] == (*new)[end_new - 1] { end_old--; end_new-- }
	if start == old.len && start == new.len { return []TextEdit{} }
	return [TextEdit{ByteRange{start, end_old}, arc.new(new[start..end_new])}]
}
fn multiple_changes(old &string, new &string) []TextEdit {
	return [TextEdit{ByteRange{0, 1}, arc.new('A')}, TextEdit{ByteRange{2, 3}, arc.new('C')}]
}

struct TestProject {
mut:
	paths map[string]int
	contents map[int]string
	next_id int = 10
	worktree bool = true
	refreshed []string
	deleted []string
	renamed []string
	opened int
	applied int
}
fn (mut project TestProject) visible_worktree() ?int { if project.worktree { return 1 }; return none }
fn (mut project TestProject) relative_path(path &string) ?string {
	if path.starts_with('/') || '..' in path.split('/') { return none }
	return path.clone()
}
fn (mut project TestProject) refresh_entries(worktree int, paths []string) { project.refreshed = paths }
fn (mut project TestProject) find_project_path(path &string) ?ProjectPath {
	if *path in project.paths || *path == 'renamed' { return ProjectPath{path.clone()} }
	return none
}
fn (mut project TestProject) open_buffer(path ProjectPath) !arc.Arc[BufferHandle] {
	project.opened++
	id := project.paths[path.path] or { return error('missing file') }
	return arc.new(BufferHandle{id})
}
fn (mut project TestProject) create_buffer() !arc.Arc[BufferHandle] {
	id := project.next_id
	project.next_id++
	project.contents[id] = ''
	return arc.new(BufferHandle{id})
}
fn (mut project TestProject) snapshot(buffer &arc.Arc[BufferHandle]) BufferSnapshot {
	return BufferSnapshot{buffer.get().id, project.contents[buffer.get().id].clone()}
}
fn (mut project TestProject) delete_file(path ProjectPath) ! { project.deleted << path.path }
fn (mut project TestProject) buffer_file(buffer &arc.Arc[BufferHandle]) ProjectFile { return ProjectFile{true, buffer.get().id} }
fn (mut project TestProject) rename_entry(entry_id int, path ProjectPath) ! { project.renamed << '${entry_id}:${path.path}' }
fn (mut project TestProject) edit_buffer(buffer &arc.Arc[BufferHandle], edits []AnchorEdit) {
	mut text := project.contents[buffer.get().id].clone()
	for i := edits.len - 1; i >= 0; i-- {
		edit := &edits[i]
		text = text[..edit.range.start.offset] + *edit.text.get() + text[edit.range.end.offset..]
	}
	project.contents[buffer.get().id] = text
	project.applied++
}

fn test_subline_mapping_ambiguity_missing_context_and_multiple_inner_edits() {
	differ := Differ{callback: precise_change}
	content := 'repeat\nfirst\nrepeat\nsecond\n'
	diff := '--- a/file\n+++ b/file\n@@ -3,2 +3,2 @@\n repeat\n-second\n+SECOND\n'
	edits := edits_for_diff(&content, &diff, &differ)!
	assert edits.len == 1
	assert edits[0].range == ByteRange{20, 26}
	assert edits[0].text == 'SECOND'
	ambiguous := '--- a/file\n+++ b/file\n@@ ... @@\n-repeat\n+other\n'
	assert edits_for_diff(&content, &ambiguous, &differ)!.len == 0
	missing := '--- a/file\n+++ b/file\n@@ ... @@\n-missing\n+other\n'
	assert edits_for_diff(&content, &missing, &differ)!.len == 0
	empty_context := '--- /dev/null\n+++ b/new\n@@ -0,0 +1 @@\n+new\n'
	assert edits_for_diff(&content, &empty_context, &differ)!.len == 0
	multiple := Differ{callback: multiple_changes}
	small := 'abc\n'
	patch := '--- a/file\n+++ b/file\n@@ -1 +1 @@\n-abc\n+AbC\n'
	inner := edits_for_diff(&small, &patch, &multiple)!
	assert inner.len == 2
	assert inner[0].range == ByteRange{0, 1}
	assert inner[1].range == ByteRange{2, 3}
}

fn test_prediction_inline_cursor_and_cursor_only_change() {
	differ := Differ{callback: precise_change}
	mut project := TestProject{paths: {'file': 1}, contents: {1: 'hello world\n'}}
	diff := '--- a/file\n+++ b/file\n@@ -1 +1 @@\n-hello world\n+hello <|user_cursor|>zed\n'
	mut result := prediction_edits_for_single_file_diff(&diff, mut project, &differ)!
	prediction := result.take()?
	assert prediction.edits.len == 1
	assert *prediction.edits[0].text.get() == 'ze'
	assert prediction.edits[0].range.end.offset == 10
	assert prediction.edits[0].range.start.offset == 6
	assert prediction.edits[0].range.start.bias == .after
	cursor := prediction.cursor_position?
	assert cursor.anchor.offset == 6 && cursor.anchor.bias == .before && cursor.offset == 0
	only := '--- a/file\n+++ b/file\n@@ -1 +1 @@\n-hello world\n+hello <|user_cursor|>world\n'
	mut only_result := prediction_edits_for_single_file_diff(&only, mut project, &differ)!
	only_prediction := only_result.take()?
	assert only_prediction.edits.len == 0
	assert only_prediction.cursor_position?.anchor.offset == 6
	assert project.contents[1] == 'hello world\n'
}

fn test_prediction_restrictions_and_empty_input() {
	differ := Differ{callback: precise_change}
	mut project := TestProject{paths: {'a': 1, 'b': 2}, contents: {1: 'x\n', 2: 'x\n'}}
	empty := ''
	empty_result := prediction_edits_for_single_file_diff(&empty, mut project, &differ)!
	assert empty_result.is_none()
	create := '--- /dev/null\n+++ b/new\n@@ -0,0 +1 @@\n+x\n'
	if _ := prediction_edits_for_single_file_diff(&create, mut project, &differ) { assert false }
	two := '--- a/a\n+++ b/a\n@@ -1 +1 @@\n-x\n+y\n--- a/b\n+++ b/b\n@@ -1 +1 @@\n-x\n+y\n'
	if _ := prediction_edits_for_single_file_diff(&two, mut project, &differ) { assert false }
	rename := '--- a/a\n+++ b/renamed\n@@ -1 +1 @@\n-x\n+y\n'
	if _ := prediction_edits_for_single_file_diff(&rename, mut project, &differ) { assert false }
}

fn test_apply_refresh_reuse_rename_and_borrowed_opened_buffers() {
	differ := Differ{callback: precise_change}
	mut project := TestProject{paths: {'file': 1}, contents: {1: 'abc\n'}}
	diff := '--- a/file\n+++ b/file\n@@ -1 +1 @@\n-abc\n+ABC\n--- a/file\n+++ b/renamed\n@@ -1 +1 @@\n-ABC\n+xyz\n'
	opened := apply_diff(&diff, mut project, &differ)!
	assert project.contents[1] == 'xyz\n'
	assert project.opened == 1
	assert project.applied == 2
	assert project.renamed == ['1:renamed']
	path := 'file'
	buffer := opened.get(&path)?
	assert buffer.get().id == 1
	mut iterator := opened.buffers()
	assert iterator.next()?.get().id == 1
	assert iterator.next() == none
	copy := opened.clone()
	other := copy.get(&path)?
	assert arc.ptr_eq(buffer, other)
	assert buffer.strong_count() == 2
	paths := ['src/a', '/root/a', '../bad']
	refresh_worktree_entries(1, &paths, mut project)!
	assert project.refreshed == ['src/a', 'a', 'root/a', 'bad']
}

fn test_resolution_errors_deleted_file_and_created_file() {
	differ := Differ{callback: precise_change}
	buffer := BufferSnapshot{1, 'x\n'}
	ranges := [buffer.full_range()]
	bad := Hunk{context: 'none', edits: []unifieddiff.Edit{}}
	if _ := resolve_hunk_edits_in_buffer(bad, &buffer, &ranges, .modified, &differ) { assert false }
	too_large := Hunk{edits: [unifieddiff.Edit{range: ByteRange{0, 100}, text: 'x'}]}
	if _ := resolve_hunk_edits_in_buffer(too_large, &buffer, &ranges, .created, &differ) { assert false }
	mut project := TestProject{paths: {'file': 1}, contents: {1: 'x\n'}}
	create := '--- /dev/null\n+++ b/new\n@@ -0,0 +1 @@\n+new\n'
	_ := apply_diff(&create, mut project, &differ)!
	assert project.contents[10] == 'new\n'
	deleted := '--- a/file\n+++ /dev/null\n@@ -1 +0,0 @@\n-x\n'
	// The source reports FileEnd without an active buffer after deletion.
	if _ := apply_diff(&deleted, mut project, &differ) { assert false }
	assert project.deleted == ['file']
	project.worktree = false
	if _ := apply_diff(&create, mut project, &differ) { assert false }
}
