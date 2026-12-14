// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import modules.project.gitstore

pub enum NativeResourceKind {
	filesystem
	client
	watcher
	file_handle
	reader
	gitignore
	gitignore_builder
	path_matcher
	callback
}

pub struct NativeLease implements IClone {
pub:
	resource u64
	token    u64
	kind     NativeResourceKind
}

// An adapter implements this as an actual owning native reference. clone must
// retain the same native object; the implementation's Drop releases its own
// reference. NativeLease returned by lease() is borrowed from that owner.
pub interface NativeOwner {
	lease() NativeLease
	clone() NativeOwner
}

pub struct OwnedNativeResource {
pub:
	value ?NativeOwner
}

pub fn (resource &OwnedNativeResource) clone() OwnedNativeResource {
	if resource.value != none { return OwnedNativeResource{ value: resource.value.clone() } }
	return OwnedNativeResource{}
}

pub fn (resource &OwnedNativeResource) lease() !NativeLease {
	if resource.value != none {
		lease := resource.value.lease()
		if lease.token != 0 && lease.resource != 0 { return lease }
	}
	return error('native resource has no owning lease')
}

pub fn (resource &OwnedNativeResource) require_kind(kind NativeResourceKind) !NativeLease {
	lease := resource.lease()!
	if lease.kind != kind {
		return error('native resource has incorrect kind: ${lease.kind}, expected ${kind}')
	}
	return lease
}

pub enum FsOperation {
	sanitized_path
	log_error
	sanitized_paths_equal
	reader_encoding
	read_link
	read_byte_header
	yield_now
	log_debug
	metadata
	canonicalize
	load_bytes
	read_dir
	is_case_sensitive
	open_handle
	current_path
	requires_poll_watcher
	watch
	watch_add
	watch_remove
	create_dir
	write
	save
	remove_file
	remove_dir
	trash
	restore
	copy_recursive
	read_dir_items
	global_gitignore
	gitignore_builder
	gitignore_add_line
	gitignore_build
	open_sync
	read
	rewind
	decode_header
	detect_encoding
	decoding_reader
	encode_text
}

pub struct DirItem implements IClone {
pub mut:
	path         string
	is_directory bool
	failure      string
}

pub struct FsRequest implements IClone {
pub mut:
	operation            FsOperation
	resource             NativeLease
	path                 string
	other_path           string
	bytes                []u8
	text                 string
	recursive            bool
	ignore_if_not_exists bool
	overwrite            bool
	latency_ms           i64
	trash_id             string
	encoding             string
	has_bom              bool
	line_ending          LineEnding
	block_size           int
}

pub struct FsReply implements IClone {
pub mut:
	metadata         ?Metadata
	path             string
	bytes            []u8
	items            []DirItem
	flag             bool
	lease            ?NativeLease
	trash_id         string
	owned            OwnedNativeResource
	ignore           ?IgnoreRule
	encoding         string
	bom_encoding     ?string
	binary           bool
	unknown_encoding bool
	eof              bool
}

pub struct FsBridge {
	owner OwnedNativeResource
pub:
	resource       NativeLease
	style          gitstore.PathStyle
	execute        fn (FsRequest) !FsReply       = missing_fs
	retain_native  fn (NativeLease) !NativeLease = missing_retain
	release_native fn (NativeLease) !            = missing_release
}

// This owning implementation wraps the host-issued retain/release ABI. No
// numeric token is allocated by V: every clone asks the actual native owner.
struct BridgeNativeOwner implements Drop {
	value         NativeLease
	retain_value  fn (NativeLease) !NativeLease = missing_retain
	release_value fn (NativeLease) !            = missing_release
}

fn (owner &BridgeNativeOwner) lease() NativeLease { return owner.value }

fn (owner &BridgeNativeOwner) clone() NativeOwner {
	retained := owner.retain_value(owner.value) or { panic('native retain failed: ${err}') }
	if retained.token == 0 || retained.token == owner.value.token || retained.resource != owner.value.resource || retained.kind != owner.value.kind {
		panic('invalid native owning clone reply')
	}
	return BridgeNativeOwner{ value: retained, retain_value: owner.retain_value, release_value: owner.release_value }
}

