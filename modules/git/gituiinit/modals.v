module gituiinit

import sync.arc
import time

pub struct RenameBranchModal {
pub:
	current_branch string
	editor         arc.Arc[Resource]
	repo           arc.Arc[Resource]
	subscriptions  []arc.Arc[Resource]
pub mut:
	text string
}

pub fn new_rename_branch_modal(current_branch string, repo arc.Arc[Resource], mut host Host) !RenameBranchModal {
	input := editor(current_branch.clone(), '', mut host)!
	mut subscription := host.invoke(Request{ operation: .subscribe_editor, entity: input.get().id, text: 'notify_on_buffer_edited' })!
	mut subscriptions := []arc.Arc[Resource]{}
	for subscription.handles.len > 0 { subscriptions << subscription.handles.pop() }
	return RenameBranchModal{ current_branch: current_branch.clone(), text: current_branch, editor: input, repo: repo, subscriptions: subscriptions }
}

pub fn (mut modal RenameBranchModal) cancel(mut cx Context) { cx.dismissals++ }

pub fn (mut modal RenameBranchModal) confirm(mut cx Context, mut host Host) ! {
	name := host.invoke(Request{ operation: .normalize_branch, text: modal.text.clone() })!.text
	if name.len == 0 || name == modal.current_branch {
		cx.dismissals++
		return
	}
	cx.tasks << Task{ operation: .rename_branch, repository: modal.repo.clone(), text: modal.current_branch.clone(), other: name, prompt: 'Failed to rename branch' }
	cx.dismissals++
}

pub fn (modal &RenameBranchModal) focus_handle() u64 { return modal.editor.get().id }

fn modal_frame(context string, title string, icon string, input &arc.Arc[Resource]) Ui {
	return Ui{ kind: 'v_flex', id: context, styles: ['elevation_2', 'w:34rem'], actions: [
		.cancel,
		.confirm,
	], children: [
		Ui{ kind: 'h_flex', styles: ['px_3', 'pt_2', 'pb_1', 'w_full', 'gap_1p5'], children: [Ui{ kind: 'icon', icon: icon, styles: ['XSmall'] },
			element('headline', title, ['XSmall'])] },
		Ui{ kind: 'div', styles: ['px_3', 'pb_3', 'w_full'], children: [editor_element(input)] },
	] }
}

pub fn (modal &RenameBranchModal) render(mut host Host) !Ui {
	name := host.invoke(Request{ operation: .normalize_branch, text: modal.text.clone() })!.text
	mut ui := modal_frame('RenameBranchModal', 'Rename Branch (${modal.current_branch})', 'GitBranch', &modal.editor)
	ui.children[1].kind = 'v_flex'
	ui.children[1].styles << 'gap_2'
	ui.children[1].children << Ui{ kind: 'label', label: name, color: 'Muted', styles: [
		'Small',
		'single_line',
		'truncate',
	] }
	return ui
}

pub struct CreateTagModal {
pub:
	commit    string
	at_head   bool
	editor    arc.Arc[Resource]
	repo      arc.Arc[Resource]
	workspace arc.Weak[Resource]
pub mut:
	text string
}

pub fn new_create_tag_modal(commit string, at_head bool, repo arc.Arc[Resource], workspace arc.Weak[Resource], mut host Host) !CreateTagModal {
	input := editor('', 'Tag name', mut host)!
	return CreateTagModal{ commit: commit, at_head: at_head, editor: input, repo: repo, workspace: workspace }
}

pub fn (modal &CreateTagModal) tag_target_commit_label() string {
	short_sha := modal.commit[..if modal.commit.len < 7 { modal.commit.len } else { 7 }]
	return if modal.at_head { '${short_sha} (HEAD)' } else { short_sha }
}

pub fn (mut modal CreateTagModal) cancel(mut cx Context) { cx.dismissals++ }

pub fn (mut modal CreateTagModal) confirm(mut cx Context) {
	name := modal.text.trim_space().to_owned()
	if name.len == 0 { return }
	message := 'Created tag "${name}" at ${modal.tag_target_commit_label()}'
	cx.tasks << Task{ operation: .create_tag, repository: modal.repo.clone(), weak_workspace: [modal.workspace.clone()], text: name, other: modal.commit.clone(), success_message: message, prompt: 'Failed to create tag' }
	cx.dismissals++
}

pub fn (modal &CreateTagModal) focus_handle() u64 { return modal.editor.get().id }

pub fn (modal &CreateTagModal) render() Ui {
	return modal_frame('CreateTagModal', 'Create Tag at ${modal.tag_target_commit_label()}', 'GitCommit', &modal.editor)
}

pub fn create_tag_at_commit(commit string, at_head bool, repo arc.Arc[Resource], workspace &Workspace, mut host Host) !CreateTagModal {
	return new_create_tag_modal(commit, at_head, repo, workspace.identity.downgrade(), mut host)
}

pub struct RefPickerModal {
pub:
	editor        arc.Arc[Resource]
	repo          arc.Arc[Resource]
	workspace     arc.Arc[Resource]
	subscriptions []arc.Arc[Resource]
pub mut:
	text           string
	commit_details []CommitDetails
	lookup_task    []Task
	generation     u64
}

pub fn new_ref_picker_modal(repo arc.Arc[Resource], workspace arc.Arc[Resource], mut host Host) !RefPickerModal {
	input := editor('', 'Enter git ref...', mut host)!
	mut subscription := host.invoke(Request{ operation: .subscribe_editor, entity: input.get().id, text: 'lookup_on_buffer_edited' })!
	mut subscriptions := []arc.Arc[Resource]{}
	for subscription.handles.len > 0 { subscriptions << subscription.handles.pop() }
	return RefPickerModal{ editor: input, repo: repo, workspace: workspace, subscriptions: subscriptions }
}

