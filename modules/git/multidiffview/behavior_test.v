// vtest vflags: -ownership
module multidiffview

import sync.arc

fn release(_ u64) {}

struct Host {
mut:
	next            u64
	paths           []string
	display_paths   []string
	sort_prefixes   []u64
	closed          bool
	attached        bool
	emitted         int
	language_set    int
	has_buffer      bool = true
	has_diff        bool = true
	has_breadcrumbs bool = true
	has_font        bool
	deactivated     bool
	added           bool
	history         u64
	saved           SaveOptions
}

// This test adapter models the Unix Path and RelPath operations used by the
// fixtures. Production hosts supply their native platform implementations.
fn fixture_components(path &string) []string {
	mut parts := []string{}
	if path.starts_with('/') { parts << '/' }
	for part in path.split('/') {
		if part.len == 0 || (part == '.' && parts.len > 0) { continue }
		parts << part.clone()
	}
	return parts
}

fn fixture_path(parts &[]string) string {
	if parts.len == 0 { return '' }
	if parts[0] == '/' { return '/' + parts[1..].join('/') }
	return parts.join('/')
}

fn fixture_starts_with(path &string, prefix &string) bool {
	parts := fixture_components(path)
	base := fixture_components(prefix)
	if base.len > parts.len { return false }
	for ix in 0 .. base.len { if base[ix] != parts[ix] { return false } }
	return true
}

fn fixture_pop(path &string) ?string {
	parts := fixture_components(path)
	if parts.len == 0 || (parts.len == 1 && parts[0] == '/') { return none }
	retained := parts[..parts.len - 1].clone()
	return fixture_path(&retained)
}

fn fixture_strip_prefix(path &string, prefix &string) ?string {
	if !fixture_starts_with(path, prefix) { return none }
	parts := fixture_components(path)
	base := fixture_components(prefix)
	retained := parts[base.len..].clone()
	return fixture_path(&retained)
}

fn fixture_file_name(path &string) ?string {
	parts := fixture_components(path)
	if parts.len == 0 { return none }
	name := &parts[parts.len - 1]
	if *name == '/' || *name == '.' || *name == '..' { return none }
	return name.clone()
}

fn fixture_normalize_relative(path &string, _ bool) ?string {
	if path.starts_with('/') { return none }
	mut parts := []string{}
	for component in path.split('/') {
		if component.len == 0 || component == '.' { continue }
		if component == '..' {
			if parts.len == 0 { return none }
			parts.delete_last()
		} else {
			parts << component.clone()
		}
	}
	return parts.join('/')
}

fn fixture_paths() PathApi {
	return PathApi{ starts_with: fixture_starts_with, pop: fixture_pop, strip_prefix: fixture_strip_prefix, file_name: fixture_file_name, normalize_relative: fixture_normalize_relative }
}

fn (mut host Host) path_api() PathApi { return fixture_paths() }

fn (mut host Host) open_local_buffer(project &Resource, path &string) !Resource {
	host.paths << path.clone()
	host.next++
	return resource(host.next, release)
}

fn (mut host Host) build_buffer_diff(old_buffer &Resource, new_buffer &Resource) !Resource {
	host.next++
	return resource(host.next, release)
}

fn (mut host Host) hunk_ranges(buffer &Resource, diff &Resource) ![]PointRange {
	return [PointRange{Point{1, 0}, Point{3, 0}}]
}

fn (mut host Host) create_multibuffer_read_write_expanded() !Resource {
	return resource(10, release)
}

fn (mut host Host) set_excerpts(multibuffer &Resource, sort_prefix u64, path string, buffer Resource, ranges []PointRange, context_lines u32) {
	assert context_lines == 3 && ranges.len == 1
	host.display_paths << path
	host.sort_prefixes << sort_prefix
}

fn (mut host Host) add_diff(multibuffer &Resource, diff Resource) {}

fn (mut host Host) create_editor(multibuffer Resource, project Resource, workspace Resource, style &string, hidden bool) !Resource {
	assert hidden && *style == 'split'
	return resource(11, release)
}

fn (mut host Host) subscribe(target &Resource, kind SubscriptionKind) !Resource {
	return resource(20 + u64(kind), release)
}

fn (mut host Host) attach_view(editor Resource, workspace &Resource, activate bool, focus bool) {
	assert activate && focus
	host.attached = true
}

