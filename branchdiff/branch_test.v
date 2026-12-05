// vtest vflags: -ownership
module branchdiff

import sync.arc

struct Counts implements IClone {
	created  arc.Atomic[int]
	released arc.Atomic[int]
}

fn counts() Counts { return Counts{ created: arc.new_atomic(0), released: arc.new_atomic(0) } }

fn native(id u64, kind NativeKind, c &Counts) Handle {
	c.created.add(1)
	released := c.released.clone()
	return handle(id, kind, fn [released] (_ u64) { released.add(1) })
}

struct ListRecord implements Owned {
	id u64
mut:
	base         DiffBase
	repositories []Handle
}

struct DiffRecord implements Owned {
	id     u64
	list   Handle
	editor Handle
	rhs    Handle
	focus  Handle
}

struct InputOwner implements Owned, Drop {
mut:
	handles []Handle
}

fn (mut owner InputOwner) drop() { owner.handles = []Handle{} }

struct PickerRecord implements Owned {
	workspace    WeakHandle
	repositories []Handle
	selected     ?string
	callback     BranchSelection
}

struct FakeRuntime {
mut:
	counts              Counts
	next_id             u64 = 100
	projects            []Handle
	repositories        []Handle
	items               []BranchHandle
	active_index        int = -1
	lists               []ListRecord
	diffs               []DiffRecord
	actions             []RegisteredAction
	registration        string
	telemetry_events    []string
	default_polls       []TextPoll
	diff_polls          []DiffTextPoll
	unit_polls          []UnitPoll
	deploy_tasks        []DeployTask
	review_tasks        []ReviewTask
	deferred            []DeferredAction
	pickers             []PickerRecord
	forwarders          []ForwardEditorEvents
	addons              []BranchDiffAddon
	emitted             []EditorEvent
	default_requested   []bool
	ensured             []string
	diff_requested      []string
	activated           []int
	moved               []string
	added               int
	project_deploys     int
	notifications       []string
	update_error        string
	app_error           string
	use_default         bool
	display_list_id     u64
	configured_renderer int
	configured_readonly []bool
	diff_options        []DiffOptions
	placeholders        []string
	focused             []u64
	dispatched          []Action
	reviewed_texts      []string
	reviewed_bases      []string
	changed_bases       []string
	notified            int
	operations          []string
	review_count        u64
	additions           u64 = 7
	deletions           u64 = 2
	empty               bool
	ai_enabled          bool     = true
	db_base             DiffBase = DiffBase{ kind: .merge, base_ref: 'stored' }
	db_error            string
	db_reads            int
	db_saves            []string
}

fn fake(c &Counts) FakeRuntime {
	return FakeRuntime{ counts: c.clone(), projects: [native(1, .project, c)], repositories: [native(2, .repository, c)] }
}

fn (mut r FakeRuntime) make(kind NativeKind) Handle {
	r.next_id++
	return native(r.next_id, kind, &r.counts)
}

fn (r &FakeRuntime) list_index(id u64) int {
	for i in 0 .. r.lists.len { if r.lists[i].id == id { return i } }
	panic('missing list ${id}')
}

fn (r &FakeRuntime) diff_index(id u64) int {
	for i in 0 .. r.diffs.len { if r.diffs[i].id == id { return i } }
	panic('missing diff ${id}')
}

fn (mut r FakeRuntime) register_action(_ &Handle, callback RegisteredAction) {
	r.actions << callback
}

fn (mut r FakeRuntime) register_serializable_item(kind string) { r.registration = kind }

fn (mut r FakeRuntime) telemetry(event string) { r.telemetry_events << event }

fn (mut r FakeRuntime) workspace_project(_ &Handle) Handle { return r.projects[0].clone() }

fn (mut r FakeRuntime) active_repository(_ &Handle) ?Handle {
	if r.repositories.len == 0 { return none }
	return r.repositories[0].clone()
}

fn (mut r FakeRuntime) active_branch_diff(_ &Handle) ?BranchHandle {
	if r.active_index < 0 { return none }
	return r.items[r.active_index].clone()
}

fn (mut r FakeRuntime) item_act_as_branch(item &Handle) ?BranchHandle {
	for i in 0 .. r.items.len {
		mut g := r.items[i].borrow()
		found := g.read().identity.id() == item.id()
		g.drop()
		if found { return r.items[i].clone() }
	}
	return none
}

fn (mut r FakeRuntime) workspace_branch_diffs(_ &Handle) []BranchHandle {
	mut items := []BranchHandle{}
	for i in 0 .. r.items.len { items << r.items[i].clone() }
	return items
}

