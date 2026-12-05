// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/prettier/src/prettier.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module prettiercore

import os
import json2
import sync.arc

pub const fail_threshold = 4
pub const prettier_server_file = 'prettier_server.js'
pub const prettier_server_js = $embed_file('prettier_server.js').to_string()
pub const prettier_package_name = 'prettier'
pub const tailwind_prettier_plugin_package_name = 'prettier-plugin-tailwindcss'
pub const format_method = 'prettier/format'
pub const clear_cache_method = 'prettier/clear_cache'
pub const config_file_names = ['.prettierrc', '.prettierrc.json', '.prettierrc.json5',
	'.prettierrc.yaml', '.prettierrc.yml', '.prettierrc.toml', '.prettierrc.js', '.prettierrc.cjs',
	'.prettierrc.mjs', '.prettierrc.ts', '.prettierrc.cts', '.prettierrc.mts', 'package.json',
	'prettier.config.js', 'prettier.config.cjs', 'prettier.config.mjs', 'prettier.config.ts',
	'prettier.config.cts', 'prettier.config.mts', '.editorconfig', '.prettierignore']

pub struct Metadata {
pub:
	exists     bool
	is_dir     bool
	is_symlink bool
}

pub enum LogLevel {
	debug
	info
	warning
	error
}

pub interface Filesystem {
	log(level LogLevel, message string)
	metadata(path &string) !Metadata
	load(path &string) !string
	// Native PathMatcher/RelPath: reject invalid patterns and relative paths.
	workspace_matches(pattern &string, relative &string) bool
}

pub struct LocateResult {
pub:
	// Rust ControlFlow::Break means skip formatting inside node_modules.
	stop      bool
	directory ?string
}

pub struct PackageJson {
pub:
	exists             bool
	workspaces         []string
	workspace_kind     int
	invalid_workspaces []string
	workspace_display  string
}

pub struct Language implements IClone {
pub:
	name          string
	parser        ?string
	path_suffixes []string
}

pub struct PrettierSettings implements IClone {
pub:
	allowed bool = true
	plugins []string
	parser  ?string
	options map[string]json2.Any
}

pub struct LanguageSettings {
pub:
	prettier              PrettierSettings
	tab_size              int = 4
	preferred_line_length int = 80
	hard_tabs             bool
}

pub struct BufferSnapshot {
pub:
	text     string
	language ?Language
	settings LanguageSettings
}

pub struct RangeUtf16 {
pub:
	start int
	end   int
}

pub struct FormatOptions {
pub:
	plugins          []string
	parser           ?string
	path             ?string
	prettier_options ?map[string]json2.Any
	ignore_path      ?string
	range_start      ?int
	range_end        ?int
}

pub struct FormatParams {
pub:
	text    string
	options FormatOptions
}

pub struct FormatResult {
pub:
	text string
}

// serde camelCase names, explicit nulls, and omitted absent range endpoints.
pub fn (params &FormatParams) to_json() string {
	mut fields := []string{}
	fields << '"plugins":' + json2.encode(params.options.plugins.clone())
	fields << '"parser":' + if value := params.options.parser {
		json2.encode(value.clone())
	} else {
		'null'
	}
	fields << '"filepath":' + if value := params.options.path {
		json2.encode(value.clone())
	} else {
		'null'
	}
	fields << '"prettierOptions":' + if value := params.options.prettier_options {
		json2.encode(value.clone())
	} else {
		'null'
	}
	fields << '"ignorePath":' + if value := params.options.ignore_path {
		json2.encode(value.clone())
	} else {
		'null'
	}
	if value := params.options.range_start { fields << '"rangeStart":${value}' }
	if value := params.options.range_end { fields << '"rangeEnd":${value}' }
	return '{"text":' + json2.encode(params.text.clone()) + ',"options":{' + fields.join(',') + '}}'
}

pub struct Diff {
pub:
	old_text string
	new_text string
}

// A real native lease is owned by Arc. Last-owner destruction releases the
// LanguageServer; clones retain the same server identity instead of copying it.
pub interface ServerRelease {
mut:
	release(id u64)
}

pub struct LanguageServer implements Drop {
pub:
	id u64
mut:
	leases []ServerRelease
}

pub fn language_server(id u64, release ServerRelease) arc.Arc[LanguageServer] {
	return arc.new(LanguageServer{ id: id, leases: [release] })
}

@[markused]
fn (mut server LanguageServer) drop() {
	for server.leases.len > 0 {
		mut lease := server.leases.pop()
		lease.release(server.id)
	}
	unsafe { server.leases.free() }
}

pub struct ServerBinary {
pub:
	server_id         u64
	name              string = 'prettier'
	path              string
	arguments         []string
	working_directory string
}

