// vtest vflags: -ownership -gc none
module agentuiinit

__global (
	nav_created  int
	nav_released int
)

fn nav_release(_ u64) { nav_released++ }

fn nav_native(id u64) Handle {
	nav_created++
	return handle(id, nav_release)
}

fn nav_path(value string) Path { return Path{ display: value, native: [nav_native(50)] } }

struct FixtureResolve implements Drop {
mut:
	pending int
	fails   bool
	missing bool
	lease   Handle @[required]
}

fn (mut future FixtureResolve) poll() !ResolvePoll {
	if future.pending > 0 {
		future.pending--
		return ResolvePoll{ pending: true }
	}
	if future.fails { return error('lookup failed') }
	if future.missing { return ResolvePoll{} }
	return ResolvePoll{ paths: [nav_native(100)] }
}

fn (mut future FixtureResolve) drop() { future.lease.drop() }

struct FixtureOpen implements Drop {
mut:
	pending int
	fails   bool
	lease   Handle @[required]
}

fn (mut future FixtureOpen) poll() !OpenPoll {
	if future.pending > 0 {
		future.pending--
		return OpenPoll{ pending: true }
	}
	if future.fails { return error('open failed') }
	return OpenPoll{ items: [nav_native(200)] }
}

fn (mut future FixtureOpen) drop() { future.lease.drop() }

struct FixturePaths implements Drop {
mut:
	style                 PathStyle
	roots                 map[u64]string = {
		u64(1): '/root'
	}
	names                 map[u64]string = {
		u64(1): 'root'
	}
	visible               []u64          = [u64(1)]
	files                 map[string]Entry
	open_buffers          map[string]bool
	directories           map[string]Entry
	missing_trees         map[u64]bool
	non_utf8              map[string]bool
	exists                map[string]bool
	project_roots         []Handle
	jobs                  []OpenPathTask
	resolve_pending       int
	resolve_fails         bool
	resolve_missing       bool
	resolve_context_fails bool
	open_context_fails    bool
	open_pending          int
	open_fails            bool
	not_editor            bool
	not_singleton         bool
	editor_context_fails  bool
	events                []string
	visited               Point
}

fn (mut host FixturePaths) drop() {
	unsafe {
		host.jobs.free()
		host.project_roots.free()
	}
}

fn (mut host FixturePaths) path_from_text(value &string) Path { return nav_path(value.clone()) }

fn (mut host FixturePaths) native_path_is_absolute(path &Path) bool {
	return path.display.starts_with('/')
}

fn (mut host FixturePaths) path_exists(path &Path) bool {
	host.events << 'exists:${path.display}'
	return host.exists[path.display]
}

fn (mut host FixturePaths) join_path(root &Path, suffix &string) Path {
	return nav_path(if suffix.starts_with('/') {
		suffix.clone()
	} else {
		root.display + '/' + *suffix
	})
}

fn (mut host FixturePaths) project_path_style(_ &Handle) PathStyle { return host.style }

fn (mut host FixturePaths) sanitized_path(path &Path) Path { return path.clone() }

fn (mut host FixturePaths) style_is_absolute(path &Path, style PathStyle) bool {
	return path.display.starts_with('/') || style == .windows && path.display.len > 2 && path.display[1] == `:`
}

fn (mut host FixturePaths) path_utf8(path &Path) ?string {
	if host.non_utf8[path.display] { return none }
	return path.display.clone()
}

fn (mut host FixturePaths) absolute_project_path(_ &Handle, path &Path) []ProjectPath {
	for id, root in host.roots {
		if path.display.starts_with(root + '/') || path.display.starts_with(root + '\\') {
			return [ProjectPath{ worktree_id: id, path: RelativePath{ value: path.display[root.len + 1..] } }]
		}
	}
	return []ProjectPath{}
}

fn (mut host FixturePaths) worktree_for_id(_ &Handle, id u64) []Handle {
	if id !in host.roots || host.missing_trees[id] { return []Handle{} }
	return [nav_native(id)]
}

fn (mut host FixturePaths) worktree_absolute_path(tree &Handle) Path {
	return nav_path(host.roots[tree.identity()].clone())
}

fn (mut host FixturePaths) visible_worktrees(_ &Handle) []Handle {
	mut result := []Handle{}
	for id in host.visible { result << nav_native(id) }
	return result
}

fn (mut host FixturePaths) worktree_id(tree &Handle) u64 { return tree.identity() }

fn (mut host FixturePaths) worktree_root_name(tree &Handle) Path {
	return nav_path(host.names[tree.identity()].clone())
}

fn (mut host FixturePaths) strip_path_prefix(path &Path, prefix &Path) []Path {
	if path.display == prefix.display { return [nav_path('')] }
	if path.display.starts_with(prefix.display + '/') {
		return [nav_path(path.display[prefix.display.len + 1..])]
	}
	return []Path{}
}

fn (mut host FixturePaths) new_relative_path(path &Path, _ PathStyle) !RelativePath {
	if path.display.contains('invalid') { return error('invalid relative path') }
	return RelativePath{ value: path.display.clone() }
}

