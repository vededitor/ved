// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

import modules.settings.settingspage

pub enum ObjectKind {
	window
	project
	workspace
	worktree
	buffer
	buffer_store
	editor
	focus
	scroll
	subscription
	title_bar
	skill_creator
	font_cache
}

pub struct WeakEntity {
pub:
	id   u64
	kind ObjectKind
}

pub struct StrongLease {
pub:
	id    u64
	token u64
	kind  ObjectKind
}

pub struct NativeObject implements IClone {
pub mut:
	id           u64
	kind         ObjectKind
	alive        bool = true
	local        bool
	owner        bool
	references   int
	dependencies []StrongLease
}

pub enum NativeOperation {
	retain
	release
	create_object
	configure_object
	bind_window_root
	destroy_object
	notify
	focus
	focus_next
	focus_previous
	register_action
	dispatch_action
	observe
	subscribe
	unsubscribe
	defer
	next_frame
	telemetry
	clipboard
	open_window
	activate_window
	remove_window
	minimize_window
	fetch_ollama_models
	prefetch_fonts
	fuzzy_search
	timer
	cancel_task
	remeasure
	scroll_top
	scroll_reveal
	scroll_by
	set_editor_text
	render_external
	create_skill_creator
	apply_skill_mode
	retry_authentication
	manage_trust
	local_workspace
	translate_paths
	find_worktree
	open_paths
	open_project_path
	create_entry
	open_buffer
	reload_buffer
	parse_settings
	rewrite_settings
	edit_buffer
	save_buffer
	update_user_settings
	debug_error
	log_error
}

pub struct NativeRequest implements IClone {
pub mut:
	id                u64
	operation         NativeOperation
	owner             WeakEntity
	object_id         u64
	other_id          u64
	window_id         u64
	text              string
	path              string
	strings           []string
	fields            map[string]string
	index             int
	end               int
	amount            f32
	flag              bool
	leases            []StrongLease
	candidates        []SearchCandidate
	settings          settingspage.SettingsContent
	previous_settings settingspage.SettingsContent
	skill_mode        SkillOpenMode
	callback          string
	completed         bool
	canceled          bool
}

pub struct NativeReply implements IClone {
pub mut:
	request_id    u64
	error         ?string
	object_id     u64
	other_id      u64
	text          string
	path          string
	strings       []string
	settings      settingspage.SettingsContent
	fuzzy_matches []FuzzyMatch
	complete      bool = true
}

pub struct WorktreeSnapshot implements IClone {
pub mut:
	id                u64
	entity            u64
	root_name         string
	root_dir          ?string
	root_is_directory bool
	visible           bool
	entries           map[string]bool
}

pub struct ProjectSnapshot implements IClone {
pub mut:
	id           u64
	worktrees    []WorktreeSnapshot
	buffer_store u64
	restricted   bool
}

pub struct WorkspaceSnapshot implements IClone {
pub mut:
	id      u64
	project u64
	window  u64
	alive   bool = true
}

pub struct MultiWorkspaceSnapshot implements IClone {
pub mut:
	id               u64
	active_workspace u64
	workspaces       []u64
	readable         bool = true
}

pub enum MigrationStatus {
	none
	succeeded
	failed
}

pub struct FileError implements IClone {
pub mut:
	parse_error     ?string
	migration       MigrationStatus
	migration_error string
}

pub struct BufferSnapshot implements IClone {
pub mut:
	id       u64
	text     string
	conflict bool
}

pub struct SettingsStore implements IClone {
pub mut:
	files    []SettingsUiFile
	contents map[string]settingspage.SettingsContent
	// Exact precedence supplied by SettingsStore's get_value_from_file contract.
	chains map[string][]SettingsUiFile
	// get_value_up_to_file has a different boundary and is supplied independently.
	up_to_chains map[string][]SettingsUiFile
	errors       map[string]FileError
}

pub struct ResolvedValue implements IClone {
pub mut:
	file  SettingsUiFile = SettingsUiFile{ kind: .defaults }
	value ?settingspage.Value
}

pub fn (store &SettingsStore) resolve(field &settingspage.SettingField, file &SettingsUiFile, before bool, cx &Host) ResolvedValue {
	chain := store.value_chain(file, before)
	for source in chain {
		if content := store.contents[source.key()] {
			if value := field.pick(&content, &cx.page_context) {
				return ResolvedValue{ file: source.clone(), value: value }
			}
		}
	}
	return ResolvedValue{}
}

pub struct PendingSearch implements IClone {
pub:
	request_id u64
	window     WeakEntity
	generation u64
	query      string
	exact      []int
}

pub struct ScheduledFrame {
pub:
	window    WeakEntity
	focus     ?u64
	remaining int
	direction int
}

pub struct PendingOpen implements IClone {
pub mut:
	request_id      u64
	original_window ?u64
	target          ?SettingsFileTarget
	path            ?string
	page            ?string
	skill_mode      ?SkillOpenMode
	stage           string
	workspace       WeakEntity
	project         WeakEntity
	settings_path   string
	config_dir      string
	worktree_id     u64
}

