// SPDX-License-Identifier: GPL-3.0-or-later
module branchdiff

pub struct DeployTask implements Owned, Drop {
mut:
	workspaces    []Handle
	projects      []Handle
	repositories  []Handle
	futures       []DefaultBranchFuture
	notification  WeakHandle
	initial_error string
	done          bool
}

pub fn (mut task DeployTask) drop() {
	task.clear()
	task.notification.drop()
	task.initial_error = ''
}

fn (mut task DeployTask) clear() {
	task.workspaces = []Handle{}
	task.projects = []Handle{}
	task.repositories = []Handle{}
	task.futures = []DefaultBranchFuture{}
}

fn (mut task DeployTask) failed(message string, mut runtime Runtime) TaskResult {
	runtime.notify_task_error(&task.notification, message.clone())
	task.done = true
	task.clear()
	task.notification.drop()
	task.initial_error = ''
	return TaskResult{ state: .failed, error: message }
}

pub fn (mut task DeployTask) poll(mut runtime Runtime) TaskResult {
	if task.done { return TaskResult{ state: .completed } }
	if task.initial_error != '' { return task.failed(task.initial_error.clone(), mut runtime) }
	result := runtime.poll_default_branch(&task.futures[0])
	if result.state == .pending { return TaskResult{ state: .pending } }
	if result.state == .failed { return task.failed(result.error, mut runtime) }
	runtime.workspace_update(&task.workspaces[0]) or { return task.failed(err.msg(), mut runtime) }
	mut store := runtime.git_store(&task.projects[0])
	defer { store.drop() }
	if base_ref := result.value {
		mut display := []Handle{}
		if runtime.git_diff_base(&store) == .default_branch {
			display << runtime.ensure_display_diff(&store, task.repositories[0].clone(), base_ref.clone())
		}
		deploy_branch_diff_with_base_ref(&task.workspaces[0], task.projects[0].clone(), task.repositories[0].clone(), base_ref, display, none, mut runtime)
	} else {
		runtime.deploy_project_diff(&task.workspaces[0], none)
	}
	task.done = true
	task.clear()
	task.notification.drop()
	task.initial_error = ''
	return TaskResult{ state: .completed }
}

pub fn deploy_branch_diff(workspace &Handle, mut runtime Runtime) {
	runtime.telemetry('Git Branch Diff Opened')
	mut project := runtime.workspace_project(workspace)
	defer { project.drop() }
	mut repository := runtime.active_repository(&project) or {
		runtime.schedule_deploy(DeployTask{ notification: workspace.downgrade(), initial_error: 'No active repository' })
		return
	}
	defer { repository.drop() }
	future := runtime.default_branch(&repository, true)
	runtime.schedule_deploy(DeployTask{
		workspaces:   [workspace.clone()]
		projects:     [project.clone()]
		repositories: [repository.clone()]
		futures:      [future]
		notification: workspace.downgrade()
	})
}

struct BranchItems implements Owned, Drop {
mut:
	values []BranchHandle
}

fn (mut owner BranchItems) drop() { owner.values = []BranchHandle{} }

pub fn deploy_branch_diff_with_base_ref(workspace &Handle, project Handle, intended_repo Handle, base_ref string, branch_diff []Handle, entry ?GitStatusEntry, mut runtime Runtime) {
	mut inputs := DeploymentInputs{ project: project, repo: intended_repo, lists: branch_diff }
	defer { inputs.drop() }
	mut items := BranchItems{ values: runtime.workspace_branch_diffs(workspace) }
	defer { items.drop() }
	for i in 0 .. items.values.len {
		mut guard := items.values[i].borrow()
		mut matches := false
		{
			current := guard.read().cloned_base(mut runtime)
			if current.kind == .merge && current.base_ref == base_ref {
				if found := guard.read().repo(mut runtime) {
					mut candidate := found
					if runtime.repository_id(&candidate) == runtime.repository_id(&inputs.repo) {
						matches = true
						if inputs.lists.len > 0 {
							mut list := guard.read().branch_diff_list(mut runtime)
							matches = list.id() == inputs.lists[0].id()
							list.drop()
						}
					}
					candidate.drop()
				}
			}
		}
		if matches {
			guard.drop()
			runtime.activate_item(workspace, &items.values[i], true, true)
			if location := entry {
				mut active := items.values[i].borrow()
				active.state().move_to_entry(location.clone(), mut runtime)
				active.drop()
			}
			return
		}
		guard.drop()
	}
	created := new_with_base_ref(inputs.project.clone(), workspace.clone(), base_ref, [inputs.repo.clone()], take_handles(mut inputs.lists), mut runtime)
	mut item := branch_handle(created)
	defer { item.drop() }
	runtime.add_item_to_active_pane(workspace, item.clone(), none, true)
	if location := entry {
		mut guard := item.borrow()
		guard.state().move_to_entry(location.clone(), mut runtime)
		guard.drop()
	}
}

struct DeploymentInputs implements Owned, Drop {
mut:
	project Handle
	repo    Handle
	lists   []Handle
}

fn (mut owner DeploymentInputs) drop() {
	owner.project.drop()
	owner.repo.drop()
	owner.lists = []Handle{}
}

