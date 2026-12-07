// vtest vflags: -ownership
module gitpicker
import sync.arc
fn release_test_handle(_ u64) {}
fn handle(id u64) arc.Arc[NativeOwner] { return arc.new(NativeOwner{id: id, release: release_test_handle}) }
struct TestServices {
mut:
 created []GitPickerTab
 footers []bool
 widths []f32
 commands []ListAction
 command_lists []u64
 focused u64
 notifications int
 dismissals int
 stops int
 menu_open bool
}
fn (s &TestServices) branch_filter_menu_open(_ u64) bool { return s.menu_open }
fn (mut s TestServices) create_list(request ListRequest) !arc.Arc[List] {
 s.created << request.tab
 s.footers << request.show_footer
 s.widths << request.width_rems
 id := if request.tab == .branches { u64(10) } else { u64(20) }
 return arc.new(List{native: handle(id), focus: handle(id + 1), request: request})
}
fn (mut s TestServices) subscribe_dismiss(id u64, _ GitPickerTab) !Subscription { return Subscription{id: id, release: release_test_handle} }
fn (mut s TestServices) focus(id u64) { s.focused = id }
fn (mut s TestServices) new_focus_handle() !arc.Arc[NativeOwner] { return handle(99) }
fn (mut s TestServices) list_action(id u64, action ListAction, _ u32) ! { s.command_lists << id; s.commands << action }
fn (mut s TestServices) notify() { s.notifications++ }
fn (mut s TestServices) dismiss() { s.dismissals++ }
fn (mut s TestServices) stop_propagation() { s.stops++ }

fn test_lazy_lists_tab_cycles_focus_and_active_dismissal() {
 workspace := handle(1)
 repository := handle(2)
 mut services := TestServices{}
 mut picker := new(workspace.downgrade(), repository.clone(), .branches, 34, mut services)!
 assert services.created == [GitPickerTab.branches] && services.footers == [true]
 mut retained := picker.ensure_branch_list(mut services)!
 retained.drop()
 assert services.created.len == 1
 picker.child_dismissed(.stashes, mut services)
 assert services.dismissals == 0
 picker.activate_next_tab(mut services)!
 assert services.created == [GitPickerTab.branches, .stashes] && services.focused == 21
 picker.child_dismissed(.stashes, mut services)
 picker.activate_previous_tab(mut services)!
 assert picker.tab == .branches && services.focused == 11 && services.created.len == 2
 assert services.notifications == 2 && services.dismissals == 1
 picker.mouse_down_out(mut services)
 assert services.dismissals == 1
 picker.cancel(mut services)
 picker.left_mouse_down(mut services)
 assert services.dismissals == 2 && services.stops == 1
 assert workspace.strong_count() == 1
}
fn test_actions_route_to_correct_cached_list_and_render_contexts() {
 workspace := handle(1)
 mut services := TestServices{}
 mut picker := open_with_tab(&workspace, none, .branches, mut services)!
 picker.handle_delete_branch(mut services)!
 picker.handle_force_delete_branch(mut services)!
 picker.handle_show_all_branches(mut services)!
 picker.handle_show_local_branches(mut services)!
 picker.handle_show_remote_branches(mut services)!
 picker.handle_cycle_branch_filter(mut services)!
 picker.handle_modifiers_changed(3, mut services)!
 assert services.commands == [ListAction.delete_branch, .force_delete_branch, .all_branches, .local_branches, .remote_branches, .cycle_filter, .modifiers]
 assert services.command_lists.all(it == 10)
 model := picker.render(mut services)!
 assert model.key_contexts == ['Pane', 'GitPicker', 'GitBranchSelector'] && model.tab_bar.selected_index == 0
 assert model.width_rems == 34 && model.actions.len == 6
 picker.activate_tab(.stashes, mut services)!
 picker.handle_drop_stash(mut services)!
 picker.handle_show_stash(mut services)!
 picker.handle_modifiers_changed(0, mut services)!
 assert services.command_lists.last() == 20
 stash := picker.render(mut services)!
 assert stash.key_contexts.last() == 'StashList' && stash.tab_bar.selected_index == 1
 assert stash.actions == [ListAction.drop_stash, .show_stash]
}
fn test_popover_does_not_dismiss_parent_while_branch_filter_menu_is_open() {
 workspace := handle(1)
 mut services := TestServices{}
 mut picker := popover(workspace.downgrade(), none, .branches, 28, mut services)!
 assert services.focused == 11 && services.footers == [false] && services.widths == [f32(28)]
 services.menu_open = true
 picker.mouse_down_out(mut services)
 assert services.dismissals == 0
 picker.activate_tab(.stashes, mut services)!
 picker.mouse_down_out(mut services)
 assert services.dismissals == 0
 services.menu_open = false
 picker.mouse_down_out(mut services)
 assert services.dismissals == 1
 registrations := register()
 assert registrations.len == 4 && registrations[2].tab == .branches && registrations[3].tab == .stashes
 assert GitPickerTab.stashes.label() == 'Stashes'
}
fn scope_list(workspace &arc.Arc[NativeOwner], mut services TestServices) arc.Weak[List] {
 mut picker := new(workspace.downgrade(), none, .branches, 34, mut services) or { panic(err) }
 list := picker.ensure_branch_list(mut services) or { panic(err) }
 return list.downgrade()
}
fn test_owned_lists_and_subscriptions_do_not_keep_workspace_alive() {
 workspace := handle(1)
 mut services := TestServices{}
 weak_list := scope_list(&workspace, mut services)
 assert weak_list.upgrade() == none
 assert workspace.strong_count() == 1
}
