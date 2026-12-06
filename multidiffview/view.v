// SPDX-License-Identifier: GPL-3.0-or-later
module multidiffview

import sync.arc

pub struct Lease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct Resource implements IClone {
	owner arc.Arc[Lease]
}

pub fn resource(id u64, release fn (u64)) Resource { return Resource{arc.new(Lease{id, release})} }

pub fn (resource &Resource) id() u64 { return resource.owner.get().id }

pub struct DiffPair implements IClone {
pub:
	old_path string
	new_path string
}

pub struct Point {
pub:
	row    int
	column int
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct Entry {
pub:
	index      int
	new_path   string
	new_buffer Resource
	diff       Resource
}

pub struct LoadedEntries {
pub:
	entries     []Entry
	common_root ?string
}

pub enum EventKind {
	selections_changed
	language_changed
	other
}

pub struct EditorEvent implements IClone {
pub:
	kind      EventKind
	local     bool
	buffer_id u64
	// Retains the complete native event for Editor::to_item_events forwarding.
	native ?Resource
}

pub enum ItemEvent {
	close_item
	update_tab
	update_breadcrumbs
	edit
}

pub enum SubscriptionKind {
	editor_event
	buffer_language
}

// Opaque sibling values retain all native fields, including highlight styles,
// font features and the project path's worktree identity.
pub struct HighlightedText {
pub:
	native Resource @[required]
}

pub struct NativeFont {
pub:
	native Resource @[required]
}

pub struct ProjectPath {
pub:
	native Resource @[required]
}

pub struct Breadcrumbs {
pub:
	items []HighlightedText
	font  ?NativeFont
}

pub struct OptionalResource {
pub:
	value ?Resource
}

pub struct SaveOptions {
pub:
	format       bool = true
	force_format bool
	autosave     bool
}

pub struct NavHistory {
pub:
	owner Resource
}

// Exact native path operations used by this source. Paths are opaque owned
// strings at this boundary; the host retains Rust Path/PathBuf platform rules
// and RelPath normalization instead of treating a byte prefix as a path prefix.
pub struct PathApi {
pub:
	starts_with        fn (path &string, prefix &string) bool      @[required]
	pop                fn (path &string) ?string                   @[required]
	strip_prefix       fn (path &string, prefix &string) ?string   @[required]
	file_name          fn (path &string) ?string                   @[required]
	normalize_relative fn (path &string, local_style bool) ?string @[required]
}

// These are the sibling Project/MultiBuffer/SplittableEditor/Workspace methods
// invoked by this source. Awaiting native tasks belongs to the host scheduler.
pub interface Runtime {
mut:
	path_api() PathApi
	open_local_buffer(project &Resource, path &string) !Resource
	build_buffer_diff(old_buffer &Resource, new_buffer &Resource) !Resource
	hunk_ranges(buffer &Resource, diff &Resource) ![]PointRange
	create_multibuffer_read_write_expanded() !Resource
	set_excerpts(multibuffer &Resource, sort_prefix u64, display_path string, buffer Resource, ranges []PointRange, context_lines u32)
	add_diff(multibuffer &Resource, diff Resource)
	create_editor(multibuffer Resource, project Resource, workspace Resource, diff_style &string, hide_unstaged_hunks bool) !Resource
	subscribe(target &Resource, kind SubscriptionKind) !Resource
	attach_view(editor Resource, workspace &Resource, activate bool, focus bool)
	close_left_dock(workspace &Resource)
	buffer(multibuffer &Resource, buffer_id u64) ?Resource
	diff_for(multibuffer &Resource, buffer_id u64) ?Resource
	language(buffer &Resource) ?Resource
	base_text_buffer(diff &Resource) Resource
	set_language_async(buffer &Resource, language ?Resource)
	emit_editor_event(event EditorEvent)
	focus_handle(editor &Resource) u64
	to_item_events(event EditorEvent) []ItemEvent
	deactivate(editor &Resource)
	act_as_type(editor &Resource, type_name &string) OptionalResource
	active_project_path(editor &Resource) ?ProjectPath
	set_nav_history_on_rhs(editor &Resource, history NavHistory)
	navigate(editor &Resource, data Resource) bool
	breadcrumbs(editor &Resource) ?Breadcrumbs
	added_to_workspace(editor &Resource, workspace &Resource)
	can_save(editor &Resource) bool
	save(editor &Resource, options SaveOptions, project Resource) !
}

pub fn load_entries(pairs []DiffPair, project &Resource, mut runtime Runtime) !LoadedEntries {
	mut entries := []Entry{}
	mut paths := []string{}
	for ix in 0 .. pairs.len {
		pair := &pairs[ix]
		old_buffer := runtime.open_local_buffer(project, &pair.old_path)!
		new_buffer := runtime.open_local_buffer(project, &pair.new_path)!
		diff := runtime.build_buffer_diff(&old_buffer, &new_buffer)!
		paths << pair.new_path.clone()
		entries << Entry{ix, pair.new_path.clone(), new_buffer.clone(), diff}
	}
	path_api := runtime.path_api()
	root := common_prefix(&paths, &path_api)
	return LoadedEntries{entries, root}
}

pub fn common_prefix(paths &[]string, path_api &PathApi) ?string {
	if paths.len == 0 { return none }
	mut prefix := paths[0].clone()
	for ix in 1 .. paths.len {
		path := &(*paths)[ix]
		for !path_api.starts_with(path, &prefix) {
			parent := path_api.pop(&prefix) or { return '' }
			prefix = parent
		}
	}
	return prefix
}

pub fn display_path(path &string, root ?string, path_api &PathApi) string {
	if base := root {
		if relative := path_api.strip_prefix(path, &base) {
			return path_api.normalize_relative(&relative, true) or { 'untitled' }
		}
	}
	if name := path_api.file_name(path) {
		return path_api.normalize_relative(&name, false) or { 'untitled' }
	}
	return 'untitled'
}

pub fn register_entry(multibuffer &Resource, entry Entry, root ?string, context_lines u32, mut runtime Runtime) ! {
	ranges := runtime.hunk_ranges(&entry.new_buffer, &entry.diff)!
	path_api := runtime.path_api()
	path := display_path(&entry.new_path, root, &path_api)
	runtime.set_excerpts(multibuffer, u64(entry.index), path, entry.new_buffer.clone(), ranges, context_lines)
	runtime.add_diff(multibuffer, entry.diff.clone())
}

pub struct OpenTask {
	pairs         []DiffPair
	project       Resource
	workspace     arc.Weak[Lease]
	context_lines u32
	diff_style    string
}

pub fn open(pairs []DiffPair, project Resource, workspace &Resource, context_lines u32, diff_style string) OpenTask {
	return OpenTask{pairs, project, workspace.owner.downgrade(), context_lines, diff_style}
}

pub struct MultiDiffView {
	editor                       Resource
	multibuffer                  Resource
	editor_event_subscription    Resource
	buffer_language_subscription Resource
pub:
	file_count int
}

pub fn run_open(task OpenTask, mut runtime Runtime) !MultiDiffView {
	loaded := load_entries(task.pairs, &task.project, mut runtime)!
	workspace_owner := task.workspace.upgrade() or { return error('workspace has been released') }
	workspace := Resource{workspace_owner}
	multibuffer := runtime.create_multibuffer_read_write_expanded()!
	file_count := loaded.entries.len
	for ix in 0 .. loaded.entries.len {
		entry := &loaded.entries[ix]
		owned_entry := Entry{entry.index, entry.new_path.clone(), entry.new_buffer.clone(), entry.diff.clone()}
		register_entry(&multibuffer, owned_entry, copy_root(&loaded), task.context_lines, mut runtime)!
	}
	view := new(multibuffer, task.project, file_count, workspace.clone(), &task.diff_style, mut runtime)!
	runtime.attach_view(view.editor.clone(), &workspace, true, true)
	// Hide the left dock (file explorer) for a cleaner diff view
	runtime.close_left_dock(&workspace)
	return view
}

pub fn new(multibuffer Resource, project Resource, file_count int, workspace Resource, style &string, mut runtime Runtime) !MultiDiffView {
	editor := runtime.create_editor(multibuffer.clone(), project, workspace, style, true)!
	editor_subscription := runtime.subscribe(&editor, .editor_event)!
	// The buffers' languages may load after the diff was built, e.g. when
	// opening the view on startup via `zed --diff`. Propagate them from rhs
	// to the corresponding lhs buffers when they change.
	buffer_subscription := runtime.subscribe(&multibuffer, .buffer_language)!
	return MultiDiffView{editor, multibuffer, editor_subscription, buffer_subscription, file_count}
}

pub fn (view &MultiDiffView) on_editor_event(event EditorEvent, mut runtime Runtime) {
	if event.kind == .selections_changed && event.local { runtime.emit_editor_event(event) }
}

pub fn (view &MultiDiffView) on_multibuffer_event(event EditorEvent, mut runtime Runtime) {
	if event.kind != .language_changed { return }
	rhs := runtime.buffer(&view.multibuffer, event.buffer_id) or { return }
	diff := runtime.diff_for(&view.multibuffer, event.buffer_id) or { return }
	language := runtime.language(&rhs)
	lhs := runtime.base_text_buffer(&diff)
	runtime.set_language_async(&lhs, language)
}

pub fn (view &MultiDiffView) title() string {
	return if view.file_count == 1 { 'Diff (1 file)' } else { 'Diff (${view.file_count} files)' }
}

pub fn (view &MultiDiffView) focus_handle(mut runtime Runtime) u64 {
	return runtime.focus_handle(&view.editor)
}

pub struct Icon {
pub:
	name  string
	color string
}

pub fn (view &MultiDiffView) tab_icon() ?Icon { return Icon{'Diff', 'Muted'} }

pub fn (view &MultiDiffView) tab_tooltip_text() ?string { return view.title() }

pub fn (view &MultiDiffView) tab_content_text(detail int) string { return view.title() }

pub fn to_item_events(event EditorEvent, mut runtime Runtime) []ItemEvent {
	return runtime.to_item_events(event)
}

pub fn (view &MultiDiffView) telemetry_event_text() ?string { return 'Diff View Opened' }

pub fn (view &MultiDiffView) deactivated(mut runtime Runtime) { runtime.deactivate(&view.editor) }

pub fn (view &MultiDiffView) act_as_type(type_name &string, self_handle &Resource, mut runtime Runtime) ?Resource {
	if *type_name == 'MultiDiffView' { return self_handle.clone() }
	result := runtime.act_as_type(&view.editor, type_name)
	return result.value
}

pub fn (view &MultiDiffView) as_searchable() Resource { return view.editor.clone() }

pub fn (view &MultiDiffView) active_project_path(mut runtime Runtime) ?ProjectPath {
	return runtime.active_project_path(&view.editor)
}

pub fn (view &MultiDiffView) set_nav_history(history NavHistory, mut runtime Runtime) {
	runtime.set_nav_history_on_rhs(&view.editor, history)
}

pub fn (view &MultiDiffView) navigate(data Resource, mut runtime Runtime) bool {
	return runtime.navigate(&view.editor, data)
}

pub fn (view &MultiDiffView) breadcrumb_location() string { return 'PrimaryLeft' }

pub fn (view &MultiDiffView) breadcrumbs(mut runtime Runtime) ?Breadcrumbs {
	return runtime.breadcrumbs(&view.editor)
}

pub fn (view &MultiDiffView) added_to_workspace(workspace &Resource, mut runtime Runtime) {
	runtime.added_to_workspace(&view.editor, workspace)
}

pub fn (view &MultiDiffView) can_save(mut runtime Runtime) bool {
	return runtime.can_save(&view.editor)
}

pub fn (view &MultiDiffView) save(options SaveOptions, project Resource, mut runtime Runtime) ! {
	runtime.save(&view.editor, options, project)!
}

pub fn (view &MultiDiffView) render() Resource { return view.editor.clone() }

fn copy_root(loaded &LoadedEntries) ?string {
	if root := loaded.common_root { return root.clone() }
	return none
}
