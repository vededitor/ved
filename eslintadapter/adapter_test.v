// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module eslintadapter

import json2
import sync.arc

enum Failure { none download read_dir entry rename install compile binary copy version }

struct TestState {
	files []string
	versions map[string]Version
	fallback ?Version
	failure Failure
	entries []DirectoryEntry
	options json2.Any = json2.Any(json2.Null{})
	has_options bool
	settings_path string
	glob_matches map[string][]string
	cleanups arc.Atomic[int] = arc.new_atomic(0)
	downloads arc.Atomic[int] = arc.new_atomic(0)
	renames arc.Atomic[int] = arc.new_atomic(0)
	npm_steps arc.Atomic[int] = arc.new_atomic(0)
	binary_calls arc.Atomic[int] = arc.new_atomic(0)
	stream_drops arc.Atomic[int] = arc.new_atomic(0)
	copies arc.Atomic[int] = arc.new_atomic(0)
	removes arc.Atomic[int] = arc.new_atomic(0)
	mkdirs arc.Atomic[int] = arc.new_atomic(0)
	version_reads arc.Atomic[int] = arc.new_atomic(0)
	fallback_reads arc.Atomic[int] = arc.new_atomic(0)
	settings_reads arc.Atomic[int] = arc.new_atomic(0)
	glob_compiles arc.Atomic[int] = arc.new_atomic(0)
	glob_drops arc.Atomic[int] = arc.new_atomic(0)
}

struct TestHost implements Drop {
mut:
	state arc.Arc[TestState]
}

fn (host &TestHost) is_file(path &string) bool {
	return *path in host.state.get().files
}

fn (host &TestHost) metadata(path &string) ! {
	if !host.is_file(path) { return error('missing metadata') }
}

fn (host &TestHost) build_asset_url(repository &string, tag &string, kind AssetKind) !string {
	assert *repository == 'microsoft/vscode-eslint'
	assert *tag == 'release/3.0.24'
	assert kind == github_asset_kind()
	return 'https://fixture.invalid/release'.to_owned()
}

fn (host &TestHost) remove_matching(directory &string) {
	assert directory.len > 0
	host.state.get().cleanups.add(1)
}

fn copy_entries(entries &[]DirectoryEntry) []DirectoryEntry {
	mut result := []DirectoryEntry{}
	for entry in entries {
		result << DirectoryEntry{ path: entry.path.clone(), name: entry.name.clone() }
	}
	return result
}

fn (host &TestHost) read_dir(path &string) !DirectoryStream {
	assert path.len > 0
	if host.state.get().failure == .read_dir { return error('read directory failed') }
	return DirectoryStream(TestStream{
		state: host.state.clone()
		entries: copy_entries(&host.state.get().entries)
	})
}

struct TestStream implements Drop {
mut:
	state arc.Arc[TestState]
	entries []DirectoryEntry
	index int
}

fn (mut stream TestStream) next() !DirectoryNext {
	if stream.state.get().failure == .entry { return error('entry failed') }
	if stream.index >= stream.entries.len { return DirectoryNext{} }
	entry := stream.entries[stream.index]
	stream.index++
	return DirectoryNext{ entry: DirectoryEntry{ path: entry.path.clone(), name: entry.name.clone() } }
}

@[markused]
fn (mut stream TestStream) drop() {
	stream.state.get().stream_drops.add(1)
	stream.state.drop()
	drop_owned(stream.entries)
}

fn (host &TestHost) rename(source &string, destination &string) ! {
	assert source.len > 0 && destination.ends_with('vscode-eslint')
	host.state.get().renames.add(1)
	if host.state.get().failure == .rename { return error('rename failed') }
}

fn (host &TestHost) remove_file(path &string) ! {
	assert path.len > 0
	host.state.get().removes.add(1)
}

fn (host &TestHost) create_dir_all(path &string) ! {
	assert path.len > 0
	host.state.get().mkdirs.add(1)
}

fn (host &TestHost) copy(source &string, destination &string) ! {
	assert source.len > 0 && destination.len > 0
	host.state.get().copies.add(1)
	if host.state.get().failure == .copy { return error('copy failed') }
}

fn (host &TestHost) binary_path() !string {
	host.state.get().binary_calls.add(1)
	if host.state.get().failure == .binary { return error('node unavailable') }
	return '/runtime/node'.to_owned()
}

