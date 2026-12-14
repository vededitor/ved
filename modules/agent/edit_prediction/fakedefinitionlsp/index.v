// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/edit_prediction_context/src/fake_definition_lsp.rs.
module fakedefinitionlsp

import net.urllib
import strconv
import sync
import sync.arc
import unicode

pub struct Position {
pub:
	line      u32
	character u32
}

pub struct Range {
pub:
	start Position
	end   Position
}

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct Location implements IClone {
pub:
	uri   string
	range Range
}

pub struct Declaration implements IClone {
pub:
	name  string
	range ByteRange
}

pub struct ExtraDefinition implements IClone {
pub:
	name     string
	location Location
}

pub struct Annotation implements IClone {
pub:
	name      string
	type_name string
}

pub struct Capture {
pub:
	index u32
	range ByteRange
}

pub struct QueryMatch {
pub:
	captures []Capture
}

pub struct OutlineConfig {
pub:
	name_capture_ix u32
	item_capture_ix u32
}

// Native tree-sitter supplies query captures, preserving their source order.
pub type ParseOutline = fn (content &string) ![]QueryMatch

pub fn missing_parser(_ &string) ![]QueryMatch {
	return error('tree-sitter parser adapter is unavailable')
}

pub struct Language {
pub:
	name              string
	grammar_available bool
	outline_available bool
	outline_config    OutlineConfig
	parse             ParseOutline = missing_parser
}

pub interface FileSystem {
	load(path &string) !string
	files() []string
}

pub struct MissingFileSystem {}

pub fn (_ MissingFileSystem) load(_ &string) !string {
	return error('fake filesystem adapter is unavailable')
}

pub fn (_ MissingFileSystem) files() []string { panic('fake filesystem adapter is unavailable') }

pub struct FileEntry implements IClone {
pub:
	contents string
pub mut:
	is_open_in_buffer bool
}

pub struct DefinitionIndex {
	language arc.Arc[Language]
pub mut:
	definitions              map[string][]Location
	type_annotations_by_file map[string]map[string]string
	files                    map[string]FileEntry
}

pub fn new_index(language arc.Arc[Language]) DefinitionIndex {
	return DefinitionIndex{ language: language }
}

pub fn (mut index DefinitionIndex) remove_definitions_for_file(uri &string) {
	keys := index.definitions.keys()
	for key in keys {
		mut retained := []Location{}
		for location in index.definitions[key] {
			if location.uri != *uri { retained << location.clone() }
		}
		if retained.len == 0 {
			index.definitions.delete(key)
		} else {
			index.definitions[key] = retained
		}
	}
	index.type_annotations_by_file.delete(*uri)
	index.files.delete(*uri)
}

pub fn (mut index DefinitionIndex) open_buffer(uri string, content &string) {
	index.index_file_inner(uri, content, true)
}

pub fn (mut index DefinitionIndex) mark_buffer_closed(uri &string) {
	if *uri in index.files { index.files[*uri].is_open_in_buffer = false }
}

pub fn (index &DefinitionIndex) is_buffer_open(uri &string) bool {
	return *uri in index.files && index.files[*uri].is_open_in_buffer
}

pub fn (mut index DefinitionIndex) index_file(uri string, content &string) {
	index.index_file_inner(uri, content, false)
}

pub fn (mut index DefinitionIndex) index_file_inner(uri string, content &string, is_open bool) bool {
	index.remove_definitions_for_file(&uri)
	language := index.language.get()
	if !language.grammar_available || !language.outline_available { return false }
	matches := language.parse(content) or { return false }
	declarations := extract_declarations_from_tree(&matches, content, language.outline_config)
	for declaration in declarations {
		location := Location{ uri: uri.clone(), range: byte_range_to_lsp_range(content, declaration.range) }
		index.definitions[declaration.name] << location
	}
	for extra in extract_extra_definition_locations(content) {
		index.definitions[extra.name] << extra.location.clone()
	}
	mut annotations := map[string]string{}
	for entry in extract_type_annotations(content) {
		annotations[entry.name] = entry.type_name.clone()
	}
	index.type_annotations_by_file[uri] = annotations
	index.files[uri] = FileEntry{ contents: content.clone(), is_open_in_buffer: is_open }
	return true
}

pub fn (index &DefinitionIndex) get_definitions(uri &string, position Position) ?[]Location {
	if *uri !in index.files { return none }
	content := index.files[*uri].contents.clone()
	name := word_at_position(&content, position)?
	if name !in index.definitions { return none }
	return index.definitions[name].clone()
}

