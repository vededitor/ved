// vtest vflags: -ownership -gc none
module prettiercore

import sync.arc
import json2

const test_path_0 = '/missing/node_modules/pkg'
const test_path_1 = '/root/project/src/index.js'
const test_path_2 = '/root/app/src'
const test_path_3 = '/root/packages/app/src'
const test_path_4 = '/root'

struct ReleaseCount {
	count arc.Atomic[int]
}

fn (mut count ReleaseCount) release(id u64) { count.count.add(1) }

struct Fixture {
mut:
	logged_errors   arc.Atomic[int] = arc.new_atomic(0)
	logged_warnings arc.Atomic[int] = arc.new_atomic(0)
	entries         map[string]Metadata
	files           map[string]string
	fail_path       string
	format_error    bool
	init_error      bool
	allow           bool            = true
	default_dir     string          = '/default'
	server_releases arc.Atomic[int] = arc.new_atomic(0)
	events          []string
	last_json       string
	settings        PrettierSettings
}

fn (fixture &Fixture) log(level LogLevel, message string) {
	_ = message
	if level == .error { fixture.logged_errors.add(1) }
	if level == .warning { fixture.logged_warnings.add(1) }
}

fn (fixture &Fixture) metadata(path &string) !Metadata {
	if *path == fixture.fail_path && path.len > 0 { return error('metadata unavailable') }
	return fixture.entries[*path] or { Metadata{} }
}

fn (fixture &Fixture) load(path &string) !string {
	return fixture.files[*path].clone()
}

fn (fixture &Fixture) workspace_matches(pattern &string, relative &string) bool {
	return relative.match_glob(*pattern)
}

fn (mut fixture Fixture) default_prettier_dir() string { return fixture.default_dir.clone() }

fn (mut fixture Fixture) await_node_binary_path() !string {
	fixture.events << 'node'
	return '/bin/node'
}

fn (mut fixture Fixture) create_server(binary ServerBinary) !arc.Arc[LanguageServer] {
	assert binary.name == 'prettier'
	assert binary.path == '/bin/node'
	assert binary.arguments[0] == '/default/prettier_server.js'
	assert binary.arguments[1] == binary.working_directory
	fixture.events << 'create'
	return language_server(binary.server_id, ReleaseCount{ count: fixture.server_releases.clone() })
}

fn (mut fixture Fixture) await_initialize(server &arc.Arc[LanguageServer], timeout_ms u64) ! {
	fixture.events << 'initialize'
	if fixture.init_error { return error('initialization failed') }
}

fn (mut fixture Fixture) buffer_snapshot(buffer_id u64) !BufferSnapshot {
	fixture.events << 'snapshot'
	return BufferSnapshot{
		text:     'const x=1'
		language: Language{ name: 'JavaScript', parser: 'babel', path_suffixes: ['js'] }
		settings: LanguageSettings{
			prettier:              PrettierSettings{
				allowed: fixture.allow
				plugins: fixture.settings.plugins.clone()
				parser:  fixture.settings.parser
				options: fixture.settings.options.clone()
			}
			tab_size:              2
			preferred_line_length: 100
		}
	}
}

fn (mut fixture Fixture) await_format(server &arc.Arc[LanguageServer], params FormatParams, timeout_ms u64) !FormatResult {
	fixture.events << 'format'
	fixture.last_json = params.to_json()
	if fixture.format_error { return error('request failed') }
	return FormatResult{ text: 'const x = 1;' }
}

fn (mut fixture Fixture) await_clear_cache(server &arc.Arc[LanguageServer], timeout_ms u64) ! {
	fixture.events << 'clear'
}

fn (mut fixture Fixture) await_buffer_diff(buffer_id u64, replacement string) !Diff {
	fixture.events << 'diff'
	return Diff{ old_text: 'const x=1', new_text: replacement }
}

fn (mut fixture Fixture) dir(path string) {
	fixture.entries[path] = Metadata{ exists: true, is_dir: true }
}

fn (mut fixture Fixture) file(path string, contents string) {
	fixture.entries[path.clone()] = Metadata{ exists: true }
	fixture.files[path] = contents
}

