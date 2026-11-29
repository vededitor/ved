// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

pub const max_concurrent_store_probes = 16

struct CompletedPath implements IClone {
	path  string
	order u64
	index int
}

struct CompletedCheckout implements IClone {
	checkout DeltaCheckout
	order    u64
	index    int
}

fn max_path_time(a u64, b u64) u64 { return if a > b { a } else { b } }

fn path_space(c rune) bool {
	return c in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680), rune(0x2028),
		rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (c >= rune(0x2000) && c <= rune(0x200a))
}

fn path_trim(text string, leading bool) string {
	runes := text.runes()
	mut begin := 0
	mut end := runes.len
	if leading {
		for begin < end && path_space(runes[begin]) { begin++ }
	}
	for end > begin && path_space(runes[end - 1]) { end-- }
	return runes[begin..end].string()
}

pub fn resolve_git_worktree_to_main_repo(path string, mut fs PathHost) PathQuery[string] {
	dot_git := PathStyle.local().join(path, '.git')
	metadata_query := path_native('fs.metadata', dot_git, mut fs)
	if !metadata_query.ready { return PathQuery[string]{ request_id: metadata_query.request_id } }
	metadata_result := metadata_query.value or { return PathQuery[string]{ ready: true } }
	if metadata_result.failure != none { return PathQuery[string]{ ready: true } }
	metadata := metadata_result.metadata or { return PathQuery[string]{ ready: true } }
	if metadata.is_dir { return PathQuery[string]{ ready: true } } // Normal repo.
	content_query := path_native('fs.load', dot_git, mut fs)
	if !content_query.ready { return PathQuery[string]{ request_id: content_query.request_id } }
	content := content_query.value or { return PathQuery[string]{ ready: true } }
	if content.failure != none || !content.text.starts_with('gitdir:') {
		return PathQuery[string]{ ready: true }
	}
	gitdir := PathStyle.local().join(path, path_trim(content.text[7..], true))
	gitdir_query := path_native('fs.canonicalize', gitdir, mut fs)
	if !gitdir_query.ready { return PathQuery[string]{ request_id: gitdir_query.request_id } }
	gitdir_result := gitdir_query.value or { return PathQuery[string]{ ready: true } }
	if gitdir_result.failure != none || is_submodule_git_dir(gitdir_result.text) {
		return PathQuery[string]{ ready: true }
	}
	common_query := path_native('fs.load', PathStyle.local().join(gitdir_result.text, 'commondir'), mut fs)
	if !common_query.ready { return PathQuery[string]{ request_id: common_query.request_id } }
	common := common_query.value or { return PathQuery[string]{ ready: true } }
	if common.failure != none { return PathQuery[string]{ ready: true } }
	canonical_query := path_native('fs.canonicalize', PathStyle.local().join(gitdir_result.text, path_trim(common.text, true)), mut fs)
	if !canonical_query.ready { return PathQuery[string]{ request_id: canonical_query.request_id } }
	canonical := canonical_query.value or { return PathQuery[string]{ ready: true } }
	if canonical.failure != none { return PathQuery[string]{ ready: true } }
	return PathQuery[string]{ ready: true, value: repo_identity_path(canonical.text, PathStyle.local()), completed_at: canonical.completed_at }
}

pub fn discover_root_repository_group_path(folder string, mut fs PathHost) PathQuery[string] {
	query := path_native('worktree.discover_confirmed_root_repo_metadata', folder, mut fs)
	if !query.ready { return PathQuery[string]{ request_id: query.request_id } }
	result := query.value or { return PathQuery[string]{ ready: true } }
	metadata := result.repository_metadata or { return PathQuery[string]{ ready: true } }
	if result.failure != none { return PathQuery[string]{ ready: true } }
	return PathQuery[string]{ ready: true, value: root_repository_group_path(folder, metadata.common_dir, metadata.is_linked_worktree, metadata.source_common_dir, PathStyle.local()), completed_at: result.completed_at }
}

