module gituiinit

pub enum RemoteOperationKind {
	fetch
	pull
	push
}

pub fn render_remote_button(id string, branch &Branch, focus ?u64, show_fetch bool, progress ?RemoteOperationKind, menu_open bool) ?Ui {
	match branch.upstream {
		.tracked {
			if branch.ahead == 0 && branch.behind == 0 {
				if show_fetch { return render_fetch_button(focus, id, progress, menu_open) }
				return none
			}
			if branch.behind == 0 {
				return render_push_button(focus, id, branch.ahead, progress, menu_open)
			}
			return render_pull_button(focus, id, branch.ahead, branch.behind, progress, menu_open)
		}
		.gone { return render_republish_button(focus, id, progress, menu_open) }
		.absent { return render_publish_button(focus, id, progress, menu_open) }
	}
}

pub fn render_fetch_button(focus ?u64, id string, progress ?RemoteOperationKind, menu_open bool) Ui {
	return split_button(id, 'Fetch', 0, 0, 'ArrowCircle', focus, progress, menu_open, .fetch, git_action_tooltip('Fetch updates from remote', .fetch, 'git fetch', focus))
}

pub fn render_push_button(focus ?u64, id string, ahead u32, progress ?RemoteOperationKind, menu_open bool) Ui {
	return split_button(id, 'Push', ahead, 0, '', focus, progress, menu_open, .push, git_action_tooltip('Push committed changes to remote', .push, 'git push', focus))
}

pub fn render_pull_button(focus ?u64, id string, ahead u32, behind u32, progress ?RemoteOperationKind, menu_open bool) Ui {
	return split_button(id, 'Pull', ahead, behind, '', focus, progress, menu_open, .pull, git_action_tooltip('Pull', .pull, 'git pull', focus))
}

pub fn render_publish_button(focus ?u64, id string, progress ?RemoteOperationKind, menu_open bool) Ui {
	return split_button(id, 'Publish', 0, 0, 'ExpandUp', focus, progress, menu_open, .push, git_action_tooltip('Publish branch to remote', .push, 'git push --set-upstream', focus))
}

pub fn render_republish_button(focus ?u64, id string, progress ?RemoteOperationKind, menu_open bool) Ui {
	return split_button(id, 'Republish', 0, 0, 'ExpandUp', focus, progress, menu_open, .push, git_action_tooltip('Re-publish branch to remote', .push, 'git push --set-upstream', focus))
}

pub fn in_progress_tooltip(operation RemoteOperationKind) string {
	return match operation {
		.fetch { 'Fetch in Progress…' }
		.pull { 'Pull in Progress…' }
		.push { 'Push in Progress…' }
	}
}

pub fn git_action_tooltip(label string, action Action, command string, focus ?u64) Ui {
	return Ui{ kind: 'tooltip', label: label, actions: [action], command: command, focus: focus }
}

pub fn render_git_action_menu(id string, focus ?u64, menu_open bool) Ui {
	return Ui{ kind: 'popover_menu', id: id, focus: focus, styles: ['anchor:TopRight', 'offset:0,2px'], children: [
		render_split_button_chevron_trigger('split-button-right', menu_open),
		Ui{ kind: 'context_menu', focus: focus, children: [
			menu_action('Fetch', .fetch),
			menu_action('Fetch From', .fetch_from),
			menu_action('Pull', .pull),
			menu_action('Pull (Rebase)', .pull_rebase),
			element('separator', '', []),
			menu_action('Push', .push),
			menu_action('Push To', .push_to),
			menu_action('Force Push', .force_push),
		] },
	] }
}

fn menu_action(label string, action Action) Ui {
	return Ui{ kind: 'action', label: label, actions: [action] }
}

pub fn count(value u32) Ui {
	return Ui{ kind: 'h_flex', styles: ['ml_neg_px', 'h:0.875rem', 'overflow_hidden', 'px_0p5'], children: [element('label', value.str(), [
		'XSmall',
		'line_height:UiLabel',
	])] }
}