fn (mut host Host) close_left_dock(workspace &Resource) { host.closed = true }

fn (mut host Host) buffer(multibuffer &Resource, id u64) ?Resource {
	if !host.has_buffer { return none }
	return resource(30, release)
}

fn (mut host Host) diff_for(multibuffer &Resource, id u64) ?Resource {
	if !host.has_diff { return none }
	return resource(31, release)
}

fn (mut host Host) language(buffer &Resource) ?Resource { return resource(32, release) }

fn (mut host Host) base_text_buffer(diff &Resource) Resource { return resource(33, release) }

fn (mut host Host) set_language_async(buffer &Resource, language ?Resource) {
	assert buffer.id() == 33 && language?.id() == 32
	host.language_set++
}

fn (mut host Host) emit_editor_event(event EditorEvent) { host.emitted++ }

fn (mut host Host) focus_handle(editor &Resource) u64 { return editor.id() }

fn (mut host Host) to_item_events(event EditorEvent) []ItemEvent {
	native := (event.native or { panic('missing native event') }).clone()
	assert native.id() == 90
	return [.update_tab, .update_breadcrumbs]
}

fn (mut host Host) deactivate(editor &Resource) { host.deactivated = true }

fn (mut host Host) act_as_type(editor &Resource, type_name &string) OptionalResource {
	return OptionalResource{editor.clone()}
}

fn (mut host Host) active_project_path(editor &Resource) ?ProjectPath {
	return ProjectPath{resource(40, release)}
}

fn (mut host Host) set_nav_history_on_rhs(editor &Resource, history NavHistory) {
	host.history = history.owner.id()
}

fn (mut host Host) navigate(editor &Resource, data Resource) bool { return true }

fn (mut host Host) breadcrumbs(editor &Resource) ?Breadcrumbs {
	if !host.has_breadcrumbs { return none }
	if host.has_font {
		return Breadcrumbs{[HighlightedText{resource(50, release)}], NativeFont{resource(51, release)}}
	}
	return Breadcrumbs{[HighlightedText{resource(50, release)}], none}
}

fn (mut host Host) added_to_workspace(editor &Resource, workspace &Resource) { host.added = true }

fn (mut host Host) can_save(editor &Resource) bool { return true }

fn (mut host Host) save(editor &Resource, options SaveOptions, project Resource) ! {
	host.saved = options
}

fn test_component_common_prefix_and_display_fallback() {
	path_api := fixture_paths()
	assert common_prefix(&[]string{}, &path_api) == none
	assert common_prefix(&['/a/b/file', '/a/b/other'], &path_api)? == '/a/b'
	assert common_prefix(&['/a/b', '/a/beta'], &path_api)? == '/a'
	assert common_prefix(&['relative/a', 'other/b'], &path_api)? == ''
	path := '/a/b/file'
	assert display_path(&path, '/a/b', &path_api) == 'file'
	assert display_path(&path, '/a/b/file', &path_api) == ''
	assert display_path(&path, none, &path_api) == 'file'
}

fn test_open_preserves_pair_order_excerpt_sort_and_native_setup() {
	mut host := Host{}
	workspace := resource(100, release)
	task := open([DiffPair{'/old/a', '/new/a'}, DiffPair{'/old/b', '/new/b'}], resource(101, release), &workspace, 3, 'split')
	view := run_open(task, mut host)!
	assert host.paths == ['/old/a', '/new/a', '/old/b', '/new/b']
	assert host.display_paths == ['a', 'b'] && host.sort_prefixes == [u64(0), 1]
	assert host.closed && host.attached && view.title() == 'Diff (2 files)'
	assert view.tab_icon()?.name == 'Diff' && view.breadcrumb_location() == 'PrimaryLeft'
	assert view.focus_handle(mut host) == 11 && view.can_save(mut host)
	assert view.render().id() == 11 && view.as_searchable().id() == 11
}

