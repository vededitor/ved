// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module agenttoolpermissions

import sync.arc

struct NoRelease implements Drop, NativeRelease {}

fn (mut r NoRelease) release(_ u64) {}

fn (mut r NoRelease) drop() {}

fn fixture_handle(id u64) arc.Arc[NativeHandle] { return native_handle(id, NoRelease{}) }

struct WaitRelease implements Drop, NativeRelease {
mut:
	owners []arc.Arc[NativeHandle]
	paths  []Path
	count  arc.Atomic[int]
}

fn (mut r WaitRelease) release(_ u64) { r.count.add(1) }

fn (mut r WaitRelease) drop() {
	release_handles(mut r.owners)
	release_paths(mut r.paths)
	r.count.drop()
	unsafe {
		r.owners.free()
		r.paths.free()
	}
}

struct WorkBox implements Drop {
mut:
	work []AuthorizationWork
}

@[markused]
fn (mut box WorkBox) drop() {
	for box.work.len > 0 {
		work := box.work.pop()
		drop_owned(work)
	}
	unsafe { box.work.free() }
}

struct WorkRelease implements Drop, NativeRelease {
mut:
	box   arc.Arc[WorkBox]
	count arc.Atomic[int]
}

fn (mut r WorkRelease) release(_ u64) { r.count.add(1) }

fn (mut r WorkRelease) drop() {
	r.box.drop()
	r.count.drop()
}

struct EntrySpec {
	external      bool
	canonical     string
	has_canonical bool
}

enum TicketKind {
	canonical
	global_skills
	remote_skill
	authorization
	decision
}

struct Ticket {
	kind      TicketKind
	path      string
	ancestors bool
}

struct ContextInfo {
	tool    string
	paths   []string
	symlink bool
mut:
	skills bool
}

struct PromptInfo {
	title      string
	context_id u64
	always     bool
}

struct DirtyPromptInfo {
	title   ?string
	message ?string
	options []PermissionOption
}

struct MockHost {
mut:
	next_id             u64 = 100
	paths               map[u64]string
	components          map[u64]string
	tickets             map[u64]Ticket
	contexts            map[u64]ContextInfo
	root_names          []string = ['/project']
	canonical           map[string]string
	canonical_errors    map[string]bool
	unresolved          map[string]bool
	entries             map[string]EntrySpec
	missing_worktree    bool
	strip_failure       bool
	global_skills       string = '/skills'
	has_global_skills   bool   = true
	config              string = '/config'
	remote_skill        string = '/remote/skill'
	has_remote_skill    bool
	path_ready          bool = true
	authorization_ready bool = true
	authorization_error bool
	decision_ready      bool = true
	decision_error      bool
	decision_id         string       = 'save'
	permission          DecisionKind = .confirm
	deny_reason         string       = 'configured denial'
	always_confirm      bool
	thread_read_error   bool
	project             arc.Arc[NativeHandle] = fixture_handle(1)
	fs                  arc.Arc[NativeHandle] = fixture_handle(2)
	settings            arc.Arc[NativeHandle] = fixture_handle(3)
	work_ids            []u64
	work_weaks          []arc.Weak[WorkBox]
	wait_releases       arc.Atomic[int] = arc.new_atomic(0)
	work_releases       arc.Atomic[int] = arc.new_atomic(0)
	prompts             []PromptInfo
	dirty_prompts       []DirtyPromptInfo
	calls               []string
}

fn (mut h MockHost) next() u64 {
	h.next_id++
	return h.next_id
}

fn (mut h MockHost) make_path(name string) Path {
	id := h.next()
	h.paths[id] = name
	return Path{ lease: fixture_handle(id) }
}

fn (mut h MockHost) path_from_display(display &string) Path { return h.make_path(display.clone()) }

fn (mut h MockHost) path_display(id u64) string { return h.paths[id].clone() }

fn (mut h MockHost) path_components(id u64) []u64 {
	mut result := []u64{}
	for part in h.paths[id].split('/') {
		if part.len > 0 {
			component := h.next()
			h.components[component] = part
			result << component
		}
	}
	return result
}

fn ascii_equal(a &string, b &string) bool {
	left := *a
	right := *b
	if left.len != right.len { return false }
	for i in 0 .. left.len {
		l := if left[i] >= `A` && left[i] <= `Z` { left[i] + 32 } else { left[i] }
		r := if right[i] >= `A` && right[i] <= `Z` { right[i] + 32 } else { right[i] }
		if l != r { return false }
	}
	return true
}

fn (mut h MockHost) component_matches_ignore_ascii_case(id u64, name &string) bool {
	component := h.components[id]
	return ascii_equal(&component, name)
}

fn path_prefix(path &string, root &string) bool {
	return root.len == 0 || *path == *root || path.starts_with('${root.trim_right('/')}/')
}

fn (mut h MockHost) path_starts_with(path_id u64, root_id u64) bool {
	path := h.paths[path_id]
	root := h.paths[root_id]
	return path_prefix(&path, &root)
}

fn (mut h MockHost) path_strip_prefix(path_id u64, root_id u64) ?Path {
	if h.strip_failure || !h.path_starts_with(path_id, root_id) { return none }
	path := h.paths[path_id]
	root := h.paths[root_id]
	if root.len == 0 { return h.make_path(path.clone()) }
	if path == root { return h.make_path(''.to_owned()) }
	return h.make_path(path[root.trim_right('/').len + 1..].to_owned())
}

