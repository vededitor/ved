// SPDX-License-Identifier: GPL-3.0-or-later
module branchpicker

pub enum BindingKind {
	action
	delete_click
	delete_hover
	confirm_secondary
	menu_action
	mouse_down_out
	modifiers_changed
}

pub struct Binding implements IClone {
pub:
	kind   BindingKind
	action Action
	index  int
	leases []Entity
}

// An owned GPUI render plan. Style names correspond directly to the chained
// GPUI/UI methods; a native renderer supplies only those external primitives.
// Retained callback captures are real Entity leases, never borrowed model pointers.
pub struct UiNode implements Owned, IClone, Drop {
pub mut:
	kind      string
	id        string
	text      string
	icon      string
	color     string
	styles    []string
	positions []int
	selected  bool
	disabled  bool
	children  []UiNode
	bindings  []Binding
	leases    []Entity
}

pub struct RenderSettings implements IClone {
pub:
	show_author_name bool = true
	date_style       string
	alt_key_name     string = 'Alt'
}

pub struct HoverState implements Copy {
pub:
	alt           bool
	hovered_index int = -1
}

pub fn (list &BranchList) render() UiNode {
	mut bindings := []Binding{}
	bindings << Binding{ kind: .modifiers_changed, leases: [list.picker.clone()] }
	for action in [Action.delete_branch, .force_delete_branch, .show_all_branches,
		.show_local_branches, .show_remote_branches, .cycle_branch_filter, .toggle_filter_menu] {
		bindings << Binding{ kind: .action, action: action, leases: [list.picker.clone()] }
	}
	if !list.embedded {
		bindings << Binding{ kind: .mouse_down_out, leases: [list.picker.clone()] }
	}
	return UiNode{ kind: 'v_flex', styles: ['key_context:GitBranchSelector'], bindings: bindings, children: [UiNode{ kind: 'picker', leases: [list.picker.clone()] }] }
}

pub fn branch_filter_menu(filter BranchFilter, focus &Entity) UiNode {
	mut items := []UiNode{}
	for candidate in [BranchFilter.all, .local, .remote] {
		action := match candidate {
			.all { Action.show_all_branches }
			.local { Action.show_local_branches }
			.remote { Action.show_remote_branches }
		}
		items << UiNode{ kind: 'toggleable_entry', text: candidate.label(), selected: candidate == filter, styles: ['icon_position:end'], bindings: [Binding{ kind: .menu_action, action: action, leases: [focus.clone()] }] }
	}
	return UiNode{ kind: 'context_menu', leases: [focus.clone()], children: items }
}

pub fn (list &BranchList) select_filter_menu(action Action) ! {
	notice(&list.host, list.id, Notice{ kind: .focus_and_dispatch, target: list.focus.id(), action: action })!
}

pub fn (delegate &BranchListDelegate) branch_filter_trigger() UiNode {
	mut children := []UiNode{}
	if delegate.branch_filter != .all {
		children << UiNode{ kind: 'indicator', icon: 'dot', color: 'info' }
	}
	return UiNode{ kind: 'icon_button', id: 'branch-filter', icon: 'filter', styles: ['icon_size:small'], selected: delegate.branch_filter != .all, children: children }
}

pub fn branch_filter_tooltip(focus &Entity) UiNode {
	return UiNode{ kind: 'tooltip_for_action', text: 'Filter Branches', bindings: [Binding{ kind: .action, action: .toggle_filter_menu, leases: [focus.clone()] }] }
}

