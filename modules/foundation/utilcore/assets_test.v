// vtest vflags: -ownership -gc none
module utilcore

__global (
	asset_native_created  int
	asset_native_released int
)

fn release_asset_native(_ u64) { asset_native_released++ }

fn asset_native() Handle {
	asset_native_created++
	return handle(u64(asset_native_created), release_asset_native)
}

fn asset_path(value string) Path { return Path{ display: value, native: [asset_native()] } }

struct FixtureAssets {
mut:
	exe         string = '/repo/target/debug/zed'
	cwd         string = '/fallback/crate'
	exe_missing bool
	cwd_missing bool
	canonical   map[string]string
	exists      map[string]bool
	excluded    map[string]bool
	contents    map[string]string
	names       []string
	events      []string
}

fn (mut host FixtureAssets) current_exe() !Path {
	host.events << 'exe'
	if host.exe_missing { return error('missing exe') }
	return asset_path(host.exe.clone())
}

fn (mut host FixtureAssets) current_directory() !Path {
	host.events << 'cwd'
	if host.cwd_missing { return error('missing cwd') }
	return asset_path(host.cwd.clone())
}

fn (mut host FixtureAssets) canonicalize(path &Path) !Path {
	host.events << 'canonical:${path.display}'
	if value := host.canonical[path.display] { return asset_path(value.clone()) }
	return error('no canonical path')
}

fn (mut host FixtureAssets) parent(path &Path) ?Path {
	if path.display == '/' { return none }
	if i := path.display.last_index('/') {
		return asset_path(if i == 0 { '/' } else { path.display[..i] })
	}
	return none
}

fn (mut host FixtureAssets) join(path &Path, suffix &string) Path {
	return asset_path(if path.display == '/' { '/' + *suffix } else { path.display + '/' + *suffix })
}

fn (mut host FixtureAssets) path_exists(path &Path) bool {
	host.events << 'exists:${path.display}'
	return host.exists[path.display]
}

fn (mut host FixtureAssets) matching_files(root &Path, includes &[]string, excludes &[]string) []string {
	assert root.display.ends_with('/assets')
	assert includes.len == 1 && includes[0] == '*.txt'
	assert excludes.len == 1 && excludes[0] == 'skip.txt'
	host.events << 'files:${root.display}'
	return host.names.clone()
}

fn (mut host FixtureAssets) path_included(path &string, _ &[]string, _ &[]string) bool {
	host.events << 'match:${*path}'
	return !host.excluded[*path]
}

fn (mut host FixtureAssets) read_embedded_file(path &Path) !EmbeddedFile {
	host.events << 'read:${path.display}'
	if value := host.contents[path.display] {
		return EmbeddedFile{ data: value.bytes(), metadata: [asset_native()] }
	}
	return error('missing file')
}

fn (mut host FixtureAssets) compiled_asset(crate_relative &string, path &string, _ &[]string, _ &[]string) ?EmbeddedFile {
	assert *crate_relative == '../../assets'
	host.events << 'embedded:${*path}'
	if value := host.contents[*path] {
		return EmbeddedFile{ data: value.bytes(), metadata: [asset_native()] }
	}
	return none
}

fn (mut host FixtureAssets) compiled_file_names(_ &string, _ &[]string, _ &[]string) []string {
	host.events << 'embedded_names'
	return host.names.clone()
}

fn exercise_dev_root_and_asset_owners() {
	mut host := FixtureAssets{
		canonical: {
			'/repo/target/debug/zed': '/outside/zed'
		}
		exists:    {
			'/repo/.git': true
		}
		contents:  {
			'/repo/assets/a.txt': 'hello'
		}
		names:     ['a.txt']
		excluded:  {
			'skip.txt': true
		}
	}
	cache := repo_root_cache()
	source := fs_embed('../../assets'.to_owned(), 'assets'.to_owned(), ['*.txt'], ['skip.txt'], true, false)
	name := 'a.txt'
	value := asset_str(&source, &name, &cache, mut host)
	assert *value.view() == 'hello'
	assert source.iter(&cache, mut host) == ['a.txt']
	assert 'exists:/outside/.git' !in host.events
	assert host.events.filter(it == 'exe').len == 1
	excluded := 'skip.txt'
	assert source.get(&excluded, &cache, mut host) == none
	assert host.events.last() == 'match:skip.txt'
	missing := 'missing.txt'
	assert source.get(&missing, &cache, mut host) == none
}

fn test_launch_path_precedes_canonical_path_cache_and_owned_asset_release() {
	created := asset_native_created
	released := asset_native_released
	exercise_dev_root_and_asset_owners()
	assert asset_native_created - created == asset_native_released - released
}

fn test_repository_root_falls_back_to_cwd_and_caches_missing_results() {
	mut host := FixtureAssets{
		exe_missing: true
		exists:      {
			'/fallback/.git': true
		}
	}
	cache := repo_root_cache()
	mut roots := dev_repo_root(&cache, mut host)
	defer { unsafe { roots.free() } }
	assert roots.len == 1 && roots[0].display == '/fallback'
	mut missing := FixtureAssets{ exe_missing: true, cwd_missing: true }
	missing_cache := repo_root_cache()
	assert dev_repo_root(&missing_cache, mut missing).len == 0
	assert dev_repo_root(&missing_cache, mut missing).len == 0
	assert missing.events == ['exe', 'cwd']
	root := 'assets'
	includes := []string{}
	excludes := []string{}
	assert fs_embed_file_names(&root, &includes, &excludes, &missing_cache, mut missing).len == 0
}

fn test_release_and_debug_embed_choose_compiled_assets_without_checkout_lookup() {
	mut host := FixtureAssets{
		exe_missing: true
		cwd_missing: true
		contents:    {
			'a.txt': 'embedded'
		}
		names:       ['a.txt']
	}
	cache := repo_root_cache()
	name := 'a.txt'
	release := fs_embed('../../assets'.to_owned(), 'assets'.to_owned(), []string{}, []string{}, false, false)
	first := asset_str(&release, &name, &cache, mut host)
	assert *first.view() == 'embedded'
	debug := fs_embed('../../assets'.to_owned(), 'assets'.to_owned(), []string{}, []string{}, true, true)
	second := asset_str(&debug, &name, &cache, mut host)
	assert *second.view() == 'embedded'
	assert rust_embed_iter(&debug, &cache, mut host) == ['a.txt']
	assert host.events == ['embedded:a.txt', 'embedded:a.txt', 'embedded_names']
}

fn test_utf8_validation_rejects_overlong_surrogate_truncated_and_out_of_range_encodings() {
	valid := 'hello α🐈'.bytes()
	assert valid_utf8(&valid)
	overlong := [u8(0xc0), 0xaf]
	surrogate := [u8(0xed), 0xa0, 0x80]
	truncated := [u8(0xf0), 0x9f, 0x90]
	high := [u8(0xf4), 0x90, 0x80, 0x80]
	assert !valid_utf8(&overlong) && !valid_utf8(&surrogate)
	assert !valid_utf8(&truncated) && !valid_utf8(&high)
}
