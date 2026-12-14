// SPDX-License-Identifier: GPL-3.0-or-later
module gitpicker
import sync.arc

pub enum GitPickerTab { branches stashes }
pub fn (tab GitPickerTab) label() string { return if tab == .branches { 'Branches' } else { 'Stashes' } }
pub enum BranchFilter { all local remote }
pub enum ListAction { modifiers delete_branch force_delete_branch all_branches local_branches remote_branches cycle_filter drop_stash show_stash }
pub struct NativeOwner implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut owner NativeOwner) drop() { owner.release(owner.id) }
pub struct Subscription implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut subscription Subscription) drop() { subscription.release(subscription.id) }
pub struct ListRequest {
pub:
	workspace arc.Weak[NativeOwner]
	repository ?arc.Arc[NativeOwner]
	tab GitPickerTab
	width_rems f32
	show_footer bool
}
pub struct List {
pub:
	native arc.Arc[NativeOwner]
	focus arc.Arc[NativeOwner]
	request ListRequest
}
pub interface Services {
	branch_filter_menu_open(list_id u64) bool
mut:
	create_list(request ListRequest) !arc.Arc[List]
	subscribe_dismiss(list_id u64, tab GitPickerTab) !Subscription
	focus(handle_id u64)
	new_focus_handle() !arc.Arc[NativeOwner]
	list_action(list_id u64, action ListAction, modifiers u32) !
	notify()
	dismiss()
	stop_propagation()
}
pub struct MissingServices {}
pub fn (_ &MissingServices) branch_filter_menu_open(_ u64) bool { return false }
pub fn (mut _ MissingServices) create_list(_ ListRequest) !arc.Arc[List] { return error('branch/stash list adapter unavailable') }
pub fn (mut _ MissingServices) subscribe_dismiss(_ u64, _ GitPickerTab) !Subscription { return error('GPUI subscription adapter unavailable') }
pub fn (mut _ MissingServices) focus(_ u64) { panic('GPUI focus adapter unavailable') }
pub fn (mut _ MissingServices) new_focus_handle() !arc.Arc[NativeOwner] { return error('GPUI focus adapter unavailable') }
pub fn (mut _ MissingServices) list_action(_ u64, _ ListAction, _ u32) ! { return error('branch/stash action adapter unavailable') }
pub fn (mut _ MissingServices) notify() { panic('GPUI notify adapter unavailable') }
pub fn (mut _ MissingServices) dismiss() { panic('GPUI dismiss adapter unavailable') }
pub fn (mut _ MissingServices) stop_propagation() { panic('GPUI dispatch adapter unavailable') }