pub fn (list &BranchList) render_editor(editor &Entity) UiNode {
	position := list.delegate.editor_position()
	mut decoration := []UiNode{cap: 2}
	decoration << UiNode{ kind: 'divider', styles: ['horizontal'] }
	if list.delegate.branch_list_error.present {
		decoration << UiNode{
			kind:     'div'
			styles:   ['p:1.5']
			children: [UiNode{
				kind:     'banner'
				styles:   ['severity:warning']
				children: [UiNode{
					kind:     'div'
					styles:   [
						'min_w:0',
						'flex:1',
					]
					children: [UiNode{ kind: 'label', text: 'Some branches could not be loaded: ${list.delegate.branch_list_error.value}' }]
				}]
			}]
		}
	}
	mut row := []UiNode{}
	row << UiNode{ kind: 'editor', leases: [editor.clone()] }
	mut row_styles := ['height:9', 'px:2.5', 'flex:none', 'overflow:hidden']
	if list.delegate.has_filter_menu {
		row_styles << ['gap:1', 'justify:between']
		styles := if position == .end {
			['anchor:bottom_right', 'attach:top_right', 'offset:0,-1']
		} else {
			['anchor:top_right', 'attach:bottom_right', 'offset:1,1']
		}
		row << UiNode{
			kind:     'popover_menu'
			id:       'branch-filter-menu'
			styles:   styles
			children: [
				list.delegate.branch_filter_trigger(),
				branch_filter_tooltip(&list.focus),
				branch_filter_menu(list.delegate.branch_filter, &list.focus),
			]
			leases:   [list.focus.clone(), list.picker.clone()]
		}
	}
	mut children := []UiNode{}
	if position == .end {
		for child in decoration { children << child.clone() }
	}
	children << UiNode{ kind: 'h_flex', styles: row_styles, children: row }
	if position == .start {
		for child in decoration { children << child.clone() }
	}
	return UiNode{ kind: 'v_flex', styles: ['w:full', 'min_w:0'], children: children }
}

pub fn (delegate &BranchListDelegate) render_header() RenderPlan {
	if delegate.branch_filter == .all || delegate.matches.len == 0 || delegate.matches[0].kind != .branch {
		return RenderPlan{}
	}
	return RenderPlan{ nodes: [UiNode{ kind: 'div', styles: ['pt:1.5', 'mb:-0.5'], children: [UiNode{ kind: 'list_sub_header', text: delegate.branch_filter.label(), styles: ['inset'] }] }] }
}

pub struct DeleteBranchTooltip implements Owned, Drop {
	host         Host
	picker       WeakEntity
	focus        Entity
	subscription Subscription
pub:
	delete_index int
	is_remote    bool
}

pub fn new_delete_tooltip(host &Host, tooltip_id u64, picker &Entity, focus Entity, delete_index int, is_remote bool) !DeleteBranchTooltip {
	subscription := subscribe(host, tooltip_id, picker.id(), .picker_observation)!
	return DeleteBranchTooltip{ host: host.clone(), picker: picker.downgrade()!, focus: focus, delete_index: delete_index, is_remote: is_remote, subscription: subscription }
}

pub fn (tooltip &DeleteBranchTooltip) render(alt_key_name &string) UiNode {
	// `git branch -dr` always skips the merged check; remote-tracking refs have
	// no distinct force-delete affordance and do not delete the remote branch.
	if tooltip.is_remote {
		return UiNode{ kind: 'tooltip_with_meta', text: 'Delete Local Tracking Branch', children: [UiNode{ kind: 'label', text: 'Does not delete the branch on the remote' }], bindings: [Binding{ kind: .action, action: .delete_branch, leases: [tooltip.focus.clone()] }] }
	}
	mut force_delete := false
	if upgraded := tooltip.picker.upgrade() {
		mut picker := upgraded
		defer { picker.drop() }
		core := tooltip.host.core.get()
		state := core.api.picker_hover(core.id, picker.id()) or { HoverState{} }
		force_delete = state.alt && state.hovered_index == tooltip.delete_index
	}
	if force_delete {
		return UiNode{ kind: 'tooltip_for_action', text: 'Force Delete Branch', bindings: [Binding{ kind: .action, action: .force_delete_branch, leases: [tooltip.focus.clone()] }] }
	}
	return UiNode{ kind: 'tooltip_with_meta', text: 'Delete Branch', children: [UiNode{ kind: 'label', text: 'Hold ${*alt_key_name} to force delete' }], bindings: [Binding{ kind: .action, action: .delete_branch, leases: [tooltip.focus.clone()] }] }
}