fn (mut r FakeRuntime) default_branch(_ &Handle, refresh bool) DefaultBranchFuture {
	r.default_requested << refresh
	return DefaultBranchFuture{ native: r.make(.task) }
}

fn (mut r FakeRuntime) poll_default_branch(_ &DefaultBranchFuture) TextPoll {
	if r.default_polls.len == 0 { return TextPoll{ state: .pending } }
	return r.default_polls.pop_left()
}

fn (mut r FakeRuntime) poll_diff_text(_ &DiffTextFuture) DiffTextPoll {
	if r.diff_polls.len == 0 { return DiffTextPoll{ state: .pending } }
	return r.diff_polls.pop_left()
}

fn (mut r FakeRuntime) poll_unit(_ &UnitFuture) UnitPoll {
	if r.unit_polls.len == 0 { return UnitPoll{ state: .pending } }
	return r.unit_polls.pop_left()
}

fn (mut r FakeRuntime) schedule_deploy(task DeployTask) { r.deploy_tasks << task }

fn (mut r FakeRuntime) schedule_review(task ReviewTask) { r.review_tasks << task }

fn (mut r FakeRuntime) schedule_deferred(task DeferredAction) { r.deferred << task }

fn (mut r FakeRuntime) workspace_update(_ &Handle) ! {
	if r.update_error != '' { return error(r.update_error) }
}

fn (mut r FakeRuntime) app_update() ! { if r.app_error != '' { return error(r.app_error) } }

fn (mut r FakeRuntime) notify_task_error(_ &WeakHandle, message string) {
	r.notifications << message
}

fn (mut r FakeRuntime) git_store(_ &Handle) Handle { return r.make(.git_store) }

fn (mut r FakeRuntime) git_diff_base(_ &Handle) GitDiffBaseSetting {
	return if r.use_default { GitDiffBaseSetting.default_branch } else { GitDiffBaseSetting.other }
}

fn (mut r FakeRuntime) ensure_display_diff(_ &Handle, repository Handle, base_ref string) Handle {
	r.ensured << base_ref.clone()
	store := r.make(.git_store)
	return r.new_branch_list(DiffBase{ kind: .merge, base_ref: base_ref }, store, [repository])
}

fn (mut r FakeRuntime) deploy_project_diff(_ &Handle, _ ?GitStatusEntry) { r.project_deploys++ }

fn (mut r FakeRuntime) repository_id(repository &Handle) u64 { return repository.id() }

fn (mut r FakeRuntime) activate_item(_ &Handle, item &BranchHandle, focus bool, local bool) {
	assert focus && local
	mut g := item.borrow()
	r.activated << int(g.read().identity.id())
	g.drop()
}

fn (mut r FakeRuntime) add_item_to_active_pane(_ &Handle, item BranchHandle, index ?u64, focus bool) {
	assert index == none && focus
	r.added++
	r.items << item
	r.active_index = r.items.len - 1
}

fn (mut r FakeRuntime) new_branch_list(base DiffBase, git_store Handle, repository []Handle) Handle {
	mut store := git_store
	defer { store.drop() }
	list := r.make(.branch_list)
	r.lists << ListRecord{ id: list.id(), base: base, repositories: repository }
	return list
}

fn (mut r FakeRuntime) new_diff_multibuffer(branch_list Handle, project Handle, workspace Handle, placeholder string, options DiffOptions, configure ConfigureEditor) Handle {
	mut owners := InputOwner{ handles: [project, workspace] }
	defer { owners.drop() }
	mut callback := configure
	defer { callback.drop() }
	diff := r.make(.diff_multibuffer)
	mut editor := r.make(.splittable_editor)
	defer { editor.drop() }
	rhs := r.make(.editor)
	focus := r.make(.focus)
	r.diffs << DiffRecord{ id: diff.id(), list: branch_list, editor: editor.clone(), rhs: rhs, focus: focus }
	r.placeholders << placeholder
	r.diff_options << options
	callback.invoke(&editor, mut r)
	return diff
}

fn (mut r FakeRuntime) new_branch_identity() Handle { return r.make(.other) }

fn (mut r FakeRuntime) subscribe_editor_events(_ &Handle, callback ForwardEditorEvents) Handle {
	r.forwarders << callback
	return r.make(.subscription)
}

fn (mut r FakeRuntime) emit_editor_event(_ &Handle, event EditorEvent) { r.emitted << event }

fn (mut r FakeRuntime) diff_base(diff &Handle) DiffBase {
	index := r.diff_index(diff.id())
	list := r.list_index(r.diffs[index].list.id())
	return r.lists[list].base.clone()
}