pub struct Host {
pub mut:
	native_windows               map[u64]u64
	next_id                      u64 = 1
	objects                      map[u64]NativeObject
	leases                       map[u64]StrongLease
	requests                     []NativeRequest
	replies                      map[u64]NativeReply
	bindings                     map[u64]UiBinding
	windows                      map[u64]SettingsWindow
	settings                     SettingsStore
	page_context                 settingspage.PageContext
	field_types                  map[string]FieldType
	renderers                    SettingFieldRenderer
	projects                     map[u64]ProjectSnapshot
	workspaces                   map[u64]WorkspaceSnapshot
	workspace_order              []u64
	multi_workspaces             map[u64]MultiWorkspaceSnapshot
	buffers                      map[u64]BufferSnapshot
	pending_searches             map[u64]PendingSearch
	pending_opens                []PendingOpen
	update_queue                 ProjectSettingsUpdateQueue
	focused                      u64
	focus_parents                map[u64]u64
	focus_order                  []u64
	frames                       []ScheduledFrame
	font_size                    f32 = 16
	rem_size                     f32 = 16
	staff                        bool
	debug_assertions             bool
	disable_ai                   bool
	macos                        bool
	path_separator               string = '/'
	theme_name                   string
	app_id                       string
	window_decorations           string
	decorations_environment      ?string
	display                      ?u64
	default_width                f32 = 900
	default_height               f32 = 750
	config_dir                   string
	settings_path                string
	local_settings_relative_path string = '.zed/settings.json'
	initial_project_settings     string
	native_window_count          int
	global_skills                ?[]string
	project_skills               map[u64][]string
	logs                         []string
}

pub fn (mut cx Host) alloc_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (mut cx Host) request(request NativeRequest) u64 {
	mut owned := request.clone()
	if native := cx.native_windows[owned.window_id] { owned.window_id = native }
	if owned.id == 0 { owned.id = cx.alloc_id() }
	id := owned.id
	cx.requests << owned
	return id
}

pub fn (mut cx Host) register_external(id u64, kind ObjectKind) {
	cx.objects[id] = NativeObject{ id: id, kind: kind }
	if id >= cx.next_id { cx.next_id = id + 1 }
}

pub fn (mut cx Host) local_object(kind ObjectKind) u64 {
	id := cx.alloc_id()
	cx.objects[id] = NativeObject{ id: id, kind: kind, local: true, owner: true }
	cx.request(NativeRequest{ operation: .create_object, object_id: id, text: kind.str() })
	return id
}

pub fn (cx &Host) alive(weak WeakEntity) bool {
	object := cx.objects[weak.id] or { return false }
	return object.alive && object.kind == weak.kind
}

pub fn (mut cx Host) retain(id u64) ?StrongLease {
	mut object := (cx.objects[id] or { return none }).clone()
	if !object.alive { return none }
	token := cx.alloc_id()
	lease := StrongLease{ id: id, token: token, kind: object.kind }
	object.references++
	cx.objects[id] = object
	cx.leases[token] = lease
	cx.request(NativeRequest{ operation: .retain, object_id: id, other_id: token })
	return lease
}

pub fn (mut cx Host) upgrade(weak WeakEntity) ?StrongLease {
	if !cx.alive(weak) { return none }
	return cx.retain(weak.id)
}

pub fn (mut cx Host) release(lease StrongLease) {
	if lease.token !in cx.leases { return }
	cx.leases.delete(lease.token)
	mut object := (cx.objects[lease.id] or { return }).clone()
	object.references = max(0, object.references - 1)
	cx.objects[lease.id] = object.clone()
	cx.request(NativeRequest{ operation: .release, object_id: lease.id, other_id: lease.token })
	if object.local && !object.owner && object.references == 0 { cx.drop_object(lease.id) }
}

pub fn (mut cx Host) attach(owner u64, dependency u64) {
	lease := cx.retain(dependency) or { return }
	mut object := (cx.objects[owner] or {
		cx.release(lease)
		return
	}).clone()
	object.dependencies << lease
	cx.objects[owner] = object
}

pub fn (mut cx Host) drop_object(id u64) {
	mut object := (cx.objects[id] or { return }).clone()
	if !object.local || !object.alive { return }
	object.owner = false
	if object.references > 0 {
		cx.objects[id] = object
		return
	}
	object.alive = false
	deps := object.dependencies.clone()
	object.dependencies.clear()
	cx.objects[id] = object
	for lease in deps { cx.release(lease) }
	cx.request(NativeRequest{ operation: .destroy_object, object_id: id })
}

pub fn (mut cx Host) finish(id u64, canceled bool) {
	mut leases := []StrongLease{}
	mut found := false
	for mut request in cx.requests {
		if request.id == id && !request.completed {
			request.completed = true
			request.canceled = canceled
			leases = request.leases.clone()
			found = true
			break
		}
	}
	for lease in leases { cx.release(lease) }
	if canceled && found { cx.request(NativeRequest{ operation: .cancel_task, other_id: id }) }
	cx.replies.delete(id)
}

pub fn (mut cx Host) deliver(reply NativeReply) { cx.replies[reply.request_id] = reply.clone() }