fn meta_label(text string) UiNode {
	return UiNode{ kind: 'label', text: text, color: 'muted', styles: ['size:small'] }
}

fn dot() UiNode {
	return UiNode{ kind: 'label', text: '•', color: 'muted', styles: ['alpha:0.5', 'size:small'] }
}

pub fn (list &BranchList) render_match(index int, selected bool, settings &RenderSettings) !RenderPlan {
	if index < 0 || index >= list.delegate.matches.len { return RenderPlan{} }
	entry := list.delegate.matches[index].clone()
	core := list.host.core.get()
	mut dates := []DateStrings{}
	mut author := Text{}
	mut subject := Text{}
	if entry.kind == .branch && entry.branch.commit.len > 0 {
		commit := entry.branch.commit[0].clone()
		timestamp := core.api.timestamp_from_unix(core.id, commit.timestamp) or { core.api.now_utc(core.id) }
		dates << core.api.format_date(core.id, timestamp, &settings.date_style)!
		author = some_text(commit.author.clone())
		subject = some_text(commit.subject.clone())
	}
	is_head := entry.kind == .branch && entry.branch.is_head
	is_checked := entry.kind == .branch && if list.delegate.is_select_only() {
		list.delegate.behavior.selected.present && branch_matches_ref(&entry.branch, &list.delegate.behavior.selected.value)
	} else {
		is_head
	}
	is_new := entry.kind != .branch
	mut icon := 'plus'
	if !is_new {
		icon = if is_checked {
			'check'
		} else if entry.branch.is_remote() {
			remote := entry.branch.remote_name()
			if remote.present && remote.value in list.delegate.remote_icons {
				list.delegate.remote_icons[remote.value].clone()
			} else {
				'server'
			}
		} else {
			'git_branch'
		}
	}
	title := match entry.kind {
		.new_url { 'Create Remote Repository' }
		.new_branch { 'Create Branch: "${entry.text}"…' }
		.new_remote_name { 'Create Remote: "${entry.text}"' }
		.branch { entry.branch.name() }
	}
	mut info := []UiNode{}
	info << UiNode{
		kind:      if is_new { 'label' } else { 'highlighted_label' }
		text:      title
		positions: entry.positions.clone()
		styles:    [
			'single_line',
			'truncate',
		]
	}
	if !is_new {
		mut metadata := []UiNode{}
		has_author := settings.show_author_name && author.present
		if has_author { metadata << meta_label(author.value.clone()) }
		if dates.len > 0 {
			if has_author { metadata << dot() }
			metadata << meta_label(dates[0].relative.clone())
		}
		if subject.present {
			if dates.len > 0 { metadata << dot() }
			metadata << UiNode{
				kind:   'label'
				text:   subject.value.clone()
				color:  'muted'
				styles: [
					'size:small',
					'truncate',
					'flex:1',
				]
			}
		}
		if dates.len == 0 { metadata << meta_label('No commits found') }
		info << UiNode{ kind: 'h_flex', styles: ['w:full', 'min_w:0', 'gap:1.5'], children: metadata }
		mut tooltip := []UiNode{}
		tooltip << UiNode{ kind: 'label', text: entry.branch.name() }
		if list.delegate.is_select_only() && is_checked { tooltip << meta_label('Selected Branch') }
		if is_head { tooltip << meta_label('Current Branch') }
		if dates.len > 0 { tooltip << meta_label(dates[0].absolute.clone()) }
		info << UiNode{ kind: 'tooltip_element', children: [UiNode{ kind: 'v_flex', children: tooltip }] }
	} else {
		mut based_off := if entry.kind == .new_url {
			'Based off ${entry.text}'
		} else if entry.kind == .new_remote_name {
			'Based off ${entry.url}'
		} else {
			'Based off the current branch'
		}
		if entry.kind == .new_branch && list.repositories.len > 0 {
			snapshot := core.api.repository_snapshot(core.id, list.repositories[0].id())!
			if snapshot.active.len > 0 { based_off = 'Based off ${snapshot.active[0].name()}' }
		}
		info << UiNode{
			kind:   'label'
			text:   based_off
			color:  'muted'
			styles: [
				'size:small',
				'truncate',
			]
		}
	}
	mut contents := []UiNode{}
	contents << UiNode{
		kind:     'h_flex'
		styles:   ['w:full', 'min_w:0', 'gap:2.5', 'flex_grow:1']
		children: [
			UiNode{ kind: 'icon', icon: icon, color: if is_checked { 'accent' } else { 'muted' }, styles: ['size:small'] },
			UiNode{
				kind:     'v_flex'
				id:       'info_container'
				styles:   [
					'w:full',
					'min_w:0',
				]
				children: info
			},
		]
	}
	if !list.delegate.is_select_only() && !is_new && !is_head {
		remote := entry.branch.is_remote()
		force := !remote && list.delegate.is_force_delete_hovering_index(index)
		contents << UiNode{
			kind:     'end_slot'
			styles:   ['show_on_hover']
			children: [UiNode{
				kind:     'div'
				id:       'delete-hover-${index}'
				bindings: [Binding{ kind: .delete_hover, index: index, leases: [list.picker.clone()] }]
				children: [UiNode{
					kind:     'icon_button'
					id:       'delete-${index}'
					icon:     'trash'
					color:    if force {
						'error'
					} else {
						''
					}
					styles:   ['icon_size:small']
					bindings: [Binding{ kind: .delete_click, index: index, leases: [list.picker.clone()] }]
					children: [UiNode{
						kind:   'delete_branch_tooltip'
						text:   if remote {
							'remote'
						} else {
							'local'
						}
						id:     index.str()
						leases: [
							list.picker.clone(),
							list.focus.clone(),
						]
					}]
				}]
			}]
		}
	}
	if is_new && list.delegate.default_branch.present {
		contents << UiNode{ kind: 'end_slot', styles: ['show_on_hover'], children: [UiNode{ kind: 'icon_button', id: 'create_from_default', icon: 'git_branch_plus', styles: ['icon_size:small'], bindings: [Binding{ kind: .confirm_secondary, leases: [list.picker.clone()] }], children: [UiNode{ kind: 'tooltip_for_action', text: 'Create New From: ${list.delegate.default_branch.value}', bindings: [Binding{ kind: .action, action: .secondary_confirm, leases: [list.focus.clone()] }] }] }] }
	}
	item := UiNode{ kind: 'list_item', id: 'vcs-menu-${index}', styles: ['inset', 'spacing:sparse'], selected: selected, children: contents }
	mut children := []UiNode{}
	mut styles := ['w:full']
	if list.delegate.branch_filter == .all && !is_new {
		starts := index == 0 || list.delegate.matches[index - 1].kind != .branch || list.delegate.matches[index - 1].branch.is_remote() != entry.branch.is_remote()
		if starts {
			styles << 'pt:1.5'
			if entry.branch.is_remote() && index != 0 {
				styles << ['mt:1', 'border_top:1', 'border_color:border_variant']
			}
			children << UiNode{
				kind:   'list_sub_header'
				text:   if entry.branch.is_remote() {
					'Remote Branches'
				} else {
					'Local Branches'
				}
				styles: ['inset']
			}
		}
	}
	children << item
	return RenderPlan{ nodes: [UiNode{ kind: 'v_flex', styles: styles, children: children }] }
}

