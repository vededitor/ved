// vtest vflags: -ownership
module toolchainselector

import sync.arc

fn noop_release(_ u64) {}

fn ent(id u64) Entity { return entity(NativeLease{ id: id, release: noop_release }) }

struct ReleaseLog {
mut:
	count int
}

fn count_release(id u64) {
	if id != 0 {
		unsafe {
			mut log := &ReleaseLog(voidptr(id))
			log.count++
		}
	}
}

// Native GPUI keeps local models in its entity table. This fixture retires
// the equivalent model table when the corresponding native view is closed.
struct TestHost {
mut:
	serial            u64 = 100
	created           []WeakEntity
	path_values       map[u64]string
	style             PathStyle
	has_item          bool = true
	has_editor        bool = true
	has_buffer        bool = true
	has_language      bool = true
	has_file          bool = true
	has_worktree      bool = true
	file_root         bool
	root              string = '/project'
	file_relative     string = 'sub/file.rs'
	cwd               string = '/cwd'
	cwd_error         bool
	active_selectors  []Entity
	active_state      PollState
	active_values     []Toolchain
	path_state        PollState
	selected_paths    []string
	path_error        string
	resolve_state     PollState
	resolved          []Toolchain
	resolve_error     string
	project_paths     []ProjectPath
	metadata_state    PollState
	metadata_values   []ToolchainMetadata
	available_state   PollState
	available_values  []Toolchains
	match_state       PollState
	match_values      []StringMatch
	db_state          PollState
	db_error          string
	activation_ready  bool
	has_database      bool = true
	selector_models   []ToolchainSelector
	picker_models     []ToolchainSelectorDelegate
	add_models        []AddToolchainState
	path_delegates    []PathBrowserDelegate
	toggles           []ToggleTask
	persists          []PersistTask
	match_tasks       []MatchTask
	rendered          []Element
	factories         []SelectorFactory
	queries           map[u64]string
	editors           map[u64]string
	registered        []Action
	observed          int
	focused           []u64
	contains_focus    u64
	notifies          int
	dismissals        int
	stops             int
	scheduled_add     []WeakEntity
	scheduled_picker  []WeakEntity
	refreshes         int
	match_queries     []string
	metadata_starts   int
	available_starts  int
	available_path    string
	resolve_starts    int
	resolve_path      string
	fuzzy_starts      int
	fuzzy_query       string
	fuzzy_candidates  []StringMatchCandidate
	fuzzy_smart       bool
	fuzzy_penalize    bool
	fuzzy_max         int
	fuzzy_cancel      bool
	added             []string
	added_scopes      []ScopeKind
	removed           []string
	removed_scopes    []ScopeKind
	write_starts      int
	written           []string
	activation_starts int
	activated         []string
	dispatched        []Action
	errors            []string
	release_context   u64
}

fn (mut h TestHost) fresh() Entity {
	h.serial++
	value := ent(h.serial)
	h.created << value.downgrade()
	return value
}

fn (mut h TestHost) native_path(text string) AbsPath {
	value := h.fresh()
	h.path_values[value.id()] = text
	return AbsPath{ native: value }
}

fn (h &TestHost) path_text(path &AbsPath) string { return h.path_values[path.native.id()].clone() }

fn (mut h TestHost) observe_new_workspaces() { h.observed++ }

fn (mut h TestHost) register_workspace_action(_ &Entity, action Action) { h.registered << action }

fn (mut h TestHost) active_selector(_ &Entity) ?Entity {
	return if h.active_selectors.len > 0 { ?Entity(h.active_selectors[0].clone()) } else { none }
}

fn (mut h TestHost) active_item(_ &Entity) ?Entity {
	return if h.has_item { ?Entity(h.fresh()) } else { none }
}

fn (mut h TestHost) as_editor(_ &Entity) ?Entity {
	return if h.has_editor { ?Entity(h.fresh()) } else { none }
}

fn (mut h TestHost) active_buffer(_ &Entity) ?Entity {
	return if h.has_buffer { ?Entity(h.fresh()) } else { none }
}

fn (mut h TestHost) buffer_language(_ &Entity) ?SharedText {
	return if h.has_language { ?SharedText(shared_text('Rust')) } else { none }
}

fn (mut h TestHost) buffer_file(_ &Entity) ?BufferFile {
	return if h.has_file {
		?BufferFile(BufferFile{ worktree_id: 7, path: rel_path(h.file_relative.clone()) })
	} else {
		none
	}
}

fn (mut h TestHost) workspace_project(_ &Entity) Entity { return h.fresh() }

fn (mut h TestHost) worktree(_ &Entity, _ u64) ?Worktree {
	if !h.has_worktree { return none }
	return Worktree{ abs_path: h.native_path(h.root.clone()), root_entry_is_file: h.file_root }
}

fn (mut h TestHost) path_style(_ &Entity) PathStyle { return h.style }

fn (mut h TestHost) path_lossy(path &AbsPath) string { return h.path_text(path) }

fn (mut h TestHost) path_parent(path &AbsPath, style PathStyle) ?AbsPath {
	text := h.path_text(path)
	index := text.last_index(style.primary_separator()) or { return none }
	return h.native_path(if index == 0 { style.primary_separator() } else { text[..index] })
}

fn (mut h TestHost) path_equal(a &AbsPath, b &AbsPath) bool {
	return h.path_text(a) == h.path_text(b)
}

fn (mut h TestHost) native_strip_prefix_utf8(path &SharedText, root &AbsPath) ?string {
	text := path.text()
	base := h.path_text(root)
	if text == base { return '' }
	prefix := base + '/'
	return if text.starts_with(prefix) { ?string(text[prefix.len..]) } else { none }
}

