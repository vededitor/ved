// SPDX-License-Identifier: GPL-3.0-or-later
module utilcore

pub struct Text implements Owned, Drop {
mut:
	value string
}

pub fn text(value string) Text { return Text{ value: value } }

pub fn (value &'a Text) view['a]() &'a string { return &value.value }

pub fn (mut value Text) drop() {
	unsafe { value.value.free() }
	value.value = ''
}

pub struct EmbeddedFile implements Owned, IClone, Drop {
pub mut:
	data     []u8
	metadata []Handle
}

pub fn (mut file EmbeddedFile) drop() {
	unsafe {
		file.data.free()
		file.metadata.free()
	}
}

pub interface AssetHost {
mut:
	current_exe() !Path
	current_directory() !Path
	canonicalize(path &Path) !Path
	parent(path &Path) ?Path
	join(path &Path, suffix &string) Path
	path_exists(path &Path) bool
	matching_files(root &Path, includes &[]string, excludes &[]string) []string
	path_included(path &string, includes &[]string, excludes &[]string) bool
	read_embedded_file(path &Path) !EmbeddedFile
	compiled_asset(crate_relative &string, path &string, includes &[]string, excludes &[]string) ?EmbeddedFile
	compiled_file_names(crate_relative &string, includes &[]string, excludes &[]string) []string
}

pub struct RepoRootState implements Owned {
mut:
	initialized bool
	root        []Path
}

pub fn repo_root_cache() SharedCell[RepoRootState] { return shared_cell(RepoRootState{}) }

const git_entry = '.git'

// The checkout that produced this binary, resolved at runtime by walking up to
// the first ancestor that contains a `.git` entry (a directory in a normal
// clone, a file in a git worktree or submodule). Cargo and corgi both place
// built binaries under `<repo>/target/<profile>/`, so the repository root is
// always an ancestor of the executable.
//
// Dev-only affordances use this instead of baking a build-time path into the
// artifact: such a path points at the wrong checkout from any other worktree
// and, under corgi, is rejected because artifacts must be checkout-independent
// to be shared across worktrees.
//
// The executable's launch path is tried first, then its canonical form, then
// the working directory. In CI, `target/` (or the checkout root) can be a
// symlink onto another volume, so canonicalizing the executable alone can walk
// off the checkout and miss `.git`; the launch path and the test runner's cwd
// (a crate dir under the checkout) stay inside it.
pub fn dev_repo_root(cache &SharedCell[RepoRootState], mut host AssetHost) []Path {
	mut guard := write_recover(cache)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.initialized { return state.root.clone() }
	state.initialized = true
	mut candidates := []Path{}
	defer { unsafe { candidates.free() } }
	if mut executable := host.current_exe() {
		defer { executable.drop() }
		candidates << executable.clone()
		if mut canonical := host.canonicalize(&executable) {
			defer { canonical.drop() }
			candidates << canonical.clone()
		}
	}
	if mut cwd := host.current_directory() {
		defer { cwd.drop() }
		candidates << cwd.clone()
	}
	for candidate in &candidates {
		mut current := candidate.clone()
		defer { current.drop() }
		for {
			mut git := host.join(&current, &git_entry)
			defer { git.drop() }
			if host.path_exists(&git) {
				state.root = [current.clone()]
				return state.root.clone()
			}
			if mut parent := host.parent(&current) {
				defer { parent.drop() }
				current = parent.clone()
			} else {
				break
			}
		}
	}
	return []Path{}
}

// Backs the dev arm of [`fs_embed!`]'s `iter`: every file under the root-relative
// directory that passes the same rust_embed include/exclude globs the
// release derive uses, so the dev and release file sets are identical. Reuses
// rust_embed's own matcher rather than reimplementing glob semantics.
pub fn fs_embed_iter(root_relative &string, includes &[]string, excludes &[]string, cache &SharedCell[RepoRootState], mut host AssetHost) []string {
	return fs_embed_file_names(root_relative, includes, excludes, cache, mut host)
}

pub fn fs_embed_file_names(root_relative &string, includes &[]string, excludes &[]string, cache &SharedCell[RepoRootState], mut host AssetHost) []string {
	mut roots := dev_repo_root(cache, mut host)
	defer { unsafe { roots.free() } }
	if roots.len == 0 { return []string{} }
	mut parent := roots[0].clone()
	defer { parent.drop() }
	mut root := host.join(&parent, root_relative)
	defer { root.drop() }
	return host.matching_files(&root, includes, excludes)
}