fn (mut r FakeRuntime) diff_repository(diff &Handle) ?Handle {
	index := r.diff_index(diff.id())
	list := r.list_index(r.diffs[index].list.id())
	if r.lists[list].repositories.len == 0 { return none }
	return r.lists[list].repositories[0].clone()
}

fn (mut r FakeRuntime) diff_branch_list(diff &Handle) Handle {
	return r.diffs[r.diff_index(diff.id())].list.clone()
}

fn (mut r FakeRuntime) diff_move_to_entry(_ &Handle, entry GitStatusEntry) { r.moved << entry.path }

fn (mut r FakeRuntime) diff_autoscroll(_ &Handle) { r.operations << 'autoscroll' }

fn (mut r FakeRuntime) set_list_diff_base(list &Handle, base DiffBase) {
	r.changed_bases << base.base_ref.clone()
	r.lists[r.list_index(list.id())].base = base
}

fn (mut r FakeRuntime) repository_diff(_ &Handle, base_ref string) DiffTextFuture {
	r.diff_requested << base_ref
	return DiffTextFuture{ native: r.make(.task) }
}

fn (mut r FakeRuntime) dispatch_review_branch_diff(_ &Handle, text string, base_ref string) {
	r.reviewed_texts << text
	r.reviewed_bases << base_ref
}

fn (mut r FakeRuntime) diff_focus(diff &Handle) Handle {
	return r.diffs[r.diff_index(diff.id())].focus.clone()
}

fn (mut r FakeRuntime) focus(handle &Handle) { r.focused << handle.id() }

fn (mut r FakeRuntime) editor_to_item_events(_ &EditorEvent, callback fn (ItemEvent)) {
	callback(ItemEvent{ kind: 17 })
}

fn (mut r FakeRuntime) diff_deactivated(_ &Handle) { r.operations << 'deactivated' }

fn (mut r FakeRuntime) diff_navigate(_ &Handle, data Handle) bool {
	mut owner := data
	defer { owner.drop() }
	r.operations << 'navigate'
	return true
}

fn (mut r FakeRuntime) diff_editor(diff &Handle) Handle {
	return r.diffs[r.diff_index(diff.id())].editor.clone()
}

fn (mut r FakeRuntime) diff_rhs_editor(diff &Handle) Handle {
	return r.diffs[r.diff_index(diff.id())].rhs.clone()
}

fn (mut r FakeRuntime) diff_project_items(_ &Handle) []ProjectItem {
	return [ProjectItem{ entity_id: 44, native: r.make(.project_item) }]
}

fn (mut r FakeRuntime) diff_active_project_path(_ &Handle) ?ProjectPath {
	return ProjectPath{ worktree_id: 4, path: 'src/main.v' }
}

fn (mut r FakeRuntime) diff_set_nav_history(_ &Handle, history Handle) {
	mut owner := history
	defer { owner.drop() }
	r.operations << 'history'
}

fn (mut r FakeRuntime) diff_is_dirty(_ &Handle) bool { return true }

fn (mut r FakeRuntime) diff_has_conflict(_ &Handle) bool { return false }

fn (mut r FakeRuntime) diff_save(_ &Handle, options SaveOptions, project Handle) UnitFuture {
	assert options.format
	mut owner := project
	defer { owner.drop() }
	r.operations << 'save'
	return UnitFuture{ native: r.make(.task) }
}

fn (mut r FakeRuntime) diff_reload(_ &Handle, project Handle) UnitFuture {
	mut owner := project
	defer { owner.drop() }
	r.operations << 'reload'
	return UnitFuture{ native: r.make(.task) }
}

fn (mut r FakeRuntime) diff_added_to_workspace(_ &Handle, _ &Handle) { r.operations << 'added' }

fn (mut r FakeRuntime) diff_review_count(_ &Handle) u64 { return r.review_count }

fn (mut r FakeRuntime) diff_changed_lines(_ &Handle) (u64, u64) { return r.additions, r.deletions }

fn (mut r FakeRuntime) diff_is_empty(_ &Handle) bool { return r.empty }

fn (mut r FakeRuntime) agent_enabled() bool { return r.ai_enabled }

fn (mut r FakeRuntime) display_diff_for_repo(_ &Handle, _ u64) ?Handle {
	for i in 0 .. r.diffs.len {
		if r.diffs[i].list.id() == r.display_list_id { return r.diffs[i].list.clone() }
	}
	return none
}