fn footer_button(list &BranchList, id string, label string, action Action, disabled bool) UiNode {
	return UiNode{
		kind:     'button'
		id:       id
		text:     label
		disabled: disabled
		styles:   ['key_binding_size_px:12']
		bindings: [Binding{
			kind:   .action
			action: action
			leases: [
				list.picker.clone(),
				list.focus.clone(),
			]
		}]
	}
}

pub fn (list &BranchList) render_footer() RenderPlan {
	delegate := &list.delegate
	if delegate.is_select_only() || !delegate.show_footer || delegate.editor_position() == .end {
		return RenderPlan{}
	}
	mut children := []UiNode{}
	mut styles := ['w:full', 'p:1.5', 'border_top:1', 'border_color:border_variant', 'justify:end']
	match delegate.state {
		.list {
			index := delegate.selected
			has_entry := index >= 0 && index < delegate.matches.len
			default_button := delegate.default_branch.present && has_entry && delegate.matches[index].kind == .new_branch
			if default_button {
				children << footer_button(list, 'branch-from-default', 'Create New From: ${delegate.default_branch.value}', .secondary_confirm, false)
				children << footer_button(list, 'create', 'Create', .confirm, false)
			} else {
				mut buttons := []UiNode{}
				is_branch := has_entry && delegate.matches[index].kind == .branch
				if !is_branch || !delegate.matches[index].branch.is_head {
					label := if is_branch && delegate.matches[index].branch.is_remote() {
						'Delete Local Tracking Branch'
					} else {
						'Delete'
					}
					buttons << footer_button(list, 'delete-branch', label, .delete_branch, false)
				}
				buttons << footer_button(list, 'switch_branch', 'Switch', .confirm, false)
				children << UiNode{ kind: 'h_flex', styles: ['gap:1'], children: buttons }
			}
		}
		.new_branch {
			styles << 'gap:1'
			if delegate.default_branch.present {
				children << footer_button(list, 'branch-from-default', 'Create New From: ${delegate.default_branch.value}', .secondary_confirm, false)
			}
			children << footer_button(list, 'create-new-branch', 'Create', .confirm, false)
		}
		.create_remote {
			children << footer_button(list, 'confirm-create-remote', 'Confirm', .confirm, delegate.last_query.len == 0)
		}
		.new_remote { return RenderPlan{} }
	}
	return RenderPlan{ nodes: [UiNode{ kind: 'h_flex', styles: styles, children: children }] }
}