fn (mut h TestHost) rel_parent(path &RelPath) ?RelPath {
	text := path.value.text()
	if text.len == 0 { return none }
	index := text.last_index('/') or { return rel_path('') }
	return rel_path(text[..index])
}

fn (mut h TestHost) rel_display(path &RelPath, style PathStyle) string {
	return if style == .windows { path.value.text().replace('/', '\\') } else { path.value.text() }
}

fn (mut h TestHost) project_path_starts_with(path &ProjectPath, root &ProjectPath) bool {
	if path.worktree_id != root.worktree_id { return false }
	a := path.path.value.text()
	b := root.path.value.text()
	return b.len == 0 || a == b || a.starts_with(b + '/')
}

fn (mut h TestHost) current_dir() !AbsPath {
	if h.cwd_error { return error('cwd unavailable') }
	return h.native_path(h.cwd.clone())
}

fn (mut h TestHost) path_from_string(path string) AbsPath { return h.native_path(path) }

fn (mut h TestHost) one_shot() Channel {
	return Channel{ senders: [h.fresh()], receivers: [h.fresh()] }
}

fn (mut h TestHost) new_identity(_ ViewKind) Entity { return h.fresh() }

fn (mut h TestHost) new_path_picker(identity Entity, delegate PathBrowserDelegate) Entity {
	h.path_delegates << delegate
	return identity
}

fn (mut h TestHost) replace_path_picker(_ &Entity, delegate PathBrowserDelegate) {
	h.path_delegates = [delegate]
}

fn (mut h TestHost) set_picker_query(picker &Entity, query string) {
	h.queries[picker.id()] = query
}

fn (mut h TestHost) subscribe_path_dismiss(_ &Entity, add WeakEntity) NativeLease {
	mut owned := add
	owned.drop()
	return NativeLease{ id: h.release_context, release: count_release }
}

fn (mut h TestHost) new_add_view(identity Entity, model AddToolchainState) Entity {
	h.add_models << model
	return identity
}

fn (mut h TestHost) new_search_picker(identity Entity, delegate ToolchainSelectorDelegate) Entity {
	h.picker_models << delegate
	return identity
}

fn (mut h TestHost) focus_handle(view &Entity) Entity { return ent(10000 + view.id()) }

fn (mut h TestHost) focus(handle &Entity) { h.focused << handle.id() }

fn (mut h TestHost) contains_focused(handle &Entity) bool { return handle.id() == h.contains_focus }

fn (mut h TestHost) new_focus() Entity { return h.fresh() }

fn (mut h TestHost) new_single_line_editor(text string) Entity {
	value := h.fresh()
	h.editors[value.id()] = text
	return value
}

fn (mut h TestHost) editor_text(editor &Entity) string { return h.editors[editor.id()].clone() }

fn (mut h TestHost) editor_is_empty(editor &Entity) bool { return h.editors[editor.id()].len == 0 }

fn (mut h TestHost) notify(_ &NativeLease) { h.notifies++ }

fn (mut h TestHost) stop_propagation() { h.stops++ }

fn (mut h TestHost) emit_dismiss(_ &NativeLease) { h.dismissals++ }

fn (mut h TestHost) schedule_add_poll(target WeakEntity) { h.scheduled_add << target }

fn (mut h TestHost) schedule_picker_poll(target WeakEntity) { h.scheduled_picker << target }

fn (mut h TestHost) spawn_toggle(task ToggleTask) { h.toggles << task }

fn (mut h TestHost) spawn_persist(task PersistTask) { h.persists << task }

fn (mut h TestHost) update_selector(target &NativeLease, update SelectorUpdate) ! {
	mut parked := []ToolchainSelector{}
	for h.selector_models.len > 0 {
		mut model := h.selector_models.pop()
		if weak_id(&model.identity) == target.id {
			update.apply(mut model, mut h)
			h.selector_models << model
			for parked.len > 0 { h.selector_models << parked.pop() }
			return
		}
		parked << model
	}
	for parked.len > 0 { h.selector_models << parked.pop() }
	return error('selector retired')
}

fn (mut h TestHost) update_picker(target &NativeLease, update PickerUpdate) !PickerReply {
	mut owned := update
	defer { owned.release() }
	return h.apply_picker(target, &owned)
}

fn (mut h TestHost) apply_picker(target &NativeLease, update &PickerUpdate) !PickerReply {
	mut parked := []ToolchainSelectorDelegate{}
	for h.picker_models.len > 0 {
		mut model := h.picker_models.pop()
		if weak_id(&model.identity) == target.id {
			reply := update.apply(mut model, target, mut h)
			h.picker_models << model
			for parked.len > 0 { h.picker_models << parked.pop() }
			return reply
		}
		parked << model
	}
	for parked.len > 0 { h.picker_models << parked.pop() }
	return error('picker retired')
}

fn (mut h TestHost) toggle_modal(_ &NativeLease, factory SelectorFactory) { h.factories << factory }

fn (mut h TestHost) picker_query(picker &NativeLease) string { return h.queries[picker.id].clone() }

fn (mut h TestHost) refresh_placeholder(_ &NativeLease) { h.refreshes++ }

fn (mut h TestHost) picker_update_matches(_ &NativeLease, query string) { h.match_queries << query }

fn (mut h TestHost) begin_active_toolchain(_ &Entity, path ProjectPath, language SharedText) Entity {
	mut owned_paths := [path]
	mut owned_text := [language]
	owned_paths = []ProjectPath{}
	owned_text = []SharedText{}
	return h.fresh()
}