fn (mut r FakeRuntime) select_modal(workspace WeakHandle, repository []Handle, selected ?string, callback BranchSelection) {
	r.pickers << PickerRecord{ workspace: workspace, repositories: repository, selected: selected, callback: callback }
}

fn (mut r FakeRuntime) select_popover(workspace WeakHandle, repository []Handle, selected ?string, callback BranchSelection) Handle {
	r.pickers << PickerRecord{ workspace: workspace, repositories: repository, selected: selected, callback: callback }
	return r.make(.other)
}

fn (mut r FakeRuntime) set_editor_hidden_diff_hunk_renderer(_ &Handle) { r.configured_renderer++ }

fn (mut r FakeRuntime) editor_rhs(editor &Handle) Handle {
	for i in 0 .. r.diffs.len {
		if r.diffs[i].editor.id() == editor.id() { return r.diffs[i].rhs.clone() }
	}
	panic('missing editor')
}

fn (mut r FakeRuntime) set_editor_read_only(_ &Handle, readonly bool) {
	r.configured_readonly << readonly
}

fn (mut r FakeRuntime) register_addon(_ &Handle, addon BranchDiffAddon) { r.addons << addon }

fn (mut r FakeRuntime) status_for_buffer(_ &Handle, buffer_id u64) ?FileStatus {
	return if buffer_id == 7 { ?FileStatus(.modified) } else { none }
}

fn (mut r FakeRuntime) notify_branch(_ &BranchHandle) { r.notified++ }

fn (mut r FakeRuntime) dispatch_action(action Action) { r.dispatched << action }

fn (mut r FakeRuntime) persistence_database() Handle { return r.make(.database) }

fn (mut r FakeRuntime) get_project_diff_base(_ &Handle, item_id u64, workspace_id u64) !DiffBase {
	assert item_id == 8 && workspace_id == 9
	r.db_reads++
	if r.db_error != '' { return error(r.db_error) }
	return r.db_base.clone()
}

fn (mut r FakeRuntime) save_project_diff_base(_ &Handle, item_id u64, workspace_id u64, base DiffBase) UnitFuture {
	assert item_id == 8 && workspace_id == 9
	r.db_saves << base.base_ref
	return UnitFuture{ native: r.make(.task) }
}

fn (mut r FakeRuntime) render_send_review_button(count u64, focus &Handle) Node {
	return Node{ kind: .send_review_button, review_count: count, entities: [focus.clone()] }
}

fn new_item(workspace &Handle, base string, mut r FakeRuntime) BranchHandle {
	project := r.projects[0].clone()
	repo := r.repositories[0].clone()
	return branch_handle(new_with_base_ref(project, workspace.clone(), base, [repo], [], mut r))
}

fn install_item(workspace &Handle, base string, mut r FakeRuntime) BranchHandle {
	item := new_item(workspace, base, mut r)
	r.items << item.clone()
	r.active_index = r.items.len - 1
	return item
}

fn bind_toolbar(item &BranchHandle, mut r FakeRuntime) ToolbarHandle {
	toolbar := toolbar_handle(new_toolbar())
	mut guard := toolbar.borrow()
	mut item_guard := item.borrow()
	identities := [item_guard.read().identity.clone()]
	item_guard.drop()
	assert guard.state().set_active_pane_item(&identities, mut r) == .primary_right
	guard.drop()
	return toolbar
}

fn rendered(toolbar &ToolbarHandle, mut r FakeRuntime) Node {
	mut guard := toolbar.borrow()
	defer { guard.drop() }
	return guard.state().render(toolbar, mut r)
}

fn child_index(node &Node, id string) int {
	for i in 0 .. node.children.len { if node.children[i].id == id { return i } }
	return -1
}

fn test_registration_configuration_and_event_forwarding() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	register(&workspace, mut r)
	assert r.actions.len == 2 && r.registration == 'BranchDiff'
	item := new_item(&workspace, 'main', mut r)
	assert r.configured_renderer == 1 && r.configured_readonly == ([false]) && r.placeholders == (['No changes'])
	assert r.diff_options[0].read_write && r.diff_options[0].hidden_diff_hunk_renderer && !r.diff_options[0].rhs_read_only
	addon := r.addons.pop()
	assert addon.to_any().override_status_for_buffer_id(7, mut r) or { panic('missing') } == .modified
	assert addon.override_status_for_buffer_id(8, mut r) == none
	forward := r.forwarders.pop()
	event := EditorEvent{ native: native(50, .editor_event, &c) }
	forward.invoke(&event, mut r)
	assert r.emitted.len == 1 && r.emitted[0].native.id() == 50
	mut guard := item.borrow()
	defer { guard.drop() }
	assert guard.read().tab_content_text(5, mut r) == 'Changes since main'
}