fn (mut h MockHost) path_join(path_id u64, suffix_id u64) Path {
	return h.make_path('${h.paths[path_id].trim_right('/')}/${h.paths[suffix_id]}')
}

fn (mut h MockHost) path_is_empty(id u64) bool { return h.paths[id].len == 0 }

fn (mut h MockHost) path_parent(id u64) ?Path {
	path := h.paths[id]
	if path.len == 0 || path == '/' { return none }
	if index := path.last_index('/') {
		return h.make_path(if index == 0 { '/'.to_owned() } else { path[..index].to_owned() })
	}
	return h.make_path(''.to_owned())
}

fn (mut h MockHost) path_ancestors(id u64) []Path {
	mut result := []Path{}
	mut current := h.paths[id].clone()
	for {
		result << h.make_path(current.clone())
		if current.len == 0 || current == '/' { break }
		if index := current.last_index('/') {
			current = if index == 0 { '/'.to_owned() } else { current[..index].to_owned() }
		} else {
			current = ''.to_owned()
		}
	}
	return result
}

fn (mut h MockHost) local_settings_folder_name() string { return '.zed'.to_owned() }

fn (mut h MockHost) is_agents_skills_path(id u64) bool {
	parts := h.paths[id].split('/')
	agents := '.agents'
	skills := 'skills'
	for i in 1 .. parts.len {
		if ascii_equal(&parts[i - 1], &agents) && ascii_equal(&parts[i], &skills) { return true }
	}
	return false
}

fn (mut h MockHost) config_dir() Path { return h.make_path(h.config.clone()) }

fn (mut h MockHost) worktree_abs_paths(_ u64) []Path {
	h.calls << 'roots'
	mut result := []Path{}
	for name in h.root_names { result << h.make_path(name.clone()) }
	return result
}

fn (mut h MockHost) find_project_path(_ u64, path_id u64) ?ProjectPath {
	path := h.paths[path_id]
	h.calls << 'find:${path}'
	if h.unresolved[path] { return none }
	for root in h.root_names {
		if path_prefix(&path, &root) {
			return ProjectPath{
				worktree_id: 1
				path:        h.make_path(if path == root {
					''.to_owned()
				} else {
					path[root.trim_right('/').len + 1..].to_owned()
				})
			}
		}
	}
	if !path.starts_with('/') {
		return ProjectPath{ worktree_id: 1, path: h.make_path(path.clone()) }
	}
	return none
}

fn (mut h MockHost) worktree_snapshot(_ u64, _ u64) ?arc.Arc[NativeHandle] {
	if h.missing_worktree { return none }
	return fixture_handle(42)
}

fn (mut h MockHost) snapshot_entry(_ u64, path_id u64) ?WorktreeEntry {
	path := h.paths[path_id]
	if path !in h.entries { return none }
	spec := h.entries[path]
	return WorktreeEntry{
		is_external:     spec.external
		canonical_paths: if spec.has_canonical {
			[h.make_path(spec.canonical.clone())]
		} else {
			[]Path{}
		}
	}
}

fn (mut h MockHost) wait_handle(ticket Ticket, owners []arc.Arc[NativeHandle], paths []Path) arc.Arc[NativeHandle] {
	id := h.next()
	h.tickets[id] = ticket
	return native_handle(id, WaitRelease{ owners: owners, paths: paths, count: h.wait_releases.clone() })
}

fn (mut h MockHost) start_canonicalize(fs arc.Arc[NativeHandle], path Path, ancestors bool) arc.Arc[NativeHandle] {
	name := h.paths[path.id()].clone()
	h.calls << 'canonical:${ancestors}:${name}'
	return h.wait_handle(Ticket{ kind: .canonical, path: name, ancestors: ancestors }, [fs], [path])
}

fn (mut h MockHost) start_canonical_global_skills_dir(fs arc.Arc[NativeHandle]) arc.Arc[NativeHandle] {
	h.calls << 'global_skills'
	return h.wait_handle(Ticket{ kind: .global_skills }, [fs], []Path{})
}

fn (mut h MockHost) poll_path(id u64) PathPoll {
	if !h.path_ready { return PathPoll{} }
	ticket := h.tickets[id]
	match ticket.kind {
		.canonical {
			if h.canonical_errors[ticket.path] { return PathPoll{ ready: true } }
			name := if ticket.path in h.canonical {
				h.canonical[ticket.path].clone()
			} else {
				ticket.path.clone()
			}
			return PathPoll{ ready: true, paths: [h.make_path(name)] }
		}
		.global_skills {
			return PathPoll{
				ready: true
				paths: if h.has_global_skills {
					[h.make_path(h.global_skills.clone())]
				} else {
					[]Path{}
				}
			}
		}
		.remote_skill {
			return PathPoll{
				ready: true
				paths: if h.has_remote_skill {
					[h.make_path(h.remote_skill.clone())]
				} else {
					[]Path{}
				}
			}
		}
		else { panic('not a path ticket') }
	}
}

fn (mut h MockHost) agent_settings() arc.Arc[NativeHandle] {
	h.calls << 'settings'
	return h.settings.clone()
}