// Await methods are the missing GPUI/executor/LSP integration boundary. Each
// call finishes its native future before returning; owned arguments may escape
// into that future. Local path discovery and request construction execute here.
pub interface Host {
	Filesystem
mut:
	default_prettier_dir() string
	await_node_binary_path() !string
	create_server(binary ServerBinary) !arc.Arc[LanguageServer]
	await_initialize(server &arc.Arc[LanguageServer], timeout_ms u64) !
	buffer_snapshot(buffer_id u64) !BufferSnapshot
	await_format(server &arc.Arc[LanguageServer], params FormatParams, timeout_ms u64) !FormatResult
	await_clear_cache(server &arc.Arc[LanguageServer], timeout_ms u64) !
	await_buffer_diff(buffer_id u64, replacement string) !Diff
}

pub struct Prettier {
pub:
	default_installation bool
	directory            string
	server_owner         arc.Arc[LanguageServer]
}

pub fn (prettier &Prettier) clone() Prettier {
	return Prettier{
		default_installation: prettier.default_installation
		directory:            prettier.directory.clone()
		server_owner:         prettier.server_owner.clone()
	}
}

fn native_path(path &string) string {
	$if windows {
		return path.replace('\\', '/')
	}
	return path.clone()
}

fn in_node_modules(path &string) bool {
	return native_path(path).split('/').contains('node_modules')
}

fn parent(path &string) ?string {
	native := native_path(path)
	if native.len == 0 || native == '/' { return none }
	trimmed := native.trim_right('/')
	value := os.dir(trimmed.clone())
	if value == trimmed { return none }
	if value == '.' && !trimmed.contains('/') { return '' }
	return value
}

fn initial_directory(fs &Filesystem, locate_from &string) !string {
	metadata := fs.metadata(locate_from) or { return error('failed to get metadata for initial path ${*locate_from}: ${err}') }
	if !metadata.exists { return error('empty metadata for initial path ${*locate_from}') }
	entry := metadata
	if entry.is_dir { return locate_from.clone() }
	return parent(locate_from) or { '' }
}

fn workspace_contains(fs &Filesystem, package &PackageJson, root &string, child &string) bool {
	if package.workspace_kind != 1 { return false }
	root_path := native_path(root)
	child_path := native_path(child)
	prefix := if root_path.ends_with('/') { root_path.clone() } else { root_path + '/' }
	if !child_path.starts_with(prefix) { return false }
	relative := child_path[prefix.len..]
	for value in package.invalid_workspaces {
		fs.log(.warning, "Skipping non-string 'workspaces' value: ${value}")
	}
	for pattern in package.workspaces {
		if pattern == relative || fs.workspace_matches(&pattern, &relative) { return true }
	}
	return false
}

pub fn locate_prettier_installation(fs &Filesystem, installed_prettiers &[]string, locate_from &string) !LocateResult {
	if in_node_modules(locate_from) {
		fs.log(.debug, 'Skipping prettier location for path ${*locate_from} that is inside node_modules')
		return LocateResult{ stop: true }
	}
	mut path := initial_directory(fs, locate_from)!
	mut closest := ?string(none)
	for {
		if path in installed_prettiers {
			fs.log(.debug, 'Found prettier path ${path} in installed prettiers')
			return LocateResult{ directory: path }
		}
		package := read_package_json(fs, &path)!
		if package.exists {
			if has_prettier_in_node_modules(fs, &path)! {
				fs.log(.debug, 'Found prettier path ${path} in the node_modules')
				return LocateResult{ directory: path }
			}
			if child := closest {
				if workspace_contains(fs, &package, &path, &child) {
					if !has_prettier_in_node_modules(fs, &path)! {
						return error('Path ${path} is the workspace root for project in ${child}, but it has no prettier installed')
					}
					fs.log(.info, 'Found prettier path ${path} in the workspace root for project in ${child}')
					return LocateResult{ directory: path }
				}
				match package.workspace_kind {
					1 {
						fs.log(.warning, 'Skipping path ${path} workspace root with workspaces ${package.workspace_display} that have no prettier installed')
					}
					2 {
						fs.log(.error, 'Failed to parse workspaces for ${path} from package.json, got ${package.workspace_display}. Skipping.')
					}
					else {
						fs.log(.warning, 'Skipping path ${path} that has no prettier dependency and no workspaces section in its package.json')
					}
				}
			} else {
				closest = path.clone()
			}
		}
		path = parent(&path) or {
			fs.log(.debug, 'Found no prettier in ancestors of ${*locate_from}')
			return LocateResult{}
		}
	}
	return LocateResult{}
}