fn test_deploy_continuation_pending_default_fallback_and_errors() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	r.use_default = true
	deploy_branch_diff(&workspace, mut r)
	assert r.default_requested == ([true]) && r.telemetry_events == (['Git Branch Diff Opened'])
	mut task := r.deploy_tasks.pop()
	defer { task.drop() }
	future_weak := task.futures[0].native.downgrade()
	assert task.poll(mut r).state == .pending && r.added == 0
	r.default_polls << TextPoll{ state: .completed, value: 'main' }
	assert task.poll(mut r).state == .completed && r.added == 1 && r.ensured == (['main'])
	assert future_weak.upgrade() == none
	assert task.poll(mut r).state == .completed && r.added == 1
	deploy_branch_diff(&workspace, mut r)
	mut fallback := r.deploy_tasks.pop()
	defer { fallback.drop() }
	r.default_polls << TextPoll{ state: .completed }
	assert fallback.poll(mut r).state == .completed && r.project_deploys == 1
	deploy_branch_diff(&workspace, mut r)
	mut failed := r.deploy_tasks.pop()
	defer { failed.drop() }
	r.default_polls << TextPoll{ state: .failed, error: 'receiver closed' }
	assert failed.poll(mut r).error == 'receiver closed'
	r.repositories = []Handle{}
	deploy_branch_diff(&workspace, mut r)
	mut missing := r.deploy_tasks.pop()
	defer { missing.drop() }
	assert missing.poll(mut r).error == 'No active repository'
	assert r.notifications == (['receiver closed', 'No active repository'])
}

fn test_deploy_reuses_only_matching_base_repository_and_requested_list() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	first := install_item(&workspace, 'main', mut r)
	project := r.projects[0].clone()
	repo := r.repositories[0].clone()
	deploy_branch_diff_with_base_ref(&workspace, project, repo, 'main', [], GitStatusEntry{ path: 'src/a.v' }, mut r)
	assert r.activated.len == 1 && r.added == 0 && r.moved == (['src/a.v'])
	mut g := first.borrow()
	mut existing_list := g.read().branch_diff_list(mut r)
	g.drop()
	defer { existing_list.drop() }
	deploy_branch_diff_with_base_ref(&workspace, r.projects[0].clone(), r.repositories[0].clone(), 'main', [existing_list.clone()], none, mut r)
	assert r.activated.len == 2 && r.added == 0
	store := r.make(.git_store)
	requested := r.new_branch_list(DiffBase{ kind: .merge, base_ref: 'main' }, store, [r.repositories[0].clone()])
	deploy_branch_diff_with_base_ref(&workspace, r.projects[0].clone(), r.repositories[0].clone(), 'main', [requested], GitStatusEntry{ path: 'src/b.v' }, mut r)
	assert r.added == 1 && r.moved == (['src/a.v', 'src/b.v'])
	other_repo := native(4, .repository, &c)
	deploy_branch_diff_with_base_ref(&workspace, r.projects[0].clone(), other_repo, 'main', [], none, mut r)
	assert r.added == 2
	deploy_branch_diff_with_base_ref(&workspace, r.projects[0].clone(), r.repositories[0].clone(), 'feature', [], none, mut r)
	assert r.added == 3
}

fn test_compare_callback_captures_current_branch_and_weak_workspace() {
	c := counts()
	mut r := fake(&c)
	mut workspace := native(3, .workspace, &c)
	item := install_item(&workspace, 'topic', mut r)
	compare_with_branch(&workspace, mut r)
	assert r.pickers.len == 1
	picker := r.pickers.pop()
	assert picker.selected or { panic('missing') } == 'topic'
	branch := 'different'
	picker.callback.invoke(&branch, mut r)
	assert r.added == 1
	workspace.drop()
	picker.callback.invoke(&branch, mut r)
	assert r.added == 1
	mut g := item.borrow()
	assert g.read().workspace.upgrade() == none
	g.drop()
}