fn (mut h TestHost) poll_active_toolchain(_ &Entity) ToolchainPoll {
	return ToolchainPoll{ state: h.active_state, values: h.active_values.clone() }
}

fn (mut h TestHost) poll_paths(_ &Entity) PathPoll {
	mut paths := []AbsPath{}
	for ix in 0 .. h.selected_paths.len { paths << h.native_path(h.selected_paths[ix].clone()) }
	return PathPoll{ state: h.path_state, paths: paths, error: h.path_error.clone() }
}

fn (mut h TestHost) begin_resolve_toolchain(_ &Entity, path AbsPath, language SharedText) Entity {
	mut paths := [path]
	mut texts := [language]
	h.resolve_starts++
	h.resolve_path = h.path_values[paths[0].native.id()].clone()
	paths = []AbsPath{}
	texts = []SharedText{}
	return h.fresh()
}

fn (mut h TestHost) poll_resolve_toolchain(_ &Entity) ToolchainPoll {
	return ToolchainPoll{ state: h.resolve_state, values: h.resolved.clone(), error: h.resolve_error.clone() }
}

fn (mut h TestHost) find_project_path(_ &Entity, _ &SharedText) ?ProjectPath {
	return if h.project_paths.len > 0 { ?ProjectPath(h.project_paths[0].clone()) } else { none }
}

fn (mut h TestHost) add_toolchain(_ &Entity, toolchain Toolchain, scope ToolchainScope) {
	mut tools := [toolchain]
	mut scopes := [scope]
	h.added << tools[0].name.text()
	h.added_scopes << scopes[0].kind
	tools = []Toolchain{}
	scopes = []ToolchainScope{}
}

fn (mut h TestHost) remove_toolchain(_ &Entity, toolchain Toolchain, scope ToolchainScope) {
	mut tools := [toolchain]
	mut scopes := [scope]
	h.removed << tools[0].name.text()
	h.removed_scopes << scopes[0].kind
	tools = []Toolchain{}
	scopes = []ToolchainScope{}
}

fn (mut h TestHost) language_registry(_ &Entity) Entity { return h.fresh() }

fn (mut h TestHost) begin_toolchain_metadata(registry Entity, language SharedText) Entity {
	mut owned := registry
	owned.drop()
	mut text := [language]
	text = []SharedText{}
	h.metadata_starts++
	return h.fresh()
}

fn (mut h TestHost) poll_toolchain_metadata(_ &Entity) MetadataPoll {
	return MetadataPoll{ state: h.metadata_state, values: h.metadata_values.clone() }
}

fn (mut h TestHost) begin_available_toolchains(_ &Entity, path ProjectPath, language SharedText) Entity {
	mut paths := [path]
	mut texts := [language]
	h.available_starts++
	h.available_path = paths[0].path.value.text()
	paths = []ProjectPath{}
	texts = []SharedText{}
	return h.fresh()
}

fn (mut h TestHost) poll_available_toolchains(_ &Entity) ToolchainsPoll {
	return ToolchainsPoll{ state: h.available_state, values: h.available_values.clone() }
}

fn (mut h TestHost) to_title_case(value &SharedText) string {
	return if value.text() == 'VIRTUAL_ENV' {
		'Virtual Env'
	} else if value.text() == 'İ' {
		'İ'
	} else {
		'Toolchain'
	}
}

fn (mut h TestHost) unicode_lowercase(value &SharedText) string {
	return if value.text() == 'İ' {
		'i\u0307'
	} else if value.text() == 'VIRTUAL_ENV' {
		'virtual_env'
	} else {
		'toolchain'
	}
}

fn (mut h TestHost) background_executor() Entity { return h.fresh() }

fn (mut h TestHost) begin_match_strings(candidates []StringMatchCandidate, query string, smart_case bool, penalize_length bool, max_results int, cancel arc.Atomic[bool], executor Entity) Entity {
	mut owner := executor
	owner.drop()
	h.fuzzy_starts++
	h.fuzzy_candidates = candidates
	h.fuzzy_query = query
	h.fuzzy_smart = smart_case
	h.fuzzy_penalize = penalize_length
	h.fuzzy_max = max_results
	h.fuzzy_cancel = cancel.load()
	return h.fresh()
}

fn (mut h TestHost) poll_match_strings(_ &Entity) MatchesPoll {
	return MatchesPoll{ state: h.match_state, values: h.match_values.clone() }
}

fn (mut h TestHost) workspace_database_id(_ &NativeLease) ?u64 {
	return if h.has_database { ?u64(88) } else { none }
}

fn (mut h TestHost) project_for_workspace(_ &NativeLease) Entity { return h.fresh() }

fn (mut h TestHost) workspace_db() Entity { return h.fresh() }

fn (mut h TestHost) begin_set_toolchain(_ &Entity, workspace_id u64, root AbsPath, relative RelPath, toolchain Toolchain) Entity {
	assert workspace_id == 88
	mut roots := [root]
	mut paths := [relative]
	mut tools := [toolchain]
	h.write_starts++
	h.written = [h.path_values[roots[0].native.id()].clone(), paths[0].value.text(),
		tools[0].name.text()]
	roots = []AbsPath{}
	paths = []RelPath{}
	tools = []Toolchain{}
	return h.fresh()
}

fn (mut h TestHost) poll_set_toolchain(_ &Entity) OperationPoll {
	return OperationPoll{ state: h.db_state, error: h.db_error.clone() }
}

fn (mut h TestHost) begin_activate_toolchain(_ &Entity, path ProjectPath, toolchain Toolchain) Entity {
	mut paths := [path]
	mut tools := [toolchain]
	h.activation_starts++
	h.activated = [paths[0].path.value.text(), tools[0].name.text()]
	paths = []ProjectPath{}
	tools = []Toolchain{}
	return h.fresh()
}