pub fn locate_prettier_ignore(fs &Filesystem, prettier_ignores &[]string, locate_from &string) !LocateResult {
	if in_node_modules(locate_from) {
		fs.log(.debug, 'Skipping prettier ignore location for path ${*locate_from} that is inside node_modules')
		return LocateResult{ stop: true }
	}
	mut path := initial_directory(fs, locate_from)!
	mut closest := ?string(none)
	for {
		if path in prettier_ignores {
			fs.log(.debug, 'Found prettier ignore at ${path}')
			return LocateResult{ directory: path }
		}
		package := read_package_json(fs, &path)!
		if package.exists {
			ignore_path := os.join_path(path, '.prettierignore')
			metadata := fs.metadata(&ignore_path)!
			if metadata.exists {
				if !metadata.is_dir && !metadata.is_symlink {
					fs.log(.info, 'Found prettier ignore at ${ignore_path}')
					return LocateResult{ directory: path }
				}
			}
			if child := closest {
				if workspace_contains(fs, &package, &path, &child) {
					// Workspace fallback deliberately permits a symlink, as Rust does.
					workspace_metadata := fs.metadata(&ignore_path)!
					if workspace_metadata.exists {
						if !workspace_metadata.is_dir {
							fs.log(.info, 'Found prettier ignore at workspace root ${ignore_path}')
							return LocateResult{ directory: path }
						}
					}
				}
			} else {
				closest = path.clone()
			}
		}
		path = parent(&path) or {
			fs.log(.debug, 'Found no prettier ignore in ancestors of ${*locate_from}')
			return LocateResult{}
		}
	}
	return LocateResult{}
}

pub fn start(server_id u64, prettier_dir string, request_timeout_ms u64, mut host Host) !Prettier {
	dir_metadata := host.metadata(&prettier_dir)!
	if !dir_metadata.exists || !dir_metadata.is_dir {
		return error('Prettier dir ${prettier_dir} is not a directory')
	}
	default_dir := host.default_prettier_dir()
	script := os.join_path(default_dir, prettier_server_file)
	if !is_file(&host, &script)! { return error('no prettier server package found at ${script}') }
	node := host.await_node_binary_path()!
	server := host.create_server(ServerBinary{
		server_id:         server_id
		path:              node
		arguments:         [script, prettier_dir.clone()]
		working_directory: prettier_dir.clone()
	}) or {
		return error('prettier server creation: ${err}')
	}
	host.await_initialize(&server, request_timeout_ms) or { return error('prettier server initialization: ${err}') }
	return Prettier{ default_installation: prettier_dir == default_dir, directory: prettier_dir, server_owner: server }
}

fn is_file(fs &Filesystem, path &string) !bool {
	metadata := fs.metadata(path)!
	if metadata.exists { return !metadata.is_dir }
	return false
}

fn plugin_path(fs &Filesystem, node_modules &string, plugin &string) !string {
	directory := os.join_path(node_modules, plugin)
	for suffix in ['dist/index.mjs', 'dist/index.js', 'dist/plugin.js', 'src/plugin.js', 'lib/index.js',
		'index.mjs', 'index.js', 'plugin.js', 
		// this one is for @prettier/plugin-php
		'standalone.js', 
		// this one is for prettier-plugin-latex
		'dist/prettier-plugin-latex.js', ''] {
		candidate := if suffix.len == 0 {
			directory.clone()
		} else {
			os.join_path(directory, suffix)
		}
		if is_file(fs, &candidate)! { return candidate }
	}
	return ''
}