fn (mut h MockHost) decide_permission_for_path(_ &string, _ &string, settings_id u64) PermissionDecision {
	assert settings_id == 3
	h.calls << 'decision'
	return PermissionDecision{ kind: h.permission, reason: h.deny_reason.clone() }
}

fn (mut h MockHost) path_matches_always_confirm(_ &string, _ &string, settings_id u64) bool {
	assert settings_id == 3
	h.calls << 'always_confirm'
	return h.always_confirm
}

fn (mut h MockHost) markdown_inline_code(text &string) string { return '`${*text}`' }

fn (mut h MockHost) thread_project_fs(_ u64) !ProjectFs {
	h.calls << 'thread_read'
	if h.thread_read_error { return error('thread read failed') }
	return ProjectFs{ project: h.project.clone(), fs: h.fs.clone() }
}

fn (mut h MockHost) global_skill_files(project arc.Arc[NativeHandle]) arc.Arc[NativeHandle] {
	h.calls << 'global_files'
	return native_handle(h.next(), WaitRelease{ owners: [project], count: h.wait_releases.clone() })
}

fn (mut h MockHost) start_resolve_global_skill(files arc.Arc[NativeHandle], path Path) arc.Arc[NativeHandle] {
	h.calls << 'remote_skill'
	return h.wait_handle(Ticket{ kind: .remote_skill }, [files], [path])
}

fn (mut h MockHost) permission_context(tool string, paths []string, symlink bool) PermissionContext {
	id := h.next()
	h.contexts[id] = ContextInfo{ tool: tool, paths: paths, symlink: symlink }
	return PermissionContext{ lease: fixture_handle(id) }
}

fn (mut h MockHost) context_for_agent_skills(context PermissionContext) PermissionContext {
	h.contexts[context.lease.get().id].skills = true
	return context
}

fn (mut h MockHost) start_authorize(event arc.Arc[NativeHandle], title string, context PermissionContext, always bool) arc.Arc[NativeHandle] {
	h.prompts << PromptInfo{ title: title, context_id: context.lease.get().id, always: always }
	return h.wait_handle(Ticket{ kind: .authorization }, [event, context.lease.clone()], []Path{})
}

fn (mut h MockHost) spawn_authorization(work AuthorizationWork) arc.Arc[NativeHandle] {
	h.calls << 'spawn'
	box := arc.new(WorkBox{ work: [work] })
	id := h.next()
	h.work_ids << id
	h.work_weaks << box.downgrade()
	return native_handle(id, WorkRelease{ box: box, count: h.work_releases.clone() })
}

fn (mut h MockHost) poll_authorization(id u64) !bool {
	for index in 0 .. h.work_ids.len {
		if h.work_ids[index] != id { continue }
		mut owner := h.work_weaks[index].upgrade() or { return error('work released') }
		mut box := unsafe { owner.get() }
		if box.work.len == 0 {
			owner.drop()
			return true
		}
		ready := box.work[0].poll(mut h) or {
			work := box.work.pop()
			drop_owned(work)
			owner.drop()
			return err
		}
		if ready {
			work := box.work.pop()
			drop_owned(work)
		}
		owner.drop()
		return ready
	}
	assert h.tickets[id].kind == .authorization
	if h.authorization_error { return error('user rejected') }
	return h.authorization_ready
}

fn (mut h MockHost) start_decision(event arc.Arc[NativeHandle], title ?string, message ?string, options []PermissionOption) arc.Arc[NativeHandle] {
	h.dirty_prompts << DirtyPromptInfo{ title: title, message: message, options: options }
	return h.wait_handle(Ticket{ kind: .decision }, [event], []Path{})
}

fn (mut h MockHost) poll_decision(id u64) !DecisionPoll {
	assert h.tickets[id].kind == .decision
	if h.decision_error { return error('prompt cancelled') }
	return DecisionPoll{ ready: h.decision_ready, option_id: h.decision_id.clone() }
}

fn fixture_roots(mut host MockHost, names []string) []Path {
	mut result := []Path{}
	for name in names { result << host.make_path(name.clone()) }
	return result
}

fn test_canonical_roots_preserve_order_and_fall_back_after_failure() {
	mut host := MockHost{
		root_names:       ['/project', '/other']
		canonical:        {
			'/project': '/real'
		}
		canonical_errors: {
			'/other': true
		}
		path_ready:       false
	}
	project := host.project.clone()
	fs := host.fs.clone()
	mut task := canonicalize_worktree_roots(&project, &fs)
	assert !task.poll(mut host)
	assert host.calls == ['roots', 'canonical:false:/project']
	host.path_ready = true
	assert task.poll(mut host)
	values := task.take_roots()
	assert values.len == 2 && host.path_display(values[0].id()) == '/real' && host.path_display(values[1].id()) == '/other'
	assert host.calls == ['roots', 'canonical:false:/project', 'canonical:false:/other']
}

fn sensitivity_result(name string, names []string, mut host MockHost) ?SensitiveSettingsKind {
	path := host.make_path(name)
	worktree_roots := fixture_roots(mut host, names)
	fs := host.fs.clone()
	mut task := sensitive_settings_kind(&path, &worktree_roots, &fs)
	result := task.poll(mut host)
	assert result.ready
	return result.kind
}