fn (mut h TestHost) poll_activation(_ &Entity) bool { return h.activation_ready }

fn (mut h TestHost) platform_os() string { return 'linux' }

fn (mut h TestHost) dispatch_action(action Action) { h.dispatched << action }

fn (mut h TestHost) log_error(message string) { h.errors << message }

fn weak_id(weak &WeakEntity) u64 {
	mut owner := weak.upgrade() or { return 0 }
	defer { owner.drop() }
	return owner.get().id
}

fn tc(name string, path string) Toolchain {
	return Toolchain{ name: shared_text(name), path: shared_text(path), language_name: shared_text('Rust') }
}

fn make_add(parent &Entity, root string, mut h TestHost) Entity {
	return new_add_toolchain_state(h.fresh(), shared_text('Rust'), ProjectPath{ worktree_id: 7, path: rel_path(root) }, parent.downgrade(), mut h) or { panic(err) }
}

fn make_delegate(identity &Entity, selector &Entity, workspace &Entity, mut h TestHost) ToolchainSelectorDelegate {
	return new_delegate([]Toolchain{}, selector.downgrade(), workspace.downgrade(), 7, h.native_path('/project'), h.fresh(), rel_path('sub'), shared_text('Rust'), identity, mut h)
}

fn install_picker(identity &Entity, selector &Entity, workspace &Entity, mut h TestHost) {
	h.picker_models << make_delegate(identity, selector, workspace, mut h)
}

fn source_selector(identity &Entity, workspace &Entity, mut h TestHost) ToolchainSelector {
	return new_selector(workspace.downgrade(), h.fresh(), [tc('original', '/project/original')], 7, h.native_path('/project'), rel_path('sub'), shared_text('Rust'), identity, mut h)
}

fn (mut h TestHost) take_picker() ToolchainSelectorDelegate { return h.picker_models.pop() }

fn test_path_browser_roots_file_parent_and_fallback() {
	mut h := TestHost{}
	p := ent(1)
	assert h.path_lossy(path_browser_base(&p, 7, mut h) or { panic('missing') }) == '/project'
	h.file_root = true
	h.root = '/project/README'
	assert h.path_lossy(path_browser_base(&p, 7, mut h) or { panic('missing') }) == '/project'
	h.has_worktree = false
	owner := ent(2)
	a := create_path_browser_delegate(p.clone(), 7, owner.downgrade(), mut h)
	assert h.path_lossy(&a.delegates[0].relative_to) == '/cwd'
	assert !a.delegates[0].multiple && a.delegates[0].show_hidden
	h.cwd_error = true
	b := create_path_browser_delegate(p.clone(), 7, owner.downgrade(), mut h)
	assert h.path_lossy(&b.delegates[0].relative_to) == '.'
}

fn test_add_wait_resolve_failure_retry_and_footer() {
	mut h := TestHost{}
	parent := ent(1)
	view := make_add(&parent, 'sub', mut h)
	mut model := h.add_models.pop()
	assert model.kind == .path
	assert h.queries[model.paths[0].picker.id()] == '/project/'
	assert model.focus_handle(mut h).id() == model.paths[0].picker.id() + 10000
	assert !model.poll_path(mut h)
	h.path_state = .ready
	h.selected_paths = ['/first', '/ignored']
	assert !model.poll_path(mut h)
	assert model.paths[0].input.kind == .resolving
	footer := h.path_delegates[0].render_footer(&model)
	assert footer.children[1].children[0].animation[0].duration_seconds == 2
	assert footer.children[1].children[0].animation[0].minimum == 0.4
	assert !model.poll_path(mut h)
	assert h.resolve_path == '/first'
	h.resolve_state = .failed
	h.resolve_error = 'not a toolchain'
	assert !model.poll_path(mut h)
	assert model.paths[0].input.kind == .waiting
	assert model.paths[0].error[0].text() == 'not a toolchain'
	assert h.queries[model.paths[0].picker.id()] == '/first'
	assert h.focused.len == 1 && h.notifies == 0
	error_footer := h.path_delegates[0].render_footer(&model)
	assert error_footer.children[1].children[1].text == 'not a toolchain'
	assert error_footer.children[1].children[0].animation.len == 0
	path_picker_dismissed(mut h)
	assert h.stops == 1
	assert view.id() > 0
}

fn test_cancelled_empty_and_successful_paths_choose_default_scope() {
	parent := ent(1)
	mut empty := TestHost{ path_state: .ready }
	view_empty := make_add(&parent, 'sub', mut empty)
	mut empty_model := empty.add_models.pop()
	assert empty_model.poll_path(mut empty)
	assert empty_model.kind == .path
	mut canceled := TestHost{ path_state: .failed, path_error: 'sender canceled' }
	view_canceled := make_add(&parent, 'sub', mut canceled)
	mut canceled_model := canceled.add_models.pop()
	assert canceled_model.poll_path(mut canceled)
	assert canceled.errors == ['sender canceled']
	for kind in [ScopeKind.global, .project, .subproject] {
		mut h := TestHost{ path_state: .ready, selected_paths: ['/project/sub/env'], resolve_state: .ready, resolved: [tc('env', '/project/sub/env')] }
		if kind != .global {
			h.project_paths = [ProjectPath{
				worktree_id: 7
				path:        rel_path(if kind == .project {
					'other/env'
				} else {
					'sub/env'
				})
			}]
		}
		view := make_add(&parent, 'sub', mut h)
		mut model := h.add_models.pop()
		assert !model.poll_path(mut h)
		assert model.poll_path(mut h)
		assert model.kind == .name && model.paths.len == 0
		assert model.names[0].scope_picker.selected_scope.kind == kind
		assert model.names[0].scope_picker.entries.len == 3
		assert h.editor_text(&model.names[0].editor) == 'env'
		assert h.focused.len == 1 && h.notifies == 0
		assert view.id() > 0
	}
	assert view_empty.id() != 0 && view_canceled.id() != 0
}

