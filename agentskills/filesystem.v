// SPDX-License-Identifier: GPL-3.0-or-later
module agentskills

import sync.arc

pub struct FileMetadata implements Copy {
pub:
	is_dir bool
	len    u64
}

pub struct MetadataLookup {
pub:
	value ?FileMetadata
}

pub struct DirectoryEntry implements IClone {
pub:
	path   string
	failed bool
}

pub enum PathEventKind {
	unknown
	created
	removed
	modified
}

pub struct PathEvent implements IClone {
pub:
	path string
	kind PathEventKind
}

pub struct FsResource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn (mut resource FsResource) drop() {
	if resource.id != 0 { resource.release(resource.id) }
}

pub struct WatchResource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn (mut resource WatchResource) drop() {
	if resource.id != 0 { resource.release(resource.id) }
}

// The watch and its event stream share one native owner. Dropping Watcher stops
// watching even when an early callback return terminates the loop.
pub struct Watcher implements Owned {
pub:
	resource   WatchResource
	add        fn (&WatchResource, &string) !   = missing_watch_add
	next_batch fn (&WatchResource) ?[]PathEvent = missing_watch_next
}

fn missing_watch_add(_ &WatchResource, _ &string) ! {
	return error('agentskills: connect FsWatcher.add')
}

fn missing_watch_next(_ &WatchResource) ?[]PathEvent {
	panic('agentskills: connect the filesystem watch event stream')
}

pub struct FsApi implements Copy {
pub:
	is_dir     fn (&FsResource, &string) bool              = missing_is_dir
	is_file    fn (&FsResource, &string) bool              = missing_is_file
	read_dir   fn (&FsResource, &string) ![]DirectoryEntry = missing_read_dir
	metadata   fn (&FsResource, &string) !MetadataLookup   = missing_metadata
	load       fn (&FsResource, &string) !string           = missing_load
	create_dir fn (&FsResource, &string) !                 = missing_create_dir
	write      fn (&FsResource, &string, &string) !        = missing_write
	watch      fn (&FsResource, &string, u64) Watcher      = missing_watch
}

// FsHandle clones retain the same resource instead of copying a native handle.
// Hosts must support concurrent borrowed calls, as required by Rust's Fs trait.
pub struct FsHandle implements IClone {
pub:
	resource arc.Arc[FsResource]
	api      FsApi
}

fn missing_is_dir(_ &FsResource, _ &string) bool {
	panic('agentskills: connect Fs.is_dir')
}

fn missing_is_file(_ &FsResource, _ &string) bool {
	panic('agentskills: connect Fs.is_file')
}

fn missing_read_dir(_ &FsResource, _ &string) ![]DirectoryEntry {
	return error('agentskills: connect Fs.read_dir')
}

fn missing_metadata(_ &FsResource, _ &string) !MetadataLookup {
	return error('agentskills: connect Fs.metadata')
}

fn missing_load(_ &FsResource, _ &string) !string {
	return error('agentskills: connect Fs.load')
}

fn missing_create_dir(_ &FsResource, _ &string) ! {
	return error('agentskills: connect Fs.create_dir')
}

fn missing_write(_ &FsResource, _ &string, _ &string) ! {
	return error('agentskills: connect Fs.write')
}

fn missing_watch(_ &FsResource, _ &string, _ u64) Watcher {
	panic('agentskills: connect Fs.watch')
}

// A tagged result keeps the Rust Vec<Result<Skill, SkillLoadError>> shape:
// each result has exactly one initialized variant, including its owned path.
pub struct SkillResult implements IClone {
	skill   ?Skill
	failure ?SkillLoadError
}

fn result_error(path &string, message string) SkillResult {
	return SkillResult{ failure: SkillLoadError{ path: path.clone(), message: message } }
}

// Borrow the container and return an independent owner. Direct option payload
// extraction from a copied array-loop binding triggers duplicate cleanup in
// the current V compiler; these accessors keep that operation inside a borrow.
pub fn (result &SkillResult) skill_clone() ?Skill {
	if skill := result.skill { return skill.clone() }
	return none
}

pub fn (result &SkillResult) failure_clone() ?SkillLoadError {
	if failure := result.failure { return failure.clone() }
	return none
}

pub fn (result &SkillResult) path() string {
	if skill := result.skill { return skill.skill_file_path.clone() }
	if failure := result.failure { return failure.path.clone() }
	panic('agentskills: invalid empty SkillResult')
}

pub fn load_skill_frontmatter(fs FsHandle, path string, source SkillSource,
	codec YamlCodec) SkillResult {
	metadata := fs.api.metadata(fs.resource.get(), &path) or {
		return result_error(&path, 'Failed to read SKILL.md metadata: ${err.msg()}')
	}
	if item := metadata.value {
		if item.len > u64(max_skill_file_size) {
			return result_error(&path, 'SKILL.md file exceeds maximum size of 100KB')
		}
	}
	content := fs.api.load(fs.resource.get(), &path) or {
		return result_error(&path, 'Failed to read file: ${err.msg()}')
	}
	skill := parse_skill_frontmatter(&path, &content, source, &codec) or {
		return result_error(&path, err.msg())
	}
	return SkillResult{ skill: skill }
}

fn discover_entry(fs FsHandle, path string) ?string {
	metadata := fs.api.metadata(fs.resource.get(), &path) or { return none }
	item := metadata.value or { return none }
	if !item.is_dir { return none }
	file := join_path(&path, &skill_file_name)
	if !fs.api.is_file(fs.resource.get(), &file) { return none }
	return file
}