pub struct GitPicker {
pub mut:
	tab GitPickerTab
mut:
	workspace arc.Weak[NativeOwner]
	repository ?arc.Arc[NativeOwner]
	width f32
	branch_list []arc.Arc[List]
	stash_list []arc.Arc[List]
	subscriptions []Subscription
	popover_style bool
}
pub fn new(workspace arc.Weak[NativeOwner], repository ?arc.Arc[NativeOwner], initial_tab GitPickerTab, width f32, mut services Services) !GitPicker {
	return new_internal(workspace, repository, initial_tab, width, false, mut services)
}
pub fn new_internal(workspace arc.Weak[NativeOwner], repository ?arc.Arc[NativeOwner], initial_tab GitPickerTab, width f32, popover_style bool, mut services Services) !GitPicker {
	mut picker := GitPicker{workspace: workspace, repository: repository, tab: initial_tab, width: width, popover_style: popover_style}
	picker.ensure_active_picker(mut services)!
	return picker
}
fn (picker &GitPicker) clone_repository() ?arc.Arc[NativeOwner] { if owner := picker.repository { return owner.clone() }; return none }
pub fn (mut picker GitPicker) ensure_active_picker(mut services Services) ! {
	mut list := picker.render_active_picker(mut services)!
	list.drop()
}
pub fn (mut picker GitPicker) ensure_branch_list(mut services Services) !arc.Arc[List] {
	if picker.branch_list.len > 0 { return picker.branch_list[0].clone() }
	request := ListRequest{workspace: picker.workspace.clone(), repository: picker.clone_repository(), tab: .branches, width_rems: picker.width, show_footer: !picker.popover_style}
	list := services.create_list(request)!
	subscription := services.subscribe_dismiss(list.get().native.get().id, .branches)!
	picker.subscriptions << subscription
	picker.branch_list << list.clone()
	return list
}
pub fn (mut picker GitPicker) ensure_stash_list(mut services Services) !arc.Arc[List] {
	if picker.stash_list.len > 0 { return picker.stash_list[0].clone() }
	request := ListRequest{workspace: picker.workspace.clone(), repository: picker.clone_repository(), tab: .stashes, width_rems: picker.width, show_footer: !picker.popover_style}
	list := services.create_list(request)!
	subscription := services.subscribe_dismiss(list.get().native.get().id, .stashes)!
	picker.subscriptions << subscription
	picker.stash_list << list.clone()
	return list
}
pub fn (mut picker GitPicker) activate_next_tab(mut services Services) ! {
	picker.tab = if picker.tab == .branches { .stashes } else { .branches }
	picker.ensure_active_picker(mut services)!
	picker.focus_active_picker(mut services)
	services.notify()
}
pub fn (mut picker GitPicker) activate_previous_tab(mut services Services) ! { picker.activate_next_tab(mut services)! }
pub fn (mut picker GitPicker) activate_tab(tab GitPickerTab, mut services Services) ! {
	picker.tab = tab
	picker.ensure_active_picker(mut services)!
	picker.focus_active_picker(mut services)
	services.notify()
}
pub fn (picker &GitPicker) focus_active_picker(mut services Services) {
	match picker.tab {
		.branches { if picker.branch_list.len > 0 { services.focus(picker.branch_list[0].get().focus.get().id) } }
		.stashes { if picker.stash_list.len > 0 { services.focus(picker.stash_list[0].get().focus.get().id) } }
	}
}
pub fn (picker &GitPicker) focus_handle(mut services Services) !arc.Arc[NativeOwner] {
	match picker.tab {
		.branches { if picker.branch_list.len > 0 { return picker.branch_list[0].get().focus.clone() } }
		.stashes { if picker.stash_list.len > 0 { return picker.stash_list[0].get().focus.clone() } }
	}
	return services.new_focus_handle()
}
pub struct TabButton {
pub:
	label string
	tooltip string
	tab GitPickerTab
	focus arc.Arc[NativeOwner]
}
pub struct TabBar {
pub:
	id string = 'git-picker-tabs'
	buttons []TabButton
	selected_index int
	style string = 'outlined'
	auto_width bool = true
}
pub fn (picker &GitPicker) render_tab_bar(mut services Services) !TabBar {
	focus := picker.focus_handle(mut services)!
	return TabBar{buttons: [TabButton{label: 'Branches', tooltip: 'Toggle Branch Picker', tab: .branches, focus: focus.clone()}, TabButton{label: 'Stashes', tooltip: 'Toggle Stash Picker', tab: .stashes, focus: focus.clone()}], selected_index: if picker.tab == .branches { 0 } else { 1 }}
}
pub fn (mut picker GitPicker) render_active_picker(mut services Services) !arc.Arc[List] {
	return match picker.tab { .branches { picker.ensure_branch_list(mut services)! } .stashes { picker.ensure_stash_list(mut services)! } }
}
fn (picker &GitPicker) branch_action(action ListAction, modifiers u32, mut services Services) ! {
	if picker.branch_list.len > 0 { services.list_action(picker.branch_list[0].get().native.get().id, action, modifiers)! }
}
fn (picker &GitPicker) stash_action(action ListAction, modifiers u32, mut services Services) ! {
	if picker.stash_list.len > 0 { services.list_action(picker.stash_list[0].get().native.get().id, action, modifiers)! }
}
pub fn (picker &GitPicker) handle_modifiers_changed(modifiers u32, mut services Services) ! {
	match picker.tab { .branches { picker.branch_action(.modifiers, modifiers, mut services)! } .stashes { picker.stash_action(.modifiers, modifiers, mut services)! } }
}
pub fn (picker &GitPicker) handle_delete_branch(mut services Services) ! { picker.branch_action(.delete_branch, 0, mut services)! }
pub fn (picker &GitPicker) handle_force_delete_branch(mut services Services) ! { picker.branch_action(.force_delete_branch, 0, mut services)! }
pub fn (picker &GitPicker) set_active_branch_filter(filter BranchFilter, mut services Services) ! {
	action := match filter { .all { ListAction.all_branches } .local { ListAction.local_branches } .remote { ListAction.remote_branches } }
	picker.branch_action(action, 0, mut services)!
}
pub fn (picker &GitPicker) handle_show_all_branches(mut services Services) ! { picker.set_active_branch_filter(.all, mut services)! }
pub fn (picker &GitPicker) handle_show_local_branches(mut services Services) ! { picker.set_active_branch_filter(.local, mut services)! }
pub fn (picker &GitPicker) handle_show_remote_branches(mut services Services) ! { picker.set_active_branch_filter(.remote, mut services)! }
pub fn (picker &GitPicker) handle_cycle_branch_filter(mut services Services) ! { picker.branch_action(.cycle_filter, 0, mut services)! }
pub fn (picker &GitPicker) handle_drop_stash(mut services Services) ! { picker.stash_action(.drop_stash, 0, mut services)! }
pub fn (picker &GitPicker) handle_show_stash(mut services Services) ! { picker.stash_action(.show_stash, 0, mut services)! }
pub fn (picker &GitPicker) child_dismissed(tab GitPickerTab, mut services Services) { if picker.tab == tab { services.dismiss() } }
pub fn (picker &GitPicker) mouse_down_out(mut services Services) {
	if !picker.popover_style { return }
	if picker.branch_list.len > 0 { if services.branch_filter_menu_open(picker.branch_list[0].get().native.get().id) { return } }
	services.dismiss()
}
pub fn (picker &GitPicker) cancel(mut services Services) { services.dismiss() }
pub fn (picker &GitPicker) left_mouse_down(mut services Services) { services.stop_propagation() }
pub struct RenderModel {
pub:
	width_rems f32
	key_contexts []string
	tab_bar TabBar
	active_list arc.Arc[List]
	actions []ListAction
	popover_style bool
	occludes bool = true
	elevation int = 3
	overflow_hidden bool = true
}
pub fn (mut picker GitPicker) render(mut services Services) !RenderModel {
	contexts := ['Pane', 'GitPicker', if picker.tab == .branches { 'GitBranchSelector' } else { 'StashList' }]
	actions := if picker.tab == .branches { [ListAction.delete_branch, .force_delete_branch, .all_branches, .local_branches, .remote_branches, .cycle_filter] } else { [ListAction.drop_stash, .show_stash] }
	tab_bar := picker.render_tab_bar(mut services)!
	active := picker.render_active_picker(mut services)!
	return RenderModel{width_rems: picker.width, key_contexts: contexts, tab_bar: tab_bar, active_list: active, actions: actions, popover_style: picker.popover_style}
}
pub fn open_with_tab(workspace &arc.Arc[NativeOwner], repository ?arc.Arc[NativeOwner], tab GitPickerTab, mut services Services) !GitPicker {
	return new(workspace.downgrade(), repository, tab, 34, mut services)
}
pub fn popover(workspace arc.Weak[NativeOwner], repository ?arc.Arc[NativeOwner], tab GitPickerTab, width f32, mut services Services) !GitPicker {
	mut picker := new_internal(workspace, repository, tab, width, true, mut services)!
	owner := picker.focus_handle(mut services)!
	services.focus(owner.get().id)
	return picker
}
pub struct Registration {
pub:
	action string
	tab GitPickerTab
}
pub fn register() []Registration {
	return [Registration{action: 'git::Branch', tab: .branches}, Registration{action: 'git::Switch', tab: .branches}, Registration{action: 'git::CheckoutBranch', tab: .branches}, Registration{action: 'git::ViewStash', tab: .stashes}]
}