pub fn (index &DefinitionIndex) get_type_definitions(uri &string, position Position) ?[]Location {
	if *uri !in index.files { return none }
	content := index.files[*uri].contents.clone()
	name := word_at_position(&content, position)?
	if *uri in index.type_annotations_by_file && name in index.type_annotations_by_file[*uri] {
		type_name := index.type_annotations_by_file[*uri][name]
		if type_name in index.definitions { return index.definitions[type_name].clone() }
	}
	// If the identifier itself is an uppercase name (a type), return its own definition.
	// This mirrors real LSP behavior where GotoTypeDefinition on a type name
	// resolves to that type's definition.
	if name.len > 0 && unicode.is_upper(name.runes()[0]) && name in index.definitions {
		return index.definitions[name].clone()
	}
	return none
}

// Rust str::trim and split_whitespace use the Unicode White_Space property.
fn trim_whitespace(text &string) string {
	mut start := 0
	mut end := 0
	mut offset := 0
	for ch in text.runes_iterator() {
		offset += ch.length_in_bytes()
		if !unicode.is_space(ch) {
			end = offset
		} else if end == 0 {
			start = offset
		}
	}
	if end == 0 { return ''.to_owned() }
	return (*text)[start..end]
}

fn split_whitespace(text &string) []string {
	mut fields := []string{}
	mut start := 0
	mut offset := 0
	for ch in text.runes_iterator() {
		if unicode.is_space(ch) {
			if start < offset { fields << (*text)[start..offset] }
			start = offset + ch.length_in_bytes()
		}
		offset += ch.length_in_bytes()
	}
	if start < offset { fields << (*text)[start..] }
	return fields
}

pub fn extract_extra_definition_locations(content &string) []ExtraDefinition {
	mut result := []ExtraDefinition{}
	for line in content.split_into_lines() {
		trimmed := trim_whitespace(&line)
		prefix := '// fake-definition-lsp-extra '
		if !trimmed.starts_with(prefix) { continue }
		parts := split_whitespace(trimmed[prefix.len..])
		if parts.len < 6 { continue }
		uri := uri_from_path(&parts[1]) or { continue }
		start_row := parse_u32(&parts[2]) or { continue }
		start_column := parse_u32(&parts[3]) or { continue }
		end_row := parse_u32(&parts[4]) or { continue }
		end_column := parse_u32(&parts[5]) or { continue }
		result << ExtraDefinition{ name: parts[0].clone(), location: Location{ uri: uri, range: Range{ start: Position{ line: start_row, character: start_column }, end: Position{ line: end_row, character: end_column } } } }
	}
	return result
}

fn parse_u32(value &string) ?u32 {
	// Rust accepts one optional leading plus on unsigned decimals.
	start := if value.starts_with('+') { 1 } else { 0 }
	number := strconv.parse_uint((*value)[start..], 10, 32) or { return none }
	return u32(number)
}

pub fn extract_type_annotations(content &string) []Annotation {
	mut annotations := []Annotation{}
	for line in content.split_into_lines() {
		trimmed := trim_whitespace(&line)
		if trimmed.starts_with('//') || trimmed.starts_with('use ') || trimmed.starts_with('pub use ') {
			continue
		}
		colon := trimmed.index(':') or { continue }
		parts := split_whitespace(trimmed[..colon])
		if parts.len == 0 { continue }
		name := parts.last()
		if name.len == 0 || !valid_identifier(&name) || unicode.is_upper(name.runes()[0]) {
			continue
		}
		right := trimmed[colon + 1..]
		type_name := extract_base_type_name(&right)
		if type_name.len > 0 && unicode.is_upper(type_name.runes()[0]) {
			annotations << Annotation{ name: name.clone(), type_name: type_name }
		}
	}
	return annotations
}

fn valid_identifier(name &string) bool {
	for ch in name.runes() {
		if ch != `_` && !unicode.is_alphabetic(ch) && !unicode.is_number(ch) { return false }
	}
	return true
}

