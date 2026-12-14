// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import modules.project.gitstore

pub const delta_checkout_marker = 'delta/copy-baseline'
pub const objects_alternates = 'objects/info/alternates'

// V represents Result<Option<T>> with an explicit owning value wrapper.
pub struct OptionalValue[T] implements IClone {
pub:
	value ?T
}

// Native filesystem adapters preserve NotFound as a typed IError. Other I/O
// failures must not be converted to a missing optional file.
pub enum FsIoErrorKind {
	other
	not_found
	interrupted
}

pub struct FsIoError {
pub:
	kind   FsIoErrorKind
	detail string
}

pub fn (failure FsIoError) msg() string { return failure.detail.clone() }

pub fn (failure FsIoError) code() int { return int(failure.kind) }

pub struct DeltaSourceChange implements IClone {
pub:
	replaced bool
	source   ?string
}

pub struct KnownRepositoryPaths implements IClone {
pub:
	common_dir        string
	source_common_dir ?string
}

fn git_debug(fs &FsBridge, message string) {
	fs.call(FsRequest{ operation: .log_debug, text: message }) or {}
}

fn git_error(fs &FsBridge, message string) {
	fs.call(FsRequest{ operation: .log_error, text: message }) or {}
}

// Register the reftable directory and every directory below refs. Native
// recursive watchers may deduplicate the extra registrations.
pub fn watch_git_dir_subdirectories(git_dir_abs_path string, fs &FsBridge, watcher Watcher) {
	reftable := fs.style.join(git_dir_abs_path.clone(), 'reftable')
	if fs.is_dir(reftable.clone()) {
		watcher.add(reftable, fs) or { git_error(fs, 'failed to add reftable directory to watcher: ${err}') }
	}
	watch_dir_tree(fs.style.join(git_dir_abs_path.clone(), 'refs'), fs, watcher)
}

pub fn watch_delta_source_inputs(common_dir_abs_path string, fs &FsBridge, watcher Watcher) ! {
	if !may_be_delta_clone_with_style(common_dir_abs_path.clone(), fs.style) { return }
	mut first_error := ''
	for input_path in [objects_alternates, delta_checkout_marker] {
		mut input_dir := common_dir_abs_path.clone()
		parent := gitstore.PathStyle.posix.parent(input_path) or { '' }
		for component in parent.split('/') {
			if component.len == 0 { continue }
			input_dir = fs.style.join(input_dir.clone(), component)
			if !fs.is_dir(input_dir.clone()) { break }
			// Result::and retains the first error, but evaluates every add.
			watcher.add(input_dir.clone(), fs) or {
				if first_error.len == 0 {
					first_error = 'failed to add checkout source directory to watcher: ${err}'
				}
			}
		}
	}
	if first_error.len > 0 { return error(first_error) }
}

pub fn watch_dir_tree(root_abs_path string, fs &FsBridge, watcher Watcher) {
	mut directories := [root_abs_path.clone()]
	for directories.len > 0 {
		directory := directories.pop()
		if !fs.is_dir(directory.clone()) { continue }
		// Watch before enumeration, closing the creation/enumeration race.
		watcher.add(directory.clone(), fs) or { git_error(fs, 'failed to watch directory ${directory}: ${err}') }
		children := fs.read_dir(directory) or {
			git_error(fs, err.msg())
			continue
		}
		for child in children {
			if child.failure.len > 0 {
				git_error(fs, child.failure)
				continue
			}
			if fs.is_dir(child.path) { directories << child.path.clone() }
		}
	}
}

pub fn is_dot_git(path string, fs &FsBridge) bool {
	if fs.style.file_name(path.clone()) == ?string('.git') { return true }
	// A bare repository has regular config and HEAD files; HEAD can also be
	// a dangling symbolic reference when the target lives only in packed-refs.
	return fs.is_file(fs.style.join(path.clone(), 'config')) && is_file_or_symlink(fs.style.join(path, 'HEAD'), fs)
}

pub fn is_file_or_symlink(path string, fs &FsBridge) bool {
	if fs.is_file(path.clone()) { return true }
	fs.call(FsRequest{ operation: .read_link, path: path }) or { return false }
	return true
}

fn git_trim_space(text string) string {
	// Rust str::trim recognizes Unicode White_Space, not just ASCII space.
	runes := text.runes()
	mut first := 0
	mut last := runes.len
	for first < last && git_whitespace(runes[first]) { first++ }
	for last > first && git_whitespace(runes[last - 1]) { last-- }
	return runes[first..last].string()
}