pub fn (mut cx Host) notify(id u64) {
	cx.request(NativeRequest{ operation: .notify, object_id: id })
}

pub fn (mut cx Host) log_error(text string) {
	cx.logs << text
	cx.request(NativeRequest{ operation: .log_error, text: text })
}

pub fn (mut cx Host) telemetry(name string, fields map[string]string) {
	cx.request(NativeRequest{ operation: .telemetry, text: name, fields: fields })
}

pub fn (mut cx Host) focus(id u64) {
	cx.focused = id
	cx.request(NativeRequest{ operation: .focus, object_id: id })
}

pub fn (cx &Host) contains_focus(id u64) bool {
	mut focus := cx.focused
	mut seen := map[u64]bool{}
	for focus != 0 && !seen[focus] {
		if focus == id { return true }
		seen[focus] = true
		focus = cx.focus_parents[focus] or { u64(0) }
	}
	return false
}

pub fn (mut cx Host) step_focus(direction int) {
	if cx.focus_order.len > 0 {
		mut i := cx.focus_order.index(cx.focused)
		i = (i + direction + cx.focus_order.len) % cx.focus_order.len
		cx.focused = cx.focus_order[i]
	}
	cx.request(NativeRequest{ operation: if direction > 0 { .focus_next } else { .focus_previous } })
}

pub fn (mut cx Host) release_binding(id u64) {
	binding := cx.bindings[id] or { return }
	leases := binding.leases.clone()
	cx.bindings.delete(id)
	for lease in leases { cx.release(lease) }
}

pub fn (mut cx Host) release_element(element &UiElement) {
	for binding in element.callbacks { cx.release_binding(binding.id) }
	for child in element.children { cx.release_element(&child) }
}

pub fn (window &SettingsWindow) weak() WeakEntity {
	return WeakEntity{ id: window.id, kind: .window }
}

// Rust: settings_ui.rs:414
pub fn new_non_focusable_handle(tab_index int, tab_stop bool, mut cx Host) u64 {
	handle := cx.local_object(.focus)
	cx.request(NativeRequest{ operation: .configure_object, object_id: handle, index: tab_index, flag: tab_stop, callback: 'non_focusable_focus' })
	return non_focusable_from_handle(handle, mut cx)
}

// Rust: settings_ui.rs:419
pub fn non_focusable_from_handle(handle u64, mut cx Host) u64 {
	cx.request(NativeRequest{ operation: .observe, object_id: handle, callback: 'non_focusable_focus' })
	return handle
}

// Rust: settings_ui.rs:435
pub fn non_focusable_focus_handle(handle u64) u64 { return handle }

pub fn non_focusable_on_focus(mut cx Host) { cx.step_focus(1) }

// Rust: settings_ui.rs:4745
pub fn all_projects(original ?u64, cx &Host) []u64 {
	mut result := []u64{}
	mut seen := map[u64]bool{}
	mut workspaces := cx.workspace_order.clone()
	if id := original {
		if multi := cx.multi_workspaces[id] {
			if multi.readable { workspaces << multi.workspaces }
		}
	}
	for id in workspaces {
		workspace := cx.workspaces[id] or { continue }
		if !workspace.alive { continue }
		if !seen[workspace.project] && workspace.project in cx.projects {
			seen[workspace.project] = true
			result << workspace.project
		}
	}
	return result
}

pub fn project_for_tree(original ?u64, tree_id u64, cx &Host) ?(ProjectSnapshot, WorktreeSnapshot) {
	for id in all_projects(original, cx) {
		project := cx.projects[id] or { continue }
		for tree in project.worktrees {
			if tree.id == tree_id { return project.clone(), tree.clone() }
		}
	}
	return none
}

// Matches the external SettingsStore's ordered file precedence, including the
// current-file exclusion and worktree/ancestor restriction used by reset.
pub fn (store &SettingsStore) value_chain(target &SettingsUiFile, before bool) []SettingsUiFile {
	if before {
		if chain := store.up_to_chains[target.key()] { return chain.clone() }
	} else {
		if chain := store.chains[target.key()] { return chain.clone() }
	}
	mut found := false
	mut chain := []SettingsUiFile{}
	for file in store.files {
		if !found && file.kind != .defaults {
			if file.to_settings() != target.to_settings() { continue }
			found = true
			if before { continue }
		}
		if file.kind == .project && target.kind == .project {
			ancestor := file.path == '' || target.path == file.path || target.path.starts_with(file.path.trim_right('/') + '/')
			if file.tree_id != target.tree_id || !ancestor { continue }
		}
		chain << file.clone()
	}
	return chain
}

pub fn (mut cx Host) detach(owner_id u64, dependency u64) {
	mut owner := (cx.objects[owner_id] or { return }).clone()
	for i, lease in owner.dependencies {
		if lease.id == dependency {
			owned := lease
			owner.dependencies.delete(i)
			cx.objects[owner_id] = owner
			cx.release(owned)
			return
		}
	}
}

pub fn (mut cx Host) bind_native_window(entity u64, native_window u64) {
	cx.native_windows[entity] = native_window
	cx.request(NativeRequest{ operation: .bind_window_root, object_id: entity, window_id: native_window })
}