fn test_disappeared_worktree_preserves_source_resolving_state() {
	mut h := TestHost{ path_state: .ready, selected_paths: ['/project/sub/env'], resolve_state: .ready, resolved: [tc('env', '/project/sub/env')], project_paths: [ProjectPath{ worktree_id: 7, path: rel_path('sub/env') }] }
	parent := ent(1)
	view := make_add(&parent, 'sub', mut h)
	mut model := h.add_models.pop()
	assert !model.poll_path(mut h)
	h.has_worktree = false
	assert model.poll_path(mut h)
	assert model.kind == .path && model.paths[0].input.kind == .resolving
	assert model.paths[0].input.resolving[0].complete
	assert model.paths[0].error.len == 0 && h.errors.len == 0
	assert view.id() != 0
}

fn test_name_confirmation_scope_navigation_and_whitespace_name() {
	mut h := TestHost{ path_state: .ready, selected_paths: ['/tool'], resolve_state: .ready, resolved: [tc('tool', '/tool')] }
	parent := ent(1)
	view := make_add(&parent, 'sub', mut h)
	mut model := h.add_models.pop()
	assert !model.poll_path(mut h)
	assert model.poll_path(mut h)
	h.editors[model.names[0].editor.id()] = ''
	model.confirm_toolchain(mut h)
	assert h.added.len == 0
	page := model.render(mut h)
	assert page.style.border == 1 && page.style.rounded_large
	assert page.children[0].navigation.len == 3
	content := &page.children[0].children[0]
	assert content.children[1].children[3].children[0].style.disabled
	rows := &content.children[1].children[1].children
	(*rows)[1].handlers[0].callback.get().fire_add(mut model, mut h)
	assert model.names[0].scope_picker.selected_scope.kind == .project
	assert h.notifies == 1
	h.editors[model.names[0].editor.id()] = '  '
	model.confirm_toolchain(mut h)
	assert h.added == ['  '] && h.added_scopes == [ScopeKind.project]
	assert view.id() != 0
}

fn test_toggle_prerequisites_pending_and_closed_workspace() {
	mut h := TestHost{}
	mut workspace := ent(1)
	init(mut h)
	register(&workspace, mut h)
	assert h.observed == 1 && h.registered == [Action.select, .add_toolchain]
	h.has_item = false
	assert !toggle(&workspace, mut h)
	h.has_item = true
	h.has_editor = false
	assert !toggle(&workspace, mut h)
	h.has_editor = true
	h.has_language = false
	assert !toggle(&workspace, mut h)
	h.has_language = true
	assert toggle(&workspace, mut h)
	mut task := h.toggles.pop()
	assert !task.poll(mut h)
	assert h.factories.len == 0
	h.active_state = .ready
	h.active_values = [tc('active', '/project/active')]
	assert task.poll(mut h)
	assert h.factories[0].active_toolchains[0].name.text() == 'active'
	assert h.factories[0].relative_path.value.text() == 'sub'
	assert toggle(&workspace, mut h)
	mut orphan := h.toggles.pop()
	workspace.drop()
	assert orphan.poll(mut h)
	assert h.factories.len == 1
}

fn test_selector_factory_focus_reset_add_guard_and_render() {
	mut h := TestHost{}
	identity := ent(1)
	workspace := ent(2)
	mut selector := source_selector(&identity, &workspace, mut h)
	assert selector.state.kind == .search
	assert h.picker_models[0].focus.id() == selector.state.view.id() + 10000
	page := selector.render(mut h)
	assert page.style.width_rems == 34 && page.platform_os == 'linux'
	assert page.key_context == ['ToolchainSelector']
	page.handlers[0].callback.get().fire_selector(mut selector, mut h)
	assert selector.state.kind == .add_toolchain && h.add_models.len == 1
	selector.handle_add_toolchain(mut h)
	assert h.add_models.len == 1
	selector.reset_search(mut h)
	assert selector.state.kind == .search && h.picker_models.len == 2
	assert h.picker_models[1].fetch_candidates_task[0].active_toolchains[0].name.text() == 'original'
	assert h.notifies == 2 && h.focused.len == 2
}

fn test_fetch_metadata_then_available_order_active_and_placeholder() {
	mut h := TestHost{}
	identity := ent(1)
	selector := ent(2)
	workspace := ent(3)
	install_picker(&identity, &selector, &workspace, mut h)
	mut model := h.picker_models.pop()
	model.relative_path = rel_path('changed-before-metadata')
	mut job := model.fetch_candidates_task.pop()
	job.active_toolchains = [tc('auto', '/auto')]
	h.picker_models << model
	h.queries[identity.id()] = 'typed'
	assert !job.poll(mut h)
	assert h.metadata_starts == 1 && h.available_starts == 0
	h.metadata_state = .ready
	h.metadata_values = [ToolchainMetadata{ term: shared_text('VIRTUAL_ENV') }]
	assert !job.poll(mut h)
	assert h.available_path == 'changed-before-metadata'
	assert h.picker_models[0].add_toolchain_text.text() == 'Add Virtual Env'
	h.available_state = .ready
	h.available_values = [Toolchains{
		root_path:       rel_path('resolved/root')
		user_toolchains: [UserToolchains{
			scope:      global_scope()
			toolchains: [
				tc('user1', '/user1'),
				tc('user2', '/user2'),
			]
		}]
		toolchains:      [tc('auto', '/auto')]
	}]
	assert job.poll(mut h)
	assert job.stage == .done && job.projects.len == 0
	assert h.picker_models[0].relative_path.value.text() == 'resolved/root'
	assert h.picker_models[0].placeholder_text().text() == 'Select a virtual_env for `resolved/root`…'
	assert (*h.picker_models[0].candidates.get())[0].toolchain.name.text() == 'user1'
	assert (*h.picker_models[0].candidates.get())[2].toolchain.name.text() == 'auto'
	assert h.picker_models[0].selected_index() == 2
	assert h.match_queries == ['typed'] && h.refreshes == 1
}

