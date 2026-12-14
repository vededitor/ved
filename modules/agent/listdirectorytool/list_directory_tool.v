// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent/src/tools/list_directory_tool.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb.
module listdirectorytool

import sync.arc
import modules.project.lsplogstore as native

pub const name = 'list_directory'

pub enum ToolKind {
	read
}

pub enum PollState {
	pending
	ready
}

pub struct Input implements IClone {
pub:
	path string
}

pub struct InputPoll {
pub:
	state  PollState
	values []Input
}

// An owned tool-input receiver; dropping it cancels a pending receive.
pub interface InputSource {
mut:
	poll_input() !InputPoll
}

pub struct RootEntry {
pub:
	present bool = true
	is_dir  bool
	display string
}

pub struct SkillEntry {
pub:
	display string
	is_dir  bool
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id      u64
	path             string
	canonical_target ?string
}

pub struct Entry {
pub:
	path    string
	parent  string
	display string
	is_dir  bool
}

pub struct Snapshot {
pub:
	entries []Entry
	owners  []native.Entity
}

pub struct SettingsFlags {
pub:
	excluded     bool
	private_path bool
}

pub struct ResolveSkillRequest {
pub:
	project native.Entity @[required]
	path    string
}

pub struct CanonicalRootsRequest {
pub:
	project native.Entity @[required]
}

pub struct ListSkillRequest {
pub:
	project        native.Entity @[required]
	canonical_path string
}

pub struct AuthorizeRequest {
pub:
	event_stream     native.Entity @[required]
	tool_name        string
	input_path       string
	canonical_target string
}

pub type NativeRequest = ResolveSkillRequest
	| CanonicalRootsRequest
	| ListSkillRequest
	| AuthorizeRequest

pub struct PathValue {
pub:
	paths []string
}

pub struct RootsValue {
pub:
	roots []string
}

pub struct EntriesValue {
pub:
	entries []SkillEntry
}

pub struct UnitValue {}

pub type NativeValue = PathValue | RootsValue | EntriesValue | UnitValue

pub struct NativePoll {
pub:
	state PollState
	value NativeValue = UnitValue{}
}

// Required native project/GPUI/filesystem/settings/permission operations.
// Requests own their captures; native task destruction cancels pending work.
// A settings owner is the immutable settings selected at the listed directory,
// and path_flags applies those same captured settings to each child path.
pub interface Host {
mut:
	begin(request NativeRequest) native.Entity
	poll(request &native.Entity) !NativePoll
	root_entries(project &native.Entity) []RootEntry
	resolve_project_path(project &native.Entity, path &string, roots &[]string) !ProjectPath
	worktree(project &native.Entity, id u64) ?native.Entity
	snapshot(worktree &native.Entity) Snapshot
	global_settings() native.Entity
	worktree_settings(path &ProjectPath) native.Entity
	path_flags(settings &native.Entity, path &string) SettingsFlags
}

pub struct ListDirectoryTool {
pub:
	project native.Entity @[required]
}

pub fn new(project native.Entity) ListDirectoryTool {
	return ListDirectoryTool{ project: project }
}

pub fn kind() ToolKind { return .read }

pub fn (tool &ListDirectoryTool) initial_title(input ?Input) string {
	if parsed := input {
		path := markdown_inline_code(&parsed.path)
		return "List the ${path} directory's contents"
	}
	return 'List directory'
}

fn first_native['a](owners &'a []native.Entity) &'a native.Entity { return &(*owners)[0] }

fn native_at['a](owners &'a []native.Entity, index int) &'a native.Entity {
	return &(*owners)[index]
}

fn first_path['a](paths &'a []ProjectPath) &'a ProjectPath { return &(*paths)[0] }

fn first_snapshot['a](values &'a []Snapshot) &'a Snapshot { return &(*values)[0] }

// List the contents of a directory under the global skills tree, which
// is outside any worktree. Its native await is driven by Task.poll.
pub fn list_global_skill_directory(entries &[]SkillEntry, input_path &string) string {
	mut folders := []string{}
	mut files := []string{}
	for entry in entries {
		if entry.is_dir { folders << entry.display.clone() } else { files << entry.display.clone() }
	}
	folders.sort()
	files.sort()
	return format_directory_output(&folders, &files, input_path)
}

pub fn build_directory_output(project &native.Entity, path &ProjectPath, input_path &string, mut host Host) !string {
	mut worktrees := []native.Entity{}
	defer { worktrees = []native.Entity{} }
	worktrees << host.worktree(project, path.worktree_id) or { return error('${*input_path} is not in a known worktree') }
	mut settings := [host.global_settings(), host.worktree_settings(path)]
	defer { settings = []native.Entity{} }
	mut snapshots := [host.snapshot(first_native(&worktrees))]
	defer { snapshots = []Snapshot{} }
	snapshot := first_snapshot(&snapshots)
	validate_entry(snapshot, &path.path, input_path)!
	mut folders := []string{}
	mut files := []string{}
	for index in 0 .. snapshot.entries.len {
		entry := &snapshot.entries[index]
		if entry.parent != path.path { continue }
		// Skip private and excluded files and directories
		global := host.path_flags(native_at(&settings, 0), &entry.path)
		if global.private_path || global.excluded { continue }
		local := host.path_flags(native_at(&settings, 1), &entry.path)
		if local.excluded || local.private_path { continue }
		if entry.is_dir { folders << entry.display.clone() } else { files << entry.display.clone() }
	}
	return format_directory_output(&folders, &files, input_path)
}