fn resolve_result(name string, names []string, mut host MockHost) !ResolvedProjectPath {
	path := host.make_path(name)
	worktree_roots := fixture_roots(mut host, names)
	project := host.project.clone()
	return resolve_project_path(&project, &path, &worktree_roots, mut host)
}

fn test_sensitivity_raw_checks_are_case_insensitive_and_do_not_start_io() {
	mut host := MockHost{ path_ready: false }
	assert (sensitivity_result('/project/.ZeD/settings.json', ['/project'], mut host) or { panic('expected sensitive settings') }) == SensitiveSettingsKind.local
	assert (sensitivity_result('/project/.AGENTS/SkIlLs/example/SKILL.md', ['/project'], mut host) or { panic('expected sensitive settings') }) == SensitiveSettingsKind.agent_skills
	assert (sensitivity_result('/project/.zed/.agents/skills/SKILL.md', ['/project'], mut host) or { panic('expected sensitive settings') }) == SensitiveSettingsKind.local
	assert host.calls.len == 0
}

fn test_sensitivity_canonicalization_catches_traversal_and_in_project_aliases() {
	mut host := MockHost{
		canonical: {
			'/project/alias/config': '/project/.zed/settings.json'
			'/project/alias/skill':  '/project/.agents/skills/SKILL.md'
		}
	}
	assert (sensitivity_result('/project/alias/config', ['/project'], mut host) or { panic('expected sensitive settings') }) == SensitiveSettingsKind.local
	assert (sensitivity_result('/project/alias/skill', ['/project'], mut host) or { panic('expected sensitive settings') }) == SensitiveSettingsKind.agent_skills
	assert host.calls == ['canonical:true:/project/alias/config', 'canonical:true:/project/alias/skill']
}

fn test_sensitivity_strips_the_first_matching_root_before_scanning() {
	mut host := MockHost{
		canonical: {
			'/alias/file': '/.zed/project/file'
		}
	}
	assert sensitivity_result('/alias/file', ['/.zed/project'], mut host) == none
	host.canonical['/alias/file'] = '/project/.zed/file'
	assert sensitivity_result('/alias/file', ['/project/.zed', '/project'], mut host) == none
	assert (sensitivity_result('/alias/file', ['/project', '/project/.zed'], mut host) or { panic('expected sensitive settings') }) == SensitiveSettingsKind.local
}

fn test_sensitivity_global_skills_precedes_global_config_and_prefix_is_component_based() {
	mut host := MockHost{ global_skills: '/config/skills' }
	assert (sensitivity_result('/config/skills/name/SKILL.md', ['/project'], mut host) or { panic('expected sensitive settings') }) == SensitiveSettingsKind.agent_skills
	assert host.calls == ['canonical:true:/config/skills/name/SKILL.md', 'global_skills']
	host.calls.clear()
	assert (sensitivity_result('/config/settings.json', ['/project'], mut host) or { panic('expected sensitive settings') }) == SensitiveSettingsKind.global
	assert host.calls == ['canonical:true:/config/settings.json', 'global_skills',
		'canonical:true:/config']
	assert sensitivity_result('/config-other/settings.json', ['/project'], mut host) == none
	host.canonical_errors['/missing/file'] = true
	host.calls.clear()
	assert sensitivity_result('/missing/file', ['/project'], mut host) == none
	assert host.calls == ['canonical:true:/missing/file']
}

fn test_sensitivity_pending_native_waits_preserve_captures_and_cancel_on_drop() {
	mut host := MockHost{ path_ready: false }
	mut path := host.make_path('/project/file')
	path_weak := path.lease.downgrade()
	fs := host.fs.clone()
	worktree_roots := fixture_roots(mut host, ['/project'])
	mut task := sensitive_settings_kind(&path, &worktree_roots, &fs)
	assert !task.poll(mut host).ready
	assert path.lease.strong_count() == 3
	assert fs.strong_count() == 4
	path.drop()
	mut surviving := path_weak.upgrade() or { panic('lost pending path') }
	assert surviving.strong_count() == 3
	surviving.drop()
	task.drop()
	assert path_weak.upgrade() == none
	assert fs.strong_count() == 2
	assert host.wait_releases.load() == 1
}

fn test_snapshot_resolution_uses_scanner_metadata_and_all_worktree_roots() {
	mut host := MockHost{
		entries: {
			'ordinary': EntrySpec{}
			'cross':    EntrySpec{ external: true, has_canonical: true, canonical: '/other/real' }
			'escape':   EntrySpec{ external: true, has_canonical: true, canonical: '/outside/real' }
		}
	}
	ordinary := resolve_result('/project/ordinary', ['/project', '/other'], mut host) or { panic(err) }
	assert ordinary.kind == .safe
	cross := resolve_result('/project/cross', ['/project', '/other'], mut host) or { panic(err) }
	assert cross.kind == .safe
	escape := resolve_result('/project/escape', ['/project', '/other'], mut host) or { panic(err) }
	assert escape.kind == .symlink_escape
	assert host.path_display(escape.project_path.path.id()) == 'escape'
	assert host.path_display(escape.canonical_targets[0].id()) == '/outside/real'
	assert host.calls == ['find:/project/ordinary', 'find:/project/cross', 'find:/project/escape']
}