fn (mut owner BridgeNativeOwner) drop() {
	owner.release_value(owner.value) or { panic('native owning reference release failed: ${err}') }
}

fn (bridge FsBridge) into_owned() FsBridge {
	if bridge.owner.value != none || bridge.resource.token == 0 { return bridge }
	return FsBridge{
		resource:       bridge.resource
		owner:          OwnedNativeResource{ value: BridgeNativeOwner{ value: bridge.resource, retain_value: bridge.retain_native, release_value: bridge.release_native } }
		style:          bridge.style
		execute:        bridge.execute
		retain_native:  bridge.retain_native
		release_native: bridge.release_native
	}
}

pub fn (bridge &FsBridge) clone() FsBridge {
	if bridge.resource.token == 0 {
		return FsBridge{ style: bridge.style, execute: bridge.execute, retain_native: bridge.retain_native, release_native: bridge.release_native }
	}
	owned := if bridge.owner.value != none {
		bridge.owner.clone()
	} else {
		retained := bridge.retain(bridge.resource) or { panic('filesystem owning clone failed: ${err}') }
		OwnedNativeResource{ value: BridgeNativeOwner{ value: retained, retain_value: bridge.retain_native, release_value: bridge.release_native } }
	}
	lease := owned.lease() or { panic(err.msg()) }
	return FsBridge{ resource: lease, owner: owned, style: bridge.style, execute: bridge.execute, retain_native: bridge.retain_native, release_native: bridge.release_native }
}

fn missing_fs(request FsRequest) !FsReply {
	return error('worktree filesystem adapter unavailable: ${request.operation}')
}

fn missing_retain(_ NativeLease) !NativeLease {
	return error('worktree native retain adapter unavailable')
}

fn missing_release(_ NativeLease) ! { return error('worktree native release adapter unavailable') }

pub fn (bridge &FsBridge) call(input FsRequest) !FsReply {
	mut request := input.clone()
	if request.resource.token == 0 { request.resource = bridge.resource }
	if request.resource.token == 0 {
		return error('native operation requires a live host-issued lease')
	}
	return bridge.execute(request)
}

pub fn (bridge &FsBridge) retain(lease NativeLease) !NativeLease {
	if lease.token == 0 { return error('cannot retain an empty native lease') }
	retained := bridge.retain_native(lease)!
	if retained.token == 0 || retained.token == lease.token || retained.resource != lease.resource || retained.kind != lease.kind {
		return error('invalid native retain reply')
	}
	return retained
}

pub fn (bridge &FsBridge) release(lease NativeLease) ! {
	// An owning bridge's own token is released by its NativeOwner Drop. All
	// other tokens, including explicit task captures/readers/watchers, are
	// released through the host immediately.
	if lease == bridge.resource && bridge.owner.value != none { return }
	if lease.token != 0 { bridge.release_native(lease)! }
}

pub fn (bridge &FsBridge) metadata(path string) !OptionalValue[Metadata] {
	reply := bridge.call(FsRequest{ operation: .metadata, path: path })!
	return OptionalValue[Metadata]{ value: reply.metadata }
}

pub fn (bridge &FsBridge) canonicalize(path string) !string {
	reply := bridge.call(FsRequest{ operation: .canonicalize, path: path })!
	return reply.path
}

pub fn (bridge &FsBridge) load_bytes(path string) ![]u8 {
	reply := bridge.call(FsRequest{ operation: .load_bytes, path: path })!
	return reply.bytes
}

pub fn (bridge &FsBridge) load(path string) !string {
	bytes := bridge.load_bytes(path.clone())!
	if utf8_prefix_length(bytes, true) != bytes.len { return error('invalid UTF-8 file: ${path}') }
	return bytes.bytestr()
}

pub fn (bridge &FsBridge) is_file(path string) bool {
	metadata := (bridge.metadata(path) or { return false }).value
	if value := metadata { return !value.is_dir && !value.is_fifo }
	return false
}