fn test_fetch_absent_metadata_or_closed_picker_stops_followup() {
	mut h := TestHost{ metadata_state: .ready }
	mut identity := ent(1)
	selector := ent(2)
	workspace := ent(3)
	mut model := make_delegate(&identity, &selector, &workspace, mut h)
	mut missing := model.fetch_candidates_task.pop()
	assert missing.poll(mut h)
	assert h.available_starts == 0
	mut next := make_delegate(&identity, &selector, &workspace, mut h)
	mut closed := next.fetch_candidates_task.pop()
	h.metadata_values = [ToolchainMetadata{ term: shared_text('İ') }]
	identity.drop()
	assert closed.poll(mut h)
	assert h.available_starts == 0
}

fn test_match_empty_query_fuzzy_flags_and_selected_clamp() {
	mut h := TestHost{}
	identity := ent(1)
	selector := ent(2)
	workspace := ent(3)
	mut model := make_delegate(&identity, &selector, &workspace, mut h)
	model.candidates = candidate_snapshot([
		Candidate{ toolchain: tc('é', '/project/a') },
		Candidate{ toolchain: tc('B', '/other') },
	])
	model.selected = 5
	mut empty := model.update_matches('', mut h)
	h.picker_models << model
	assert empty.poll(mut h)
	assert h.fuzzy_starts == 0
	assert h.picker_models[0].matches[0].string_value == 'é./a'
	assert h.picker_models[0].matches[1].string_value == 'B/other'
	assert h.picker_models[0].selected == 1
	mut current := h.take_picker()
	mut fuzzy := current.update_matches('é', mut h)
	h.picker_models << current
	assert !fuzzy.poll(mut h)
	assert h.fuzzy_starts == 1 && !h.fuzzy_smart && h.fuzzy_penalize && h.fuzzy_max == 100 && !h.fuzzy_cancel
	assert h.fuzzy_candidates[0].string_value == 'é./a'
	h.match_state = .ready
	assert fuzzy.poll(mut h)
	assert h.picker_models[0].matches.len == 0 && h.picker_models[0].selected == 0
}

fn test_match_render_byte_highlights_and_source_row_index_deletion() {
	mut h := TestHost{}
	identity := ent(1)
	selector := ent(2)
	workspace := ent(3)
	mut model := make_delegate(&identity, &selector, &workspace, mut h)
	model.candidates = candidate_snapshot([
		Candidate{ toolchain: tc('first', '/project/first'), scopes: [project_scope()] },
		Candidate{ toolchain: tc('é', '/project/env'), scopes: [global_scope()] },
	])
	model.matches = [StringMatch{ candidate_id: 1, positions: [0, 2, 4] },
		StringMatch{ candidate_id: 0 }]
	model.selected = 1
	row := model.render_match(0, true, mut h) or { panic('missing') }
	assert row.style.toggled && row.children[0].positions == [0]
	assert row.children[1].positions == [0, 2]
	assert row.end_slot[0].icon == 'Trash'
	row.end_slot[0].handlers[0].callback.get().fire_picker(mut model, mut h)
	assert h.removed == ['é'] && h.removed_scopes == [ScopeKind.global]
	// Source captures the displayed row index for local removal, even when the
	// fuzzy match points to another candidate. Preserve that exact behavior.
	assert (*model.candidates.get())[0].toolchain.name.text() == 'é'
	assert model.matches.len == 1 && model.matches[0].candidate_id == 0 && model.selected == 0
	assert h.stops == 1
	footer := model.render_footer()
	assert footer.children[1].children[0].id == 'xd'
	footer.children[1].children[0].handlers[0].callback.get().fire_global(mut h)
	footer.children[1].children[1].handlers[0].callback.get().fire_global(mut h)
	assert h.dispatched == [Action.add_toolchain, .confirm]
}

fn test_confirm_persists_then_activates_even_after_database_error() {
	mut h := TestHost{}
	identity := ent(1)
	parent := ent(2)
	workspace := ent(3)
	h.selector_models << source_selector(&parent, &workspace, mut h)
	mut model := make_delegate(&identity, &parent, &workspace, mut h)
	model.candidates = candidate_snapshot([Candidate{ toolchain: tc('selected', '/tool') }])
	model.matches = [StringMatch{ candidate_id: 0 }]
	model.confirm(false, mut h)
	assert h.dismissals == 1 && h.persists.len == 1 && h.write_starts == 0
	mut task := h.persists.pop()
	assert !task.poll(mut h)
	assert h.written == ['/project', 'sub', 'selected'] && h.activation_starts == 0
	h.db_state = .failed
	h.db_error = 'database unavailable'
	assert !task.poll(mut h)
	assert h.errors == ['database unavailable'] && h.activation_starts == 1
	assert h.activated == ['sub', 'selected']
	h.activation_ready = true
	assert task.poll(mut h) && task.stage == .done && task.toolchains.len == 0
}