pub fn (mut modal RefPickerModal) lookup_commit_details(mut cx Context) {
	git_ref := modal.text.trim_space().to_owned()
	if git_ref.len == 0 {
		modal.commit_details = []
		cx.notifications++
		return
	}
	modal.generation++
	modal.lookup_task = [Task{ operation: .show_commit, repository: modal.repo.clone(), text: git_ref, delay_ms: 300, generation: modal.generation }]
}

// poll_lookup is the event-loop continuation of the owned, replaceable debounce task.
pub fn (mut modal RefPickerModal) poll_lookup(elapsed_ms int, mut cx Context, mut host Host) {
	if modal.lookup_task.len == 0 || elapsed_ms < modal.lookup_task[0].delay_ms { return }
	task := modal.lookup_task.pop()
	result := task.run(mut host) or {
		modal.commit_details = []
		cx.notifications++
		return
	}
	modal.commit_details = result
	cx.notifications++
}

pub fn (mut modal RefPickerModal) cancel(mut cx Context) { cx.dismissals++ }

pub fn (mut modal RefPickerModal) confirm(mut cx Context) {
	git_ref := modal.text.trim_space().to_owned()
	if git_ref.len > 0 {
		cx.tasks << Task{ operation: .show_commit, repository: modal.repo.clone(), strong_workspace: [modal.workspace.clone()], text: git_ref }
	}
	cx.dismissals++
}

pub fn show_git_error_toast(_git_ref &string, message string, workspace &arc.Arc[Resource], mut host Host) ! {
	host.invoke(Request{ operation: .show_toast, workspace: workspace.get().id, text: message })!
}

pub fn (modal &RefPickerModal) focus_handle() u64 { return modal.editor.get().id }

pub fn (modal &RefPickerModal) render(mut host Host) !Ui {
	mut formatted_timestamp := ''
	if modal.commit_details.len > 0 {
		now := time.now().unix()
		stamp := modal.commit_details[0].commit_timestamp
		valid_stamp := if stamp < i64(-377705116800) || stamp > i64(253402300799) {
			now
		} else {
			stamp
		}
		formatted_timestamp = host.invoke(Request{ operation: .format_timestamp, timestamp: valid_stamp, now: now, flag: true, text: 'Relative', other: 'current_local_offset_or_UTC' })!.text
	}
	mut ui := modal_frame('RefPickerModal', 'View Commit', 'Hash', &modal.editor)
	ui.children[1].styles = ['px_3', 'w_full']
	if modal.commit_details.len > 0 {
		details := &modal.commit_details[0]
		lines := details.message.split_into_lines()
		subject := if lines.len > 0 { lines[0] } else { '' }
		ui.children << Ui{ kind: 'h_flex', styles: ['px_3', 'pb_3', 'w_full', 'gap_6', 'justify_between',
			'overflow_x_hidden'], children: [
			Ui{ kind: 'label', label: '${details.author_name} • ${subject}', color: 'Muted', styles: [
				'max_w_96',
				'Small',
				'truncate',
			] },
			Ui{ kind: 'label', label: formatted_timestamp, color: 'Muted', styles: ['Small'] },
		] }
	} else {
		ui.children << element('div', '', ['pb_3'])
	}
	return ui
}

pub struct GitCloneModal {
pub:
	panel      arc.Arc[Resource]
	repo_input arc.Arc[Resource]
pub mut:
	text string
}

pub fn show_clone_modal(panel arc.Arc[Resource], mut host Host) !GitCloneModal {
	input := editor('', 'Enter repository URL…', mut host)!
	host.invoke(Request{ operation: .focus, entity: input.get().id })!
	return GitCloneModal{ panel: panel, repo_input: input }
}

pub fn (modal &GitCloneModal) focus_handle() u64 { return modal.repo_input.get().id }

pub fn (modal &GitCloneModal) render() Ui {
	return Ui{ kind: 'div', styles: ['elevation_3', 'w:34rem', 'flex_1', 'overflow_hidden'], actions: [
		.cancel,
		.confirm,
	], children: [
		Ui{ kind: 'div', styles: ['w_full', 'p_2', 'border_b_1', 'border:variant'], children: [editor_element(&modal.repo_input)] },
		Ui{ kind: 'h_flex', styles: ['w_full', 'p_2', 'gap_0p5', 'rounded_b_sm', 'bg:editor_background'], children: [Ui{ kind: 'label', label: 'Clone a repository from GitHub or other sources.', color: 'Muted', styles: ['Small'] },
			Ui{ kind: 'button', id: 'learn-more', label: 'Learn More', icon: 'ArrowUpRight', styles: [
				'Small',
				'icon:XSmall',
			], actions: [.learn_more] }] },
	] }
}

pub fn (mut modal GitCloneModal) on_action(action Action, mut cx Context, mut host Host) ! {
	match action {
		.cancel { cx.dismissals++ }
		.confirm {
			host.invoke(Request{ operation: .panel_action, entity: modal.panel.get().id, action: .clone_repository, text: modal.text.clone() })!
			cx.dismissals++
		}
		.learn_more {
			host.invoke(Request{ operation: .open_url, text: 'https://github.com/git-guides/git-clone' })!
		}
		else {}
	}
}
