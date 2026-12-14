// SPDX-License-Identifier: GPL-3.0-or-later
module worktreepicker

pub fn (p &WorktreePicker) render() Ui {
	mut rows := []Ui{}
	for i in 0 .. p.delegate.match_count() {
		if row := p.delegate.render_match(i, i == p.delegate.selected_index()) { rows << row }
	}
	if trailer := p.delegate.searchbar_trailer() { rows << trailer }
	if footer := p.delegate.render_footer() { rows << footer }
	return Ui{
		kind:        .picker
		key_context: 'WorktreePicker'
		style:       ['v_flex', 'elevation_3', 'list_measure_all', 'show_scrollbar', 'embedded']
		focus_id:    p.focus_handle()
		children:    rows
	}
}

pub fn new_delete_worktree_tooltip(picker &Entity, focus_id u64, index int, host &Host) DeleteWorktreeTooltip {
	r := host.query(&Query{ kind: .subscribe, entity_id: picker.id() })
	assert r.resource_ids.len == 1, 'tooltip observation must return one subscription lease'
	return DeleteWorktreeTooltip{ picker: picker.downgrade(), focus_id: focus_id, delete_index: index, subscription: Subscription{ host: host.clone(), id: r.resource_ids[0] } }
}

pub fn (t &DeleteWorktreeTooltip) render(delegate &WorktreePickerDelegate, alt_key_name &string) Ui {
	mut alive := false
	if mut picker := t.picker.upgrade() {
		alive = true
		picker.drop()
	}
	force := alive && delegate.is_force_delete_hovering_index(t.delete_index)
	return Ui{
		kind:            .tooltip
		label:           if force {
			'Force Delete Worktree'
		} else {
			'Delete Worktree'
		}
		focus_id:        t.focus_id
		disabled_reason: if force {
			Text{}
		} else {
			text('Hold ${*alt_key_name} to force delete')
		}
		id:              if force { 'ForceDeleteWorktree' } else { 'DeleteWorktree' }
	}
}

pub fn render_workspace_row(id string, name string, positions []int, branch Text, branch_positions []int, paths string, selected bool) Ui {
	branch_separator := branch.present
	return Ui{
		kind:                .workspace
		id:                  id
		label:               name
		positions:           positions
		branch:              branch
		branch_positions:    branch_positions
		path:                paths
		selected:            selected
		icon:                'git_worktree'
		icon_color:          'muted'
		truncate_label:      true
		truncate_path_start: true
		branch_separator:    branch_separator
		style:               [
			'h_flex',
			'w_full',
			'gap_2p5',
			'small_icon',
			'v_flex_label',
			'min_w_0',
			'h_flex_metadata',
			'gap_1p5',
			'small_muted_metadata',
			'bullet_alpha_0p5',
			'path_flex_1',
		]
	}
}

pub fn create_new_list_item(id string, label string, reason Text, selected bool) Ui {
	color := if reason.present { 'disabled' } else { 'muted' }
	return Ui{
		kind:            .create
		id:              id
		label:           label
		disabled_reason: reason
		selected:        selected
		icon:            'plus'
		icon_color:      color
		style:           [
			'h_flex',
			'w_full',
			'gap_2p5',
			'small_icon',
			'label_disabled_when_reason',
		]
	}
}