fn git_whitespace(value rune) bool {
	return (value >= 0x0009 && value <= 0x000d) || value == 0x0020 || value == 0x0085
		|| value == 0x00a0 || value == 0x1680 || (value >= 0x2000 && value <= 0x200a)
		|| value == 0x2028 || value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}

pub fn parse_gitfile(content string) !string {
	if !content.starts_with('gitdir:') { return error('parsing gitfile content ${content}') }
	return git_trim_space(content[7..])
}

fn absolute_native_path(path string, style gitstore.PathStyle) bool {
	return style.is_absolute(path)
}

pub fn resolve_gitfile_path(dot_git_abs_path string, gitfile_path string, style gitstore.PathStyle) string {
	if absolute_native_path(gitfile_path.clone(), style) { return gitfile_path.clone() }
	return style.join(style.parent(dot_git_abs_path.clone()) or { '' }, gitfile_path)
}

pub fn resolve_commondir_path(repository_dir_abs_path string, content string, style gitstore.PathStyle) string {
	path := git_trim_space(content)
	if absolute_native_path(path.clone(), style) { return path }
	return style.join(repository_dir_abs_path, path)
}

pub fn discover_root_repo_common_dir(root_abs_path string, fs &FsBridge) ?string {
	paths := discover_root_git_paths(root_abs_path, fs) or { return none }
	return paths.common_dir.clone()
}

pub fn is_submodule_git_dir(git_dir string) bool {
	return is_submodule_git_dir_with_style(git_dir, gitstore.PathStyle.local())
}

fn is_submodule_git_dir_with_style(git_dir string, style gitstore.PathStyle) bool {
	mut current := git_dir.clone()
	for {
		parent := style.parent(current.clone()) or { return false }
		if style.file_name(current.clone()) == ?string('modules') {
			if name := style.file_name(parent.clone()) {
				if name.ends_with('.git') { return true }
			}
		}
		current = parent.clone()
	}
	return false
}

pub fn discover_delta_source_common_dir(common_dir_abs_path string, fs &FsBridge) !OptionalValue[string] {
	return read_delta_source_common_dir(common_dir_abs_path.clone(), fs) or {
		return error('discovering the Delta source of ${common_dir_abs_path}: ${err}')
	}
}

pub fn read_delta_source_common_dir(common_dir_abs_path string, fs &FsBridge) !OptionalValue[string] {
	if !is_delta_clone(common_dir_abs_path.clone(), fs)! { return OptionalValue[string]{} }
	alternates_path := fs.style.join(common_dir_abs_path, objects_alternates)
	maybe_alternates := load_bytes_if_exists(alternates_path.clone(), fs)!
	alternates := maybe_alternates.value or { return OptionalValue[string]{} }
	mut end := 0
	for end < alternates.len && alternates[end] != `\n` { end++ }
	first := alternates[..end].clone()
	if utf8_prefix_length(&first, true) != first.len {
		git_debug(fs, 'ignoring the first alternate in ${alternates_path}: invalid UTF-8')
		return OptionalValue[string]{}
	}
	first_alternate := first.bytestr().trim_right('\r')
	source := alternate_source_common_dir_with_style(first_alternate, fs.style) or { return OptionalValue[string]{} }
	canonical := canonicalize_existing_prefix(source, fs)!
	if is_submodule_git_dir_with_style(canonical.clone(), fs.style) || is_delta_clone(canonical.clone(), fs)! {
		return OptionalValue[string]{}
	}
	return OptionalValue[string]{ value: canonical }
}

pub fn discover_root_repo_metadata(root_abs_path string, fs &FsBridge) ?RootRepoMetadata {
	paths := discover_root_git_paths(root_abs_path, fs) or { return none }
	source := discover_delta_source_common_dir(paths.common_dir.clone(), fs) or {
		git_error(fs, err.msg())
		OptionalValue[string]{}
	}
	return RootRepoMetadata{
		repository_dir:     paths.git_dir
		common_dir:         paths.common_dir
		is_linked_worktree: !paths_component_equal(paths.git_dir.clone(), paths.common_dir.clone(), fs.style)
		source_common_dir:  source.value
	}
}