fn test_snapshot_resolution_uses_ancestor_suffix_and_permits_missing_metadata() {
	mut host := MockHost{
		entries: {
			'link':         EntrySpec{ external: true, has_canonical: true, canonical: '/outside' }
			'link/sub/new': EntrySpec{ external: true }
		}
	}
	escape := resolve_result('/project/link/sub/new', ['/project'], mut host) or { panic(err) }
	assert escape.kind == .symlink_escape
	assert host.path_display(escape.canonical_targets[0].id()) == '/outside/sub/new'
	host.entries['link'] = EntrySpec{ external: true, has_canonical: true, canonical: '/other' }
	cross := resolve_result('/project/link/sub/new', ['/project', '/other'], mut host) or { panic(err) }
	assert cross.kind == .safe
	host.entries['link/sub'] = EntrySpec{}
	verified := resolve_result('/project/link/sub/new', ['/project'], mut host) or { panic(err) }
	assert verified.kind == .safe
	unknown := resolve_result('/project/unscanned/new', ['/project'], mut host) or { panic(err) }
	assert unknown.kind == .safe
}

fn test_snapshot_resolution_error_messages_preserve_the_display_path() {
	mut host := MockHost{}
	if _ := resolve_result('/outside/file', ['/project'], mut host) {
		assert false
	} else {
		assert err.msg() == 'Path /outside/file is not in the project'
	}
	host.missing_worktree = true
	if _ := resolve_result('/project/file', ['/project'], mut host) {
		assert false
	} else {
		assert err.msg() == 'Could not resolve path /project/file'
	}
	host.missing_worktree = false
	host.strip_failure = true
	host.entries['link'] = EntrySpec{ external: true, has_canonical: true, canonical: '/outside' }
	if _ := resolve_result('/project/link/new', ['/project'], mut host) {
		assert false
	} else {
		assert err.msg() == 'Path /project/link/new could not be resolved in the project'
	}
}

fn test_escape_collection_borrows_displays_preserves_order_and_does_not_deduplicate() {
	mut host := MockHost{
		entries: {
			'source':      EntrySpec{ external: true, has_canonical: true, canonical: '/outside/source' }
			'destination': EntrySpec{ external: true, has_canonical: true, canonical: '/outside/destination' }
		}
	}
	project := host.project.clone()
	worktree_roots := fixture_roots(mut host, ['/project'])
	source := display_path('/project/source'.to_owned())
	destination := display_path('/project/destination'.to_owned())
	escapes := collect_symlink_escapes(&project, &source, &destination, &worktree_roots, mut host)
	assert escapes.len() == 2
	assert escapes.get(0).display() == source.text() && escapes.get(1).display() == destination.text()
	assert host.path_display(escapes.get(0).canonical_target.id()) == '/outside/source'
	assert host.path_display(escapes.get(1).canonical_target.id()) == '/outside/destination'
	duplicates := collect_symlink_escapes(&project, &source, &source, &worktree_roots, mut host)
	assert duplicates.len() == 2 && duplicates.get(0).display() == source.text() && duplicates.get(1).display() == source.text()
	out_of_project := display_path('/not-in-project'.to_owned())
	assert detect_symlink_escape(&project, &out_of_project, &worktree_roots, mut host) == none
	assert host.prompts.len == 0 && host.work_ids.len == 0
}

fn consume_display_owner(display DisplayPath) {
	assert display.text().len > 0
}

fn test_display_guard_preserves_original_bytes_after_an_unchecked_aggregate_owner_move() {
	mut host := MockHost{}
	text := 'stable display'.to_owned()
	original_bytes := uint(text.str)
	display := display_path(text)
	weak := display.downgrade()
	mut escape := symlink_escape(&display, host.make_path('/target'))
	assert display.strong_count() == 2
	assert uint(escape.display().str) == original_bytes
	// Upstream currently permits this aggregate loan move. The retained
	// same-storage owner makes it safe without replacing the string with a copy.
	consume_display_owner(display)
	assert *escape.display() == 'stable display'
	mut retained := weak.upgrade() or { panic('display guard released too early') }
	assert retained.strong_count() == 2 && uint(retained.get().text.str) == original_bytes
	retained.drop()
	escape.drop()
	assert weak.upgrade() == none
}

fn test_collected_display_guards_release_each_original_owner_after_collection_drop() {
	mut host := MockHost{ entries: {
		'source':      EntrySpec{ external: true, has_canonical: true, canonical: '/outside/source' }
		'destination': EntrySpec{ external: true, has_canonical: true, canonical: '/outside/destination' }
	} }
	project := host.project.clone()
	worktree_roots := fixture_roots(mut host, ['/project'])
	source := display_path('/project/source'.to_owned())
	destination := display_path('/project/destination'.to_owned())
	source_weak := source.downgrade()
	destination_weak := destination.downgrade()
	source_bytes := uint(source.text().str)
	destination_bytes := uint(destination.text().str)
	mut escapes := collect_symlink_escapes(&project, &source, &destination, &worktree_roots, mut host)
	assert source.strong_count() == 3 && destination.strong_count() == 3
	consume_display_owner(source)
	consume_display_owner(destination)
	assert escapes.len() == 2
	assert uint(escapes.get(0).display().str) == source_bytes && uint(escapes.get(1).display().str) == destination_bytes
	assert *escapes.get(0).display() == '/project/source' && *escapes.get(1).display() == '/project/destination'
	escapes.drop()
	assert source_weak.upgrade() == none && destination_weak.upgrade() == none
}