fn (host &TestHost) run_npm_subcommand(directory &string, command &string, arguments &[]string) ! {
	assert directory.ends_with('vscode-eslint')
	if *command == 'install' {
		assert arguments.len == 0
		host.state.get().npm_steps.store(host.state.get().npm_steps.load() * 10 + 1)
		if host.state.get().failure == .install { return error('install failed') }
	} else {
		assert *command == 'run-script' && *arguments == ['compile']
		host.state.get().npm_steps.store(host.state.get().npm_steps.load() * 10 + 2)
		if host.state.get().failure == .compile { return error('compile failed') }
	}
}

fn (host &TestHost) worktree_root_path() string { return '/project'.to_owned() }
fn (host &TestHost) worktree_root_uri() string { return 'file:///project'.to_owned() }
fn (host &TestHost) worktree_id() u64 { return 17 }

fn (host &TestHost) read_package_installed_version(directory &string, package &string) !VersionLookup {
	assert *package == 'eslint'
	host.state.get().version_reads.add(1)
	if host.state.get().failure == .version { return error('invalid package') }
	if version := host.state.get().versions[*directory] { return VersionLookup{ value: version } }
	return VersionLookup{}
}

fn (host &TestHost) npm_package_installed_version(package &string) !InstalledVersionLookup {
	assert *package == 'eslint'
	host.state.get().fallback_reads.add(1)
	if version := host.state.get().fallback {
		return InstalledVersionLookup{ value: InstalledVersion{ path: '/global/eslint'.to_owned(), version: version } }
	}
	return InstalledVersionLookup{}
}

fn (host &TestHost) download_server_binary(url &string, destination &string, kind AssetKind) ! {
	assert url.len > 0 && destination.ends_with('vscode-eslint-3.0.24')
	assert kind == github_asset_kind()
	host.state.get().downloads.add(1)
	if host.state.get().failure == .download { return error('download failed') }
}

struct TestMatcher implements Drop {
mut:
	state arc.Arc[TestState]
	matches []string
}

fn (matcher &TestMatcher) is_match(path &string) bool { return *path in matcher.matches }

fn (host &TestHost) compile_glob_literal_separator(pattern &string) !GlobMatcher {
	host.state.get().glob_compiles.add(1)
	if *pattern == '[' { return error('invalid glob') }
	matches := host.state.get().glob_matches[*pattern] or { []string{} }
	return GlobMatcher(TestMatcher{ state: host.state.clone(), matches: matches.clone() })
}

fn (host &TestHost) language_server_settings_for(location &SettingsLocation, server &string) ?json2.Any {
	assert location.worktree_id == 17 && location.path == host.state.get().settings_path
	assert *server == 'eslint'
	host.state.get().settings_reads.add(1)
	if host.state.get().has_options { return clone_json(&host.state.get().options) }
	return none
}

fn (host &TestHost) merge_json_value_into(source &json2.Any, mut destination json2.Any) {
	merge_fixture_json(source, mut destination)
}

fn merge_fixture_json(source &json2.Any, mut destination json2.Any) {
	if source is map[string]json2.Any {
		if mut destination is map[string]json2.Any {
			for key, value in source {
				if existing := destination[key] {
					mut merged := clone_json(&existing)
					merge_fixture_json(&value, mut merged)
					destination[key.clone()] = merged
				} else { destination[key.clone()] = clone_json(&value) }
			}
			return
		}
	}
	destination = clone_json(source)
}

fn make_adapter(state &arc.Arc[TestState]) EsLintLspAdapter {
	return new(
		NodeRuntime{
			backend: arc.new[NodeHost](TestHost{ state: state.clone() })
			install: arc.new[InstallHost](TestHost{ state: state.clone() })
		},
		arc.new[FileSystem](TestHost{ state: state.clone() }),
	)
}

fn make_delegate(state &arc.Arc[TestState]) arc.Arc[LspDelegate] {
	return arc.new[LspDelegate](TestHost{ state: state.clone() })
}

fn fixture_version() GitHubLspBinaryVersion {
	return GitHubLspBinaryVersion{ name: '3.0.24'.to_owned(), url: 'https://fixture.invalid'.to_owned() }
}