pub fn (mut list BranchList) dispatch_binding(binding &Binding, hovered bool) ! {
	match binding.kind {
		.action { list.dispatch(binding.action)! }
		.delete_click { list.delete_at(binding.index, list.delegate.modifiers.alt)! }
		.delete_hover {
			list.delegate.set_delete_hover(binding.index, hovered)
			notice(&list.host, list.id, Notice{ kind: .notify })!
		}
		.confirm_secondary { list.confirm(true)! }
		.menu_action { list.select_filter_menu(binding.action)! }
		.mouse_down_out { list.mouse_down_out()! }
		.modifiers_changed { list.handle_modifiers_changed(Modifiers{ alt: hovered })! }
	}
}

@[markused]
pub fn (mut tooltip DeleteBranchTooltip) drop() {
	tooltip.subscription.drop()
	tooltip.picker.drop()
	tooltip.focus.drop()
	tooltip.host.drop()
}

@[markused]
pub fn (mut node UiNode) drop() {
	node.kind = ''
	node.id = ''
	node.text = ''
	node.icon = ''
	node.color = ''
	node.styles = []string{}
	node.positions = []int{}
	node.children = []UiNode{}
	node.bindings = []Binding{}
	node.leases = []Entity{}
}

// A frame owns its optional root elements as one move-only value.
// Explicit ownership prevents returned borrowed-array inference from extending captures.
pub struct RenderPlan implements Owned, Drop {
pub mut:
	nodes []UiNode
}

@[markused]
pub fn (mut plan RenderPlan) drop() { plan.nodes = []UiNode{} }
