// SPDX-License-Identifier: GPL-3.0-or-later
module branchdiff

import sync.arc

pub enum SelectionMode {
	deploy
	change_in_place
}

pub struct SelectionCapture implements Owned {
	mode         SelectionMode
	workspace    WeakHandle
	project      Handle
	repositories []Handle
	views        []WeakBranch
}

pub struct BranchSelection implements Owned, IClone, Drop {
	owner arc.Arc[SelectionCapture]
}

pub fn selection(capture SelectionCapture) BranchSelection {
	return BranchSelection{ owner: arc.new(capture) }
}

pub fn (callback &BranchSelection) clone() BranchSelection {
	return BranchSelection{ owner: callback.owner.clone() }
}

pub fn (mut callback BranchSelection) drop() { callback.owner.drop() }

pub fn (callback &BranchSelection) invoke(branch_name &string, mut runtime Runtime) {
	captured := callback.owner.get()
	if captured.mode == .deploy {
		if captured.repositories.len == 0 { return }
		mut workspace := captured.workspace.upgrade() or { return }
		defer { workspace.drop() }
		runtime.workspace_update(&workspace) or { return }
		deploy_branch_diff_with_base_ref(&workspace, captured.project.clone(), captured.repositories[0].clone(), branch_name.clone(), [], none, mut runtime)
	} else {
		if captured.views.len == 0 { return }
		mut item := captured.views[0].upgrade() or { return }
		defer { item.drop() }
		mut guard := item.borrow()
		guard.state().set_merge_base(branch_name.clone(), mut runtime)
		guard.drop()
		runtime.notify_branch(&item)
	}
}

pub struct PickerMenu implements Owned {
	view              WeakBranch
	workspace         WeakHandle
	repositories      []Handle
	project           Handle
	selected          string
	uses_display_diff bool
}

pub fn (menu &PickerMenu) open(mut runtime Runtime) Handle {
	mut repos := []Handle{}
	for i in 0 .. menu.repositories.len { repos << menu.repositories[i].clone() }
	callback := selection(SelectionCapture{
		mode:         if menu.uses_display_diff {
			SelectionMode.deploy
		} else {
			SelectionMode.change_in_place
		}
		workspace:    menu.workspace.clone()
		repositories: repos
		project:      menu.project.clone()
		views:        [menu.view.clone()]
	})
	mut picker_repos := []Handle{}
	for i in 0 .. menu.repositories.len { picker_repos << menu.repositories[i].clone() }
	return runtime.select_popover(menu.workspace.clone(), picker_repos, menu.selected.clone(), callback)
}

pub struct BranchDiffToolbar implements Owned, Drop {
mut:
	branch_diffs []WeakBranch
}

pub fn new_toolbar() BranchDiffToolbar { return BranchDiffToolbar{} }

pub fn (mut toolbar BranchDiffToolbar) drop() { toolbar.branch_diffs = []WeakBranch{} }

pub fn (toolbar &BranchDiffToolbar) branch_diff() ?BranchHandle {
	if toolbar.branch_diffs.len == 0 { return none }
	return toolbar.branch_diffs[0].upgrade()
}

pub fn (toolbar &BranchDiffToolbar) dispatch_action(action Action, mut runtime Runtime) {
	if value := toolbar.branch_diff() {
		mut item := value
		mut guard := item.borrow()
		mut focus := guard.read().focus_handle(mut runtime)
		runtime.focus(&focus)
		focus.drop()
		guard.drop()
		item.drop()
	}
	runtime.schedule_deferred(DeferredAction{ action: action })
}

pub struct DeferredAction implements Owned {
	action Action
}

pub fn (action &DeferredAction) invoke(mut runtime Runtime) {
	runtime.dispatch_action(action.action)
}

