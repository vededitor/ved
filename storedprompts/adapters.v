// SPDX-License-Identifier: GPL-3.0-or-later
module storedprompts

import sync.arc

// Native resources are leaf owners; outer strings, arrays and Arcs autodrop.
pub struct NativeHandle implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	active bool = true
}

pub fn (mut handle NativeHandle) drop() {
	if handle.active {
		handle.active = false
		handle.release(handle.id)
	}
}

fn no_release(_ u64) {}

pub struct FsHandle {
pub:
	native NativeHandle
}

@[heap]
pub struct App {
pub:
	id u64
}

pub struct Engine {
pub:
	native     NativeHandle
	lock       fn (u64) NativeHandle                                      = missing_lock
	register   fn (u64, &string, &string) !                               = missing_register
	content    fn (u64, &string, &ContentPromptContext) !string           = missing_content
	content_v2 fn (u64, &string, &ContentPromptContextV2) !string         = missing_content_v2
	terminal   fn (u64, &string, &TerminalAssistantPromptContext) !string = missing_terminal
}

fn missing_lock(_ u64) NativeHandle { panic('Handlebars mutex adapter is not installed') }

fn missing_register(_ u64, _ &string, _ &string) ! {
	return error('Handlebars registry adapter is not installed')
}

fn missing_content(_ u64, _ &string, _ &ContentPromptContext) !string {
	return error('Handlebars renderer is not installed')
}

fn missing_content_v2(_ u64, _ &string, _ &ContentPromptContextV2) !string {
	return error('Handlebars renderer is not installed')
}

fn missing_terminal(_ u64, _ &string, _ &TerminalAssistantPromptContext) !string {
	return error('Handlebars renderer is not installed')
}

pub struct PromptBuilder implements IClone {
pub:
	engine arc.Arc[Engine]
}

pub struct PromptLoadingParams['a] {
pub:
	fs        arc.Arc[FsHandle]
	repo_path ?string
	cx        &'a App
}

pub struct Asset {
pub:
	found bool
	bytes []u8
}

pub enum LogLevel {
	trace
	debug
	info
	error
}

pub interface AssetHost {
mut:
	list_assets(prefix &string) ![]string
	load_asset(path &string) !Asset
	log(level LogLevel, message string)
}

pub struct TaskHandle implements Drop {
pub:
	id            u64
	detach_native fn (u64) = no_release
	release       fn (u64) = no_release
mut:
	active bool = true
}

pub fn (mut task TaskHandle) drop() {
	if task.active {
		task.active = false
		task.release(task.id)
	}
}

pub fn (task TaskHandle) detach() {
	mut owned_task := task
	defer { owned_task.drop() }
	owned_task.detach_native(owned_task.id)
}

pub interface LoadingHost {
mut:
	new_engine() Engine
	current_dir() !string
	prompt_overrides_dir(repo_path ?string) string
	spawn_background(app_id u64, job TemplateWatch) TaskHandle
	list_assets(prefix &string) ![]string
	load_asset(path &string) !Asset
	log(level LogLevel, message string)
}

pub struct PathEvent implements IClone {
pub:
	path string
}

pub struct ChangeBatch implements IClone {
pub:
	events []PathEvent
}

pub struct DirectoryEntry implements IClone {
pub:
	path          string
	error_message ?string
}

pub struct DirectoryEntries implements IClone {
pub:
	entries []DirectoryEntry
}

pub interface WatchHost {
mut:
	parent(path &string) ?string
	file_stem(path &string) ?string
	path_starts_with(path &string, directory &string) bool
	has_hbs_extension(path &string) bool
	is_dir(fs_id u64, path &string) bool
	read_link(fs_id u64, path &string) !string
	read_dir(fs_id u64, path &string) !DirectoryEntries
	load(fs_id u64, path &string) !string
	watch(fs_id u64, path &string, interval_seconds u64) NativeHandle
	next_change(watch_id u64) ?ChangeBatch
	select_changes(first_id u64, second_id u64) NativeHandle
	list_assets(prefix &string) ![]string
	load_asset(path &string) !Asset
	log(level LogLevel, message string)
}

pub struct TemplateWatch {
pub:
	fs        arc.Arc[FsHandle]
	engine    arc.Arc[Engine]
	directory string
}

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct Diagnostic implements IClone {
pub:
	range     ByteRange
	start_row u32
	message   string
}

pub struct BufferData implements IClone {
pub:
	text        string
	diagnostics []Diagnostic
}

pub enum Bias {
	left
	right
}

// BufferSnapshot sibling boundary. Storage is shared and immutable. Returned
// chunks and diagnostics are independent, as in the caller's Rust collections.
pub interface SnapshotAccess {
	clip(data &BufferData, offset int, bias Bias) int
	chunks(data &BufferData, range ByteRange) []string
	diagnostics(data &BufferData, range ByteRange, reverse bool) []Diagnostic
}

pub struct SnapshotData {
pub:
	data   BufferData
	access SnapshotAccess
}

pub fn new_snapshot(data BufferData, access SnapshotAccess) arc.Arc[SnapshotData] {
	return arc.new(SnapshotData{ data: data, access: access })
}