fn test_windows_rooted_working_directories_and_patterns_keep_workspace_prefix() {
	state := arc.new(TestState{
		glob_matches: {
			r'C:\packages\*\': [r'C:\packages\ui\']
		}
	})
	host := LspDelegate(TestHost{ state: state.clone() })
	root := r'C:\repo'
	directory := chosen_directory(determine_working_directory_for(
		Uri{ scheme: 'file', file_path: r'C:\packages\a.ts' },
		[WorkingDirectory(r'\packages'.to_owned())], root.clone(), &host, .windows))
	assert directory.directory == r'C:\packages\' && directory.not_cwd == ?bool(false)
	pattern := chosen_directory(determine_working_directory_for(
		Uri{ scheme: 'file', file_path: r'C:\packages\ui\src\a.ts' },
		[WorkingDirectory(PatternItem{ pattern: r'\packages\*'.to_owned(), not_cwd: true })],
		root.clone(), &host, .windows))
	assert pattern.directory == r'C:\packages\ui\' && pattern.not_cwd == ?bool(true)
	assert state.get().glob_compiles.load() == 1 && state.get().glob_drops.load() == 1
	unc := chosen_directory(determine_working_directory_for(
		Uri{ scheme: 'file', file_path: r'\\server\share\packages\a.ts' },
		[WorkingDirectory(r'\packages'.to_owned())], r'\\server\share\repo'.to_owned(), &host, .windows))
	assert unc.directory == r'\\server\share\packages\'
	root_only := r'\packages'
	assert !path_is_absolute_for(&root_only, .windows)
	assert path_is_absolute_for(&root, .windows)
}

fn test_windows_drive_prefix_case_and_normal_components_follow_rust_paths() {
	root := r'C:\repo'
	file := r'c:\repo\pkg\a.ts'
	assert path_starts_with_for(&file, &root, .windows)
	assert ancestor_directories_for(&root, file.clone(), .windows) == [r'c:\repo\pkg', r'c:\repo']
	case_distinct := r'C:\Repo'
	assert !path_starts_with_for(&file, &case_distinct, .windows)
	bare_drive := r'C:'
	assert path_starts_with_for(&file, &bare_drive, .windows)
	other_drive := r'D:\repo'
	assert !path_starts_with_for(&file, &other_drive, .windows)
	state := arc.new(TestState{})
	host := LspDelegate(TestHost{ state: state.clone() })
	chosen := chosen_directory(determine_working_directory_for(
		Uri{ scheme: 'file', file_path: file.clone() },
		[WorkingDirectory(r'C:\repo\pkg'.to_owned())], root.clone(), &host, .windows))
	assert chosen.directory == r'C:\repo\pkg\'
	verbatim := r'\\?\c:\repo\a.ts'
	verbatim_root := r'\\?\C:\repo'
	assert path_starts_with_for(&verbatim, &verbatim_root, .windows)
	assert !path_starts_with_for(&verbatim, &root, .windows)
}

fn test_path_components_keep_root_parent_and_verbatim_boundaries() {
	verbatim_drive := r'\\?\C:'.to_owned()
	verbatim_unc := r'\\?\UNC\server\share'.to_owned()
	verbatim_unc_root := r'\\?\UNC\server\share\'.to_owned()
	empty_component := ''.to_owned()
	assert path_is_absolute_for(&verbatim_drive, .windows)
	assert lexical_path(&verbatim_drive, .windows).parts.len == 1
	assert lexical_path(&verbatim_unc, .windows).parts.len == 1
	assert lexical_path(&verbatim_unc_root, .windows).parts.len == 2
	assert path_starts_with_for(&verbatim_unc_root, &verbatim_unc, .windows)
	assert !path_starts_with_for(&verbatim_unc, &verbatim_unc_root, .windows)
	assert path_join_for(&verbatim_drive, &empty_component, .windows) == r'\\?\C:\'
	verbatim_empty_share := r'\\?\UNC\server\'.to_owned()
	assert lexical_path(&verbatim_empty_share, .windows).parts.len == 2
	verbatim_unc_slash := r'\\?\UNC/server\share'.to_owned()
	assert path_starts_with_for(&verbatim_unc_slash, &verbatim_unc, .windows)
	drive_dot := r'C:.\file.ts'.to_owned()
	drive_plain := r'C:file.ts'.to_owned()
	assert path_starts_with_for(&drive_dot, &drive_plain, .windows)
	assert parent_path_for(&drive_dot, .windows) or { panic('missing drive-relative parent') } == r'C:.'
	unc_root := r'\\server\share'
	assert parent_path_for(&unc_root, .windows) == none
	drive_root := r'C:\'
	assert parent_path_for(&drive_root, .windows) == none
	root := '/repo'
	text := '/repo/./package/a.ts'
	assert ancestor_directories_for(&root, text.clone(), .unix) == ['/repo/./package', '/repo']
	child := '../other'
	assert path_join_for(&root, &child, .unix) == '/repo/../other'
	bare_drive := r'C:'
	name := 'relative'
	assert path_join_for(&bare_drive, &name, .windows) == r'C:relative'
	base := r'C:\repo'
	unc_child := r'\\server\share\file'
	assert path_join_for(&base, &unc_child, .windows) == unc_child
	verbatim := r'\\?\c:\root\one'
	parent_child := r'..\two'
	assert path_join_for(&verbatim, &parent_child, .windows) == r'\\?\c:\root\two'
	with_current := r'\\?\C:\root\.\a'
	without_current := r'\\?\C:\root\a'
	assert !path_starts_with_for(&with_current, &without_current, .windows)
}

