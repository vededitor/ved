// SPDX-License-Identifier: GPL-3.0-or-later
// Complete local render decisions and named listener bodies. GPUI consumes the
// owning descriptors to create native elements; it supplies layout and paint.
module multiworkspace

import sync.arc

pub enum ActionKind {
	close_window
	toggle_workspace_sidebar
	close_workspace_sidebar
	focus_workspace_sidebar
	toggle_thread_switcher
	next_project
	previous_project
	move_project_up
	move_project_down
	next_thread
	previous_thread
	new_thread
	move_project_to_new_window
}

pub struct Corners implements Copy {
pub mut:
	top_left     bool
	top_right    bool
	bottom_right bool
	bottom_left  bool
}

pub struct SidebarView implements Owned, IClone, Drop {
pub mut:
	handle                SidebarHandle
	view                  Native
	width                 f32
	on_right              bool
	container_id          string = 'sidebar-container'
	container_relative    bool   = true
	container_full_height bool   = true
	container_flex_shrink f32
	resize_id             string = 'sidebar-resize-handle'
	resize_width          f32    = 6
	resize_outer_offset   f32    = -3
	resize_top            f32
	resize_absolute       bool = true
	resize_full_height    bool = true
	resize_deferred       bool = true
	resize_column_cursor  bool = true
	resize_occlude        bool = true
}

pub struct RenderView implements Owned, IClone, Drop {
pub mut:
	owner                       WeakMultiWorkspace
	host                        arc.Arc[Backend]
	window_id                   u64
	root                        Native
	font                        Native
	text_color                  Native
	key_context                 string
	workspace                   Native
	sidebar                     []SidebarView
	modal_layer                 []Native
	overlay                     []Native
	pending_popup               []Native
	registered_actions          []ActionKind
	corners                     Corners
	sidebar_on_right            bool
	drag_move_registered        bool
	root_horizontal_flex        bool = true
	root_relative               bool = true
	root_full_size              bool = true
	main_flex                   bool = true
	main_flex_1                 bool = true
	main_full_size              bool = true
	main_overflow_hidden        bool = true
	overlay_priority            int  = 2
	overlay_absolute            bool = true
	overlay_full_size           bool = true
	overlay_inset_zero          bool = true
	overlay_occlude             bool = true
	overlay_column_height       f32
	overlay_column_top_spacing  int  = 20
	overlay_column_items_center bool = true
	overlay_row_occlude         bool = true
	pending_popup_priority      int  = 3
	client_side_decorations     bool = true
}

pub fn (value &MultiWorkspace) render() !RenderView {
	enabled := value.multi_workspace_enabled()!
	side := value.sidebar_side()!
	on_right := side == .right
	mut state := value.snapshot()
	defer { state.drop() }
	mut sidebars := []SidebarView{}
	if enabled && state.sidebar_open && state.sidebar.len > 0 {
		sidebars << SidebarView{ handle: state.sidebar[0].clone(), view: state.sidebar[0].to_any(), width: state.sidebar[0].width()!, on_right: on_right }
	}
	mut font := value.host().one_native(Call{ kind: .setup_ui_font, window_id: value.session().window_id })!
	defer { font.drop() }
	mut color := value.host().one_native(Call{ kind: .theme_text_color })!
	defer { color.drop() }
	mut workspace := value.workspace()
	defer { workspace.drop() }
	mut snapshot := value.host().workspace_snapshot(&workspace)!
	defer { snapshot.drop() }
	mut root := value.host().one_native(Call{ kind: .workspace_actions, objects: [workspace.clone()], window_id: value.session().window_id })!
	defer { root.drop() }
	left_sidebar := sidebars.len > 0 && !on_right
	right_sidebar := sidebars.len > 0 && on_right
	mut actions := [ActionKind.close_window]
	if enabled {
		actions << [ActionKind.toggle_workspace_sidebar, .close_workspace_sidebar,
			.focus_workspace_sidebar, .toggle_thread_switcher, .next_project, .previous_project,
			.move_project_up, .move_project_down, .next_thread, .previous_thread]
		if state.project_groups.len >= 2 { actions << .move_project_to_new_window }
	}
	return RenderView{
		owner:                value.downgrade()
		host:                 value.session().host.clone()
		window_id:            value.session().window_id
		root:                 root.clone()
		font:                 font.clone()
		text_color:           color.clone()
		key_context:          snapshot.key_context.clone()
		workspace:            workspace.clone()
		sidebar:              sidebars
		modal_layer:          snapshot.modal_layer.clone()
		overlay:              state.sidebar_overlay.clone()
		pending_popup:        state.pending_bindings_popup.clone()
		registered_actions:   actions
		sidebar_on_right:     on_right
		drag_move_registered: state.sidebar_open && enabled
		corners:              Corners{ top_left: snapshot.has_title_bar || left_sidebar, top_right: snapshot.has_title_bar || right_sidebar, bottom_right: snapshot.has_status_bar || right_sidebar, bottom_left: snapshot.has_status_bar || left_sidebar }
	}
}