fn test_review_waits_preserves_base_and_ignores_expired_workspace() {
	c := counts()
	mut r := fake(&c)
	mut workspace := native(3, .workspace, &c)
	item := new_item(&workspace, 'base', mut r)
	mut g := item.borrow()
	g.state().review_diff(mut r)
	g.drop()
	assert r.diff_requested == (['base'])
	mut task := r.review_tasks.pop()
	defer { task.drop() }
	assert task.poll(mut r).state == .pending && r.reviewed_texts.len == 0
	r.diff_polls << DiffTextPoll{ state: .completed, value: 'diff text' }
	assert task.poll(mut r).state == .completed
	assert r.reviewed_texts == (['diff text']) && r.reviewed_bases == (['base'])
	mut g2 := item.borrow()
	g2.state().review_diff(mut r)
	g2.drop()
	mut expired := r.review_tasks.pop()
	defer { expired.drop() }
	workspace.drop()
	r.diff_polls << DiffTextPoll{ state: .completed, value: 'ignored' }
	assert expired.poll(mut r).state == .completed && r.reviewed_texts.len == 1
	mut g3 := item.borrow()
	g3.state().review_diff(mut r)
	g3.drop()
	mut failed := r.review_tasks.pop()
	defer { failed.drop() }
	r.diff_polls << DiffTextPoll{ state: .failed, error: 'diff failed' }
	assert failed.poll(mut r).state == .failed && r.notifications == (['diff failed'])
}

fn test_item_delegation_type_projections_and_nonmerge_titles() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	item := new_item(&workspace, 'base', mut r)
	mut g := item.borrow()
	defer { g.drop() }
	assert g.read().can_split() && g.read().can_save() && g.read().is_dirty(mut r) && !g.read().has_conflict(mut r)
	assert g.read().tab_icon() or { panic('missing') } == TabIcon{ git_branch: true, muted: true }
	assert g.read().telemetry_event_text() or { panic('missing') } == 'Branch Diff Opened'
	assert g.read().tab_tooltip_text(mut r) or { panic('missing') } == 'Changes since base'
	for kind in [AnyType.branch_diff, .diff_multibuffer, .editor, .splittable_editor, .branch_list] {
		value := g.read().act_as_type(kind, &item, mut r) or { panic('missing') }
		assert value.branches.len + value.natives.len == 1
	}
	assert g.read().act_as_type(.other, &item, mut r) == none
	g.state().deactivated(mut r)
	g.read().autoscroll(mut r)
	assert g.state().navigate(native(8, .other, &c), mut r)
	g.state().set_nav_history(native(9, .navigation, &c), mut r)
	g.state().added_to_workspace(&workspace, mut r)
	saved := g.state().save(SaveOptions{ format: true }, r.projects[0].clone(), mut r)
	reloaded := g.state().reload(r.projects[0].clone(), mut r)
	assert saved.native.kind() == .task && reloaded.native.kind() == .task
	assert r.operations == (['deactivated', 'autoscroll', 'navigate', 'history', 'added', 'save',
		'reload'])
	event := EditorEvent{ native: native(10, .editor_event, &c) }
	to_item_events(&event, fn (event ItemEvent) {
		assert event.kind == 17
	}, mut r)
	g.read().for_each_project_item(fn (id u64, item &Handle) {
		assert id == 44 && item.kind() == .project_item
	}, mut r)
	path := g.read().active_project_path(mut r) or { panic('missing') }
	assert path.worktree_id == 4 && path.path == 'src/main.v'
	assert !g.read().should_serialize(&event)
	r.lists[0].base = DiffBase{ kind: .head }
	assert g.read().tab_content_text(0, mut r) == 'Changes'
	r.lists[0].base = DiffBase{ kind: .index }
	assert g.read().tab_content_text(0, mut r) == 'Changes'
	r.lists[0].base = DiffBase{ kind: .staged }
	assert g.read().tab_content_text(0, mut r) == 'Changes'
}

fn test_split_shares_list_and_rejects_nonmerge_or_dead_workspace() {
	c := counts()
	mut r := fake(&c)
	mut workspace := native(3, .workspace, &c)
	item := new_item(&workspace, 'base', mut r)
	mut g := item.borrow()
	defer { g.drop() }
	split := g.read().clone_on_split(mut r)
	assert split.state == .completed && split.item.len == 1
	assert r.lists.len == 1 && r.diffs.len == 2 && r.diffs[0].list.id() == r.diffs[1].list.id()
	r.lists[0].base = DiffBase{ kind: .head }
	assert g.read().clone_on_split(mut r).item.len == 0
	r.lists[0].base = DiffBase{ kind: .merge, base_ref: 'base' }
	workspace.drop()
	assert g.read().clone_on_split(mut r).item.len == 0
}