pub fn is_plain_directory(path string, mut fs PathHost) PathQuery[bool] {
	link_query := path_native('fs.read_link', path, mut fs)
	if !link_query.ready { return PathQuery[bool]{ request_id: link_query.request_id } }
	link := link_query.value or { return PathQuery[bool]{ ready: true, value: false } }
	if link.failure == none {
		return PathQuery[bool]{ ready: true, value: false, completed_at: link.completed_at }
	}
	directory_query := path_native('fs.is_dir', path, mut fs)
	if !directory_query.ready { return PathQuery[bool]{ request_id: directory_query.request_id } }
	directory := directory_query.value or { return PathQuery[bool]{ ready: true, value: false } }
	return PathQuery[bool]{ ready: true, value: directory.flag, completed_at: max_path_time(link.completed_at, directory.completed_at) }
}

pub fn read_directory_paths(directory string, delta_names_only bool, mut fs PathHost) PathQuery[[]string] {
	dir_query := path_native('fs.is_dir', directory, mut fs)
	if !dir_query.ready { return PathQuery[[]string]{ request_id: dir_query.request_id } }
	dir := dir_query.value or { return PathQuery[[]string]{ ready: true, value: []string{} } }
	if !dir.flag {
		return PathQuery[[]string]{ ready: true, value: []string{}, completed_at: dir.completed_at }
	}
	entries_query := path_native('fs.read_dir', directory, mut fs)
	if !entries_query.ready { return PathQuery[[]string]{ request_id: entries_query.request_id } }
	entries := entries_query.value or { return PathQuery[[]string]{ ready: true, value: []string{} } }
	if failure := entries.failure {
		fs.logs << PathLog{ level: 'debug', message: 'reading Delta checkouts in ${directory}: ${failure}' }
		return PathQuery[[]string]{ ready: true, value: []string{}, completed_at: entries.completed_at }
	}
	mut result := []CompletedPath{}
	mut pending := u64(0)
	mut finished := max_path_time(dir.completed_at, entries.completed_at)
	mut running := 0
	for index, entry in entries.entries {
		if entry.failure != none { continue }
		if delta_names_only {
			name := PathStyle.local().file_name(entry.path) or { continue }
			if !is_delta_directory_name(name) { continue }
		}
		plain := is_plain_directory(entry.path, mut fs)
		if !plain.ready {
			if pending == 0 { pending = plain.request_id }
			running++
			if running >= max_concurrent_store_probes { break }
			continue
		}
		finished = max_path_time(finished, plain.completed_at)
		if plain.value or { false } {
			result << CompletedPath{ path: entry.path.clone(), order: plain.completed_at, index: index }
		}
	}
	if pending != 0 { return PathQuery[[]string]{ request_id: pending } }
	result.sort_with_compare(fn (a &CompletedPath, b &CompletedPath) int {
		if a.order < b.order { return -1 }
		if a.order > b.order { return 1 }
		return a.index - b.index
	})
	return PathQuery[[]string]{ ready: true, value: result.map(it.path.clone()), completed_at: finished }
}

pub fn read_store_entries(store_paths []string, mut fs PathHost) PathQuery[[]string] {
	mut namespaces := []string{}
	mut pending := u64(0)
	mut finished := u64(0)
	for path in store_paths {
		canonical_query := path_native('fs.canonicalize', path.clone(), mut fs)
		if !canonical_query.ready {
			if pending == 0 { pending = canonical_query.request_id }
			continue
		}
		canonical := canonical_query.value or { PathNativeResult{} }
		redirected := canonical.failure == none && canonical.text != path
		entries := read_directory_paths(path, redirected, mut fs)
		if !entries.ready {
			if pending == 0 { pending = entries.request_id }
			continue
		}
		namespaces << entries.value or { []string{} }
		finished = max_path_time(finished, entries.completed_at)
	}
	if pending != 0 { return PathQuery[[]string]{ request_id: pending } }
	mut result := []CompletedPath{}
	mut running := 0
	for index, path in namespaces {
		entries := read_directory_paths(path, false, mut fs)
		if !entries.ready {
			if pending == 0 { pending = entries.request_id }
			running++
			if running >= max_concurrent_store_probes { break }
			continue
		}
		for entry in entries.value or { []string{} } {
			result << CompletedPath{ path: entry.clone(), order: entries.completed_at, index: index }
		}
		finished = max_path_time(finished, entries.completed_at)
	}
	if pending != 0 { return PathQuery[[]string]{ request_id: pending } }
	result.sort_with_compare(fn (a &CompletedPath, b &CompletedPath) int {
		if a.order < b.order { return -1 }
		if a.order > b.order { return 1 }
		return a.index - b.index
	})
	return PathQuery[[]string]{ ready: true, value: result.map(it.path.clone()), completed_at: finished }
}

