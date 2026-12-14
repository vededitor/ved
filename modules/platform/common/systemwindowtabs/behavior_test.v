// vtest vflags: -ownership
module systemwindowtabs

struct Recorder {
mut:
 initialized int
 identifiers []u64
 added []u64
 commands []NativeCommand
 updates []NativeCommand
}
fn (mut r Recorder) initialize() ! { r.initialized++ }
fn (mut r Recorder) set_tabbing_identifier(id u64, _ ?string) ! { r.identifiers << id }
fn (mut r Recorder) add_tabs(id u64, tabs []Tab) ! { assert tabs.len > 0; r.added << id }
fn (mut r Recorder) execute(command NativeCommand) ! { r.commands << command }
fn (mut r Recorder) update_tab_position(id u64, ix int) ! { r.updates << NativeCommand{window_id: id, index: ix} }

fn test_settings_observer_only_reacts_to_changes_and_seeds_empty_groups() {
 mut observer := init(false)
 mut native := Recorder{}
 windows := [WindowSnapshot{id: 10, title: 'one'.to_owned()}, WindowSnapshot{id: 20, tabs: [Tab{id: 20, title: 'two'}]}]
 assert !observer.settings_changed(false, &windows, mut native)!
 assert observer.settings_changed(true, &windows, mut native)!
 assert native.initialized == 1 && native.identifiers == [u64(10), 20] && native.added == [u64(10), 20]
 assert observer.settings_changed(false, &windows, mut native)!
 assert native.initialized == 1 && native.added.len == 2
 assert registered_actions(1, 1).len == 0
 assert registered_actions(2, 3) == [Action.next, .previous, .move_to_window, .merge]
}
fn test_render_visibility_width_close_button_and_drag_preview() {
 mut view := new()
 window := WindowSnapshot{id: 1, title: 'first', tabs: [Tab{id: 1, title: 'first'}, Tab{id: 2, title: 'second'}], controller_visible: true, active_background: 42, inactive_background: 99, border_color: 17, ui_font: 'UI', rem_size: 20}
 model := view.render(&window, false, ItemSettings{close_position: .left, show_close_button: .hidden})
 assert model.visible && model.tabs.len == 2
 assert model.tabs[0].active && !model.tabs[1].active && model.tabs[1].muted
 assert model.tabs[0].width == 200 && model.tabs[0].close_position == .left
 assert model.tabs[0].show_close_button == .hidden
 assert view.measure_width(600, 2) && !view.measure_width(600, 2)
 next := view.render(&window, true, ItemSettings{})
 assert next.tabs[0].width == 300 && view.notifications == 1
 preview := next.tabs[1].dragged.render(&window)
 assert preview.background == 99 && preview.title == 'second' && preview.muted
 single := WindowSnapshot{id: 8, title: 'solo', controller_visible: true}
 assert !view.render(&single, false, ItemSettings{}).visible
 assert view.render(&single, true, ItemSettings{}).tabs.len == 1
 assert drop_edge(0, 1) == .left && drop_edge(2, 1) == .right && drop_edge(1, 1) == .none
}
fn test_context_targets_and_drag_detachment() {
 mut native := Recorder{}
 tabs := [Tab{id: 1, title: 'a'}, Tab{id: 2, title: 'b'}, Tab{id: 3, title: 'c'}]
 handle_right_click_action(&tabs, 2, true, .close, mut native)
 assert native.commands.len == 2 && native.commands[0].window_id == 1 && native.commands[1].window_id == 3
 mut view := new()
 dragged := DraggedWindowTab{id: 2, ix: 1, title: 'b'.to_owned()}
 _ := view.start_drag(&dragged)
 view.drop_tab(&dragged, 0, mut native)!
 assert view.last_dragged_tab == none && native.updates[0].index == 0
 _ := view.start_drag(&dragged)
 view.mouse_up_out(mut native)!
 assert native.commands.last().action == .move_to_window && native.commands.last().window_id == 2
 view.mouse_up_out(mut native)!
 assert native.commands.len == 3
}