fn json_field(value &json2.Any, key string) json2.Any {
	if value is map[string]json2.Any {
		child := value[key] or { panic('missing field ' + key) }
		return clone_json(&child)
	}
	panic('expected object')
}

fn parse_json(text string) json2.Any {
	return json2.decode[json2.Any](text) or { panic(err) }
}

fn test_config_version_gates_and_overrides() {
	assert flat_config_file_names(none).len == 0
	assert flat_config_file_names(Version{ major: 8, minor: 20 }).len == 0
	assert flat_config_file_names(Version{ major: 8, minor: 21 }) == ['eslint.config.js']
	assert flat_config_file_names(Version{ major: 8, minor: 57 }).len == 3
	assert flat_config_file_names(Version{ major: 9 }).len == 3
	assert flat_config_file_names(Version{ major: 10 }).len == 6
	for minor in [u64(21), 56] {
		actual := eslint_settings_overrides_for(Version{ major: 8, minor: minor }, .flat)
		assert actual.experimental_use_flat_config == ?bool(true) && actual.use_flat_config == none
	}
	for version in [Version{ major: 8, minor: 20 }, Version{ major: 8, minor: 57 }, Version{ major: 9 }, Version{ major: 10 }] {
		assert eslint_settings_overrides_for(version, .flat) == EslintSettingsOverrides{}
	}
	assert eslint_settings_overrides_for(Version{ major: 9 }, .legacy).use_flat_config == ?bool(false)
	assert eslint_settings_overrides_for(none, .legacy) == EslintSettingsOverrides{}
	assert eslint_settings_overrides_for(Version{ major: 9 }, none) == EslintSettingsOverrides{}
	mut config := parse_json('{"experimental":{"other":3}}')
	EslintSettingsOverrides{ experimental_use_flat_config: true }.apply_to(mut config)
	experimental := json_field(&config, 'experimental')
	assert json_field(&experimental, 'useFlatConfig') == json2.Any(true)
	assert json_field(&experimental, 'other').str() == '3'
	mut scalar_experimental := parse_json('{"experimental":false}')
	EslintSettingsOverrides{ experimental_use_flat_config: true }.apply_to(mut scalar_experimental)
	assert json_field(&scalar_experimental, 'experimental') == json2.Any(false)
	mut scalar := json2.Any(false)
	EslintSettingsOverrides{ use_flat_config: true, experimental_use_flat_config: true }.apply_to(mut scalar)
	assert scalar == json2.Any(false)
}

fn test_ancestors_component_boundaries_and_config_precedence() {
	root := '/project'
	assert ancestor_directories(&root, '/project/packages/ui/src/a.ts') == ['/project/packages/ui/src', '/project/packages/ui', '/project/packages', '/project']
	assert ancestor_directories(&root, '/project-other/a.ts') == ['/project']
	assert ancestor_directories(&root, '/project') == []string{}
	assert path_join(&root, '../other') == '/project/../other'
	file_path := '/project/other/a'
	parent_path := '/project/../other'
	assert !path_starts_with(&file_path, &parent_path)
	state := arc.new(TestState{
		files: ['/project/eslint.config.js', '/project/packages/ui/.eslintrc', '/project/packages/ui/eslint.config.mjs']
	})
	host := FileSystem(TestHost{ state: state.clone() })
	assert find_eslint_config_kind(&root, '/project/packages/ui/src/a.ts', Version{ major: 8, minor: 21 }, &host) == ?EslintConfigKind(.legacy)
	assert find_eslint_config_kind(&root, '/project/packages/ui/src/a.ts', Version{ major: 8, minor: 57 }, &host) == ?EslintConfigKind(.flat)
	assert find_eslint_config_kind(&root, none, none, &host) == none
}