pub fn read_registered_worktrees(registry_paths []string, mut fs PathHost) PathQuery[[]string] {
	mut entries := []string{}
	mut pending := u64(0)
	mut finished := u64(0)
	for registry in registry_paths {
		query := read_directory_paths(PathStyle.local().join(registry, 'worktrees'), false, mut fs)
		if !query.ready {
			if pending == 0 { pending = query.request_id }
			continue
		}
		entries << query.value or { []string{} }
		finished = max_path_time(finished, query.completed_at)
	}
	if pending != 0 { return PathQuery[[]string]{ request_id: pending } }
	mut result := []string{}
	for entry in entries {
		gitdir_path := PathStyle.local().join(entry.clone(), 'gitdir')
		file_query := path_native('fs.is_file', gitdir_path, mut fs)
		if !file_query.ready {
			if pending == 0 { pending = file_query.request_id }
			continue
		}
		file := file_query.value or { PathNativeResult{} }
		if !file.flag { continue }
		gitdir_query := path_native('fs.load', gitdir_path, mut fs)
		if !gitdir_query.ready {
			if pending == 0 { pending = gitdir_query.request_id }
			continue
		}
		gitdir := gitdir_query.value or { PathNativeResult{} }
		finished = max_path_time(finished, gitdir.completed_at)
		if gitdir.failure != none { continue }
		dot_git := PathStyle.local().join(entry, path_trim(gitdir.text, false))
		if PathStyle.local().file_name(dot_git) == ?string('.git') {
			if parent := PathStyle.local().parent(dot_git) { result << parent.clone() }
		} else {
			result << dot_git.clone()
		}
	}
	if pending != 0 { return PathQuery[[]string]{ request_id: pending } }
	return PathQuery[[]string]{ ready: true, value: result, completed_at: finished }
}

pub fn verified_delta_checkouts(checkout_paths []string, repository_path string, mut fs PathHost) PathQuery[[]DeltaCheckout] {
	mut result := []CompletedCheckout{}
	mut pending := u64(0)
	mut finished := u64(0)
	mut running := 0
	for index, path in checkout_paths {
		canonical_query := path_native('fs.canonicalize', path.clone(), mut fs)
		if !canonical_query.ready {
			if pending == 0 { pending = canonical_query.request_id }
			running++
			if running >= max_concurrent_store_probes { break }
			continue
		}
		canonical := canonical_query.value or { PathNativeResult{} }
		if canonical.failure != none { continue }
		metadata_query := path_native('worktree.discover_confirmed_root_repo_metadata', canonical.text, mut fs)
		if !metadata_query.ready {
			if pending == 0 { pending = metadata_query.request_id }
			running++
			if running >= max_concurrent_store_probes { break }
			continue
		}
		metadata_result := metadata_query.value or { PathNativeResult{} }
		metadata := metadata_result.repository_metadata or { continue }
		if metadata_result.failure != none || (metadata.source_common_dir == none && !metadata.is_linked_worktree) {
			continue
		}
		group := root_repository_group_path(canonical.text, metadata.common_dir, metadata.is_linked_worktree, metadata.source_common_dir, PathStyle.local())
		if group != repository_path { continue }
		finished = max_path_time(finished, metadata_result.completed_at)
		result << CompletedCheckout{ checkout: DeltaCheckout{ clone: DeltaClone{ path: metadata.common_dir.clone(), is_linked_worktree: metadata.is_linked_worktree, checkout_path: canonical.text.clone() }, repository_dir: metadata.repository_dir.clone(), is_delta_clone: metadata.source_common_dir != none }, order: metadata_result.completed_at, index: index }
	}
	if pending != 0 { return PathQuery[[]DeltaCheckout]{ request_id: pending } }
	result.sort_with_compare(fn (a &CompletedCheckout, b &CompletedCheckout) int {
		if a.order < b.order { return -1 }
		if a.order > b.order { return 1 }
		return a.index - b.index
	})
	return PathQuery[[]DeltaCheckout]{ ready: true, value: result.map(it.checkout.clone()), completed_at: finished }
}