fn test_empty_escape_collection_keeps_its_lifetime_views_valid_until_drop() {
	mut host := MockHost{}
	project := host.project.clone()
	worktree_roots := fixture_roots(mut host, ['/project'])
	source := display_path('/project/source'.to_owned())
	destination := display_path('/project/destination'.to_owned())
	source_weak := source.downgrade()
	destination_weak := destination.downgrade()
	mut escapes := collect_symlink_escapes(&project, &source, &destination, &worktree_roots, mut host)
	assert escapes.len() == 0 && source.strong_count() == 2 && destination.strong_count() == 2
	consume_display_owner(source)
	consume_display_owner(destination)
	assert *escapes.source_path == '/project/source' && *escapes.destination_path == '/project/destination'
	escapes.drop()
	assert source_weak.upgrade() == none && destination_weak.upgrade() == none
}

fn test_symlink_prompts_use_exact_single_and_multiple_target_wording() {
	mut host := MockHost{ authorization_ready: false }
	event := fixture_handle(90)
	tool := 'move'
	source := display_path('source'.to_owned())
	destination := display_path('destination'.to_owned())
	escapes := symlink_escapes(&source, &destination, [
		symlink_escape(&source, host.make_path('/outside/source')),
		symlink_escape(&destination, host.make_path('/outside/destination')),
	])
	mut single := authorize_symlink_access(&tool, source.text(), &escapes.get(0).canonical_target, &event, mut host)
	assert !single.poll(mut host) or { panic(err) }
	mut multiple := authorize_symlink_escapes(&tool, &escapes, &event, mut host)
	assert !multiple.poll(mut host) or { panic(err) }
	assert host.prompts[0].title == '`source` points outside the project (symlink to `/outside/source`)'
	assert host.prompts[1].title == '`source` → `/outside/source` and `destination` → `/outside/destination` (symlinks outside project)'
	for prompt in host.prompts {
		assert prompt.always && host.contexts[prompt.context_id].symlink
	}
	assert host.contexts[host.prompts[1].context_id].paths == ['/outside/source', '/outside/destination']
	assert host.contexts[host.prompts[1].context_id].tool == 'move'
	assert event.strong_count() == 3
	single.drop()
	multiple.drop()
	assert event.strong_count() == 1 && host.wait_releases.load() == 2
}

fn test_sensitive_prompt_suffixes_and_agent_skills_context_are_preserved() {
	mut host := MockHost{}
	event := fixture_handle(90)
	title := 'Edit `file`'
	mut ordinary := authorize_with_sensitive_settings(none, host.permission_context('edit', ['file'], false), &title, &event, mut host)
	mut local := authorize_with_sensitive_settings(.local, host.permission_context('edit', ['file'], false), &title, &event, mut host)
	mut global := authorize_with_sensitive_settings(.global, host.permission_context('edit', ['file'], false), &title, &event, mut host)
	mut skill := authorize_with_sensitive_settings(.agent_skills, host.permission_context('edit', ['file'], false), &title, &event, mut host)
	assert ordinary.poll(mut host) or { panic(err) }
	assert local.poll(mut host) or { panic(err) }
	assert global.poll(mut host) or { panic(err) }
	assert skill.poll(mut host) or { panic(err) }
	assert host.prompts.map(it.title) == ['Edit `file`', 'Edit `file` (local settings)',
		'Edit `file` (settings)', 'Edit `file` (agent skills)']
	assert host.prompts.map(it.always) == [false, true, true, true]
	assert !host.contexts[host.prompts[0].context_id].skills
	assert host.contexts[host.prompts[3].context_id].skills
	assert event.strong_count() == 1 && host.wait_releases.load() == 4
}

fn file_edit(name string, thread_ref &arc.Weak[NativeHandle], event &arc.Arc[NativeHandle], mut host MockHost) AuthorizationTask {
	path := host.make_path(name)
	tool := 'edit_file'
	return authorize_file_edit(&tool, &path, thread_ref, event, mut host)
}

fn test_explicit_deny_precedes_every_other_authorization_check() {
	mut host := MockHost{ permission: .deny, always_confirm: true, has_remote_skill: true }
	owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	event := fixture_handle(90)
	mut task := file_edit('/project/.zed/settings.json', &thread_ref, &event, mut host)
	assert host.calls == ['settings', 'decision']
	assert host.work_ids.len == 0 && host.prompts.len == 0
	assert event.strong_count() == 1 && host.settings.strong_count() == 1
	if _ := task.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'configured denial'
	}
	host.permission = .allow
	if _ := task.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'configured denial'
	}
	assert host.calls == ['settings', 'decision']
}

fn test_direct_symlink_approval_precedes_allow_sensitive_settings_and_always_confirm() {
	mut host := MockHost{
		permission:     .allow
		always_confirm: true
		entries:        {
			'.zed/settings.json': EntrySpec{ external: true, has_canonical: true, canonical: '/outside/settings.json' }
		}
	}
	owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	event := fixture_handle(90)
	mut task := file_edit('/project/.zed/settings.json', &thread_ref, &event, mut host)
	assert task.poll(mut host) or { panic(err) }
	assert host.prompts.len == 1
	assert host.prompts[0].title == '`/project/.zed/settings.json` points outside the project (symlink to `/outside/settings.json`)'
	assert host.prompts[0].always
	context := host.contexts[host.prompts[0].context_id]
	assert context.symlink && !context.skills && context.paths == ['/outside/settings.json']
	assert host.calls == ['settings', 'decision', 'always_confirm', 'spawn', 'thread_read', 'roots',
		'canonical:false:/project', 'find:/project/.zed/settings.json']
	assert owner.strong_count() == 1 && event.strong_count() == 1
	assert host.project.strong_count() == 1 && host.fs.strong_count() == 1
}