pub fn (mut toolbar BranchDiffToolbar) set_active_pane_item(active &[]Handle, mut runtime Runtime) ToolbarLocation {
	toolbar.branch_diffs = []WeakBranch{}
	if active.len > 0 {
		if value := runtime.item_act_as_branch(&(*active)[0]) {
			mut item := value
			toolbar.branch_diffs << item.downgrade()
			item.drop()
		}
	}
	return if toolbar.branch_diffs.len > 0 {
		ToolbarLocation.primary_right
	} else {
		ToolbarLocation.hidden
	}
}

pub fn (mut toolbar BranchDiffToolbar) pane_focus_update(_ bool) {}

pub struct ToolbarCell {
mut:
	value    BranchDiffToolbar
	borrowed bool
}

pub struct ToolbarHandle implements Owned, IClone, Drop {
	owner arc.Arc[ToolbarCell]
}

pub struct WeakToolbar implements Owned, Drop {
	owner arc.Weak[ToolbarCell]
}

pub struct ToolbarGuard implements Owned, Drop {
mut:
	owner    arc.Arc[ToolbarCell]
	released bool
}

pub fn toolbar_handle(value BranchDiffToolbar) ToolbarHandle {
	return ToolbarHandle{ owner: arc.new(ToolbarCell{ value: value }) }
}

pub fn (h &ToolbarHandle) clone() ToolbarHandle { return ToolbarHandle{ owner: h.owner.clone() } }

pub fn (h &ToolbarHandle) downgrade() WeakToolbar {
	return WeakToolbar{ owner: h.owner.downgrade() }
}

pub fn (h &WeakToolbar) upgrade() ?ToolbarHandle {
	owner := h.owner.upgrade() or { return none }
	return ToolbarHandle{ owner: owner }
}

pub fn (mut h ToolbarHandle) drop() { h.owner.drop() }

pub fn (mut h WeakToolbar) drop() { h.owner.drop() }

pub fn (h &ToolbarHandle) borrow() ToolbarGuard {
	mut cell := unsafe { &ToolbarCell(h.owner.get()) }
	assert !cell.borrowed, 'branch toolbar already borrowed'
	cell.borrowed = true
	return ToolbarGuard{ owner: h.owner.clone() }
}

pub fn (mut guard ToolbarGuard) drop() {
	if guard.released { return }
	guard.released = true
	mut cell := unsafe { &ToolbarCell(guard.owner.get()) }
	cell.borrowed = false
	guard.owner.drop()
}

pub fn (guard &'a ToolbarGuard) read['a]() &'a BranchDiffToolbar { return &guard.owner.get().value }

pub fn (mut guard ToolbarGuard) state() &BranchDiffToolbar {
	return unsafe { &BranchDiffToolbar(&guard.owner.get().value) }
}

pub struct ToolbarAction implements Owned {
	toolbar WeakToolbar
	action  Action
}

pub fn (callback &ToolbarAction) invoke(mut runtime Runtime) {
	mut toolbar := callback.toolbar.upgrade() or { return }
	defer { toolbar.drop() }
	mut guard := toolbar.borrow()
	defer { guard.drop() }
	guard.read().dispatch_action(callback.action, mut runtime)
}

pub struct ReviewListener implements Owned {
	item WeakBranch
}

pub fn (callback &ReviewListener) invoke(mut runtime Runtime) {
	mut item := callback.item.upgrade() or { return }
	defer { item.drop() }
	mut guard := item.borrow()
	defer { guard.drop() }
	guard.state().review_diff(mut runtime)
}

pub enum NodeKind {
	div
	h_flex
	diff_entity
	diff_stat
	divider
	popover
	button
	send_review_button
}

pub enum IconKind {
	none
	chevron_down
	zed_assistant
}

pub enum IconSize {
	none
	xsmall
	small
}

pub struct Tooltip implements Owned {
pub:
	text   string
	action ?Action
	meta   string
	focus  []Handle
}

pub struct Node implements Owned {
pub:
	kind                  NodeKind
	id                    string
	label                 string
	size_full             bool
	margin_y_negative_one bool
	padding_y_one         bool
	gap_one_point_five    bool
	flex_wrap             bool
	justify_between       bool
	vertical              bool
	margin_left_one       bool
	additions             u64
	deletions             u64
	review_count          u64
	start_icon            IconKind
	end_icon              IconKind
	icon_size             IconSize
	icon_muted            bool
pub mut:
	children       []Node
	tooltips       []Tooltip
	menus          []PickerMenu
	clicks         []ToolbarAction
	review_actions []ReviewListener
	entities       []Handle
}