pub fn discover_delta_checkouts(source_common_dir string, listed_common_dir ?string, mut fs PathHost) PathQuery[[]DeltaCheckout] {
	source_query := path_native('fs.canonicalize', source_common_dir, mut fs)
	if !source_query.ready {
		return PathQuery[[]DeltaCheckout]{ request_id: source_query.request_id }
	}
	source := source_query.value or { PathNativeResult{} }
	if source.failure != none {
		return PathQuery[[]DeltaCheckout]{ ready: true, value: []DeltaCheckout{} }
	}
	mut listed := listed_common_dir
	if path := listed_common_dir {
		query := path_native('fs.canonicalize', path.clone(), mut fs)
		if !query.ready { return PathQuery[[]DeltaCheckout]{ request_id: query.request_id } }
		value := query.value or { PathNativeResult{} }
		listed = if value.failure == none { value.text.clone() } else { path.clone() }
	}
	style := PathStyle.local()
	repository_path := repo_identity_path(source.text, style)
	is_dot_git := style.file_name(source.text) == ?string('.git')
	store_root := if is_dot_git {
		style.parent(source.text) or { source.text.clone() }
	} else {
		source.text.clone()
	}
	mut stores := [style.join(style.join(store_root, '.delta'), 'worktrees')]
	mut managed := ?string(none)
	if !is_dot_git {
		if parent := style.parent(source.text) {
			if style.file_name(parent) == ?string('managed-repositories') {
				managed = source.text.clone()
			} else if grandparent := style.parent(parent) {
				if style.file_name(grandparent) == ?string('managed-repositories') {
					managed = parent.clone()
				}
			}
		}
	}
	if root := managed {
		if parent := style.parent(root.clone()) {
			if store := style.parent(parent) {
				stores << style.join(root, 'worktrees')
				stores << style.join(store, 'worktrees')
				if base := style.parent(store) { stores << style.join(base, 'worktrees') }
			}
		}
	}
	entry_query := read_store_entries(stores, mut fs)
	if !entry_query.ready {
		return PathQuery[[]DeltaCheckout]{ request_id: entry_query.request_id }
	}
	verified_query := verified_delta_checkouts(entry_query.value or { []string{} }, repository_path, mut fs)
	if !verified_query.ready { return verified_query }
	mut checkouts := verified_query.value or { []DeltaCheckout{} }
	mut registries := checkouts.map(it.clone.path.clone())
	registries << source.text.clone()
	registries = registries.filter(?string(it) != listed)
	registries.sort()
	mut unique := []string{}
	for path in registries {
		if unique.len == 0 || unique.last() != path { unique << path.clone() }
	}
	registered_query := read_registered_worktrees(unique, mut fs)
	if !registered_query.ready {
		return PathQuery[[]DeltaCheckout]{ request_id: registered_query.request_id }
	}
	checkouts = checkouts.filter(is_in_its_clone_slot(&it))
	registered_verified := verified_delta_checkouts(registered_query.value or { []string{} }, repository_path, mut fs)
	if !registered_verified.ready { return registered_verified }
	checkouts << registered_verified.value or { []DeltaCheckout{} }
	checkouts = checkouts.filter(!it.clone.is_linked_worktree || ?string(it.clone.path) != listed)
	checkouts.sort_with_compare(fn (a &DeltaCheckout, b &DeltaCheckout) int {
		ap := a.clone.checkout_path or { return if b.clone.checkout_path == none { 0 } else { -1 } }
		bp := b.clone.checkout_path or { return 1 }
		return if ap < bp {
			-1
		} else if ap > bp {
			1
		} else {
			0
		}
	})
	mut output := []DeltaCheckout{}
	for checkout in checkouts {
		if output.len == 0 || output.last().clone.checkout_path != checkout.clone.checkout_path {
			output << checkout.clone()
		}
	}
	return PathQuery[[]DeltaCheckout]{ ready: true, value: output, completed_at: max_path_time(verified_query.completed_at, registered_verified.completed_at) }
}