fn test_nearest_package_version_and_error_fallback() {
	root := '/project'
	state := arc.new(TestState{
		versions: {
			'/project/packages/ui/node_modules': Version{ major: 8, minor: 57 }
			'/project/node_modules': Version{ major: 9 }
		}
		fallback: Version{ major: 10 }
	})
	host := LspDelegate(TestHost{ state: state.clone() })
	actual := find_eslint_version(&host, &root, '/project/packages/ui/src/a.ts') or { panic(err) }
	assert actual.value == ?Version(Version{ major: 8, minor: 57 })
	assert state.get().version_reads.load() == 2 && state.get().fallback_reads.load() == 0
	fallback_state := arc.new(TestState{ fallback: Version{ major: 10 } })
	fallback := LspDelegate(TestHost{ state: fallback_state.clone() })
	assert (find_eslint_version(&fallback, &root, none) or { panic(err) }).value == ?Version(Version{ major: 10 })
	assert fallback_state.get().fallback_reads.load() == 1
	bad_state := arc.new(TestState{ failure: .version, fallback: Version{ major: 9 } })
	bad := LspDelegate(TestHost{ state: bad_state.clone() })
	if _ := find_eslint_version(&bad, &root, none) { assert false }
	assert bad_state.get().fallback_reads.load() == 0
}

fn chosen_directory(result ?ResultWorkingDirectory) DirectoryItem {
	if value := result {
		if value is DirectoryItem { return DirectoryItem{ directory: value.directory.clone(), not_cwd: value.not_cwd } }
	}
	panic('expected chosen directory')
}

fn test_directory_longest_match_ties_and_mode_order() {
	state := arc.new(TestState{})
	host := LspDelegate(TestHost{ state: state.clone() })
	selected := chosen_directory(determine_working_directory(
		Uri{ scheme: 'file', file_path: '/project/packages/ui/src/a.ts' },
		[
			WorkingDirectory('packages'.to_owned()),
			WorkingDirectory(DirectoryItem{ directory: 'packages/ui'.to_owned(), not_cwd: true }),
			WorkingDirectory(DirectoryItem{ directory: 'packages/ui'.to_owned(), not_cwd: false }),
			WorkingDirectory('packages-other'.to_owned()),
		], '/project'.to_owned(), &host))
	assert selected.directory == '/project/packages/ui/' && selected.not_cwd == ?bool(true)
	legacy := chosen_directory(determine_working_directory(Uri{ scheme: 'file', file_path: '/project/a.ts' }, [WorkingDirectory(LegacyDirectoryItem{ directory: '.'.to_owned(), change_process_cwd: false })], '/project'.to_owned(), &host))
	assert legacy.not_cwd == ?bool(true)
	mode_last := determine_working_directory(Uri{ scheme: 'file', file_path: '/project/a.ts' }, [WorkingDirectory(''.to_owned()), WorkingDirectory(ModeItem{ mode: .location })], '/project'.to_owned(), &host) or { panic('missing') }
	assert mode_last is ModeItem && mode_last.mode == .location
	after_mode := chosen_directory(determine_working_directory(Uri{ scheme: 'file', file_path: '/project/a.ts' }, [WorkingDirectory(ModeItem{ mode: .location }), WorkingDirectory(''.to_owned())], '/project'.to_owned(), &host))
	assert after_mode.directory == '/project/'
	assert determine_working_directory(Uri{ scheme: 'https', file_path: '/project/a.ts' }, [WorkingDirectory(''.to_owned())], '/project'.to_owned(), &host) == none
}

fn test_glob_compiles_once_and_keeps_shallowest_matching_ancestor() {
	state := arc.new(TestState{
		glob_matches: {
			'/project/**/': ['/project/packages/ui/', '/project/packages/']
			'/project/packages/*/': ['/project/packages/ui/']
		}
	})
	host := LspDelegate(TestHost{ state: state.clone() })
	pattern := '/project/**/'
	file := '/project/packages/ui/src/a.ts'
	assert match_glob_pattern(&pattern, &file, &host) or { panic('missing') } == '/project/packages/'
	assert state.get().glob_compiles.load() == 1
	assert state.get().glob_drops.load() == 1
	bad := '['
	assert match_glob_pattern(&bad, &file, &host) == none
	chosen := chosen_directory(determine_working_directory(Uri{ scheme: 'file', file_path: file.clone() }, [WorkingDirectory(PatternItem{ pattern: 'packages/*'.to_owned(), not_cwd: true })], '/project'.to_owned(), &host))
	assert chosen.directory == '/project/packages/ui/' && chosen.not_cwd == ?bool(true)
}