pub fn compare_with_branch(workspace &Handle, mut runtime Runtime) {
	mut project := runtime.workspace_project(workspace)
	defer { project.drop() }
	mut repository := runtime.active_repository(&project) or {
		runtime.schedule_deploy(DeployTask{ notification: workspace.downgrade(), initial_error: 'No active repository' })
		return
	}
	defer { repository.drop() }
	mut selected := ?string(none)
	if current := runtime.active_branch_diff(workspace) {
		mut item := current
		mut guard := item.borrow()
		base := guard.read().cloned_base(mut runtime)
		if base.kind == .merge { selected = base.base_ref }
		guard.drop()
		item.drop()
	}
	callback := selection(SelectionCapture{ mode: .deploy, workspace: workspace.downgrade(), project: project.clone(), repositories: [repository.clone()] })
	runtime.select_modal(workspace.downgrade(), [repository.clone()], selected, callback)
}

pub struct ReviewTask implements Owned, Drop {
mut:
	workspace WeakHandle
	futures   []DiffTextFuture
	base_ref  string
	done      bool
}

pub fn (mut task ReviewTask) drop() {
	task.workspace.drop()
	task.futures = []DiffTextFuture{}
	task.base_ref = ''
}

fn (mut task ReviewTask) failed(message string, mut runtime Runtime) TaskResult {
	runtime.notify_task_error(&task.workspace, message.clone())
	task.done = true
	task.futures = []DiffTextFuture{}
	task.workspace.drop()
	task.base_ref = ''
	return TaskResult{ state: .failed, error: message }
}

pub fn (mut task ReviewTask) poll(mut runtime Runtime) TaskResult {
	if task.done { return TaskResult{ state: .completed } }
	result := runtime.poll_diff_text(&task.futures[0])
	if result.state == .pending { return TaskResult{ state: .pending } }
	if result.state == .failed { return task.failed(result.error, mut runtime) }
	if owner := task.workspace.upgrade() {
		mut workspace := owner
		runtime.workspace_update(&workspace) or {
			workspace.drop()
			return task.failed(err.msg(), mut runtime)
		}
		runtime.dispatch_review_branch_diff(&workspace, result.value, task.base_ref.clone())
		workspace.drop()
	}
	task.done = true
	task.futures = []DiffTextFuture{}
	task.workspace.drop()
	task.base_ref = ''
	return TaskResult{ state: .completed }
}

pub fn (mut item BranchDiff) review_diff(mut runtime Runtime) {
	base := item.cloned_base(mut runtime)
	if base.kind != .merge { return }
	mut repository := item.repo(mut runtime) or { return }
	defer { repository.drop() }
	future := runtime.repository_diff(&repository, base.base_ref.clone())
	runtime.schedule_review(ReviewTask{ workspace: item.workspace.clone(), futures: [future], base_ref: base.base_ref })
}

pub struct DeserializeTask implements Owned, Drop {
mut:
	projects     []Handle
	databases    []Handle
	workspace    WeakHandle
	workspace_id u64
	item_id      u64
	done         bool
}

pub fn deserialize(project Handle, workspace WeakHandle, workspace_id u64, item_id u64, mut runtime Runtime) DeserializeTask {
	return DeserializeTask{ projects: [project], databases: [runtime.persistence_database()], workspace: workspace, workspace_id: workspace_id, item_id: item_id }
}

pub fn (mut task DeserializeTask) drop() {
	task.projects = []Handle{}
	task.databases = []Handle{}
	task.workspace.drop()
}

pub fn (mut task DeserializeTask) poll(mut runtime Runtime) NewItemResult {
	if task.done { return NewItemResult{ state: .completed } }
	task.done = true
	defer {
		task.projects = []Handle{}
		task.databases = []Handle{}
		task.workspace.drop()
	}
	base := runtime.get_project_diff_base(&task.databases[0], task.item_id, task.workspace_id) or { return NewItemResult{ state: .failed, error: err.msg() } }
	if base.kind != .merge {
		return NewItemResult{ state: .failed, error: 'expected a merge base for a branch diff' }
	}
	mut workspace := task.workspace.upgrade() or { return NewItemResult{ state: .failed, error: 'workspace gone' } }
	defer { workspace.drop() }
	runtime.app_update() or { return NewItemResult{ state: .failed, error: err.msg() } }
	item := new_with_base_ref(task.projects[0].clone(), workspace.clone(), base.base_ref, [], [], mut runtime)
	return NewItemResult{ state: .completed, item: [branch_handle(item)] }
}

pub struct SerializeTask implements Owned, Drop {
mut:
	databases    []Handle
	bases        []DiffBase
	futures      []UnitFuture
	workspace_id u64
	item_id      u64
	done         bool
}

pub fn (mut task SerializeTask) drop() {
	task.databases = []Handle{}
	task.bases = []DiffBase{}
	task.futures = []UnitFuture{}
}

pub fn (mut item BranchDiff) serialize(workspace_id ?u64, item_id u64, _ bool, mut runtime Runtime) ?SerializeTask {
	id := workspace_id or { return none }
	base := item.cloned_base(mut runtime)
	if base.kind != .merge { return none }
	return SerializeTask{ databases: [runtime.persistence_database()], bases: [base], workspace_id: id, item_id: item_id }
}

pub fn (mut task SerializeTask) poll(mut runtime Runtime) TaskResult {
	if task.done { return TaskResult{ state: .completed } }
	if task.futures.len == 0 {
		task.futures << runtime.save_project_diff_base(&task.databases[0], task.item_id, task.workspace_id, task.bases[0].clone())
	}
	result := runtime.poll_unit(&task.futures[0])
	if result.state == .pending { return TaskResult{ state: .pending } }
	task.done = true
	task.databases = []Handle{}
	task.bases = []DiffBase{}
	task.futures = []UnitFuture{}
	return TaskResult{ state: result.state, error: result.error }
}
