module gituiinit

import sync.arc

// Resource is the typed boundary to GPUI entities, subscriptions, and focus handles.
// Cloning an Entity retains its allocation; weak handles never keep it alive.
pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) = noop_release
}

fn noop_release(_ u64) {}

@[markused]
pub fn (mut resource Resource) drop() { resource.release(resource.id) }

pub fn resource(id u64) arc.Arc[Resource] { return arc.new(Resource{ id: id }) }

pub enum Action {
	create_worktree
	switch_worktree
	worktree
	open_worktree_new_window
	create_pull_request
	fetch
	fetch_from
	push
	push_to
	force_push
	pull
	pull_rebase
	stash_all
	stash_staged
	stash_tracked
	stash_pop
	stash_apply
	stage_all
	unstage_all
	uncommit
	git_init
	clone_repository
	open_modified_files
	open_file_diff
	rename_branch
	create_tag_at_head
	copy_branch_name
	view_commit
	diff_clipboard
	cancel
	confirm
	learn_more
}

pub enum Operation {
	new_editor
	subscribe_editor
	normalize_branch
	panel_action
	worktree_picker
	open_worktree_paths
	create_worktree
	switch_worktree
	open_path
	open_diff
	rename_branch
	create_tag
	show_commit
	open_commit
	show_toast
	clipboard
	text_diff
	open_url
	focus
	resolve_file_history
	open_graph
	branch_picker
	register_editor
	format_timestamp
}

pub struct Request {
pub:
	operation Operation
	entity    u64
	workspace u64
	text      string
	other     string
	paths     []string
	flag      bool
	flag2     bool
	action    Action
	timestamp i64
	now       i64
}

pub struct CommitDetails implements IClone {
pub:
	sha              string
	message          string
	author_name      string
	commit_timestamp i64
}

pub struct Reply {
pub:
	handles []arc.Arc[Resource]
	text    string
	details []CommitDetails
	ids     []u64
	flag    bool
}

pub interface Host {
mut:
	invoke(request Request) !Reply
}

pub struct PlaceholderHost {}

pub fn (mut host PlaceholderHost) invoke(request Request) !Reply {
	return error('gituiinit external dependency ${request.operation} is not connected')
}

pub enum FileStatus {
	added
	modified
	deleted
	conflicted
}

pub struct GitStatusEntry implements IClone {
pub:
	repo_path    string
	project_path string
	status       FileStatus
	staged       bool
	additions    int
	deletions    int
}

pub enum UpstreamState {
	absent
	tracked
	gone
}

pub struct Branch implements IClone {
pub:
	name     string
	upstream UpstreamState
	ahead    u32
	behind   u32
}

pub struct Repository {
pub:
	identity    arc.Arc[Resource]
	branches    []Branch
	head_commit string
	entries     []GitStatusEntry
}

pub fn (repo &Repository) clone() Repository {
	return Repository{ identity: repo.identity.clone(), branches: repo.branches.clone(), head_commit: repo.head_commit.clone(), entries: repo.entries.clone() }
}

pub struct Workspace {
pub:
	identity          arc.Arc[Resource]
	read_only         bool
	via_collab        bool
	panels            []arc.Arc[Resource]
	repositories      []Repository
	active_repository int = -1
	active_path       string
	focused_dock      string
}

pub struct Registration {
pub:
	name     string
	callback string
}

pub struct App {
pub mut:
	registrations []Registration
}

pub struct Task {
pub:
	operation        Operation
	repository       arc.Arc[Resource]
	strong_workspace []arc.Arc[Resource]
	weak_workspace   []arc.Weak[Resource]
	text             string
	other            string
	success_message  string
	prompt           string
	delay_ms         int
	generation       u64
}

pub struct Context {
pub mut:
	tasks         []Task
	dismissals    int
	notifications int
	clipboard     string
}

pub struct Ui implements IClone {
pub mut:
	kind     string
	id       string
	label    string
	icon     string
	color    string
	styles   []string
	children []Ui
	actions  []Action
	disabled bool
	selected bool
	focus    ?u64
	tooltip  string
	command  string
	entity   u64
}

pub fn element(kind string, label string, styles []string) Ui {
	return Ui{ kind: kind, label: label, styles: styles }
}

pub fn editor_element(identity &arc.Arc[Resource]) Ui {
	return Ui{ kind: 'editor', entity: identity.get().id }
}

fn editor(text string, placeholder string, mut host Host) !arc.Arc[Resource] {
	mut reply := host.invoke(Request{ operation: .new_editor, text: text, other: placeholder })!
	if reply.handles.len == 0 { return error('editor adapter returned no entity') }
	return reply.handles.pop()
}

pub fn (task &Task) run(mut host Host) ![]CommitDetails {
	if task.operation == .open_diff {
		strong := task.weak_workspace[0].upgrade() or { return error('Operation was canceled') }
		host.invoke(Request{ operation: .open_diff, entity: task.repository.get().id, workspace: strong.get().id, text: task.text.clone() })!
		return []CommitDetails{}
	}
	result := host.invoke(Request{ operation: task.operation, entity: task.repository.get().id, text: task.text.clone(), other: task.other.clone() }) or {
		if task.operation == .show_commit && task.strong_workspace.len > 0 {
			host.invoke(Request{ operation: .show_toast, workspace: task.strong_workspace[0].get().id, text: 'View commit failed' }) or {}
			return []CommitDetails{}
		}
		return error('${task.prompt}: ${err}')
	}
	if task.operation == .create_tag && task.weak_workspace.len > 0 {
		if strong := task.weak_workspace[0].upgrade() {
			host.invoke(Request{ operation: .show_toast, workspace: strong.get().id, text: task.success_message.clone() }) or {}
		}
	}
	if task.operation == .show_commit && task.strong_workspace.len > 0 && result.details.len > 0 {
		host.invoke(Request{ operation: .open_commit, entity: task.repository.get().id, workspace: task.strong_workspace[0].get().id, text: result.details[0].sha.clone() })!
	}
	return result.details.clone()
}