pub fn discover_confirmed_root_repo_metadata(root_abs_path string, fs &FsBridge) ?RootRepoMetadata {
	result := read_root_repo_metadata(root_abs_path, fs) or { return none }
	return result.value
}

pub fn read_root_repo_metadata(root_abs_path string, fs &FsBridge) !OptionalValue[RootRepoMetadata] {
	dot_git := fs.style.join(root_abs_path, '.git')
	maybe_metadata := fs.metadata(dot_git.clone())!
	metadata := maybe_metadata.value or { return OptionalValue[RootRepoMetadata]{} }
	mut repository := dot_git.clone()
	mut common := dot_git.clone()
	if !metadata.is_dir {
		if !fs.is_file(dot_git.clone()) { return error('${dot_git} is not a regular file') }
		gitfile := fs.load(dot_git.clone())!
		parsed := parse_gitfile(gitfile)!
		repository = fs.canonicalize(resolve_gitfile_path(dot_git, parsed, fs.style))!
		commondir := if is_submodule_git_dir_with_style(repository.clone(), fs.style) {
			OptionalValue[[]u8]{}
		} else {
			load_bytes_if_exists(fs.style.join(repository.clone(), 'commondir'), fs)!
		}
		if bytes := commondir.value {
			if utf8_prefix_length(&bytes, true) != bytes.len {
				return error('invalid UTF-8 in commondir')
			}
			common = fs.canonicalize(resolve_commondir_path(repository.clone(), bytes.bytestr(), fs.style))!
		} else {
			common = repository.clone()
		}
	}
	source := discover_delta_source_common_dir(common.clone(), fs)!
	return OptionalValue[RootRepoMetadata]{
		value: RootRepoMetadata{
			repository_dir:     repository.clone()
			common_dir:         common.clone()
			is_linked_worktree: !paths_component_equal(repository.clone(), common.clone(), fs.style)
			source_common_dir:  source.value
		}
	}
}

pub fn discover_root_git_paths(root_abs_path string, fs &FsBridge) ?GitPaths {
	dot_git := fs.style.join(root_abs_path, '.git')
	metadata := fs.metadata(dot_git.clone()) or { return none }
	if metadata.value == none { return none }
	return discover_git_paths(dot_git, fs)
}

pub fn delta_source_input_changed(snapshot LocalSnapshot, common_dir_abs_path string, path_in_git_dir string, fs &FsBridge, watcher Watcher) bool {
	if !may_be_delta_clone_with_style(common_dir_abs_path.clone(), fs.style) { return false }
	mut current := objects_alternates.clone()
	mut matches := false
	for {
		if paths_component_equal(current.clone(), path_in_git_dir, fs.style) {
			matches = true
			break
		}
		current = fs.style.parent(current) or { break }
	}
	if !matches { return false }
	repository := snapshot.local_repo_for_work_directory_path('') or { return false }
	if !sanitized_paths_equal(repository.common_dir_abs_path.clone(), common_dir_abs_path.clone(), fs) {
		return false
	}
	change := discover_delta_source_change(common_dir_abs_path, repository.source_common_dir_abs_path, fs, watcher)
	return change.replaced
}

fn paths_component_equal(left string, right string, style gitstore.PathStyle) bool {
	return style.starts_with(left.clone(), right.clone()) && style.starts_with(right, left)
}

fn sanitized_paths_equal(left string, right string, fs &FsBridge) bool {
	if fs.style == .posix { return paths_component_equal(left, right, fs.style) }
	// The sibling SanitizedPath helper uses dunce::simplified. Its conditional
	// handling of verbatim, reserved and device paths belongs to the native
	// helper; blindly stripping the Windows prefix changes path identity.
	reply := fs.call(FsRequest{ operation: .sanitized_paths_equal, path: left, other_path: right }) or {
		panic('native SanitizedPath comparison unavailable: ${err}')
	}
	return reply.flag
}

pub fn source_common_dir_after_failed_discovery(existing_repository ?KnownRepositoryPaths, root_repository ?KnownRepositoryPaths, common_dir_abs_path string) ?string {
	known := if value := existing_repository {
		value.clone()
	} else {
		root_repository or { return none }
	}
	if !paths_component_equal(known.common_dir.clone(), common_dir_abs_path, gitstore.PathStyle.local()) {
		return none
	}
	return known.source_common_dir
}