fn test_create_mode_parent_symlink_prompt_keeps_parent_target_and_original_display() {
	mut host := MockHost{
		permission: .allow
		unresolved: {
			'/project/link/new': true
		}
		entries:    {
			'link': EntrySpec{ external: true, has_canonical: true, canonical: '/outside' }
		}
	}
	owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	event := fixture_handle(90)
	mut task := file_edit('/project/link/new', &thread_ref, &event, mut host)
	assert task.poll(mut host) or { panic(err) }
	assert host.prompts.len == 1
	assert host.prompts[0].title == '`/project/link/new` points outside the project (symlink to `/outside`)'
	assert host.contexts[host.prompts[0].context_id].paths == ['/outside']
	assert host.calls[host.calls.len - 2..] == ['find:/project/link/new', 'find:/project/link']
}

fn test_confirm_defaults_allow_ordinary_project_files_but_prompt_outside_project() {
	mut host := MockHost{}
	owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	event := fixture_handle(90)
	mut inside := file_edit('/project/file', &thread_ref, &event, mut host)
	assert inside.poll(mut host) or { panic(err) }
	assert host.prompts.len == 0 && 'remote_skill' in host.calls
	mut outside := file_edit('/outside/file', &thread_ref, &event, mut host)
	assert outside.poll(mut host) or { panic(err) }
	assert host.prompts.len == 1 && !host.prompts[0].always
	assert host.prompts[0].title == 'Edit `/outside/file`'
	assert host.contexts[host.prompts[0].context_id].paths == ['/outside/file']
	assert !host.contexts[host.prompts[0].context_id].symlink
}

fn test_explicit_allow_skips_ordinary_prompt_only_after_sensitive_and_remote_checks() {
	mut host := MockHost{ permission: .allow, always_confirm: true }
	owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	event := fixture_handle(90)
	mut task := file_edit('/outside/file', &thread_ref, &event, mut host)
	assert task.poll(mut host) or { panic(err) }
	assert host.prompts.len == 0
	assert 'canonical:true:/outside/file' in host.calls && 'global_skills' in host.calls && 'canonical:true:/config' in host.calls && 'remote_skill' in host.calls
	assert event.strong_count() == 1 && host.project.strong_count() == 1 && host.fs.strong_count() == 1
}

fn test_explicit_allow_never_skips_sensitive_settings_or_remote_global_skill_prompts() {
	mut host := MockHost{ permission: .allow }
	owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	event := fixture_handle(90)
	mut local := file_edit('/project/.ZED/settings.json', &thread_ref, &event, mut host)
	assert local.poll(mut host) or { panic(err) }
	assert host.prompts[0].title == 'Edit `/project/.ZED/settings.json` (local settings)' && host.prompts[0].always
	assert 'canonical:true:/project/.ZED/settings.json' !in host.calls && 'remote_skill' !in host.calls
	mut raw_skill := file_edit('/project/.agents/skills/SKILL.md', &thread_ref, &event, mut host)
	assert raw_skill.poll(mut host) or { panic(err) }
	assert host.prompts[1].title == 'Edit `/project/.agents/skills/SKILL.md` (agent skills)'
	assert host.contexts[host.prompts[1].context_id].skills
	host.has_remote_skill = true
	mut remote := file_edit('/remote/input', &thread_ref, &event, mut host)
	assert remote.poll(mut host) or { panic(err) }
	assert host.prompts[2].title == 'Edit `/remote/input` (agent skills)' && host.prompts[2].always
	assert host.contexts[host.prompts[2].context_id].skills && 'remote_skill' in host.calls
}

fn test_always_confirm_uses_the_original_settings_snapshot_and_never_redecides() {
	mut host := MockHost{ always_confirm: true, path_ready: false }
	owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	event := fixture_handle(90)
	mut task := file_edit('/project/file', &thread_ref, &event, mut host)
	assert !task.poll(mut host) or { panic(err) }
	// Changing settings after spawn must not replace the captured decision.
	host.permission = .allow
	host.always_confirm = false
	host.path_ready = true
	assert task.poll(mut host) or { panic(err) }
	assert host.prompts.len == 1 && host.prompts[0].always
	assert host.calls.filter(it == 'settings').len == 1
	assert host.calls.filter(it == 'decision').len == 1
	assert host.calls.filter(it == 'always_confirm').len == 1
}

fn test_weak_thread_failure_and_project_read_error_release_owned_work() {
	mut host := MockHost{}
	mut owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	event := fixture_handle(90)
	mut expired := file_edit('/project/file', &thread_ref, &event, mut host)
	owner.drop()
	if _ := expired.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'thread was released'
	}
	assert 'thread_read' !in host.calls && event.strong_count() == 1
	assert host.work_releases.load() == 1
	other := fixture_handle(81)
	other_ref := other.downgrade()
	host.thread_read_error = true
	mut failed := file_edit('/project/file', &other_ref, &event, mut host)
	if _ := failed.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'thread read failed'
	}
	assert other.strong_count() == 1 && event.strong_count() == 1
	assert 'roots' !in host.calls && host.work_releases.load() == 2
}