pub fn split_button(id string, label string, ahead u32, behind u32, left_icon string, focus ?u64, progress ?RemoteOperationKind, menu_open bool, action Action, tooltip Ui) Ui {
	mut content := []Ui{}
	if left_icon.len == 0 && (ahead > 0 || behind > 0) {
		mut counts := []Ui{}
		if behind > 0 {
			counts << Ui{ kind: 'icon', icon: 'ArrowDown', styles: ['XSmall'] }
			counts << count(behind)
		}
		if ahead > 0 {
			counts << Ui{ kind: 'icon', icon: 'ArrowUp', styles: ['XSmall'] }
			counts << count(ahead)
		}
		content << Ui{ kind: 'h_flex', styles: ['ml_neg_0p5'], children: counts }
	}
	if left_icon.len > 0 {
		content << if progress != none {
			Ui{ kind: 'icon', icon: 'LoadCircle', color: 'Disabled', styles: ['XSmall', 'rotate:2s'] }
		} else {
			Ui{ kind: 'icon', icon: left_icon, styles: ['XSmall'] }
		}
	}
	content << Ui{ kind: 'label', label: label, color: if progress != none {
		'Disabled'
	} else {
		''
	}, styles: ['Small', 'mr_0p5'] }
	mut tip := tooltip.label.clone()
	if operation := progress { tip = in_progress_tooltip(operation) }
	return Ui{ kind: 'split_button', children: [
		Ui{ kind: 'button_like', id: 'split-button-left-${id}', styles: ['rounded_left',
			'layer:ModalSurface', 'Compact'], disabled: progress != none, actions: [action], tooltip: tip, command: tooltip.command.clone(), focus: focus, children: content },
		render_git_action_menu('split-button-right-${id}', focus, menu_open),
	] }
}

pub fn render_split_button_chevron_trigger(id string, menu_open bool) Ui {
	return Ui{ kind: 'button_like', id: id, icon: if menu_open {
		'ChevronUp'
	} else {
		'ChevronDown'
	}, styles: ['rounded_right', 'layer:ModalSurface', 'selected_style:TintedAccent', 'width:20px',
		'height:20px', 'icon:XSmall'] }
}

/// A visual representation of a file's Git status.
pub struct GitStatusIcon {
pub:
	status FileStatus
}

pub fn git_status_icon(status FileStatus) GitStatusIcon { return new_git_status_icon(status) }

pub fn new_git_status_icon(status FileStatus) GitStatusIcon {
	return GitStatusIcon{ status: status }
}

pub fn (icon GitStatusIcon) render() Ui {
	return match icon.status {
		.conflicted { Ui{ kind: 'icon', icon: 'Warning', color: 'version_control_conflict' } }
		.deleted { Ui{ kind: 'icon', icon: 'SquareMinus', color: 'version_control_deleted' } }
		.modified { Ui{ kind: 'icon', icon: 'SquareDot', color: 'version_control_modified' } }
		.added { Ui{ kind: 'icon', icon: 'SquarePlus', color: 'version_control_added' } }
	}
}

// View this component preview using `workspace: open component-preview`
pub fn git_status_icon_scope() string { return 'VersionControl' }

pub fn git_status_icon_description() string {
	return 'An icon that visually represents the git status of a file, using a distinct glyph and color for modified, added, deleted, and conflicted states.'
}

pub fn tracked_file_status(code FileStatus) FileStatus { return code }

pub fn git_status_icon_preview() Ui {
	mut examples := []Ui{}
	for status in [FileStatus.modified, .added, .deleted, .conflicted] {
		examples << Ui{ kind: 'example', label: status.str().capitalize(), children: [new_git_status_icon(tracked_file_status(status)).render()] }
	}
	return Ui{ kind: 'v_flex', styles: ['gap_6'], children: [Ui{ kind: 'example_group', children: examples }] }
}