// Backs the dev arm of [`fs_embed!`]'s `get`: reads a single file from the
// checkout, returning `None` when the include/exclude globs filter it out so
// `get` matches release's embedded set exactly.
pub fn fs_embed_get(root_relative &string, path &string, includes &[]string, excludes &[]string, cache &SharedCell[RepoRootState], mut host AssetHost) ?EmbeddedFile {
	if !host.path_included(path, includes, excludes) { return none }
	mut roots := dev_repo_root(cache, mut host)
	defer { unsafe { roots.free() } }
	if roots.len == 0 { panic('dev asset loading requires running from within the checkout') }
	mut parent := roots[0].clone()
	defer { parent.drop() }
	mut root := host.join(&parent, root_relative)
	defer { root.drop() }
	mut file := host.join(&root, path)
	defer { file.drop() }
	return host.read_embedded_file(&file) or { return none }
}

pub struct AssetSource implements Owned {
	crate_relative string
	root_relative  string
	includes       []string
	excludes       []string
	use_embedded   bool
}

// A `rust_embed` asset source that embeds files in release builds. Dev builds
// read from the checkout at runtime unless the `debug-embed` feature is enabled,
// in which case they embed the files too.
//
// The build tool provides the release/debug-embed set through the required native adapter.
pub fn fs_embed(crate_relative string, root_relative string, includes []string, excludes []string, debug_assertions bool, debug_embed bool) AssetSource {
	return AssetSource{ crate_relative: crate_relative, root_relative: root_relative, includes: includes, excludes: excludes, use_embedded: !debug_assertions || debug_embed }
}

// `crate_path` points the derive's generated code at util's re-export so
// the caller needs no direct `rust_embed` dependency.
// Mirror the derive's public surface: inherent `get`/`iter` (callable
// without the trait in scope) plus the trait impl (for generic bounds
// like `util::asset_str` and `handlebars::register_embed_templates`), so
// the two arms are interchangeable at call sites.
pub fn (source &AssetSource) get(path &string, cache &SharedCell[RepoRootState], mut host AssetHost) ?EmbeddedFile {
	if source.use_embedded {
		return host.compiled_asset(&source.crate_relative, path, &source.includes, &source.excludes)
	}
	return fs_embed_get(&source.root_relative, path, &source.includes, &source.excludes, cache, mut host)
}

pub fn (source &AssetSource) iter(cache &SharedCell[RepoRootState], mut host AssetHost) []string {
	if source.use_embedded {
		return host.compiled_file_names(&source.crate_relative, &source.includes, &source.excludes)
	}
	return fs_embed_iter(&source.root_relative, &source.includes, &source.excludes, cache, mut host)
}

pub fn rust_embed_get(source &AssetSource, path &string, cache &SharedCell[RepoRootState], mut host AssetHost) ?EmbeddedFile {
	return source.get(path, cache, mut host)
}

pub fn rust_embed_iter(source &AssetSource, cache &SharedCell[RepoRootState], mut host AssetHost) []string {
	return source.iter(cache, mut host)
}

fn valid_utf8(bytes &[]u8) bool {
	mut i := 0
	for i < bytes.len {
		first := bytes[i]
		if first < 0x80 {
			i++
			continue
		}
		if first < 0xc2 || first > 0xf4 { return false }
		width := char_width(first)
		if i + width > bytes.len { return false }
		for j in 1 .. width { if bytes[i + j] & 0xc0 != 0x80 { return false } }
		if (first == 0xe0 && bytes[i + 1] < 0xa0) || (first == 0xed && bytes[i + 1] >= 0xa0) || (first == 0xf0 && bytes[i + 1] < 0x90) || (first == 0xf4 && bytes[i + 1] >= 0x90) {
			return false
		}
		i += width
	}
	return true
}

// Get an embedded file as a string.
pub fn asset_str(source &AssetSource, path &string, cache &SharedCell[RepoRootState], mut host AssetHost) Text {
	mut file := source.get(path, cache, mut host) or { panic(*path) }
	defer { file.drop() }
	if !valid_utf8(&file.data) { panic('embedded file contains invalid UTF-8') }
	return text(file.data.bytestr())
}
