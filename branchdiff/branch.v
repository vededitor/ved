// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/git_ui/src/branch_diff.rs at Zed 1ee5d079e0c70319134f3579db345be210b808bb.
module branchdiff

@[heap]
pub struct BranchDiff implements Owned {
	identity     Handle
	diff         Handle
	project      Handle
	workspace    WeakHandle
	subscription Handle
}

pub struct BranchDiffAddon implements Owned {
	branch_diff Handle
}

pub fn (addon &'a BranchDiffAddon) to_any['a]() &'a BranchDiffAddon { return addon }

pub fn (addon &BranchDiffAddon) override_status_for_buffer_id(buffer_id u64, mut runtime Runtime) ?FileStatus {
	return runtime.status_for_buffer(&addon.branch_diff, buffer_id)
}

pub struct ConfigureEditor implements Owned, Drop {
mut:
	branch_list []Handle
}

pub fn (mut callback ConfigureEditor) drop() { callback.branch_list = []Handle{} }

pub fn (mut callback ConfigureEditor) invoke(editor &Handle, mut runtime Runtime) {
	assert callback.branch_list.len == 1, 'editor configuration callback is one shot'
	runtime.set_editor_hidden_diff_hunk_renderer(editor)
	mut rhs := runtime.editor_rhs(editor)
	defer { rhs.drop() }
	runtime.set_editor_read_only(&rhs, false)
	runtime.register_addon(&rhs, BranchDiffAddon{ branch_diff: callback.branch_list.pop() })
}

pub struct ForwardEditorEvents implements Owned {
	target WeakHandle
}

pub fn (callback &ForwardEditorEvents) invoke(event &EditorEvent, mut runtime Runtime) {
	mut target := callback.target.upgrade() or { return }
	defer { target.drop() }
	runtime.emit_editor_event(&target, event.clone())
}

pub struct RegisteredAction implements Owned {
	kind      Action
	workspace WeakHandle
}

pub fn (callback &RegisteredAction) invoke(mut runtime Runtime) {
	mut workspace := callback.workspace.upgrade() or { return }
	defer { workspace.drop() }
	match callback.kind {
		.deploy_branch_diff { deploy_branch_diff(&workspace, mut runtime) }
		.compare_with_branch { compare_with_branch(&workspace, mut runtime) }
		else { panic('unsupported registered branch diff action') }
	}
}

pub fn register(workspace &Handle, mut runtime Runtime) {
	runtime.register_action(workspace, RegisteredAction{ kind: .deploy_branch_diff, workspace: workspace.downgrade() })
	runtime.register_action(workspace, RegisteredAction{ kind: .compare_with_branch, workspace: workspace.downgrade() })
	runtime.register_serializable_item(serialized_item_kind())
}

pub fn new_with_base_ref(project Handle, workspace Handle, base_ref string, repository []Handle, branch_diff []Handle, mut runtime Runtime) BranchDiff {
	mut inputs := CreationInputs{ project: project, workspace: workspace, repository: repository, branch_list: branch_diff }
	defer { inputs.drop() }
	mut list := if inputs.branch_list.len > 0 {
		inputs.branch_list.pop()
	} else {
		store := runtime.git_store(&inputs.project)
		runtime.new_branch_list(DiffBase{ kind: .merge, base_ref: base_ref }, store, take_handles(mut inputs.repository))
	}
	defer { list.drop() }
	diff := runtime.new_diff_multibuffer(list.clone(), inputs.project.clone(), inputs.workspace.clone(), 'No changes',
		DiffOptions{ read_write: true, hidden_diff_hunk_renderer: true, rhs_read_only: false }, ConfigureEditor{ branch_list: [list.clone()] })
	return from_diff(diff, inputs.project.clone(), inputs.workspace.clone(), mut runtime)
}

struct CreationInputs implements Owned, Drop {
mut:
	project     Handle
	workspace   Handle
	repository  []Handle
	branch_list []Handle
}

fn (mut owner CreationInputs) drop() {
	owner.project.drop()
	owner.workspace.drop()
	owner.repository = []Handle{}
	owner.branch_list = []Handle{}
}

pub fn from_diff(diff Handle, project Handle, workspace Handle, mut runtime Runtime) BranchDiff {
	mut workspace_owner := workspace
	defer { workspace_owner.drop() }
	identity := runtime.new_branch_identity()
	subscription := runtime.subscribe_editor_events(&diff, ForwardEditorEvents{ target: identity.downgrade() })
	return BranchDiff{ identity: identity, diff: diff, project: project, workspace: workspace_owner.downgrade(), subscription: subscription }
}

pub struct DiffBaseView['a] implements Owned, Drop {
	source &'a BranchDiff
mut:
	data []DiffBase
}