fn test_persistence_defers_work_handles_errors_and_retains_tasks() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	item := new_item(&workspace, 'saved', mut r)
	mut g := item.borrow()
	defer { g.drop() }
	assert serialized_item_kind() == 'BranchDiff' && cleanup(9, [u64(8)]).state == .completed
	assert g.state().serialize(none, 8, false, mut r) == none
	mut task := g.state().serialize(u64(9), 8, false, mut r) or { panic('missing') }
	defer { task.drop() }
	assert r.db_saves.len == 0
	assert task.poll(mut r).state == .pending && r.db_saves == (['saved'])
	r.unit_polls << UnitPoll{ state: .failed, error: 'db save error' }
	assert task.poll(mut r).error == 'db save error'
	r.lists[0].base = DiffBase{ kind: .index }
	assert g.state().serialize(u64(9), 8, false, mut r) == none
	mut load := deserialize(r.projects[0].clone(), workspace.downgrade(), 9, 8, mut r)
	defer { load.drop() }
	assert r.db_reads == 0
	loaded := load.poll(mut r)
	assert loaded.state == .completed && loaded.item.len == 1 && r.db_reads == 1
	r.db_base = DiffBase{ kind: .head }
	mut wrong := deserialize(r.projects[0].clone(), workspace.downgrade(), 9, 8, mut r)
	defer { wrong.drop() }
	assert wrong.poll(mut r).error == 'expected a merge base for a branch diff'
	r.db_error = 'db read error'
	mut failed := deserialize(r.projects[0].clone(), workspace.downgrade(), 9, 8, mut r)
	defer { failed.drop() }
	assert failed.poll(mut r).error == 'db read error'
}

fn test_toolbar_render_matrix_preserves_controls_styles_and_metadata() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	item := install_item(&workspace, 'main', mut r)
	toolbar := bind_toolbar(&item, mut r)
	r.review_count = 2
	node := rendered(&toolbar, mut r)
	assert node.kind == .h_flex && node.margin_y_negative_one && node.padding_y_one && node.gap_one_point_five && node.flex_wrap && node.justify_between
	assert node.children.len == 7 && node.children[0].kind == .diff_stat && node.children[0].additions == 7 && node.children[0].deletions == 2
	assert node.children[1].vertical && node.children[1].margin_left_one
	assert node.children[2].id == 'branch-diff-base-branch-picker' && node.children[2].children[0].label == 'Base: main'
	assert node.children[2].children[0].end_icon == .chevron_down && node.children[2].children[0].icon_size == .xsmall
	assert node.children[2].children[0].tooltips[0].text == 'Select Base Branch'
	button := child_index(&node, 'review-diff')
	assert button == 4
	assert node.children[button].tooltips[0].meta == 'Send this diff for your last agent to review.'
	assert node.children[button].tooltips[0].action or { panic('missing') } == .review_diff
	assert node.children[6].kind == .send_review_button && node.children[6].review_count == 2
	r.empty = true
	empty := rendered(&toolbar, mut r)
	assert child_index(&empty, 'review-diff') < 0 && empty.children.len == 4
	r.empty = false
	r.ai_enabled = false
	disabled := rendered(&toolbar, mut r)
	assert child_index(&disabled, 'review-diff') < 0 && disabled.children.len == 5
	r.lists[0].base = DiffBase{ kind: .head }
	assert rendered(&toolbar, mut r).kind == .div
}

fn test_picker_switches_existing_base_or_deploys_separate_display_diff() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	item := install_item(&workspace, 'main', mut r)
	toolbar := bind_toolbar(&item, mut r)
	node := rendered(&toolbar, mut r)
	mut popover := node.children[2].menus[0].open(mut r)
	popover.drop()
	picker := r.pickers.pop()
	assert picker.selected or { panic('missing') } == 'main'
	next := 'next'
	picker.callback.invoke(&next, mut r)
	assert r.changed_bases == (['next']) && r.notified == 1 && r.added == 0
	r.display_list_id = r.diffs[0].list.id()
	display := rendered(&toolbar, mut r)
	mut popover2 := display.children[2].menus[0].open(mut r)
	popover2.drop()
	picker2 := r.pickers.pop()
	other := 'other'
	picker2.callback.invoke(&other, mut r)
	assert r.added == 1 && r.changed_bases == (['next']) && r.notified == 1
}

