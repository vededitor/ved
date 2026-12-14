module worktreeservice

import sync.arc

pub struct WorktreeFetchFailedToast {
pub:
	workspace          arc.Weak[WorkspaceIdentity]
	worktree_name      ?string
	branch_target      NewWorktreeBranchTarget
	focused_dock       ?DockPosition
	remote_branch_name string
	operation          string
	output             string
	focus              arc.Arc[FocusHandle]
}

pub fn new_fetch_failed_toast(workspace arc.Weak[WorkspaceIdentity], worktree_name ?string, branch_target NewWorktreeBranchTarget, focused_dock ?DockPosition, failure &WorktreeFetchError, mut host Host) !WorktreeFetchFailedToast {
	return WorktreeFetchFailedToast{ workspace: workspace, worktree_name: worktree_name, branch_target: branch_target, focused_dock: focused_dock, remote_branch_name: failure.remote_branch_name(), operation: 'fetch ${failure.remote_name}', output: failure.output(), focus: host.new_focus_handle()! }
}

pub fn (toast &WorktreeFetchFailedToast) focus_handle() arc.Arc[FocusHandle] {
	return toast.focus.clone()
}

pub struct ToastViewAction {
pub:
	id u64
}

pub fn (_ &WorktreeFetchFailedToast) action() ?ToastViewAction { return none }

pub fn (_ &WorktreeFetchFailedToast) auto_dismiss() bool { return false }

pub enum ToastActionKind {
	retry
	show_logs
	dismiss
}

pub struct ToastAction implements IClone {
pub:
	kind          ToastActionKind
	workspace     arc.Weak[WorkspaceIdentity]
	focus         arc.Arc[FocusHandle]
	create_action CreateWorktreeAction
	focused_dock  ?DockPosition
	operation     string
	output        string
}

pub struct Element {
pub:
	kind     string
	id       string
	label    string
	icon     string
	styles   []string
	children []Element
	action   ?ToastAction
}

pub fn (toast &WorktreeFetchFailedToast) render() Element {
	retry := ToastAction{
		kind:          .retry
		workspace:     toast.workspace.clone()
		focus:         toast.focus.clone()
		create_action: CreateWorktreeAction{
			worktree_name: if name := toast.worktree_name {
				name.clone()
			} else {
				none
			}
			branch_target: toast.branch_target.clone()
		}
		focused_dock:  toast.focused_dock
	}
	logs := ToastAction{ kind: .show_logs, workspace: toast.workspace.clone(), focus: toast.focus.clone(), operation: toast.operation.clone(), output: toast.output.clone() }
	dismiss := ToastAction{ kind: .dismiss, workspace: toast.workspace.clone(), focus: toast.focus.clone() }
	return Element{
		kind:     'h_flex'
		id:       'worktree-fetch-failed-toast'
		styles:   ['elevation_3', 'gap_2', 'py_1p5', 'pl_2p5', 'pr_1p5', 'flex_none',
			'surface_background', 'shadow_lg']
		children: [
			Element{ kind: 'icon', icon: 'x_circle', styles: ['small', 'error'] },
			Element{ kind: 'label', label: 'git fetch failed for ${toast.remote_branch_name}' },
			Element{ kind: 'button', id: 'use-local-worktree-base', label: 'Use local ${toast.remote_branch_name}', styles: ['muted'], action: retry },
			Element{ kind: 'button', id: 'view-worktree-fetch-log', label: 'Show Error Logs', styles: ['muted'], action: logs },
			Element{
				kind:   'icon_button'
				id:     'dismiss-worktree-fetch-failed-toast'
				icon:   'close'
				styles: ['square', 'small', 'muted']
				action: dismiss
			},
		]
	}
}

pub fn (action &ToastAction) invoke(mut host Host) {
	host.dismiss_toast(action.focus.get()) or {}
	if action.kind == .dismiss { return }
	mut workspace := action.workspace.upgrade() or { return }
	defer { workspace.drop() }
	match action.kind {
		.retry {
			// User-initiated retry of a foreground create.
			mut task := create_worktree_workspace_inner(&workspace, &action.create_action, action.focused_dock, .use_local, true, mut host)
			task.detach()
			snapshot := task.snapshot()
			if snapshot.status == .failure { eprintln(snapshot.error_message) }
		}
		.show_logs {
			host.open_output(workspace.get(), action.operation.clone(), action.output.clone()) or {}
		}
		.dismiss {}
	}
}

pub fn (element &Element) click_action() ?ToastAction {
	if action := element.action { return action.clone() }
	return none
}