pub fn (mut item BranchDiff) render(self_handle &BranchHandle) Node {
	return Node{ kind: .div, size_full: true, review_actions: [ReviewListener{ item: self_handle.downgrade() }], children: [Node{ kind: .diff_entity, entities: [item.diff.clone()] }] }
}

pub fn (mut toolbar BranchDiffToolbar) render(self_handle &ToolbarHandle, mut runtime Runtime) Node {
	mut item := toolbar.branch_diff() or { return Node{ kind: .div } }
	defer { item.drop() }
	mut guard := item.borrow()
	defer { guard.drop() }
	mut focus := guard.read().focus_handle(mut runtime)
	defer { focus.drop() }
	review_count := runtime.diff_review_count(&guard.read().diff)
	additions, deletions := runtime.diff_changed_lines(&guard.read().diff)
	base := guard.read().cloned_base(mut runtime)
	if base.kind != .merge { return Node{ kind: .div } }
	mut repositories := []Handle{}
	if repository := guard.read().repo(mut runtime) { repositories << repository }
	mut project := guard.read().project.clone()
	defer { project.drop() }
	mut buffers := guard.read().branch_diff_list(mut runtime)
	defer { buffers.drop() }
	mut uses_display_diff := false
	if repositories.len > 0 {
		mut store := runtime.git_store(&project)
		mut selected_repo := repositories[0].clone()
		repository_id := runtime.repository_id(&selected_repo)
		selected_repo.drop()
		if display := runtime.display_diff_for_repo(&store, repository_id) {
			mut display_owner := display
			uses_display_diff = display_owner.id() == buffers.id()
			display_owner.drop()
		}
		store.drop()
	}
	empty := runtime.diff_is_empty(&guard.read().diff)
	enabled := runtime.agent_enabled()
	mut children := []Node{}
	if !empty {
		children << Node{ kind: .diff_stat, id: 'branch-diff-stat', additions: additions, deletions: deletions }
	}
	children << Node{ kind: .divider, vertical: true, margin_left_one: true }
	children << Node{
		kind:     .popover
		id:       'branch-diff-base-branch-picker'
		menus:    [PickerMenu{
			view:              item.downgrade()
			workspace:         guard.read().workspace.clone()
			repositories:      repositories
			project:           project.clone()
			selected:          base.base_ref.clone()
			uses_display_diff: uses_display_diff
		}]
		children: [Node{
			kind:       .button
			id:         'branch-diff-base-branch'
			label:      'Base: ${base.base_ref}'
			end_icon:   .chevron_down
			icon_size:  .xsmall
			icon_muted: true
			tooltips:   [Tooltip{ text: 'Select Base Branch' }]
		}]
	}
	if !empty && enabled {
		children << Node{ kind: .divider, vertical: true }
		children << Node{
			kind:       .button
			id:         'review-diff'
			label:      'Review Diff'
			start_icon: .zed_assistant
			icon_size:  .small
			icon_muted: true
			tooltips:   [Tooltip{ text: 'Review Diff', action: .review_diff, meta: 'Send this diff for your last agent to review.', focus: [focus.clone()] }]
			clicks:     [ToolbarAction{ toolbar: self_handle.downgrade(), action: .review_diff }]
		}
	}
	if review_count > 0 {
		children << Node{ kind: .divider, vertical: true }
		mut button := runtime.render_send_review_button(review_count, &focus)
		button.clicks << ToolbarAction{ toolbar: self_handle.downgrade(), action: .send_review_to_agent }
		children << button
	}
	return Node{ kind: .h_flex, margin_y_negative_one: true, padding_y_one: true, gap_one_point_five: true, flex_wrap: true, justify_between: true, children: children }
}