fn (mut host FixturePaths) has_open_buffer(_ &Handle, path &ProjectPath) bool {
	return host.open_buffers[path.path.value]
}

fn (mut host FixturePaths) project_entry(_ &Handle, path &ProjectPath) ?Entry {
	if entry := host.files[path.path.value] { return entry }
	return none
}

fn (mut host FixturePaths) worktree_entry(_ &Handle, prefix &string) ?Entry {
	host.events << 'prefix:${*prefix}'
	if entry := host.directories[*prefix] { return entry }
	return none
}

fn (mut host FixturePaths) valid_relative_component(component &string) bool {
	return *component != 'bad' && !component.contains('\x00')
}

fn (mut host FixturePaths) workspace_project(_ &Handle) Handle {
	return host.project_roots[0].clone()
}

fn (mut host FixturePaths) open_project_path(_ &Handle, path &ProjectPath, activate bool) !OpenFuture {
	assert activate
	host.events << 'open:${path.path.value}'
	if host.open_context_fails { return error('context gone') }
	return FixtureOpen{ pending: host.open_pending, fails: host.open_fails, lease: nav_native(300) }
}

fn (mut host FixturePaths) resolve_abs_file_link(_ &Handle, path &string) !ResolveFuture {
	host.events << 'resolve:${*path}'
	if host.resolve_context_fails { return error('context gone') }
	return FixtureResolve{ pending: host.resolve_pending, fails: host.resolve_fails, missing: host.resolve_missing, lease: nav_native(301) }
}

fn (mut host FixturePaths) open_resolved_path(_ &Handle, path &Handle) !OpenFuture {
	assert path.identity() == 100
	host.events << 'open_resolved'
	if host.open_context_fails { return error('context gone') }
	return FixtureOpen{ pending: host.open_pending, fails: host.open_fails, lease: nav_native(300) }
}

fn (mut host FixturePaths) item_editor(_ &Handle) []Handle {
	if host.not_editor { return []Handle{} }
	return [nav_native(201)]
}

fn (mut host FixturePaths) editor_singleton_buffer(_ &Handle) ![]Handle {
	if host.editor_context_fails { return error('editor gone') }
	if host.not_singleton { return []Handle{} }
	return [nav_native(202)]
}

fn (mut host FixturePaths) point_from_external_input(_ &Handle, point Point) Point {
	return Point{ row: if point.row > 10 { u32(10) } else { point.row }, column: if point.column > 3 {
		u32(3)
	} else {
		point.column
	} }
}

fn (mut host FixturePaths) go_to_singleton_buffer_point(_ &Handle, point Point) {
	host.visited = point
	host.events << 'go_to'
}

fn (mut host FixturePaths) request_center_autoscroll(_ &Handle) { host.events << 'center' }

fn (mut host FixturePaths) debug_path(path &Path) string { return '"${path.display}"' }

fn (mut host FixturePaths) log_warning(message string) { host.events << 'warning:${message}' }

fn (mut host FixturePaths) detach_open_task(task OpenPathTask) { host.jobs << task }

fn test_image_url_absolute_and_root_order() {
	mut host := FixturePaths{ exists: {
		'/absolute':    true
		'/second/icon': true
	} }
	defer { host.drop() }
	roots := [Path{ display: '/first' }, Path{ display: '/second' }]
	url := 'https://example.invalid/image'
	assert resolve_agent_image(&url, &roots, mut host)[0].uri == url
	assert host.events.len == 0
	absolute := '/absolute'
	mut images := resolve_agent_image(&absolute, &roots, mut host)
	defer { unsafe { images.free() } }
	assert images[0].paths[0].display == '/absolute'
	icon := 'icon'
	mut relative := resolve_agent_image(&icon, &roots, mut host)
	defer { unsafe { relative.free() } }
	assert relative[0].paths[0].display == '/second/icon'
	assert host.events == ['exists:/absolute', 'exists:/first/icon', 'exists:/second/icon']
}

fn test_relative_project_paths_prefix_retry_open_buffers_and_parent_validation() {
	mut host := FixturePaths{ files: {
		'file':         Entry{ is_file: true }
		'dir/../file':  Entry{ is_file: true }
		'link/../file': Entry{ is_file: true }
		'../file':      Entry{ is_file: true }
		'bad/file':     Entry{ is_file: true }
	}, directories: {
		'dir':  Entry{ is_dir: true }
		'link': Entry{ is_dir: true, canonical_path_exists: true }
		'':     Entry{ is_dir: true }
	} }
	defer { host.drop() }
	project := nav_native(9)
	for value in ['root/file', 'dir/../file'] {
		path := Path{ display: value }
		mut matches := project_path_for_file_link(&project, &path, mut host)
		defer { unsafe { matches.free() } }
		assert matches.len == 1
	}
	for value in ['link/../file', '../file', 'bad/file', 'missing', 'invalid/file'] {
		path := Path{ display: value }
		assert project_path_for_file_link(&project, &path, mut host).len == 0
	}
	host.open_buffers['unlisted'] = true
	unlisted := Path{ display: 'unlisted' }
	mut opened := project_path_for_file_link(&project, &unlisted, mut host)
	defer { unsafe { opened.free() } }
	assert opened.len == 1
	host.missing_trees[u64(1)] = true
	assert project_path_for_file_link(&project, &unlisted, mut host).len == 0
}