fn ready_fixture() Fixture {
	mut fixture := Fixture{}
	fixture.dir('/default')
	fixture.dir('/default/node_modules')
	fixture.file('/default/prettier_server.js', 'server')
	return fixture
}

fn test_locate_node_modules_stops_before_filesystem() {
	fixture := Fixture{}
	assert locate_prettier_installation(&fixture, &[]string{}, &test_path_0)!.stop
	assert locate_prettier_ignore(&fixture, &[]string{}, &test_path_0)!.stop
}

fn test_locate_cache_and_nearest_package() {
	mut fixture := Fixture{}
	fixture.file('/root/project/src/index.js', '')
	fixture.file('/root/project/package.json', '{}')
	fixture.dir('/root/project/node_modules/prettier')
	result := locate_prettier_installation(&fixture, &[]string{}, &test_path_1)!
	assert result.directory or { '' } == '/root/project'
	cache := locate_prettier_installation(&fixture, &['/root/project/src'], &test_path_1)!
	assert cache.directory or { '' } == '/root/project/src'
}

fn test_missing_package_and_workspace_error() {
	mut fixture := Fixture{}
	fixture.dir('/root/app/src')
	assert locate_prettier_installation(&fixture, &[]string{}, &test_path_2)!.directory == none
	fixture.file('/root/app/package.json', '{}')
	fixture.file('/root/package.json', '{"workspaces":["app",42]}')
	locate_prettier_installation(&fixture, &[]string{}, &test_path_2) or {
		assert err.msg().contains('workspace root')
		return
	}
	assert false
}

fn test_ignore_closest_and_workspace_symlink() {
	mut fixture := Fixture{}
	fixture.dir('/root/packages/app/src')
	fixture.file('/root/packages/app/package.json', '{}')
	fixture.file('/root/package.json', '{"workspaces":["packages/*"]}')
	fixture.entries['/root/.prettierignore'] = Metadata{ exists: true, is_symlink: true }
	result := locate_prettier_ignore(&fixture, &[]string{}, &test_path_3)!
	assert result.directory or { '' } == '/root'
	fixture.file('/root/packages/app/.prettierignore', '')
	local_result := locate_prettier_ignore(&fixture, &[]string{}, &test_path_3)!
	assert local_result.directory or { '' } == '/root/packages/app'
}

fn test_package_json_validation_and_metadata_errors() {
	mut fixture := Fixture{}
	fixture.file('/root/package.json', '[]')
	read_package_json(&fixture, &test_path_4) or { assert err.msg().contains('expected JSON object') }
	fixture.file('/root/package.json', '{invalid')
	read_package_json(&fixture, &test_path_4) or { assert err.msg().contains('parsing') }
	fixture.entries['/root/package.json'] = Metadata{ exists: true, is_symlink: true }
	assert !read_package_json(&fixture, &test_path_4)!.exists
	fixture.fail_path = '/root'
	locate_prettier_ignore(&fixture, &[]string{}, &test_path_4) or { assert err.msg().contains('metadata') }
}

fn test_parser_selection() {
	settings := PrettierSettings{ parser: 'typescript' }
	language := Language{ parser: 'babel', path_suffixes: ['js'] }
	assert prettier_parser_name(&ParserInput{ has_language: true, language: language.clone() }, &settings)!.value or { '' } == 'typescript'
	assert prettier_parser_name(&ParserInput{ has_path: true, path: 'index.js', has_language: true, language: language.clone() }, &settings)!.value or { '' } == 'typescript'
	assert prettier_parser_name(&ParserInput{ has_path: true, path: 'index.custom', has_language: true, language: language.clone() }, &settings)!.value or { '' } == 'babel'
	assert prettier_parser_name(&ParserInput{ has_path: true, path: 'index', has_language: true, language: language.clone() }, &PrettierSettings{})!.value == none
	assert prettier_parser_name(&ParserInput{ has_language: true, language: language.clone() }, &PrettierSettings{})!.value or { '' } == 'babel'
	prettier_parser_name(&ParserInput{}, &PrettierSettings{}) or {
		assert err.msg().contains('unsaved file')
		return
	}
	assert false
}