pub fn (mut view DiffBaseView['a]) drop['a]() { view.data = []DiffBase{} }

pub fn (view &'a DiffBaseView['a]) value['a]() &'a DiffBase { return &view.data[0] }

pub fn (item &'a BranchDiff) diff_base['a](mut runtime Runtime) DiffBaseView['a] {
	return DiffBaseView['a]{ source: item, data: [runtime.diff_base(&item.diff)] }
}

fn (item &BranchDiff) cloned_base(mut runtime Runtime) DiffBase {
	mut view := item.diff_base(mut runtime)
	defer { view.drop() }
	return view.value().clone()
}

pub fn (item &BranchDiff) repo(mut runtime Runtime) ?Handle {
	return runtime.diff_repository(&item.diff)
}

pub fn (item &BranchDiff) branch_diff_list(mut runtime Runtime) Handle {
	return runtime.diff_branch_list(&item.diff)
}

pub fn (mut item BranchDiff) move_to_entry(entry GitStatusEntry, mut runtime Runtime) {
	runtime.diff_move_to_entry(&item.diff, entry)
}

pub fn (item &BranchDiff) autoscroll(mut runtime Runtime) { runtime.diff_autoscroll(&item.diff) }

pub fn (mut item BranchDiff) set_merge_base(base_ref string, mut runtime Runtime) {
	mut list := item.branch_diff_list(mut runtime)
	defer { list.drop() }
	runtime.set_list_diff_base(&list, DiffBase{ kind: .merge, base_ref: base_ref })
}

pub fn (item &BranchDiff) focus_handle(mut runtime Runtime) Handle {
	return runtime.diff_focus(&item.diff)
}

pub fn (item &BranchDiff) tab_icon() ?TabIcon { return TabIcon{ git_branch: true, muted: true } }

pub fn to_item_events(event &EditorEvent, callback fn (ItemEvent), mut runtime Runtime) {
	runtime.editor_to_item_events(event, callback)
}

pub fn (mut item BranchDiff) deactivated(mut runtime Runtime) {
	runtime.diff_deactivated(&item.diff)
}

pub fn (mut item BranchDiff) navigate(data Handle, mut runtime Runtime) bool {
	return runtime.diff_navigate(&item.diff, data)
}

pub fn (item &BranchDiff) tab_tooltip_text(mut runtime Runtime) ?string {
	return item.tab_content_text(0, mut runtime)
}

pub fn (item &BranchDiff) tab_content_text(_ u64, mut runtime Runtime) string {
	base := item.cloned_base(mut runtime)
	return if base.kind == .merge { 'Changes since ${base.base_ref}' } else { 'Changes' }
}

pub fn (item &BranchDiff) telemetry_event_text() ?string { return 'Branch Diff Opened' }

pub fn (item &BranchDiff) as_searchable(mut runtime Runtime) ?Handle {
	return runtime.diff_editor(&item.diff)
}

pub fn (item &BranchDiff) for_each_project_item(callback fn (u64, &Handle), mut runtime Runtime) {
	mut items := ProjectItems{ values: runtime.diff_project_items(&item.diff) }
	defer { items.drop() }
	for i in 0 .. items.values.len { callback(items.values[i].entity_id, &items.values[i].native) }
}

struct ProjectItems implements Owned, Drop {
mut:
	values []ProjectItem
}

fn (mut owner ProjectItems) drop() { owner.values = []ProjectItem{} }

pub fn (item &BranchDiff) active_project_path(mut runtime Runtime) ?ProjectPath {
	return runtime.diff_active_project_path(&item.diff)
}

pub fn (mut item BranchDiff) set_nav_history(history Handle, mut runtime Runtime) {
	runtime.diff_set_nav_history(&item.diff, history)
}

pub fn (item &BranchDiff) can_split() bool { return true }

pub fn (item &BranchDiff) clone_on_split(mut runtime Runtime) NewItemResult {
	mut workspace := item.workspace.upgrade() or { return NewItemResult{ state: .completed } }
	defer { workspace.drop() }
	base := item.cloned_base(mut runtime)
	if base.kind != .merge { return NewItemResult{ state: .completed } }
	mut repos := []Handle{}
	if repo := item.repo(mut runtime) { repos << repo }
	cloned := new_with_base_ref(item.project.clone(), workspace.clone(), base.base_ref, repos, [item.branch_diff_list(mut runtime)], mut runtime)
	return NewItemResult{ state: .completed, item: [branch_handle(cloned)] }
}

pub fn (item &BranchDiff) is_dirty(mut runtime Runtime) bool {
	return runtime.diff_is_dirty(&item.diff)
}

pub fn (item &BranchDiff) has_conflict(mut runtime Runtime) bool {
	return runtime.diff_has_conflict(&item.diff)
}

pub fn (item &BranchDiff) can_save() bool { return true }

pub fn (mut item BranchDiff) save(options SaveOptions, project Handle, mut runtime Runtime) UnitFuture {
	return runtime.diff_save(&item.diff, options, project)
}

pub fn (mut item BranchDiff) save_as(_ Handle, _ ProjectPath) UnitFuture {
	panic('unreachable: branch diffs cannot be saved as another path')
}

pub fn (mut item BranchDiff) reload(project Handle, mut runtime Runtime) UnitFuture {
	return runtime.diff_reload(&item.diff, project)
}

pub struct AnyEntity implements Owned {
pub:
	branches []BranchHandle
	natives  []Handle
}

pub fn (item &BranchDiff) act_as_type(kind AnyType, self_handle &BranchHandle, mut runtime Runtime) ?AnyEntity {
	return match kind {
		.branch_diff { AnyEntity{ branches: [self_handle.clone()] } }
		.diff_multibuffer { AnyEntity{ natives: [item.diff.clone()] } }
		.editor { AnyEntity{ natives: [runtime.diff_rhs_editor(&item.diff)] } }
		.splittable_editor { AnyEntity{ natives: [runtime.diff_editor(&item.diff)] } }
		.branch_list { AnyEntity{ natives: [item.branch_diff_list(mut runtime)] } }
		.other { none }
	}
}

pub fn (mut item BranchDiff) added_to_workspace(workspace &Handle, mut runtime Runtime) {
	runtime.diff_added_to_workspace(&item.diff, workspace)
}

pub fn serialized_item_kind() string { return 'BranchDiff' }

pub fn cleanup(_ u64, _ []u64) TaskResult { return TaskResult{ state: .completed } }

pub fn (item &BranchDiff) should_serialize(_ &EditorEvent) bool { return false }

fn take_handles(mut input []Handle) []Handle {
	mut output := []Handle{}
	for input.len > 0 { output << input.pop_left() }
	return output
}