fn test_untagged_json_variant_order_and_invalid_values() {
	legacy := parse_json('{"directory":"ui","changeProcessCWD":true,"!cwd":true}')
	parsed := parse_working_directory(&legacy) or { panic('missing') }
	assert parsed is LegacyDirectoryItem && parsed.change_process_cwd
	fallback := parse_json('{"directory":"ui","!cwd":3,"mode":"auto"}')
	mode := parse_working_directory(&fallback) or { panic('missing mode fallback') }
	assert mode is ModeItem && mode.mode == .auto
	null_cwd := parse_json('{"directory":"ui","!cwd":null}')
	dir := parse_working_directory(&null_cwd) or { panic('missing directory') }
	assert dir is DirectoryItem && dir.not_cwd == none
	bad_array := parse_json('["ui",{"mode":"invalid"}]')
	assert parse_working_directories(&bad_array) == none
	null_value := json2.Any(json2.Null{})
	assert parse_working_directories(&null_value) == none
}

fn cancel_fetch_scope(adapter &EsLintLspAdapter, delegate &arc.Arc[LspDelegate]) {
	task := adapter.fetch_server_binary(fixture_version(), '/cache'.to_owned(), delegate)
	assert task.node.backend.strong_count() == 2
	assert task.delegate.strong_count() == 2
}

fn test_fetch_task_cancellation_install_cache_and_capture_release() {
	state := arc.new(TestState{ entries: [DirectoryEntry{ path: '/cache/archive'.to_owned(), name: 'archive'.to_owned() }] })
	adapter := make_adapter(&state)
	delegate := make_delegate(&state)
	cancel_fetch_scope(&adapter, &delegate)
	assert adapter.node.backend.strong_count() == 1 && delegate.strong_count() == 1
	latest := adapter.fetch_latest_server_version() or { panic(err) }
	assert latest.name == '3.0.24' && latest.digest == none
	task := adapter.fetch_server_binary(latest, '/cache'.to_owned(), &delegate)
	binary := task.run() or { panic(err) }
	assert binary.path == '/runtime/node'
	assert binary.env == none
	assert binary.arguments == ['--max-old-space-size=8192', '/cache/vscode-eslint-3.0.24/vscode-eslint/server/out/eslintServer.js', '--stdio']
	assert state.get().cleanups.load() == 1 && state.get().downloads.load() == 1
	assert state.get().renames.load() == 1 && state.get().npm_steps.load() == 12
	assert state.get().stream_drops.load() == 1
	assert adapter.node.backend.strong_count() == 1 && delegate.strong_count() == 1
	assert adapter.cached_server_binary('/missing'.to_owned()) == none
	cached_state := arc.new(TestState{ files: ['/cache/vscode-eslint-3.0.24/vscode-eslint/server/out/eslintServer.js'] })
	cached_adapter := make_adapter(&cached_state)
	cached_delegate := make_delegate(&cached_state)
	cached_task := cached_adapter.fetch_server_binary(fixture_version(), '/cache'.to_owned(), &cached_delegate)
	cached := cached_task.run() or { panic(err) }
	assert cached.path == '/runtime/node'
	assert cached_state.get().cleanups.load() == 0 && cached_state.get().npm_steps.load() == 0
	assert (cached_adapter.cached_server_binary('/cache'.to_owned()) or { panic('cache missing') }).arguments.len == 3
	assert cached_adapter.name() == 'eslint'
	assert cached_adapter.code_action_kinds() or { panic('actions missing') } == ['quickfix', 'source.fixAll.eslint']
}

fn check_fetch_failure(failure Failure, entries []DirectoryEntry, expected string) {
	state := arc.new(TestState{ failure: failure, entries: entries })
	adapter := make_adapter(&state)
	delegate := make_delegate(&state)
	task := adapter.fetch_server_binary(fixture_version(), '/cache'.to_owned(), &delegate)
	mut failed := false
	task.run() or {
		assert err.msg() == expected
		failed = true
	}
	assert failed
	assert adapter.node.backend.strong_count() == 1 && adapter.node.install.strong_count() == 1
	assert delegate.strong_count() == 1
	if failure in [.entry, .rename, .install, .compile, .binary] || failure == .none {
		assert state.get().stream_drops.load() == 1
	}
}