fn test_absolute_windows_separators_and_non_utf8_roots() {
	mut host := FixturePaths{ style: .windows, roots: {
		u64(1): 'C:\\root'
	}, files: {
		'dir\\..\\file': Entry{ is_file: true }
	}, directories: {
		'dir': Entry{ is_dir: true }
	} }
	defer { host.drop() }
	project := nav_native(9)
	path := Path{ display: 'C:\\root\\dir\\..\\file' }
	mut matches := project_path_for_file_link(&project, &path, mut host)
	defer { unsafe { matches.free() } }
	assert matches.len == 1 && host.events == ['prefix:dir']
	host.non_utf8['C:\\root'] = true
	assert project_path_for_file_link(&project, &path, mut host).len == 0
}

fn exercise_opening_and_cancellation() ! {
	mut host := FixturePaths{ project_roots: [nav_native(9)], resolve_pending: 1, open_pending: 1 }
	defer { host.drop() }
	workspace := nav_native(8)
	open_abs_path_at_point(&workspace, nav_path('/outside/file'), Point{ row: 99, column: 99 }, mut host)
	assert host.events.len == 0
	mut task := host.jobs.pop()
	defer { task.drop() }
	assert !task.poll(mut host)!
	assert !task.poll(mut host)!
	assert task.poll(mut host)!
	assert host.events == ['resolve:/outside/file', 'open_resolved', 'go_to', 'center']
	assert host.visited == Point{ row: 10, column: 3 } && workspace.strong_count() == 1
	open_abs_path_at_point(&workspace, nav_path('/outside/cancel'), none, mut host)
	mut cancel := host.jobs.pop()
	defer { cancel.drop() }
	assert !cancel.poll(mut host)!
}

fn test_async_external_open_waits_clips_point_and_releases_all_native_owners() {
	created := nav_created
	released := nav_released
	exercise_opening_and_cancellation()!
	assert nav_created - created == nav_released - released
}

fn test_unresolved_file_does_not_open_or_create_a_buffer() {
	mut host := FixturePaths{ project_roots: [nav_native(9)], resolve_missing: true }
	defer { host.drop() }
	workspace := nav_native(8)
	open_abs_path_at_point(&workspace, nav_path('/missing'), none, mut host)
	mut task := host.jobs.pop()
	defer { task.drop() }
	assert task.poll(mut host)!
	assert host.events == ['resolve:/missing',
		'warning:Could not resolve agent file link to "/missing": no matching file']
}

fn test_project_open_skips_resolution_and_non_editor_or_missing_point_skips_navigation() {
	mut host := FixturePaths{ project_roots: [nav_native(9)], files: {
		'file': Entry{ is_file: true }
	}, not_editor: true }
	defer { host.drop() }
	workspace := nav_native(8)
	open_abs_path_at_point(&workspace, nav_path('/root/file'), Point{}, mut host)
	mut task := host.jobs.pop()
	defer { task.drop() }
	assert task.poll(mut host)!
	assert host.events == ['open:file']
	host.not_editor = false
	open_abs_path_at_point(&workspace, nav_path('/root/file'), none, mut host)
	mut no_point := host.jobs.pop()
	defer { no_point.drop() }
	assert no_point.poll(mut host)!
	assert host.events == ['open:file', 'open:file']
}

fn test_context_failure_expired_workspace_and_error_context() {
	mut host := FixturePaths{ project_roots: [nav_native(9)], resolve_context_fails: true }
	defer { host.drop() }
	mut workspace := nav_native(8)
	open_abs_path_at_point(&workspace, nav_path('/outside'), none, mut host)
	mut context := host.jobs.pop()
	defer { context.drop() }
	assert context.poll(mut host)!
	host.resolve_context_fails = false
	host.resolve_fails = true
	open_abs_path_at_point(&workspace, nav_path('/failed'), none, mut host)
	mut failed := host.jobs.pop()
	defer { failed.drop() }
	failed.poll(mut host) or { assert err.msg() == 'resolving agent file link "/failed"' }
	host.resolve_fails = false
	host.non_utf8['nonutf'] = true
	open_abs_path_at_point(&workspace, nav_path('nonutf'), none, mut host)
	mut nonutf := host.jobs.pop()
	defer { nonutf.drop() }
	nonutf.poll(mut host) or { assert err.msg() == 'file link path is not valid UTF-8' }
	host.files['file'] = Entry{ is_file: true }
	open_abs_path_at_point(&workspace, nav_path('/root/file'), none, mut host)
	workspace.drop()
	mut expired := host.jobs.pop()
	defer { expired.drop() }
	assert expired.poll(mut host)!
	assert 'open:file' !in host.events
}