fn test_toolbar_callbacks_use_current_item_and_defer_action_after_focus() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	first := install_item(&workspace, 'main', mut r)
	toolbar := bind_toolbar(&first, mut r)
	node := rendered(&toolbar, mut r)
	second := install_item(&workspace, 'other', mut r)
	mut second_guard := second.borrow()
	identities := [second_guard.read().identity.clone()]
	expected_focus := r.diffs[1].focus.id()
	second_guard.drop()
	mut toolbar_guard := toolbar.borrow()
	assert toolbar_guard.state().set_active_pane_item(&identities, mut r) == .primary_right
	toolbar_guard.drop()
	node.children[4].clicks[0].invoke(mut r)
	assert r.focused == ([expected_focus]) && r.dispatched.len == 0 && r.deferred.len == 1
	deferred := r.deferred.pop()
	deferred.invoke(mut r)
	assert r.dispatched == ([Action.review_diff])
	mut guard := toolbar.borrow()
	assert guard.state().set_active_pane_item(&[]Handle{}, mut r) == .hidden
	guard.state().pane_focus_update(false)
	guard.read().dispatch_action(.send_review_to_agent, mut r)
	guard.drop()
	assert r.focused.len == 1 && r.deferred.len == 1
}

fn lifecycle_scope(c &Counts) {
	mut r := fake(c)
	workspace := native(3, .workspace, c)
	item := install_item(&workspace, 'main', mut r)
	toolbar := bind_toolbar(&item, mut r)
	r.review_count = 3
	node := rendered(&toolbar, mut r)
	mut picker := node.children[2].menus[0].open(mut r)
	picker.drop()
	node.children[4].clicks[0].invoke(mut r)
	deploy_branch_diff(&workspace, mut r)
	mut guard := item.borrow()
	guard.state().review_diff(mut r)
	view := guard.state().render(&item)
	assert view.size_full && view.children.len == 1
	guard.drop()
	assert r.deploy_tasks.len == 1 && r.review_tasks.len == 1 && r.deferred.len == 1
}

fn test_lifecycle_releases_native_handles_owned_by_nodes_callbacks_and_pending_tasks() {
	c := counts()
	lifecycle_scope(&c)
	assert c.created.load() == 15
	assert c.released.load() == c.created.load()
}

fn test_update_failures_and_pending_task_cancellation_release_captures() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	deploy_branch_diff(&workspace, mut r)
	mut task := r.deploy_tasks.pop()
	defer { task.drop() }
	r.default_polls << TextPoll{ state: .completed, value: 'main' }
	r.update_error = 'window gone'
	assert task.poll(mut r).error == 'window gone' && r.added == 0
	r.update_error = ''
	before := workspace.strong_count()
	deploy_branch_diff(&workspace, mut r)
	mut canceled := r.deploy_tasks.pop()
	weak_future := canceled.futures[0].native.downgrade()
	assert workspace.strong_count() == before + 1
	canceled.drop()
	assert weak_future.upgrade() == none && workspace.strong_count() == before
	item := new_item(&workspace, 'base', mut r)
	mut guard := item.borrow()
	guard.state().review_diff(mut r)
	guard.drop()
	mut review := r.review_tasks.pop()
	defer { review.drop() }
	r.diff_polls << DiffTextPoll{ state: .completed, value: 'text' }
	r.update_error = 'review window gone'
	assert review.poll(mut r).error == 'review window gone' && r.reviewed_texts.len == 0
	assert r.notifications == (['window gone', 'review window gone'])
}

fn test_persistence_workspace_expiry_and_native_update_failure() {
	c := counts()
	mut r := fake(&c)
	mut workspace := native(3, .workspace, &c)
	mut failed := deserialize(r.projects[0].clone(), workspace.downgrade(), 9, 8, mut r)
	defer { failed.drop() }
	r.app_error = 'app closed'
	assert failed.poll(mut r).error == 'app closed'
	r.app_error = ''
	mut expired := deserialize(r.projects[0].clone(), workspace.downgrade(), 9, 8, mut r)
	defer { expired.drop() }
	workspace.drop()
	assert expired.poll(mut r).error == 'workspace gone'
}

fn test_nonmerge_and_repository_absence_suppress_review_and_picker_selection() {
	c := counts()
	mut r := fake(&c)
	workspace := native(3, .workspace, &c)
	item := install_item(&workspace, 'main', mut r)
	r.lists[0].base = DiffBase{ kind: .head }
	compare_with_branch(&workspace, mut r)
	assert r.pickers[0].selected == none
	mut guard := item.borrow()
	guard.state().review_diff(mut r)
	assert r.review_tasks.len == 0
	r.lists[0].base = DiffBase{ kind: .merge, base_ref: 'main' }
	r.lists[0].repositories = []Handle{}
	guard.state().review_diff(mut r)
	assert r.review_tasks.len == 0
	guard.drop()
	r.repositories = []Handle{}
	compare_with_branch(&workspace, mut r)
	assert r.deploy_tasks.len == 1 && r.notifications.len == 0
	mut failure := r.deploy_tasks.pop()
	defer { failure.drop() }
	assert failure.poll(mut r).error == 'No active repository'
}