pub fn (d &WorktreePickerDelegate) render_match(index int, selected bool) ?Ui {
	if index < 0 || index >= d.entries.len { return none }
	e := d.entries[index].clone()
	match e.kind {
		.separator { return Ui{ kind: .separator, style: ['py_base04', 'horizontal_divider'] } }
		.section {
			return Ui{
				kind:  .section
				label: e.name.clone()
				style: [
					'list_sub_header',
					'inset',
				]
			}
		}
		.create_current, .create_default {
			branch := if e.kind == .create_default {
				Branch{ present: true, value: e.default_branch.clone() }
			} else {
				Branch{}
			}
			label := d.host.query(&Query{ kind: .branch_label, multiple: d.has_multiple_repositories, branch: branch, current_branch: d.current_branch_name.clone() }).text.value
			return create_new_list_item(if e.kind == .create_current {
				'create-from-current'
			} else {
				'create-from-main'
			}, 'Create new worktree based on ${label}', d.creation_blocked_reason(), selected)
		}
		.open_workspace {
			return render_workspace_row('open-workspace-${index}', e.open_workspace.name.clone(), e.positions.clone(), e.open_workspace.branch.clone(), e.branch_positions.clone(), e.open_workspace.paths.clone(), selected)
		}
		.closed_checkout {
			return render_workspace_row('closed-checkout-${index}', e.checkout.name.clone(), e.positions.clone(), e.checkout.branch.clone(), e.branch_positions.clone(), d.host.compact_path(&e.checkout.path), selected)
		}
		.create_named {
			branch := if e.from_branch.present {
				e.from_branch.value.display_name()
			} else if d.current_branch_name.present {
				d.current_branch_name.value.clone()
			} else {
				'HEAD'
			}
			id := if e.from_branch.present {
				'create-named-from-${e.from_branch.value.display_name()}'
			} else {
				'create-named-from-current'
			}
			return create_new_list_item(id, 'Create "${e.name}" based on ${branch}', e.disabled_reason.clone(), selected)
		}
		.worktree {
			name := d.worktree_name(&e.worktree)
			lines := name.split_into_lines()
			first := if lines.len > 0 { lines[0].clone() } else { name.clone() }
			mut positions := []int{}
			for pos in e.positions { if pos < first.len { positions << pos } }
			runes := e.worktree.sha.runes()
			sha := runes[..int_min(7, runes.len)].string()
			current := present_path(&d.active_worktree_paths, &e.worktree.path)
			deleting := present_path(&d.deleting_worktree_paths, &e.worktree.path)
			can_remove := !current && present_path(&d.project_worktree_paths, &e.worktree.path)
			mut buttons := []Button{}
			if !deleting && !current {
				buttons << Button{ kind: .new_window, label: 'Open in New Window', tooltip: 'Open in New Window' }
				if can_remove {
					buttons << Button{ kind: .remove_from_window, label: 'Remove Worktree from Window', tooltip: 'Remove Worktree from Window' }
				}
				if d.can_delete_worktree(&e.worktree) {
					buttons << Button{ kind: .delete, label: 'Delete Worktree', error_color: d.is_force_delete_hovering_index(index) }
				}
			}
			branch := e.worktree.branch_name()
			has_branch := branch.present
			has_sha := sha.len > 0
			return Ui{
				kind:                .worktree
				id:                  'worktree-${index}'
				label:               first
				path:                d.host.compact_path(&e.worktree.path)
				sha:                 sha
				branch:              branch
				positions:           positions
				branch_positions:    e.branch_positions.clone()
				selected:            selected
				icon:                if current {
					'check'
				} else {
					'git_worktree'
				}
				icon_color:          if current { 'accent' } else { 'muted' }
				buttons:             buttons
				loading:             deleting
				end_slot_on_hover:   !deleting && !current
				truncate_label:      true
				truncate_path_start: true
				branch_separator:    has_branch
				sha_separator:       has_sha
				style:               [
					'h_flex',
					'w_full',
					'gap_2p5',
					'small_icon',
					'v_flex_label',
					'min_w_0',
					'h_flex_metadata',
					'gap_1p5',
					'small_muted_metadata',
					'bullet_alpha_0p5',
					'path_flex_1',
					'end_slot_gap_0p5',
				]
			}
		}
	}
}

pub fn (d &WorktreePickerDelegate) searchbar_trailer() ?Ui {
	if d.show_footer { return none }
	return Ui{ kind: .footer, id: 'configure-worktree-tasks', focus_id: d.focus_id, buttons: [Button{ kind: .setup, label: '', tooltip: 'Automate Worktree Setup', key_binding: 'OpenWorktreeSetupTasks' }] }
}

pub fn (d &WorktreePickerDelegate) render_footer() ?Ui {
	if !d.show_footer || d.selection < 0 || d.selection >= d.entries.len { return none }
	e := d.entries[d.selection].clone()
	mut buttons := [Button{ kind: .setup, label: 'Automate Setup', key_binding: 'OpenWorktreeSetupTasks' }]
	if e.kind in [.create_current, .create_default, .create_named] {
		buttons << Button{ kind: .create, label: 'Create', key_binding: 'menu::Confirm' }
	} else if e.kind in [.worktree, .open_workspace, .closed_checkout] {
		deleting := e.kind == .worktree && present_path(&d.deleting_worktree_paths, &e.worktree.path)
		current := e.kind == .worktree && present_path(&d.project_worktree_paths, &e.worktree.path)
		if deleting {
			buttons << Button{ kind: .delete, label: 'Deleting…', loading: true, disabled: true }
		} else {
			if e.kind == .worktree && d.can_delete_worktree(&e.worktree) {
				buttons << Button{ kind: .delete, label: 'Delete', key_binding: 'DeleteWorktree' }
			}
			if !current {
				buttons << Button{ kind: .new_window, label: 'Open in New Window', key_binding: 'menu::SecondaryConfirm' }
			}
			buttons << Button{ kind: .open, label: 'Open', key_binding: 'menu::Confirm' }
		}
	} else {
		return none
	}
	return Ui{
		kind:     .footer
		buttons:  buttons
		focus_id: d.focus_id
		style:    ['h_flex', 'w_full', 'p_1p5', 'gap_0p5', 'justify_between', 'border_t_1',
			'border_variant', 'key_binding_12px']
	}
}