fn test_cancelling_file_edit_releases_pending_wait_and_all_strong_captures() {
	mut host := MockHost{ path_ready: false }
	mut owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	mut event := fixture_handle(90)
	event_weak := event.downgrade()
	mut path := host.make_path('/project/file')
	path_weak := path.lease.downgrade()
	tool := 'edit_file'
	mut task := authorize_file_edit(&tool, &path, &thread_ref, &event, mut host)
	assert !task.poll(mut host) or { panic(err) }
	assert owner.strong_count() == 1
	assert host.project.strong_count() == 3 && host.fs.strong_count() == 4
	assert event.strong_count() == 2 && path.lease.strong_count() == 2
	owner.drop()
	path.drop()
	event.drop()
	assert thread_ref.upgrade() == none
	task.drop()
	assert path_weak.upgrade() == none && event_weak.upgrade() == none
	assert host.project.strong_count() == 1 && host.fs.strong_count() == 1
	assert host.wait_releases.load() == 1 && host.work_releases.load() == 1
	assert host.work_weaks[0].upgrade() == none
}

fn test_prompt_waits_can_suspend_fail_and_release_captured_event_stream() {
	mut host := MockHost{ always_confirm: true, authorization_ready: false }
	owner := fixture_handle(80)
	thread_ref := owner.downgrade()
	event := fixture_handle(90)
	mut task := file_edit('/project/file', &thread_ref, &event, mut host)
	assert !task.poll(mut host) or { panic(err) }
	assert host.prompts.len == 1 && event.strong_count() == 3
	host.authorization_error = true
	if _ := task.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'user rejected'
	}
	assert event.strong_count() == 1 && host.project.strong_count() == 1 && host.fs.strong_count() == 1
	host.authorization_error = false
	if _ := task.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'user rejected'
	}
	assert host.prompts.len == 1 && host.work_releases.load() == 1
}

fn test_dirty_buffer_prompts_preserve_messages_options_and_decision_ids() {
	mut host := MockHost{ decision_ready: false }
	event := fixture_handle(90)
	mut edit := authorize_dirty_buffer(.edit, &event, mut host)
	assert !edit.poll(mut host) or { panic(err) }.ready
	assert host.dirty_prompts[0].title == none
	assert (host.dirty_prompts[0].message or { panic('missing message') }) == 'This file has unsaved changes. Do you want to save or discard them before the agent continues editing?'
	assert host.dirty_prompts[0].options == [
		PermissionOption{ id: 'save', label: 'Save', kind: .allow_once },
		PermissionOption{ id: 'discard', label: 'Discard', kind: .reject_once },
	]
	assert event.strong_count() == 2
	host.decision_ready = true
	edit_result := edit.poll(mut host) or { panic(err) }
	assert edit_result.ready && (edit_result.decision or { panic('missing decision') }) == .save
	assert event.strong_count() == 1
	host.decision_id = 'discard'
	assert (edit.poll(mut host) or { panic(err) }.decision or { panic('missing decision') }) == .save
	mut discard := authorize_dirty_buffer(.edit, &event, mut host)
	assert (discard.poll(mut host) or { panic(err) }.decision or { panic('missing decision') }) == .discard
	mut overwrite := authorize_dirty_buffer(.overwrite, &event, mut host)
	assert (host.dirty_prompts[2].message or { panic('missing message') }) == 'This file has unsaved changes and the agent wants to overwrite it.'
	assert host.dirty_prompts[2].options == [
		PermissionOption{ id: 'discard', label: 'Overwrite', kind: .allow_once },
		PermissionOption{ id: 'keep', label: 'Cancel', kind: .reject_once },
	]
	host.decision_id = 'keep'
	assert (overwrite.poll(mut host) or { panic(err) }.decision or { panic('missing decision') }) == .keep
	assert host.wait_releases.load() == 3 && event.strong_count() == 1
}

fn test_dirty_buffer_unexpected_ids_native_errors_and_cancellation_preserve_owners() {
	mut host := MockHost{ decision_id: 'unknown' }
	mut event := fixture_handle(90)
	event_weak := event.downgrade()
	mut unknown := authorize_dirty_buffer(.edit, &event, mut host)
	if _ := unknown.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'Unexpected dirty-buffer decision option_id: unknown'
	}
	host.decision_id = 'save'
	if _ := unknown.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'Unexpected dirty-buffer decision option_id: unknown'
	}
	host.decision_error = true
	mut failed := authorize_dirty_buffer(.overwrite, &event, mut host)
	if _ := failed.poll(mut host) {
		assert false
	} else {
		assert err.msg() == 'prompt cancelled'
	}
	host.decision_error = false
	host.decision_ready = false
	mut cancelled := authorize_dirty_buffer(.edit, &event, mut host)
	assert !cancelled.poll(mut host) or { panic(err) }.ready
	assert event.strong_count() == 2
	event.drop()
	cancelled.drop()
	assert event_weak.upgrade() == none && host.wait_releases.load() == 3
}