pub fn (bridge &FsBridge) is_dir(path string) bool {
	metadata := (bridge.metadata(path) or { return false }).value
	if value := metadata { return value.is_dir }
	return false
}

pub fn (bridge &FsBridge) read_dir(path string) ![]DirItem {
	reply := bridge.call(FsRequest{ operation: .read_dir, path: path })!
	return reply.items
}

pub struct Watcher implements IClone {
pub:
	lease        ?NativeLease
	null_watcher bool
}

pub struct NullWatcher {}

pub fn (_ &NullWatcher) add(_ string) ! {}

pub fn (_ &NullWatcher) remove(_ string) ! {}

pub fn (watcher &Watcher) add(path string, fs &FsBridge) ! {
	if watcher.null_watcher {
		NullWatcher{}.add(path)!
		return
	}
	lease := watcher.lease or { return error('watcher is not initialized') }
	fs.call(FsRequest{ operation: .watch_add, resource: lease, path: path })!
}

pub fn (watcher &Watcher) remove(path string, fs &FsBridge) ! {
	if watcher.null_watcher {
		NullWatcher{}.remove(path)!
		return
	}
	lease := watcher.lease or { return error('watcher is not initialized') }
	fs.call(FsRequest{ operation: .watch_remove, resource: lease, path: path })!
}

pub fn (stack &IgnoreStack) is_abs_path_ignored(path string, is_dir bool) bool {
	style := gitstore.PathStyle.local()
	if is_dir && style.file_name(path.clone()) == ?string('.git') { return true }
	if stack.all_ignored { return true }
	for i := stack.rules.len - 1; i >= 0; i-- {
		rule := stack.rules[i].clone()
		mut matched_path := path.clone()
		match rule.kind {
			.global {
				if root := stack.global_ignore_root {
					relative := style.strip_prefix(path.clone(), root) or { return false }
					matched_path = style.join(rule.root.clone(), relative)
				}
			}
			.repo_exclude {
				if !style.starts_with(path.clone(), rule.root.clone()) { continue }
			}
			.gitignore {
				matched_path = style.strip_prefix(path.clone(), rule.root.clone()) or { panic('Gitignore base is not an ancestor of the matched path') }
			}
		}
		lease := rule.owner.require_kind(.gitignore) or { panic('Gitignore matcher has no owning native reference: ${err}') }
		matched := rule.match_path(lease.resource, matched_path, is_dir)
		if matched != 0 { return matched > 0 }
	}
	return false
}

pub fn (stack &IgnoreStack) append(kind IgnoreKind, rule IgnoreRule) IgnoreStack {
	mut result := stack.clone()
	mut value := rule.clone()
	value.kind = kind
	result.rules << value
	return result
}

pub fn ignore_stack_none() IgnoreStack { return IgnoreStack{} }

pub fn ignore_stack_all() IgnoreStack { return IgnoreStack{ all_ignored: true } }

pub fn ignore_stack_global(rule IgnoreRule) IgnoreStack {
	return IgnoreStack{}.append(.global, rule)
}

pub fn build_gitignore(path string, fs &FsBridge) !IgnoreRule {
	return build_gitignore_with_root(path.clone(), fs.style.parent(path.clone()) or { '/' }, fs)
}

pub fn build_gitignore_with_root(path string, root string, fs &FsBridge) !IgnoreRule {
	if !fs.is_file(path.clone()) { return error('not a regular file: ${path}') }
	content := fs.load(path.clone()) or { return error('failed to load gitignore file at ${path}: ${err}') }
	created := fs.call(FsRequest{ operation: .gitignore_builder, path: root.clone() })!
	builder := created.lease or { return error('gitignore builder returned no native lease') }
	if builder.kind != .gitignore_builder || builder.token == 0 {
		return error('invalid gitignore builder lease')
	}
	defer { fs.release(builder) or { panic('failed to release gitignore builder: ${err}') } }
	// Rust str::lines omits the trailing empty line and removes CR only when it
	// precedes LF; a lone final CR is part of the line passed to the builder.
	mut start := 0
	for i, byte in content.bytes() {
		if byte != `\n` { continue }
		end := if i > start && content[i - 1] == `\r` { i - 1 } else { i }
		fs.call(FsRequest{ operation: .gitignore_add_line, resource: builder, path: path.clone(), text: content[start..end].clone() })!
		start = i + 1
	}
	if start < content.len {
		fs.call(FsRequest{ operation: .gitignore_add_line, resource: builder, path: path.clone(), text: content[start..].clone() })!
	}
	reply := fs.call(FsRequest{ operation: .gitignore_build, resource: builder })!
	mut rule := reply.ignore or { return error('gitignore compiler returned no rule') }
	lease := rule.owner.require_kind(.gitignore)!
	rule.native_id = lease.resource
	rule.root = root.clone()
	return rule
}