fn test_closed_workspace_after_database_does_not_activate_and_empty_dismisses() {
	mut h := TestHost{ db_state: .ready }
	identity := ent(1)
	parent := ent(2)
	mut workspace := ent(3)
	h.selector_models << source_selector(&parent, &workspace, mut h)
	mut model := make_delegate(&identity, &parent, &workspace, mut h)
	model.confirm(false, mut h)
	assert h.dismissals == 1 && h.persists.len == 0
	model.candidates = candidate_snapshot([Candidate{ toolchain: tc('selected', '/tool') }])
	model.matches = [StringMatch{ candidate_id: 0 }]
	model.confirm(false, mut h)
	mut task := h.persists.pop()
	workspace.drop()
	assert task.poll(mut h)
	assert h.write_starts == 1 && h.activation_starts == 0
}

fn test_relativize_native_path_prefix_and_platform_separator() {
	mut h := TestHost{}
	root := h.native_path('/project')
	assert relativize_path(shared_text('/project/env'), &root, .unix, mut h).text() == './env'
	assert relativize_path(shared_text('/project/env'), &root, .windows, mut h).text() == '.\\env'
	assert relativize_path(shared_text('/project-other/env'), &root, .unix, mut h).text() == '/project-other/env'
	assert relativize_path(shared_text('/project'), &root, .unix, mut h).text() == './'
	assert name() == 'toolchain selector'
}

fn (h &TestHost) assert_native_released(context string) {
	for index in 0 .. h.created.len {
		assert weak_id(&h.created[index]) == 0, '${context}: native resource ${index} remains owned'
	}
}

fn exercise_pending_path_scope(mut h TestHost) {
	parent := ent(1)
	view := make_add(&parent, 'sub', mut h)
	mut model := h.add_models.pop()
	assert !model.poll_path(mut h)
	h.path_state = .ready
	h.selected_paths = ['/pending', '/discarded']
	assert !model.poll_path(mut h)
	assert !model.poll_path(mut h)
	assert h.resolve_starts == 1
	page := model.render(mut h)
	assert page.children[0].views[0].strong_count() == 2
	assert view.strong_count() == 1
}

fn test_pending_path_cancellation_drops_channel_resolver_subscription_and_view() {
	mut log := ReleaseLog{}
	mut h := TestHost{ release_context: unsafe { u64(voidptr(&log)) } }
	exercise_pending_path_scope(mut h)
	assert log.count == 1
	// Retiring the native picker also destroys its imported OpenPathDelegate.
	h.path_delegates = []PathBrowserDelegate{}
	h.assert_native_released('test_pending_path_cancellation_drops_channel_resolver_subscription_and_view')
}

fn retain_match_and_delete_callback(mut h TestHost) WeakEntity {
	identity := ent(1)
	selector := ent(2)
	workspace := ent(3)
	mut model := make_delegate(&identity, &selector, &workspace, mut h)
	json := h.fresh()
	weak := json.downgrade()
	model.candidates = candidate_snapshot([Candidate{ toolchain: Toolchain{ name: shared_text('native'), path: shared_text('/project/native'), language_name: shared_text('Rust'), as_json: [JsonValue{ native: json }] }, scopes: [global_scope()] }])
	model.matches = [StringMatch{ candidate_id: 0 }]
	h.match_tasks << model.update_matches('native', mut h)
	assert model.candidates.strong_count() == 2
	h.rendered << model.render_match(0, false, mut h) or { panic('missing row') }
	return weak
}

fn finish_retained_match(mut h TestHost) {
	mut task := h.match_tasks.pop()
	assert !task.poll(mut h)
	h.match_state = .ready
	assert task.poll(mut h)
	assert task.captured.len == 0 && task.executors.len == 0
}

fn test_candidate_snapshot_and_callback_keep_native_json_until_final_owner() {
	mut h := TestHost{}
	weak := retain_match_and_delete_callback(mut h)
	{
		mut alive := weak.upgrade() or { panic('snapshot and callback must own JSON') }
		assert alive.strong_count() == 3
		alive.drop()
	}
	finish_retained_match(mut h)
	assert h.errors == ['picker has been dropped']
	{
		mut alive := weak.upgrade() or { panic('rendered delete callback must retain JSON') }
		assert alive.strong_count() == 2
		alive.drop()
	}
	h.rendered = []Element{}
	assert weak.upgrade() == none
	h.assert_native_released('test_candidate_snapshot_and_callback_keep_native_json_until_final_owner')
}

fn exercise_toggle_lifecycle(mut h TestHost) {
	workspace := ent(1)
	h.active_state = .ready
	h.active_values = [Toolchain{ name: shared_text('active'), path: shared_text('/active'), language_name: shared_text('Rust'), as_json: [JsonValue{ native: h.fresh() }] }]
	assert toggle(&workspace, mut h)
	mut task := h.toggles.pop()
	assert task.poll(mut h)
	assert h.active_values[0].as_json[0].native.strong_count() == 2
}

fn test_toggle_completion_releases_temporary_result_and_native_path_owners() {
	mut h := TestHost{}
	exercise_toggle_lifecycle(mut h)
	h.active_values = []Toolchain{}
	h.factories = []SelectorFactory{}
	h.assert_native_released('test_toggle_completion_releases_temporary_result_and_native_path_owners')
}

fn exercise_fetch_cancellation(mut h TestHost) {
	identity := ent(1)
	selector := ent(2)
	workspace := ent(3)
	mut model := make_delegate(&identity, &selector, &workspace, mut h)
	mut job := model.fetch_candidates_task.pop()
	assert !job.poll(mut h)
	assert h.metadata_starts == 1
}