pub fn extract_base_type_name(type_str &string) string {
	mut trimmed := type_str.clone()
	wrappers := ['Arc', 'Box', 'Rc', 'Option', 'Vec', 'Cow']
	for {
		trimmed = trim_whitespace(&trimmed)
		for trimmed.starts_with('&') { trimmed = trimmed[1..] }
		for trimmed.starts_with('mut ') { trimmed = trimmed[4..] }
		for trimmed.ends_with(',') { trimmed = trimmed[..trimmed.len - 1] }
		for trimmed.ends_with('{') { trimmed = trimmed[..trimmed.len - 1] }
		for trimmed.ends_with(')') { trimmed = trimmed[..trimmed.len - 1] }
		trimmed = trim_whitespace(&trimmed)
		for trimmed.starts_with('dyn ') { trimmed = trimmed[4..] }
		for trimmed.starts_with('impl ') { trimmed = trimmed[5..] }
		trimmed = trim_whitespace(&trimmed)
		if angle := trimmed.index('<') {
			outer := trimmed[..angle]
			if outer in wrappers {
				end := trimmed.last_index('>') or { trimmed.len }
				trimmed = trimmed[angle + 1..end]
				continue
			}
			return outer
		}
		if call := trimmed.index('::') {
			outer := trimmed[..call]
			if outer in wrappers {
				rest := trimmed[call + 2..]
				if paren := rest.index('(') {
					inner := trim_whitespace(rest[paren + 1..])
					if inner.len > 0 {
						trimmed = inner.clone()
						continue
					}
				}
			}
		}
		mut end := 0
		for ch in trimmed.runes() {
			if ch != `_` && !unicode.is_alphabetic(ch) && !unicode.is_number(ch) { break }
			end += ch.str().len
		}
		return trimmed[..end]
	}
	return ''.to_owned()
}

pub fn extract_declarations_from_tree(matches &[]QueryMatch, content &string, outline OutlineConfig) []Declaration {
	mut declarations := []Declaration{}
	mut names := map[string]bool{}
	for query_match in *matches {
		mut name_range := ?ByteRange(none)
		mut has_item := false
		for capture in query_match.captures {
			if capture.index == outline.name_capture_ix {
				name_range = capture.range
			} else if capture.index == outline.item_capture_ix {
				has_item = true
			}
		}
		if range := name_range {
			if !has_item { continue }
			name := content[range.start..range.end]
			if name in names { continue }
			names[name] = true
			declarations << Declaration{ name: name, range: range }
		}
	}
	return declarations
}

pub fn byte_range_to_lsp_range(content &string, range ByteRange) Range {
	return Range{ start: byte_offset_to_position(content, range.start), end: byte_offset_to_position(content, range.end) }
}

pub fn byte_offset_to_position(content &string, offset int) Position {
	mut line := u32(0)
	mut character := u32(0)
	mut current := 0
	for ch in content.runes() {
		if current >= offset { break }
		if ch == `\n` {
			line++
			character = 0
		} else {
			character++
		}
		current += ch.str().len
	}
	return Position{ line: line, character: character }
}

// The source uses byte columns for word lookup and scalar columns for conversion.
// Keep that behavior instead of silently changing the helper to UTF-16 columns.
// Return an owned word: the current compiler does not reliably enforce the
// source lifetime through an optional borrowed slice result.
pub fn word_at_position(content &string, position Position) ?string {
	mut row := u32(0)
	mut line_start := 0
	for row < position.line {
		newline := content.index_after('\n', line_start) or { return none }
		line_start = newline + 1
		row++
	}
	if line_start >= content.len { return none }
	mut line_end := content.index_after('\n', line_start) or { content.len }
	if line_end > line_start && (*content)[line_end - 1] == `\r` { line_end-- }
	column := int(position.character)
	if column > line_end - line_start { return none }
	point := line_start + column
	if point < content.len && ((*content)[point] & 0xc0) == 0x80 { return none }
	mut start := line_start
	mut cursor := line_start
	for ch in content[line_start..point].runes() {
		if ch != `_` && !unicode.is_alphabetic(ch) && !unicode.is_number(ch) { start = cursor + 1 }
		cursor += ch.str().len
	}
	mut end := line_end
	cursor = point
	for ch in content[point..line_end].runes() {
		if ch != `_` && !unicode.is_alphabetic(ch) && !unicode.is_number(ch) {
			end = cursor
			break
		}
		cursor += ch.str().len
	}
	if start >= end || ((*content)[start] & 0xc0) == 0x80 { return none }
	return (*content)[start..end].clone()
}

pub fn uri_from_path(path &string) ?string {
	if !path.starts_with('/') { return none }
	mut parts := []string{}
	for part in path.split('/') { parts << urllib.path_escape(part) }
	return 'file://' + parts.join('/')
}

pub fn path_from_uri(uri &string) ?string {
	if !uri.starts_with('file:///') { return none }
	return urllib.path_unescape(uri[7..]) or { return none }
}

struct MutexOwner implements Drop {
mut:
	mutex &sync.Mutex = sync.new_mutex()
}

fn (mut owner MutexOwner) drop() {
	owner.mutex.destroy()
	unsafe { free(owner.mutex) }
}