pub fn (prettier &Prettier) format(buffer_id u64, buffer_path ?string, ignore_dir ?string, range_utf16 ?RangeUtf16, request_timeout_ms u64, mut host Host) !Diff {
	snapshot := host.buffer_snapshot(buffer_id) or { return error('building prettier request: ${err}') }
	settings := &snapshot.settings.prettier
	if !settings.allowed { return error('Cannot format: prettier is not allowed for language') }
	node_modules := os.join_path(prettier.directory, 'node_modules')
	metadata := host.metadata(&node_modules)!
	if !metadata.exists || !metadata.is_dir {
		return error('Prettier node_modules dir does not exist: ${node_modules}')
	}
	// Tailwind plugin requires being added last
	// https://github.com/tailwindlabs/prettier-plugin-tailwindcss#compatibility-with-other-prettier-plugins
	mut tailwind := false
	mut plugins := []string{}
	for plugin in settings.plugins {
		if plugin == tailwind_prettier_plugin_package_name {
			tailwind = true
			continue
		}
		path := plugin_path(&host, &node_modules, &plugin)!
		if path.len > 0 {
			plugins << path
		} else {
			host.log(.error, 'Have not found plugin path for ${plugin} inside ${node_modules}')
		}
	}
	if tailwind {
		path := plugin_path(&host, &node_modules, &tailwind_prettier_plugin_package_name)!
		if path.len > 0 {
			plugins << path
		} else {
			host.log(.error, 'Have not found plugin path for ${tailwind_prettier_plugin_package_name} inside ${node_modules}')
		}
	}
	mut options := ?map[string]json2.Any(none)
	if prettier.is_default() {
		mut values := settings.options.clone()
		if 'tabWidth' !in values { values['tabWidth'] = snapshot.settings.tab_size }
		if 'printWidth' !in values {
			values['printWidth'] = snapshot.settings.preferred_line_length
		}
		if 'useTabs' !in values { values['useTabs'] = snapshot.settings.hard_tabs }
		options = values.move()
	}
	parser_path := if path := buffer_path { path.clone() } else { '' }
	parser_language := if language := snapshot.language { language.clone() } else { Language{} }
	parser_input := ParserInput{ has_path: buffer_path != none, path: parser_path, has_language: snapshot.language != none, language: parser_language }
	parser := prettier_parser_name(&parser_input, settings) or { return error('getting prettier parser: ${err}') }
	mut ignore_path := ?string(none)
	if directory := ignore_dir {
		path := os.join_path(directory, '.prettierignore')
		if is_file(&host, &path)! { ignore_path = path }
	}
	mut range_start := ?int(none)
	mut range_end := ?int(none)
	if range := range_utf16 {
		range_start = range.start
		range_end = range.end
	}
	params := FormatParams{
		text:    snapshot.text.clone()
		options: FormatOptions{
			path:             buffer_path
			parser:           parser.value
			plugins:          plugins
			prettier_options: options
			ignore_path:      ignore_path
			range_start:      range_start
			range_end:        range_end
		}
	}
	response := host.await_format(&prettier.server_owner, params, request_timeout_ms)!
	return host.await_buffer_diff(buffer_id, response.text)!
}

pub fn (prettier &Prettier) clear_cache(request_timeout_ms u64, mut host Host) ! {
	host.await_clear_cache(&prettier.server_owner, request_timeout_ms) or { return error('prettier clear cache: ${err}') }
}

pub fn (prettier &'a Prettier) server['a]() &'a arc.Arc[LanguageServer] {
	return &prettier.server_owner
}

pub fn (prettier &Prettier) is_default() bool { return prettier.default_installation }

pub fn (prettier &'a Prettier) prettier_dir['a]() &'a string { return &prettier.directory }

pub struct ParserName {
pub:
	value ?string
}

pub struct ParserInput {
pub:
	has_path     bool
	path         string
	has_language bool
	language     Language
}

pub fn prettier_parser_name(input &ParserInput, settings &PrettierSettings) !ParserName {
	if input.has_path {
		if input.has_language {
			extension := os.file_ext(input.path.clone())
			if extension.len > 0 && extension[1..] !in input.language.path_suffixes {
				if parser := input.language.parser { return ParserName{ value: parser.clone() } }
				return ParserName{}
			}
		}
		if parser := settings.parser { return ParserName{ value: parser.clone() } }
		return ParserName{}
	}
	if parser := settings.parser { return ParserName{ value: parser.clone() } }
	if input.has_language {
		if parser := input.language.parser { return ParserName{ value: parser.clone() } }
	}
	return error('Cannot determine prettier parser for unsaved file')
}

pub fn has_prettier_in_node_modules(fs &Filesystem, path &string) !bool {
	candidate := os.join_path(path, 'node_modules', prettier_package_name)
	metadata := fs.metadata(&candidate) or { return error('fetching metadata for ${candidate}: ${err}') }
	if metadata.exists {
		return metadata.is_dir
	}
	return false
}

pub fn read_package_json(fs &Filesystem, path &string) !PackageJson {
	candidate := os.join_path(path, 'package.json')
	metadata := fs.metadata(&candidate) or { return error('fetching metadata for package json ${candidate}: ${err}') }
	if metadata.exists {
		if metadata.is_dir || metadata.is_symlink { return PackageJson{} }
		contents := fs.load(&candidate) or { return error('reading ${candidate} file contents: ${err}') }
		value := json2.decode[json2.Any](contents, strict: true) or { return error('parsing ${candidate} file contents: ${err}') }
		if value !is map[string]json2.Any {
			return error('parsing ${candidate} file contents: expected JSON object')
		}
		mut workspaces := []string{}
		mut invalid := []string{}
		mut kind := 0
		mut display := ''
		if values := value['workspaces'] {
			kind = 2
			display = json2.encode(&values)
			if values is []json2.Any {
				kind = 1
				for entry in values {
					if entry is string {
						workspaces << entry.clone()
					} else {
						invalid << json2.encode(&entry)
					}
				}
			}
		}
		return PackageJson{ exists: true, workspaces: workspaces, workspace_kind: kind, invalid_workspaces: invalid, workspace_display: display }
	}
	return PackageJson{}
}