fn test_cancel_pending_metadata_releases_registry_project_and_request() {
	mut h := TestHost{}
	exercise_fetch_cancellation(mut h)
	h.assert_native_released('test_cancel_pending_metadata_releases_registry_project_and_request')
}

fn exercise_subproject_scope_lifecycle(orphaned bool, mut h TestHost) {
	parent := ent(1)
	mut view := make_add(&parent, 'sub', mut h)
	mut model := h.add_models.pop()
	assert !model.poll_path(mut h)
	if orphaned { view.drop() }
	assert model.poll_path(mut h)
	assert model.kind == if orphaned { AddKind.path } else { AddKind.name }
	if !orphaned {
		page := model.render(mut h)
		assert page.children[0].navigation.len == 3
	}
}

fn test_subproject_success_and_failed_weak_update_release_root_owners() {
	for orphaned in [false, true] {
		mut h := TestHost{ path_state: .ready, selected_paths: ['/project/sub/env'], resolve_state: .ready, resolved: [tc('env', '/project/sub/env')], project_paths: [ProjectPath{ worktree_id: 7, path: rel_path('sub/env') }] }
		exercise_subproject_scope_lifecycle(orphaned, mut h)
		h.path_delegates = []PathBrowserDelegate{}
		h.assert_native_released('test_subproject_success_and_failed_weak_update_release_root_owners')
	}
}

fn test_relativized_shared_string_temporary_drops_after_matching_and_rendering() {
	mut h := TestHost{}
	identity := ent(1)
	selector := ent(2)
	workspace := ent(3)
	mut model := make_delegate(&identity, &selector, &workspace, mut h)
	source_path := shared_text('/outside')
	model.candidates = candidate_snapshot([Candidate{ toolchain: Toolchain{ name: shared_text('external'), path: source_path.clone(), language_name: shared_text('Rust') } }])
	model.matches = [StringMatch{ candidate_id: 0 }]
	job := model.update_matches('external', mut h)
	assert source_path.values[0].strong_count() == 2
	matches := job.all_matches(mut h)
	assert matches[0].string_value == 'external/outside'
	assert source_path.values[0].strong_count() == 2
	row := model.render_match(0, false, mut h) or { panic('missing') }
	assert row.children[1].text == '/outside'
	assert source_path.values[0].strong_count() == 2
}

fn exercise_factory_render_scope(mut h TestHost) {
	identity := ent(1)
	workspace := ent(2)
	active := Toolchain{ name: shared_text('original'), path: shared_text('/original'), language_name: shared_text('Rust'), as_json: [JsonValue{ native: h.fresh() }] }
	mut selector := new_selector(workspace.downgrade(), h.fresh(), [active], 7, h.native_path('/project'), rel_path('sub'), shared_text('Rust'), &identity, mut h)
	page := selector.render(mut h)
	assert page.children[0].views[0].strong_count() == 2
	selector.handle_add_toolchain(mut h)
	selector.reset_search(mut h)
	assert selector.state.kind == .search
}

fn test_shared_search_factory_and_rendered_views_release_native_captures() {
	mut h := TestHost{}
	exercise_factory_render_scope(mut h)
	h.picker_models = []ToolchainSelectorDelegate{}
	h.add_models = []AddToolchainState{}
	h.path_delegates = []PathBrowserDelegate{}
	h.assert_native_released('test_shared_search_factory_and_rendered_views_release_native_captures')
}

fn create_orphaned_persistence(mut h TestHost) WeakEntity {
	identity := ent(1)
	selector := ent(2)
	workspace := ent(3)
	mut model := make_delegate(&identity, &selector, &workspace, mut h)
	json := h.fresh()
	weak := json.downgrade()
	model.candidates = candidate_snapshot([Candidate{ toolchain: Toolchain{ name: shared_text('selected'), path: shared_text('/selected'), language_name: shared_text('Rust'), as_json: [JsonValue{ native: json }] } }])
	model.matches = [StringMatch{ candidate_id: 0 }]
	model.confirm(false, mut h)
	mut task := h.persists.pop()
	assert !task.poll(mut h)
	h.persists << task
	return weak
}

fn finish_orphaned_persistence(mut h TestHost) {
	mut task := h.persists.pop()
	h.db_state = .ready
	assert task.poll(mut h)
	assert h.activation_starts == 0
}

fn test_persistence_outlives_picker_and_releases_after_workspace_closed() {
	mut h := TestHost{}
	weak := create_orphaned_persistence(mut h)
	{
		mut alive := weak.upgrade() or { panic('database continuation must retain JSON') }
		assert alive.strong_count() == 2
		alive.drop()
	}
	finish_orphaned_persistence(mut h)
	assert weak.upgrade() == none
	h.assert_native_released('test_persistence_outlives_picker_and_releases_after_workspace_closed')
}

fn test_metadata_unicode_lowercase_expansion_and_empty_root_placeholder() {
	mut h := TestHost{ metadata_state: .ready, metadata_values: [ToolchainMetadata{ term: shared_text('İ') }], available_state: .ready, available_values: [Toolchains{ root_path: rel_path('') }] }
	identity := ent(1)
	selector := ent(2)
	workspace := ent(3)
	mut model := make_delegate(&identity, &selector, &workspace, mut h)
	mut job := model.fetch_candidates_task.pop()
	h.picker_models << model
	assert job.poll(mut h)
	assert h.picker_models[0].add_toolchain_text.text() == 'Add İ'
	assert h.picker_models[0].placeholder.text() == 'Select a i\u0307 for worktree root…'
}