pub fn (mut snapshot LocalSnapshot) insert_entry(input Entry, fs &FsBridge) Entry {
	mut entry := input.clone()
	if entry.is_file() && path_name(entry.path) == '.gitignore' {
		abs_path := snapshot.snapshot.absolutize(entry.path)
		if rule := build_gitignore(abs_path, fs) {
			parent := fs.style.parent(abs_path) or { '' }
			snapshot.ignores_by_parent_abs_path[parent] = IgnoreRecord{ rule: rule, needs_update: true }
		} else {
			snapshot.snapshot.logs << 'error loading .gitignore ${entry.path}: ${err}'
		}
	}
	if old := snapshot.snapshot.entries_by_path[entry.path] {
		if entry.kind == .pending_dir { entry.kind = old.kind }
		if old.id != entry.id { snapshot.snapshot.entries_by_id.delete(old.id.value) }
	}
	snapshot.snapshot.entries_by_path[entry.path] = entry.clone()
	snapshot.snapshot.entries_by_id[entry.id.value] = PathEntry{ id: entry.id, path: entry.path, scan_id: snapshot.snapshot.current_scan_id }
	return entry
}

pub fn (snapshot &LocalSnapshot) ignore_stack_for_abs_path(path string, is_dir bool, fs &FsBridge) IgnoreStack {
	mut new_ignores := []IgnoreRecord{}
	mut parent_paths := []string{}
	mut excludes := []IgnoreRule{}
	mut repo_root := ?string(none)
	mut ancestor := path.clone()
	mut index := 0
	for {
		if index > 0 {
			new_ignores << snapshot.ignores_by_parent_abs_path[ancestor] or { IgnoreRecord{} }
			parent_paths << ancestor.clone()
		}
		if exclude := snapshot.repo_exclude_by_work_dir_abs_path[ancestor] {
			excludes << exclude.rule.clone()
		}
		metadata := (fs.metadata(fs.style.join(ancestor.clone(), '.git')) or { OptionalValue[Metadata]{} }).value
		if metadata != none {
			if repo_root == none { repo_root = ancestor.clone() }
			if fs.style.starts_with(snapshot.snapshot.root_path.clone(), ancestor.clone()) { break }
		}
		ancestor = fs.style.parent(ancestor.clone()) or { break }
		index++
	}
	mut stack := if rule := snapshot.global_gitignore {
		ignore_stack_global(rule)
	} else {
		ignore_stack_none()
	}
	for i := excludes.len - 1; i >= 0; i-- { stack = stack.append(.repo_exclude, excludes[i]) }
	stack.repo_root = repo_root
	stack.global_ignore_root = stack.clone().repo_root or { snapshot.snapshot.root_path.clone() }
	mut ancestors := stack.clone()
	for i := new_ignores.len - 1; i >= 0; i-- {
		if ancestors.is_abs_path_ignored(parent_paths[i], true) {
			stack = ignore_stack_all()
			break
		}
		rule := new_ignores[i].rule
		if rule.native_id != 0 {
			ancestors = ancestors.append(.gitignore, rule.clone())
			stack = stack.append(.gitignore, rule)
		}
	}
	if stack.is_abs_path_ignored(path, is_dir) { stack = ignore_stack_all() }
	return stack
}
