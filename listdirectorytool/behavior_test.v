// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module listdirectorytool

import sync.arc

struct FixtureInput {
	path string
}

fn (mut source FixtureInput) recv() !Input {
	return Input{ path: source.path.clone() }
}

struct FailedInput {}

fn (mut source FailedInput) recv() !Input {
	return error('input stream failed')
}

fn roots_fixture() ![]RootEntry {
	return [
		RootEntry{ display: 'z'.to_owned(), is_dir: true },
		RootEntry{ display: 'file'.to_owned() },
		RootEntry{ display: 'missing'.to_owned(), is_dir: true, present: false },
		RootEntry{ display: 'a'.to_owned(), is_dir: true },
	]
}

fn skill_fixture(path &string) ?string {
	if path.starts_with('~/.agents/skills') {
		return '/canonical/skills'.to_owned()
	}
	return none
}

fn skill_entries_fixture(_ &string) ![]SkillEntry {
	return [
		SkillEntry{ display: 'z.txt'.to_owned() },
		SkillEntry{ display: 'z'.to_owned(), is_dir: true },
		SkillEntry{ display: 'a.txt'.to_owned() },
		SkillEntry{ display: 'a'.to_owned(), is_dir: true },
	]
}

fn canonical_fixture() ![]string {
	return ['/repo'.to_owned()]
}

fn path_fixture(path &string, roots &[]string) !ProjectPath {
	assert *roots == ['/repo']
	return ProjectPath{
		worktree_id:      1
		path:             'src'.to_owned()
		canonical_target: if path.contains('link') { ?string('/outside'.to_owned()) } else { none }
	}
}

fn snapshot_fixture(id u64) !Snapshot {
	assert id == 1
	return Snapshot{
		entries: [
			Entry{ path: 'src'.to_owned(), parent: ''.to_owned(), display: 'repo/src'.to_owned(), is_dir: true },
			Entry{ path: 'src/z'.to_owned(), parent: 'src'.to_owned(), display: 'repo/src/z'.to_owned(), is_dir: true },
			Entry{ path: 'src/a'.to_owned(), parent: 'src'.to_owned(), display: 'repo/src/a'.to_owned(), is_dir: true },
			Entry{ path: 'src/private'.to_owned(), parent: 'src'.to_owned(), display: 'secret'.to_owned() },
			Entry{ path: 'src/excluded'.to_owned(), parent: 'src'.to_owned(), display: 'excluded'.to_owned() },
			Entry{ path: 'src/f'.to_owned(), parent: 'src'.to_owned(), display: 'repo/src/f'.to_owned() },
			Entry{ path: 'other/f'.to_owned(), parent: 'other'.to_owned(), display: 'other/f'.to_owned() },
		]
	}
}

fn global_fixture(path &string) !SettingsFlags {
	return SettingsFlags{ private_path: path.ends_with('private') }
}

fn local_fixture(_ u64, path &string) !SettingsFlags {
	return SettingsFlags{ excluded: path.ends_with('excluded') }
}

fn deny_symlink(_ &string, _ &string, _ &string, _ &EventStream) ! {
	return error('symlink access denied')
}

fn project_fixture() ProjectServices {
	return ProjectServices{
		root_entries:         roots_fixture
		resolve_global_skill: skill_fixture
		list_global_skill:    skill_entries_fixture
		canonical_roots:      canonical_fixture
		resolve_project_path: path_fixture
		snapshot:             snapshot_fixture
		global_settings:      global_fixture
		worktree_settings:    local_fixture
		authorize_symlink:    deny_symlink
	}
}

fn test_root_shortcuts_preserve_order_and_filter_missing_or_file_roots() {
	for path in ['.', '', './', '*'] {
		tool := arc.new(new(arc.new(project_fixture())))
		result := run(tool, FixtureInput{ path: path.clone() }, EventStream{}) or { panic(err) }
		assert result == 'z\na'
	}
}

fn test_global_skill_fast_path_sorts_folders_and_files() {
	tool := arc.new(new(arc.new(project_fixture())))
	result := run(tool, FixtureInput{ path: '~/.agents/skills/demo'.to_owned() }, EventStream{}) or { panic(err) }
	assert result == '# Folders:\na\nz\n\n# Files:\na.txt\nz.txt\n'
}

fn test_project_filters_each_child_and_retains_snapshot_order() {
	tool := arc.new(new(arc.new(project_fixture())))
	result := run(tool, FixtureInput{ path: 'repo/src'.to_owned() }, EventStream{}) or { panic(err) }
	assert result == '# Folders:\nrepo/src/z\nrepo/src/a\n\n# Files:\nrepo/src/f\n'
}

fn test_symlink_authorization_and_input_failures_propagate() {
	tool := arc.new(new(arc.new(project_fixture())))
	if _ := run(tool, FixtureInput{ path: 'repo/link'.to_owned() }, EventStream{}) {
		assert false
	} else {
		assert err.msg() == 'symlink access denied'
	}
	other := arc.new(new(arc.new(project_fixture())))
	if _ := run(other, FailedInput{}, EventStream{}) {
		assert false
	} else {
		assert err.msg() == 'input stream failed'
	}
}

fn test_empty_output_title_escaping_and_missing_adapters() {
	path := 'repo/empty'.to_owned()
	folders := []string{}
	files := []string{}
	assert format_directory_output(&folders, &files, &path) == 'repo/empty is empty.\n'
	tool := new(arc.new(ProjectServices{}))
	assert tool.initial_title(none) == 'List directory'
	assert tool.initial_title(Input{ path: '`x`'.to_owned() }) == "List the `` `x` `` directory's contents"
	if _ := tool.build_directory_output(&ProjectPath{ worktree_id: 2, path: 'x'.to_owned() }, &path) {
		assert false
	} else {
		assert err.msg() == 'repo/empty is not in a known worktree'
	}
}