fn validate_project_directory(project &native.Entity, path &ProjectPath, input_path &string, mut host Host) ! {
	mut worktrees := []native.Entity{}
	defer { worktrees = []native.Entity{} }
	worktrees << host.worktree(project, path.worktree_id) or { return error('${*input_path} is not in a known worktree') }
	mut settings := [host.global_settings()]
	defer { settings = []native.Entity{} }
	// Check settings exclusions synchronously
	global := host.path_flags(native_at(&settings, 0), &path.path)
	if global.excluded {
		return error("Cannot list directory because its path matches the user's global `file_scan_exclusions` setting: ${*input_path}")
	}
	if global.private_path {
		return error("Cannot list directory because its path matches the user's global `private_files` setting: ${*input_path}")
	}
	settings << host.worktree_settings(path)
	local := host.path_flags(native_at(&settings, 1), &path.path)
	if local.excluded {
		return error("Cannot list directory because its path matches the user's worktree `file_scan_exclusions` setting: ${*input_path}")
	}
	if local.private_path {
		return error("Cannot list directory because its path matches the user's worktree `private_paths` setting: ${*input_path}")
	}
	mut snapshots := [host.snapshot(first_native(&worktrees))]
	defer { snapshots = []Snapshot{} }
	validate_entry(first_snapshot(&snapshots), &path.path, input_path)!
}

enum Stage {
	input
	resolve_skill
	list_skill
	canonical_roots
	authorize
	finished
}

pub struct Task implements Owned, Drop {
mut:
	project      []native.Entity
	event_stream []native.Entity
	inputs       []InputSource
	request      []native.Entity
	path         []ProjectPath
	input_path   string
	stage        Stage
	done         bool
	failure      ?string
	output       string
}

// The Rust spawned closure owns the project clone, receiver and event stream.
// Constructing the V task does not receive input or start native I/O.
pub fn run(tool arc.Arc[ListDirectoryTool], input InputSource, event_stream native.Entity) Task {
	mut owners := [tool]
	defer { owners = []arc.Arc[ListDirectoryTool]{} }
	return Task{ project: [owners[0].get().project.clone()], event_stream: [event_stream], inputs: [input] }
}

fn (mut task Task) release_captures() {
	task.request = []native.Entity{}
	task.inputs = []InputSource{}
	task.project = []native.Entity{}
	task.event_stream = []native.Entity{}
	task.path = []ProjectPath{}
	task.input_path = ''
}

fn (mut task Task) drop() {
	task.release_captures()
	task.failure = none
	task.output = ''
}

pub fn (task &Task) completed() bool { return task.done }

pub fn (mut task Task) cancel() {
	task.failure = 'directory listing cancelled'
	task.done = true
	task.stage = .finished
	task.release_captures()
}

fn (mut task Task) finish(output string) PollState {
	task.output = output
	task.done = true
	task.stage = .finished
	task.release_captures()
	return .ready
}

pub fn (mut task Task) poll(mut host Host) !PollState {
	return task.poll_inner(mut host) or {
		task.failure = err.msg().clone()
		task.done = true
		task.stage = .finished
		task.release_captures()
		return err
	}
}

fn request_path(result NativePoll) ![]string {
	match result.value {
		PathValue { return result.value.paths.clone() }
		else { return error('global skill resolver returned an unexpected response') }
	}
}

fn request_roots(result NativePoll) ![]string {
	match result.value {
		RootsValue { return result.value.roots.clone() }
		else { return error('canonical root resolver returned an unexpected response') }
	}
}

fn format_entries(result NativePoll, input_path &string) !string {
	match result.value {
		EntriesValue {
			return list_global_skill_directory(&result.value.entries, input_path)
		}
		else { return error('global skill listing returned an unexpected response') }
	}
}

fn authorization_target(paths &[]ProjectPath) ?string {
	if target := (*paths)[0].canonical_target { return target.clone() }
	return none
}

fn recorded_failure(task &Task) ?string {
	if message := task.failure { return message.clone() }
	return none
}