struct ServerState {
mut:
	guard MutexOwner
	index DefinitionIndex
}

struct SharedFs {
	fs FileSystem
}

pub struct FakeDefinitionServer implements IClone {
	state arc.Arc[ServerState]
	fs    arc.Arc[SharedFs]
}

pub struct Registration {
pub:
	name                     string
	language_name            string
	binary_path              string
	definition_provider      bool
	type_definition_provider bool
	full_document_sync       bool
	notifications            []string
	requests                 []string
	server                   FakeDefinitionServer
}

pub struct ServerReceiver {
pub mut:
	servers []FakeDefinitionServer
}

pub interface Registry {
mut:
	register(registration Registration) !ServerReceiver
}

pub struct MissingRegistry {}

pub fn (mut _ MissingRegistry) register(_ Registration) !ServerReceiver {
	return error('fake LSP registry adapter is unavailable')
}

pub fn register_fake_definition_server(mut registry Registry, language arc.Arc[Language], fs FileSystem) !ServerReceiver {
	language_name := language.get().name.clone()
	server := FakeDefinitionServer{ state: arc.new(ServerState{ index: new_index(language) }), fs: arc.new(SharedFs{ fs: fs }) }
	return registry.register(Registration{
		name:                     'fake-definition-lsp'.to_owned()
		language_name:            language_name
		binary_path:              'fake-definition-lsp'.to_owned()
		definition_provider:      true
		type_definition_provider: true
		full_document_sync:       true
		notifications:            ['textDocument/didOpen', 'textDocument/didClose',
			'workspace/didChangeWatchedFiles', 'textDocument/didChange',
			'workspace/didChangeWorkspaceFolders']
		requests:                 ['textDocument/definition', 'textDocument/typeDefinition']
		server:                   server
	})!
}

pub fn (server &FakeDefinitionServer) did_open(uri string, text &string) {
	mut state := unsafe { server.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.index.open_buffer(uri, text)
}

pub fn (server &FakeDefinitionServer) did_close(uri string) {
	mut state := unsafe { server.state.get() }
	state.guard.mutex.lock()
	state.index.mark_buffer_closed(&uri)
	state.guard.mutex.unlock()
	path := path_from_uri(&uri) or { return }
	content := server.fs.get().fs.load(&path) or { return }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.index.index_file(uri, &content)
}

pub struct FileEvent implements IClone {
pub:
	uri  string
	kind FileChangeKind
}

pub enum FileChangeKind {
	created
	changed
	deleted
	other
}

pub fn (server &FakeDefinitionServer) did_change_watched_files(changes &[]FileEvent) {
	for event in *changes {
		mut state := unsafe { server.state.get() }
		state.guard.mutex.lock()
		open := state.index.is_buffer_open(&event.uri)
		state.guard.mutex.unlock()
		if open { continue }
		if event.kind == .deleted {
			state.guard.mutex.lock()
			state.index.remove_definitions_for_file(&event.uri)
			state.guard.mutex.unlock()
		} else if event.kind in [.created, .changed] {
			path := path_from_uri(&event.uri) or { continue }
			content := server.fs.get().fs.load(&path) or { continue }
			state.guard.mutex.lock()
			state.index.index_file(event.uri.clone(), &content)
			state.guard.mutex.unlock()
		}
	}
}

pub fn (server &FakeDefinitionServer) did_change(uri string, changes []string) {
	if changes.len == 0 { return }
	content := changes.last()
	mut state := unsafe { server.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.index.index_file(uri, &content)
}

pub fn (server &FakeDefinitionServer) did_change_workspace_folders(added &[]string) {
	files := server.fs.get().fs.files()
	for folder in *added {
		path := path_from_uri(&folder) or { continue }
		for file in files {
			if file != path && !(file.starts_with(path) && (path.ends_with('/') || file[path.len] == `/`)) {
				continue
			}
			uri := uri_from_path(&file) or { continue }
			content := server.fs.get().fs.load(&file) or { continue }
			mut state := unsafe { server.state.get() }
			state.guard.mutex.lock()
			state.index.index_file(uri, &content)
			state.guard.mutex.unlock()
		}
	}
}

pub fn (server &FakeDefinitionServer) goto_definition(uri &string, position Position) ?[]Location {
	mut state := unsafe { server.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	return state.index.get_definitions(uri, position)
}

pub fn (server &FakeDefinitionServer) goto_type_definition(uri &string, position Position) ?[]Location {
	mut state := unsafe { server.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	return state.index.get_type_definitions(uri, position)
}
