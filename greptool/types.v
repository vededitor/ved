// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed grep_tool.rs, revision
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module greptool

import sync.arc

pub const name = 'grep'
pub const results_per_page = u32(20)

pub enum ToolKind {
	search
}

pub enum PathStyle {
	posix
	windows
}

pub struct Input implements IClone {
pub:
	regex              string
	include_pattern    ?string
	offset             u32
	case_sensitive     bool
	max_ancestor_lines u32 = 10
	context_lines      u32 = 2
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct PointRange implements Copy {
pub mut:
	start Point
	end   Point
}

pub struct OffsetRange {
pub:
	start int
	end   int
}

pub struct ProjectPath {
pub:
	worktree_id u64
	path        string
}

pub struct File {
pub:
	full_path    string
	project_path ProjectPath
}

pub struct Symbol {
pub:
	text string
}

pub struct ExcludePatterns {
pub:
	file_scan_exclusions []string
	private_files        []string
}

pub struct SettingsFlags {
pub:
	excluded     bool
	private_path bool
}

pub struct PathMatcher {
pub:
	patterns []string
	style    PathStyle
}

// SearchQuery owns its strings and matchers; the native search consumes it.
// The host compiles the Rust-regex and PathMatcher semantics at the typed
// validation boundaries, then uses this exact query to launch project.search.
pub struct SearchQuery {
pub:
	regex              string
	whole_word         bool
	case_sensitive     bool
	include_ignored    bool
	one_match_per_line bool
	files_to_include   PathMatcher
	files_to_exclude   PathMatcher
	match_full_paths   bool = true
	// Rust supplies None for the optional restriction to a list of buffers.
	restrict_buffers bool
}

// These hooks are stateless functions. Captured state belongs to the native
// object identified by id, whose lifetime is owned by Project/Buffer/Watch.
pub struct ProjectServices {
pub:
	path_style        fn (u64) PathStyle                  = missing_path_style
	global_excludes   fn (u64) ExcludePatterns            = missing_excludes
	validate_globs    fn (&[]string, PathStyle) !         = missing_globs
	validate_regex    fn (&string, bool) !                = missing_regex
	start_search      fn (u64, SearchQuery) !SearchSource = missing_search
	worktree_settings fn (&ProjectPath) SettingsFlags     = missing_settings
	absolute_path     fn (u64, &ProjectPath) ?string      = missing_absolute_path
	selection_uri     fn (&string, u32, u32) string       = missing_uri
	release           fn (u64) = no_release
}

pub struct Project implements Drop {
pub:
	id       u64
	services ProjectServices
}

@[markused]
fn (mut project Project) drop() { project.services.release(project.id) }

pub struct GrepTool implements Drop {
pub:
	project arc.Arc[Project]
}

@[markused]
fn (mut tool GrepTool) drop() { tool.project.drop() }

pub struct ResourceLink {
pub:
	name string
	uri  string
}

pub struct TextContent {
pub:
	text string
}

pub type Content = ResourceLink | TextContent

pub struct Location {
pub:
	abs_path string
	line     u32
}

pub struct EventStream implements Drop {
pub:
	id            u64
	update_fields fn (u64, []Content, []Location) = missing_update
	release       fn (u64)                        = no_release
}

fn (mut events EventStream) drop() { events.release(events.id) }

// The host awaits the input receiver. Implementations own their captures,
// declare Drop, and release those captures in drop().
pub interface InputSource {
mut:
	recv() !Input
	drop()
}

// select_next races the next stream item against user cancellation. The
// returned source also owns the producer task: dropping it must cancel that
// task, without detaching it or prebuffering all of the search results.
pub interface SearchSource {
mut:
	select_next(&EventStream) !SearchResult
	drop()
}

pub struct BufferMatches implements Drop {
pub:
	buffer arc.Arc[Buffer]
	ranges []OffsetRange
}

@[markused]
fn (mut matches BufferMatches) drop() {
	matches.buffer.drop()
	unsafe { matches.ranges.free() }
}

pub struct LimitReached {}

pub struct WaitingForScan {}

pub struct Searching {}

pub struct EndOfStream {}

pub struct Cancelled {}

pub type SearchResult = BufferMatches
	| Cancelled
	| EndOfStream
	| LimitReached
	| Searching
	| WaitingForScan

struct ResultOwner implements Drop {
mut:
	items []SearchResult
}

fn (mut owner ResultOwner) drop() {
	for owner.items.len > 0 { drop_owned(owner.items.pop()) }
	owner.items.clear()
	unsafe { owner.items.free() }
}

// A one-slot owner explicitly destroys the dynamic implementation, including
// captures. This is the owner of Rust's SearchResults producer task and rx.
struct SearchTask implements Drop {
mut:
	sources []SearchSource
}

fn (mut task SearchTask) next(events &EventStream) !SearchResult {
	return task.sources[0].select_next(events)
}

fn (mut task SearchTask) drop() {
	for task.sources.len > 0 {
		mut source := task.sources.pop()
		drop_owned(source)
	}
	task.sources.clear()
	unsafe { task.sources.free() }
}

pub struct BufferServices {
pub:
	metadata fn (u64) Metadata = missing_metadata
	snapshot fn (u64) Snapshot = missing_snapshot
	release  fn (u64)          = no_release
}

pub struct Buffer implements Drop {
pub:
	id       u64
	services BufferServices
}

@[markused]
fn (mut buffer Buffer) drop() { buffer.services.release(buffer.id) }

pub struct Metadata {
pub:
	file         ?File
	parse_status ParseWatch
}

pub struct ParseWatch implements Drop {
pub:
	id      u64
	is_idle fn (u64) bool = missing_idle
	changed fn (u64) !    = missing_changed
	release fn (u64)      = no_release
}

fn (mut watch ParseWatch) drop() { watch.release(watch.id) }

// This immutable native snapshot owns its text and any parser lease. Point
// conversion and snippet extraction below use UTF-8 byte columns, as Rust does.
pub struct Snapshot implements Drop {
pub:
	id                 u64
	text               string
	syntax_ancestor    fn (u64, PointRange) ?OffsetRange = missing_ancestor
	symbols_containing fn (u64, Point) []Symbol          = missing_symbols
	release            fn (u64) = no_release
}

fn (mut snapshot Snapshot) drop() {
	snapshot.release(snapshot.id)
	unsafe { snapshot.text.free() }
}

fn (snapshot &Snapshot) point(offset int) Point {
	assert offset >= 0 && offset <= snapshot.text.len
	mut row := u32(0)
	mut column := u32(0)
	for byte in snapshot.text[..offset] {
		if byte == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

fn (snapshot &Snapshot) offset(point Point) int {
	mut row := u32(0)
	mut start := 0
	for i, byte in snapshot.text {
		if row == point.row { break }
		if byte == `\n` {
			row++
			start = i + 1
		}
	}
	assert row == point.row
	return start + int(point.column)
}

fn (snapshot &Snapshot) line_len(row u32) u32 {
	start := snapshot.offset(Point{ row: row })
	mut end := start
	for end < snapshot.text.len && snapshot.text[end] != `\n` { end++ }
	return u32(end - start)
}

fn (snapshot &Snapshot) text_for_range(range PointRange) string {
	return snapshot.text[snapshot.offset(range.start)..snapshot.offset(range.end)]
}

fn no_release(_ u64) {}

fn missing_path_style(_ u64) PathStyle { panic('Project.path_style is not connected') }

fn missing_excludes(_ u64) ExcludePatterns { panic('WorktreeSettings.get_global is not connected') }

fn missing_globs(_ &[]string, _ PathStyle) ! { return error('PathMatcher.new is not connected') }

fn missing_regex(_ &string, _ bool) ! { return error('SearchQuery.regex is not connected') }

fn missing_search(_ u64, _ SearchQuery) !SearchSource {
	return error('Project.search is not connected')
}

fn missing_settings(_ &ProjectPath) SettingsFlags { panic('WorktreeSettings.get is not connected') }

fn missing_absolute_path(_ u64, _ &ProjectPath) ?string {
	panic('Project.absolute_path is not connected')
}

fn missing_uri(_ &string, _ u32, _ u32) string {
	panic('MentionUri.Selection.to_uri is not connected')
}

fn missing_update(_ u64, _ []Content, _ []Location) {
	panic('ToolCallEventStream.update_fields is not connected')
}

fn missing_metadata(_ u64) Metadata { panic('Buffer.file/parse_status is not connected') }

fn missing_snapshot(_ u64) Snapshot { panic('Buffer.snapshot is not connected') }

fn missing_idle(_ u64) bool { panic('ParseStatus.borrow is not connected') }

fn missing_changed(_ u64) ! { return error('ParseStatus.changed is not connected') }

fn missing_ancestor(_ u64, _ PointRange) ?OffsetRange {
	panic('BufferSnapshot.syntax_ancestor is not connected')
}

fn missing_symbols(_ u64, _ Point) []Symbol {
	panic('BufferSnapshot.symbols_containing is not connected')
}