fn (mut task Task) poll_inner(mut host Host) !PollState {
	if task.done {
		if message := recorded_failure(task) { return error(message) }
		return .ready
	}
	for {
		match task.stage {
			.input {
				result := task.inputs[0].poll_input()!
				if result.state == .pending { return .pending }
				if result.values.len != 1 {
					return error('tool input receiver returned an invalid input count')
				}
				task.input_path = result.values[0].path.clone()
				task.inputs = []InputSource{}
				// Sometimes models will return these even though we tell it to give a path and not a glob.
				// When this happens, just list the root worktree directories.
				if task.input_path in ['.', '', './', '*'] {
					roots := host.root_entries(first_native(&task.project))
					mut paths := []string{}
					for root in roots {
						if root.present && root.is_dir { paths << root.display.clone() }
					}
					return task.finish(paths.join('\n'))
				}
				// Fast path: a global skill resource lives outside any worktree, so
				// standard project-path resolution would refuse it. If the path
				// expands and resolves under the global skills tree, list it directly.
				task.request = [host.begin(ResolveSkillRequest{ project: task.project[0].clone(), path: task.input_path.clone() })]
				task.stage = .resolve_skill
			}
			.resolve_skill {
				result := host.poll(first_native(&task.request))!
				if result.state == .pending { return .pending }
				paths := request_path(result)!
				task.request = []native.Entity{}
				if paths.len > 1 { return error('global skill resolver returned multiple paths') }
				if paths.len == 1 {
					task.request = [host.begin(ListSkillRequest{ project: task.project[0].clone(), canonical_path: paths[0].clone() })]
					task.stage = .list_skill
				} else {
					task.request = [host.begin(CanonicalRootsRequest{ project: task.project[0].clone() })]
					task.stage = .canonical_roots
				}
			}
			.list_skill {
				result := host.poll(first_native(&task.request))!
				if result.state == .pending { return .pending }
				return task.finish(format_entries(result, &task.input_path)!)
			}
			.canonical_roots {
				result := host.poll(first_native(&task.request))!
				if result.state == .pending { return .pending }
				roots := request_roots(result)!
				task.request = []native.Entity{}
				path := host.resolve_project_path(first_native(&task.project), &task.input_path, &roots)!
				task.path = [path]
				validate_project_directory(first_native(&task.project), first_path(&task.path), &task.input_path, mut host)!
				if target := authorization_target(&task.path) {
					task.request = [host.begin(AuthorizeRequest{ event_stream: task.event_stream[0].clone(), tool_name: name, input_path: task.input_path.clone(), canonical_target: target })]
					task.stage = .authorize
				} else {
					output := build_directory_output(first_native(&task.project), first_path(&task.path), &task.input_path, mut host)!
					return task.finish(output)
				}
			}
			.authorize {
				result := host.poll(first_native(&task.request))!
				if result.state == .pending { return .pending }
				if result.value !is UnitValue {
					return error('symlink authorization returned an unexpected response')
				}
				task.request = []native.Entity{}
				output := build_directory_output(first_native(&task.project), first_path(&task.path), &task.input_path, mut host)!
				return task.finish(output)
			}
			.finished { return .ready }
		}
	}
	return .pending
}

pub fn take_output(task Task) !string {
	mut owners := [task]
	defer { owners = []Task{} }
	if !owners[0].done { return error('directory listing is pending') }
	if message := owners[0].failure { return error(message.clone()) }
	return owners[0].output.clone()
}

fn validate_entry(snapshot &Snapshot, path &string, input_path &string) ! {
	for entry in snapshot.entries {
		if entry.path == *path {
			if !entry.is_dir { return error('${*input_path} is not a directory.') }
			return
		}
	}
	return error('Path not found: ${*input_path}')
}

fn format_directory_output(folders &[]string, files &[]string, input_path &string) string {
	mut output := ''
	if folders.len > 0 { output += '# Folders:\n' + folders.join('\n') + '\n' }
	if files.len > 0 { output += '\n# Files:\n' + files.join('\n') + '\n' }
	if output.len == 0 { return '${*input_path} is empty.\n' }
	return output
}

// Adapted from Zed util::markdown::MarkdownInlineCode (Apache-2.0),
// from pulldown-cmark-to-cmark 20.0.0 with Zed's whitespace modification.
// Unicode White_Space matches Rust char::is_whitespace.
fn markdown_inline_code(path &string) string {
	mut chars := []rune{}
	mut all_whitespace := true
	mut current := 0
	mut longest := 0
	for ch in path.runes() {
		is_space := ch in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2000,
			0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028,
			0x2029, 0x202f, 0x205f, 0x3000]
		if is_space {
			chars << rune(0x20)
			current = 0
		} else {
			chars << ch
			all_whitespace = false
			if ch == rune(0x60) {
				current++
				if current > longest {
					longest = current
				}
			} else {
				current = 0
			}
		}
	}
	text := chars.string()
	if all_whitespace {
		return '`' + text + '`'
	}
	fence := '`'.repeat(longest + 1)
	space := if text.starts_with('`') || text.ends_with('`')
		|| (text.starts_with(' ') && text.ends_with(' ')) {
		' '
	} else {
		''
	}
	return fence + space + text + space + fence
}