fn test_subscriptions_filter_events_and_missing_language_targets() {
	mut host := Host{}
	style := 'split'
	view := new(resource(1, release), resource(2, release), 1, resource(3, release), &style, mut host)!
	view.on_editor_event(EditorEvent{ kind: .selections_changed, local: false }, mut host)
	view.on_editor_event(EditorEvent{ kind: .other, local: true }, mut host)
	view.on_editor_event(EditorEvent{ kind: .selections_changed, local: true }, mut host)
	assert host.emitted == 1
	view.on_multibuffer_event(EditorEvent{ kind: .language_changed, buffer_id: 7 }, mut host)
	assert host.language_set == 1
	host.has_buffer = false
	view.on_multibuffer_event(EditorEvent{ kind: .language_changed }, mut host)
	assert host.language_set == 1
	host.has_buffer = true
	host.has_diff = false
	view.on_multibuffer_event(EditorEvent{ kind: .language_changed }, mut host)
	assert host.language_set == 1
	assert view.title() == 'Diff (1 file)'
}

fn test_native_path_boundaries_preserve_single_root_and_normalize_relative_result() {
	path_api := fixture_paths()
	assert common_prefix(&['a//b/./c'], &path_api)? == 'a//b/./c'
	path := '/a/b/../c'
	assert display_path(&path, '/a', &path_api) == 'c'
	escaping := '/a/../c'
	assert display_path(&escaping, '/a', &path_api) == 'untitled'
	root := '/'
	assert display_path(&root, none, &path_api) == 'untitled'
	assert common_prefix(&['/a', '/b'], &path_api)? == '/'
	assert common_prefix(&['/a', 'relative'], &path_api)? == ''
}

fn test_editor_forwarding_and_optional_breadcrumbs() {
	mut host := Host{}
	style := 'split'
	view := new(resource(1, release), resource(2, release), 1, resource(3, release), &style, mut host)!
	self_handle := resource(60, release)
	own_type := 'MultiDiffView'
	editor_type := 'Editor'
	retained_self := view.act_as_type(&own_type, &self_handle, mut host)?
	retained_editor := view.act_as_type(&editor_type, &self_handle, mut host)?
	assert retained_self.id() == 60 && retained_editor.id() == 11
	assert self_handle.owner.strong_count() == 2
	assert view.editor.owner.strong_count() == 2
	crumbs := view.breadcrumbs(mut host)?
	assert crumbs.items.len == 1 && crumbs.items[0].native.id() == 50 && crumbs.font == none
	host.has_font = true
	styled_crumbs := view.breadcrumbs(mut host)?
	assert styled_crumbs.font?.native.id() == 51
	host.has_breadcrumbs = false
	assert view.breadcrumbs(mut host) == none
	project_path := view.active_project_path(mut host)?
	assert project_path.native.id() == 40
	assert view.tab_tooltip_text()? == view.title()
	assert view.tab_content_text(1) == view.title()
	assert view.telemetry_event_text()? == 'Diff View Opened'
	view.deactivated(mut host)
	view.added_to_workspace(&self_handle, mut host)
	view.set_nav_history(NavHistory{resource(70, release)}, mut host)
	assert view.navigate(resource(80, release), mut host)
	assert SaveOptions{}.format
	view.save(SaveOptions{ format: false, force_format: true, autosave: true }, resource(2, release), mut host)!
	assert host.deactivated && host.added && host.history == 70
	assert !host.saved.format && host.saved.force_format && host.saved.autosave
	assert to_item_events(EditorEvent{ kind: .other, native: resource(90, release) }, mut host) == [
		ItemEvent.update_tab,
		.update_breadcrumbs,
	]
}

fn retained_editor_with_subscription_probes(mut host Host) !(Resource, arc.Weak[Lease], arc.Weak[Lease]) {
	style := 'split'
	view := new(resource(1, release), resource(2, release), 1, resource(3, release), &style, mut host)!
	editor_subscription := view.editor_event_subscription.owner.downgrade()
	language_subscription := view.buffer_language_subscription.owner.downgrade()
	return view.render(), editor_subscription, language_subscription
}

fn task_with_expired_workspace() OpenTask {
	workspace := resource(100, release)
	return open([DiffPair{'old', 'new'}], resource(101, release), &workspace, 3, 'split')
}

fn test_shared_editor_survives_view_and_subscriptions_expire() {
	mut host := Host{}
	retained, editor_subscription, language_subscription := retained_editor_with_subscription_probes(mut host)!
	assert retained.id() == 11 && retained.owner.strong_count() == 1
	assert editor_subscription.upgrade() == none
	assert language_subscription.upgrade() == none
	task := task_with_expired_workspace()
	if _ := run_open(task, mut host) {
		assert false
	} else {
		assert err.msg() == 'workspace has been released'
	}
	assert host.paths == ['old', 'new'] && !host.closed && !host.attached
}