fn test_start_clone_drop_and_initialize_failure() {
	mut fixture := ready_fixture()
	{
		prettier := start(7, '/default', 100, mut fixture)!
		other := prettier.clone()
		assert prettier.is_default()
		assert *prettier.prettier_dir() == '/default'
		assert arc.ptr_eq(prettier.server(), other.server())
		assert prettier.server().strong_count() == 2
	}
	assert fixture.server_releases.load() == 1
	assert fixture.events == ['node', 'create', 'initialize']
	fixture.init_error = true
	start(8, '/default', 100, mut fixture) or { assert err.msg().contains('initialization') }
	assert fixture.server_releases.load() == 2
}

fn test_format_plugin_order_options_range_and_diff() {
	mut fixture := ready_fixture()
	fixture.settings = PrettierSettings{
		plugins: ['prettier-plugin-tailwindcss', 'missing', 'php', 'prettier-plugin-tailwindcss']
		options: {
			'tabWidth': json2.Any(8)
		}
	}
	fixture.file('/default/node_modules/php/standalone.js', '')
	fixture.file('/default/node_modules/prettier-plugin-tailwindcss/dist/index.mjs', '')
	fixture.file('/root/.prettierignore', '')
	prettier := start(1, '/default', 100, mut fixture)!
	diff := prettier.format(3, 'index.js', '/root', RangeUtf16{ start: 2, end: 9 }, 100, mut fixture)!
	assert diff.old_text == 'const x=1'
	assert diff.new_text == 'const x = 1;'
	assert fixture.last_json.contains('"plugins":["/default/node_modules/php/standalone.js","/default/node_modules/prettier-plugin-tailwindcss/dist/index.mjs"]')
	assert fixture.last_json.contains('"tabWidth":8')
	assert fixture.last_json.contains('"printWidth":100')
	assert fixture.last_json.contains('"useTabs":false')
	assert fixture.last_json.contains('"rangeStart":2')
	assert fixture.last_json.contains('"rangeEnd":9')
	assert fixture.last_json.contains('"ignorePath":"/root/.prettierignore"')
	assert fixture.events[3..] == ['snapshot', 'format', 'diff']
	assert fixture.logged_errors.load() == 1
	prettier.clear_cache(100, mut fixture)!
	assert fixture.events.last() == 'clear'
}

fn test_project_installation_and_format_failure() {
	mut fixture := ready_fixture()
	fixture.dir('/project')
	fixture.dir('/project/node_modules')
	prettier := start(1, '/project', 100, mut fixture)!
	assert !prettier.is_default()
	prettier.format(3, none, none, none, 100, mut fixture)!
	assert fixture.last_json.contains('"prettierOptions":null')
	assert !fixture.last_json.contains('rangeStart')
	fixture.format_error = true
	prettier.format(3, none, none, none, 100, mut fixture) or { assert err.msg() == 'request failed' }
	assert fixture.events.last() == 'format'
	fixture.allow = false
	prettier.format(3, none, none, none, 100, mut fixture) or { assert err.msg().contains('not allowed') }
	assert fixture.events.last() == 'snapshot'
}

fn test_posix_backslash_is_a_filename_byte() {
	$if !windows {
		mut fixture := Fixture{}
		path := '/root/project\\node_modules\\file.js'
		fixture.file(path.clone(), '')
		fixture.file('/root/package.json', '{}')
		fixture.dir('/root/node_modules/prettier')
		result := locate_prettier_installation(&fixture, &[]string{}, &path)!
		assert !result.stop
		assert result.directory or { '' } == '/root'
		trailing := '/root/project\\'
		assert parent(&trailing) or { '' } == '/root'
	}
}

fn test_workspace_diagnostics() {
	mut fixture := Fixture{}
	fixture.dir('/root/app/src')
	fixture.file('/root/app/package.json', '{}')
	fixture.file('/root/package.json', '{"workspaces":false}')
	path := '/root/app/src'
	locate_prettier_installation(&fixture, &[]string{}, &path)!
	assert fixture.logged_errors.load() == 1
	fixture.file('/root/package.json', '{"workspaces":[42,"other/*"]}')
	locate_prettier_installation(&fixture, &[]string{}, &path)!
	assert fixture.logged_warnings.load() == 2
}