struct DiscoveryResult {
	path ?string
}

fn discover_into(fs FsHandle, path string, output chan DiscoveryResult) {
	output <- DiscoveryResult{ path: discover_entry(fs, path) }
}

fn load_into(fs FsHandle, path string, source SkillSource, codec YamlCodec, output chan SkillResult) {
	output <- load_skill_frontmatter(fs, path, source, codec)
}

pub fn find_skill_files(fs &FsHandle, directory &string) []string {
	entries := fs.api.read_dir(fs.resource.get(), directory) or { return []string{} }
	mut entry_paths := []string{}
	for entry in entries {
		if !entry.failed { entry_paths << entry.path.clone() }
	}
	mut found := []string{}
	for offset := 0; offset < entry_paths.len; offset += skill_io_concurrency {
		mut workers := []thread{}
		output := chan DiscoveryResult{cap: skill_io_concurrency}
		end := if offset + skill_io_concurrency < entry_paths.len {
			offset + skill_io_concurrency
		} else {
			entry_paths.len
		}
		for i in offset .. end {
			workers << spawn discover_into(fs.clone(), entry_paths[i].clone(), output)
		}
		for _ in offset .. end {
			result := <-output
			if path := result.path { found << path }
		}
		for worker in workers { worker.wait() }
		output.close()
	}
	return found
}

pub fn load_skills_from_directory(fs &FsHandle, directory &string,
	source SkillSource, codec &YamlCodec) []SkillResult {
	if !fs.api.is_dir(fs.resource.get(), directory) { return []SkillResult{} }
	files := find_skill_files(fs, directory)
	mut results := []SkillResult{cap: files.len}
	for offset := 0; offset < files.len; offset += skill_io_concurrency {
		mut workers := []thread{}
		output := chan SkillResult{cap: skill_io_concurrency}
		end := if offset + skill_io_concurrency < files.len {
			offset + skill_io_concurrency
		} else {
			files.len
		}
		for i in offset .. end {
			workers << spawn load_into(fs.clone(), files[i].clone(), source.clone(), *codec, output)
		}
		for _ in offset .. end { results << <-output }
		for worker in workers { worker.wait() }
		output.close()
	}
	// Match source path ordering regardless of completion or read_dir order.
	results.sort_with_compare(fn (a &SkillResult, b &SkillResult) int {
		left := a.path()
		right := b.path()
		return path_compare(&left, &right)
	})
	return results
}

pub fn read_skill_body(fs &FsHandle, path &string, codec &YamlCodec) !string {
	content := fs.api.load(fs.resource.get(), path) or {
		return SkillLoadError{ path: path.clone(), message: 'Failed to read file: ${err.msg()}' }
	}
	return read_skill_body_from_content(path, &content, codec)
}

pub struct ChangeCallback implements Owned {
pub:
	context HookResource
	call    fn (&HookResource) bool = missing_change_callback
}

fn missing_change_callback(_ &HookResource) bool {
	panic('agentskills: connect the skills-changed callback')
}

pub fn watch_skills_dir(fs FsHandle, skills_dir string, callback ChangeCallback) bool {
	watcher := fs.api.watch(fs.resource.get(), &skills_dir, 500)
	if entries := fs.api.read_dir(fs.resource.get(), &skills_dir) {
		for entry in entries {
			if entry.failed { continue }
			metadata := fs.api.metadata(fs.resource.get(), &entry.path) or { continue }
			if item := metadata.value {
				if item.is_dir { watcher.add(&watcher.resource, &entry.path) or {} }
			}
		}
	}
	for {
		events := watcher.next_batch(&watcher.resource) or { break }
		mut root_removed := false
		for event in events {
			if event.kind == .created {
				if parent := parent_path(&event.path) {
					if path_equal(&parent, &skills_dir) && fs.api.is_dir(fs.resource.get(), &event.path) {
						watcher.add(&watcher.resource, &event.path) or {}
					}
				}
			}
			if path_equal(&event.path, &skills_dir) && event.kind == .removed {
				root_removed = true
			}
		}
		if !callback.call(&callback.context) { return false }
		if root_removed { return true }
	}
	return false
}

pub fn existing_skill_path_error(name &string, skill_dir &string, is_dir bool) string {
	if is_dir {
		return 'A skill named "${*name}" already exists at ${*skill_dir}. Pick a different name.'
	}
	return 'A file (not a skill directory) already exists at ${*skill_dir}. Delete it or pick a different skill name.'
}

pub fn write_skill_to_disk(fs &FsHandle, skills_dir &string, name &string,
	description &string, body &string, disable_model_invocation bool,
	codec &YamlCodec) !string {
	skill_dir := join_path(skills_dir, name)
	metadata := fs.api.metadata(fs.resource.get(), &skill_dir) or {
		return error('failed to check whether ${skill_dir} already exists: ${err.msg()}')
	}
	if item := metadata.value {
		return error(existing_skill_path_error(name, &skill_dir, item.is_dir))
	}
	content := format_skill_file(name, description, body, disable_model_invocation, codec)!
	fs.api.create_dir(fs.resource.get(), &skill_dir) or {
		return error('failed to create skill directory ${skill_dir}: ${err.msg()}')
	}
	file := join_path(&skill_dir, &skill_file_name)
	fs.api.write(fs.resource.get(), &file, &content) or {
		return error('failed to write ${file}: ${err.msg()}')
	}
	return file
}