fn test_fetch_errors_stop_and_release_streams_and_captures() {
	for pair in [
		[Failure.download, Failure.download],
		[Failure.read_dir, Failure.read_dir],
		[Failure.entry, Failure.entry],
		[Failure.rename, Failure.rename],
		[Failure.install, Failure.install],
		[Failure.compile, Failure.compile],
		[Failure.binary, Failure.binary],
	] {
		failure := pair[0]
		expected := match failure {
			.download { 'download failed' }
			.read_dir { 'read directory failed' }
			.entry { 'entry failed' }
			.rename { 'rename failed' }
			.install { 'install failed' }
			.compile { 'compile failed' }
			else { 'node unavailable' }
		}
		check_fetch_failure(failure, [DirectoryEntry{ path: '/archive'.to_owned(), name: 'archive'.to_owned() }], expected)
	}
	check_fetch_failure(.none, []DirectoryEntry{}, 'missing first file')
	cached_state := arc.new(TestState{ failure: .binary, files: ['/cache/vscode-eslint-3.0.24/vscode-eslint/server/out/eslintServer.js'] })
	assert make_adapter(&cached_state).cached_server_binary('/cache'.to_owned()) == none
}

fn test_windows_symlink_copy_algorithm_and_errors() {
	state := arc.new(TestState{
		files: ['/shared', '/client/shared']
		entries: [DirectoryEntry{ path: '/shared/a.ts'.to_owned(), name: 'a.ts'.to_owned() }, DirectoryEntry{ path: '/shared/b.ts'.to_owned(), name: 'b.ts'.to_owned() }]
	})
	host := InstallHost(TestHost{ state: state.clone() })
	source := '/shared'
	destination := '/client/shared'
	handle_symlink(&host, &source, &destination) or { panic(err) }
	assert state.get().removes.load() == 1 && state.get().mkdirs.load() == 1
	assert state.get().copies.load() == 2 && state.get().stream_drops.load() == 1
	missing := '/missing'
	if _ := handle_symlink(&host, &missing, &destination) { assert false }
	assert state.get().mkdirs.load() == 1
	failing_state := arc.new(TestState{ files: ['/shared'], failure: .copy, entries: [DirectoryEntry{ path: '/shared/a.ts'.to_owned(), name: 'a.ts'.to_owned() }] })
	failing_host := InstallHost(TestHost{ state: failing_state.clone() })
	if _ := handle_symlink(&failing_host, &source, &destination) { assert false }
	assert failing_state.get().stream_drops.load() == 1
}

fn cancel_workspace_scope(adapter &arc.Arc[EsLintLspAdapter], delegate &arc.Arc[LspDelegate], settings &arc.Arc[SettingsHost]) {
	task := workspace_configuration(adapter.clone(), delegate, none, none, settings.clone())
	assert task.adapter.strong_count() == 2
	assert task.delegate.strong_count() == 2
	assert task.settings.strong_count() == 2
}

fn test_workspace_defaults_override_precedence_and_requested_location() {
	options := parse_json('{"useFlatConfig":true,"workingDirectories":["packages",{"directory":"packages/ui","!cwd":true}],"codeActionOnSave":{"enable":false}}')
	state := arc.new(TestState{
		files: ['/project/.eslintrc']
		versions: { '/project/node_modules': Version{ major: 9 } }
		options: options
		has_options: true
		settings_path: 'packages/ui/a.ts'.to_owned()
	})
	adapter := arc.new(make_adapter(&state))
	delegate := make_delegate(&state)
	settings := arc.new[SettingsHost](TestHost{ state: state.clone() })
	cancel_workspace_scope(&adapter, &delegate, &settings)
	assert adapter.strong_count() == 1 && delegate.strong_count() == 1 && settings.strong_count() == 1
	task := workspace_configuration(adapter.clone(), &delegate, none, Uri{ scheme: 'file', file_path: '/project/packages/ui/a.ts' }, settings.clone())
	wrapped := task.run() or { panic(err) }
	config := json_field(&wrapped, '')
	assert json_field(&config, 'useFlatConfig') == json2.Any(true)
	assert json_field(&config, 'validate') == json2.Any('on')
	working := json_field(&config, 'workingDirectory')
	actual_directory := json_field(&working, 'directory')
	assert actual_directory == json2.Any('/project/packages/ui/')
	assert json_field(&working, '!cwd') == json2.Any(true)
	save := json_field(&config, 'codeActionOnSave')
	assert json_field(&save, 'enable') == json2.Any(false)
	folder := json_field(&config, 'workspaceFolder')
	assert json_field(&folder, 'uri') == json2.Any('file:///project')
	assert json_field(&folder, 'name') == json2.Any('project')
	assert state.get().settings_reads.load() == 1
	assert adapter.strong_count() == 1 && delegate.strong_count() == 1 && settings.strong_count() == 1
}