pub fn discover_delta_source_change(common_dir_abs_path string, known_source ?string, fs &FsBridge, watcher Watcher) DeltaSourceChange {
	watch_delta_source_inputs(common_dir_abs_path.clone(), fs, watcher) or { git_debug(fs, err.msg()) }
	result := discover_delta_source_common_dir(common_dir_abs_path, fs) or {
		git_debug(fs, err.msg())
		return DeltaSourceChange{}
	}
	source := result.value
	if !optional_paths_equal(source, known_source, fs.style) {
		return DeltaSourceChange{ replaced: true, source: source }
	}
	return DeltaSourceChange{}
}

fn optional_paths_equal(left ?string, right ?string, style gitstore.PathStyle) bool {
	if first := left {
		if second := right { return paths_component_equal(first, second, style) }
		return false
	}
	return right == none
}

pub fn may_be_delta_clone(common_dir_abs_path string) bool {
	return may_be_delta_clone_with_style(common_dir_abs_path.clone(), gitstore.PathStyle.local())
}

fn may_be_delta_clone_with_style(common_dir_abs_path string, style gitstore.PathStyle) bool {
	return style.file_name(common_dir_abs_path.clone()) != ?string('.git') && !is_submodule_git_dir_with_style(common_dir_abs_path, style)
}

pub fn is_delta_clone(common_dir_abs_path string, fs &FsBridge) !bool {
	if !may_be_delta_clone_with_style(common_dir_abs_path.clone(), fs.style) { return false }
	metadata := fs.metadata(fs.style.join(common_dir_abs_path, delta_checkout_marker))!
	return metadata.value != none
}

pub fn alternate_source_common_dir(alternate string) ?string {
	return alternate_source_common_dir_with_style(alternate, gitstore.PathStyle.local())
}

fn alternate_source_common_dir_with_style(alternate string, style gitstore.PathStyle) ?string {
	if !absolute_native_path(alternate.clone(), style) || style.file_name(alternate.clone()) != ?string('objects') {
		return none
	}
	return style.parent(alternate)
}

pub fn canonicalize_existing_prefix(abs_path string, fs &FsBridge) !string {
	mut ancestor := abs_path.clone()
	for {
		metadata := fs.metadata(ancestor.clone())!
		if metadata.value != none {
			canonical := fs.canonicalize(ancestor.clone())!
			suffix := fs.style.strip_prefix(abs_path.clone(), ancestor.clone()) or { '' }
			return if suffix.len > 0 { fs.style.join(canonical.clone(), suffix) } else { canonical }
		}
		ancestor = fs.style.parent(ancestor) or { break }
	}
	return abs_path.clone()
}

pub fn load_bytes_if_exists(abs_path string, fs &FsBridge) !OptionalValue[[]u8] {
	metadata := fs.metadata(abs_path.clone()) or { OptionalValue[Metadata]{} }
	if metadata.value != none && !fs.is_file(abs_path.clone()) {
		if _ := fs.canonicalize(abs_path.clone()) {
			return error('${abs_path} is not a regular file')
		}
	}
	bytes := fs.load_bytes(abs_path) or {
		if err is FsIoError {
			if err.kind == .not_found { return OptionalValue[[]u8]{} }
		}
		return err
	}
	return OptionalValue[[]u8]{ value: bytes }
}

pub fn discover_git_paths(dot_git_abs_path string, fs &FsBridge) GitPaths {
	mut paths := GitPaths{ git_dir: dot_git_abs_path.clone(), common_dir: dot_git_abs_path.clone() }
	if !fs.is_file(dot_git_abs_path.clone()) { return paths }
	contents := fs.load(dot_git_abs_path.clone()) or { return paths }
	parsed := parse_gitfile(contents) or {
		git_error(fs, err.msg())
		return paths
	}
	path := resolve_gitfile_path(dot_git_abs_path, parsed, fs.style)
	repository := fs.canonicalize(path) or {
		git_error(fs, err.msg())
		return paths
	}
	paths.git_dir = repository.clone()
	paths.common_dir = repository.clone()
	commondir_path := fs.style.join(repository.clone(), 'commondir')
	if fs.is_file(commondir_path.clone()) {
		commondir := fs.load(commondir_path) or { return paths }
		canonical := fs.canonicalize(resolve_commondir_path(repository.clone(), commondir, fs.style)) or {
			git_error(fs, err.msg())
			return paths
		}
		paths.common_dir = canonical.clone()
	}
	return paths
}