pub fn (view &RenderView) dispatch(action ActionKind, select_last bool) !bool {
	if action !in view.registered_actions { return false }
	mut owner := view.owner.upgrade() or { return false }
	defer { owner.drop() }
	match action {
		.close_window { owner.close_window()! }
		.toggle_workspace_sidebar { owner.toggle_sidebar()! }
		.close_workspace_sidebar { owner.close_sidebar_action()! }
		.focus_workspace_sidebar { owner.focus_sidebar()! }
		.toggle_thread_switcher, .next_project, .previous_project, .next_thread, .previous_thread {
			mut state := owner.snapshot()
			defer { state.drop() }
			if state.sidebar.len > 0 {
				match action {
					.toggle_thread_switcher {
						state.sidebar[0].toggle_thread_switcher(select_last)!
					}
					.next_project, .previous_project {
						state.sidebar[0].cycle_project(action == .next_project)!
					}
					.next_thread, .previous_thread {
						state.sidebar[0].cycle_thread(action == .next_thread)!
					}
					else {}
				}
			}
		}
		.move_project_up, .move_project_down, .move_project_to_new_window {
			mut workspace := owner.workspace()
			defer { workspace.drop() }
			mut key := owner.project_group_key_for_workspace(&workspace)!
			defer { key.drop() }
			match action {
				.move_project_up { owner.move_project_group_up(&key)! }
				.move_project_down { owner.move_project_group_down(&key)! }
				.move_project_to_new_window {
					owner.host().detached(owner.open_project_group_in_new_window(&key)!, true)!
				}
				else {}
			}
		}
		.new_thread {} // Declared by the source; no listener is registered here.
	}
	return true
}

pub fn (view &RenderView) drag_start() !Native {
	view.host.get().perform(Call{ kind: .stop_propagation })!
	return view.host.get().one_native(Call{ kind: .new_dragged_sidebar })!
}

pub fn (view &RenderView) resize_mouse_down() ! {
	view.host.get().perform(Call{ kind: .stop_propagation })!
}

pub fn (view &RenderView) resize_mouse_up(click_count int) ! {
	if acquired := view.owner.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		if click_count == 2 {
			mut state := owner.snapshot()
			defer { state.drop() }
			if state.sidebar.len > 0 { state.sidebar[0].set_width(none)! }
		}
		owner.serialize()!
	}
	if click_count == 2 { view.host.get().perform(Call{ kind: .stop_propagation })! }
}

pub fn (view &RenderView) drag_move(x f32, window_width f32) ! {
	if !view.drag_move_registered { return }
	mut owner := view.owner.upgrade() or { return }
	defer { owner.drop() }
	mut state := owner.snapshot()
	defer { state.drop() }
	if state.sidebar.len > 0 {
		state.sidebar[0].set_width(if view.sidebar_on_right { window_width - x } else { x })!
	}
}

pub fn (view &RenderView) overlay_mouse_down() ! {
	if view.overlay.len > 0 { view.host.get().perform(Call{ kind: .stop_propagation })! }
}