fn test_workspace_ignores_outside_uri_and_propagates_package_failure() {
	state := arc.new(TestState{
		files: ['/project/.eslintrc']
		versions: { '/project/node_modules': Version{ major: 9 } }
	})
	adapter := arc.new(make_adapter(&state))
	delegate := make_delegate(&state)
	settings := arc.new[SettingsHost](TestHost{ state: state.clone() })
	task := workspace_configuration(adapter.clone(), &delegate, none, Uri{ scheme: 'file', file_path: '/project-other/a.ts' }, settings.clone())
	wrapped := task.run() or { panic(err) }
	config := json_field(&wrapped, '')
	assert json_field(&config, 'useFlatConfig') == json2.Any(false)
	working := json_field(&config, 'workingDirectory')
	assert json_field(&working, 'mode') == json2.Any('auto')
	bad_state := arc.new(TestState{ failure: .version })
	bad_adapter := arc.new(make_adapter(&bad_state))
	bad_delegate := make_delegate(&bad_state)
	bad_settings := arc.new[SettingsHost](TestHost{ state: bad_state.clone() })
	bad_task := workspace_configuration(bad_adapter.clone(), &bad_delegate, none, none, bad_settings.clone())
	if _ := bad_task.run() { assert false }
	assert bad_state.get().settings_reads.load() == 0
	assert bad_adapter.strong_count() == 1 && bad_delegate.strong_count() == 1 && bad_settings.strong_count() == 1
}

fn released_node_after_task() arc.Weak[NodeHost] {
	state := arc.new(TestState{ files: ['/cache/vscode-eslint-3.0.24/vscode-eslint/server/out/eslintServer.js'] })
	adapter := make_adapter(&state)
	delegate := make_delegate(&state)
	weak := adapter.node.backend.downgrade()
	task := adapter.fetch_server_binary(fixture_version(), '/cache'.to_owned(), &delegate)
	_ := task.run() or { panic(err) }
	return weak
}

fn test_last_node_owner_expires_after_consumed_task_and_adapter_scope() {
	weak := released_node_after_task()
	assert weak.upgrade() == none
}

@[markused]
fn (mut host TestHost) drop() { host.state.drop() }

@[markused]
fn (mut matcher TestMatcher) drop() {
	matcher.state.get().glob_drops.add(1)
	matcher.state.drop()
	drop_owned(matcher.matches)
}

fn released_native_state_after_install() arc.Weak[TestState] {
	state := arc.new(TestState{ entries: [DirectoryEntry{ path: '/archive'.to_owned(), name: 'archive'.to_owned() }] })
	weak := state.downgrade()
	adapter := make_adapter(&state)
	delegate := make_delegate(&state)
	task := adapter.fetch_server_binary(fixture_version(), '/cache'.to_owned(), &delegate)
	_ := task.run() or { panic(err) }
	assert state.strong_count() == 5
	return weak
}

fn test_native_interface_captures_expire_after_last_owner_and_stream() {
	weak := released_native_state_after_install()
	assert weak.upgrade() == none
}

fn cancel_with_toolchain(adapter &arc.Arc[EsLintLspAdapter], delegate &arc.Arc[LspDelegate], settings &arc.Arc[SettingsHost], toolchain &arc.Arc[ToolchainHost]) {
	task := workspace_configuration(adapter.clone(), delegate, Toolchain{ native: toolchain.clone() }, none, settings.clone())
	assert task.toolchain != none
	assert toolchain.strong_count() == 2
}

fn released_toolchain_capture() arc.Weak[ToolchainHost] {
	state := arc.new(TestState{})
	adapter := arc.new(make_adapter(&state))
	delegate := make_delegate(&state)
	settings := arc.new[SettingsHost](TestHost{ state: state.clone() })
	toolchain := arc.new[ToolchainHost](TestHost{ state: state.clone() })
	weak := toolchain.downgrade()
	cancel_with_toolchain(&adapter, &delegate, &settings, &toolchain)
	assert toolchain.strong_count() == 1
	task := workspace_configuration(adapter.clone(), &delegate, Toolchain{ native: toolchain.clone() }, none, settings.clone())
	assert toolchain.strong_count() == 2
	_ := task.run() or { panic(err) }
	assert toolchain.strong_count() == 1
	return weak
}

fn test_unused_async_toolchain_parameter_retains_and_releases_its_owner() {
	weak := released_toolchain_capture()
	assert weak.upgrade() == none
}
