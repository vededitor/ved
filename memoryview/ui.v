// SPDX-License-Identifier: GPL-3.0-or-later
module memoryview

pub enum NodeKind {
	row
	column
	div
	label
	editor
	dropdown
	menu_item
	icon
	divider
	uniform_list
	menu_overlay
}

pub enum ColorRole {
	text
	muted
	selected
	border_focused
	border_variant
	editor_background
	panel_background
}

pub enum IconSize {
	normal
	small
	xsmall
}

pub enum Anchor {
	none
	bottom_left
	top_left
}

pub struct Style implements Copy {
pub:
	full_size          bool
	full_width         bool
	full_height        bool
	gap_rem            f32
	padding_rem        f32
	padding_x_rem      f32
	margin_bottom_rem  f32
	margin_right_rem   f32
	height_rem         f32
	border_px          f32
	border_right_px    f32
	border_x_px        f32
	border_color       ColorRole
	background         ?ColorRole
	background_opacity f32 = 1
	rounded_small      bool
	small_text         bool
	buffer_font        bool
	outlined           bool
}

pub struct EditorStyle implements Owned {
pub:
	color         ColorRole
	font_family   string
	font_features []string
	font_weight   int
	small_font    bool      = true
	background    ColorRole = .editor_background
	local_player  string
}

pub struct InputEvent implements Copy {
pub:
	action         ActionKind
	position       Point
	drag           Drag
	delta_y        f32
	delta_is_lines bool
}

pub struct Listener implements Owned {
pub:
	action  ActionKind
	target  WeakHandle
	address u64
	range   AddressRange
	width   u8
}

pub struct DispatchResult implements Owned {
pub:
	handled     bool
	drag_images []Handle
}

pub fn (listener &Listener) dispatch(event InputEvent, mut view MemoryView, mut runtime Runtime) DispatchResult {
	if event.action != listener.action { return DispatchResult{} }
	alive := listener.target.matches(view.identity.id())
	if alive {
		match listener.action {
			.cancel { view.cancel(mut runtime) }
			.go_to_address { view.go_to_address(mut runtime) }
			.confirm { view.confirm(mut runtime) }
			.toggle_data_breakpoint { view.toggle_data_breakpoint(mut runtime) }
			.page_down { view.page_down(mut runtime) }
			.page_up { view.page_up(mut runtime) }
			.set_width {
				all := widths()
				for i in 0 .. all.len {
					if all[i].width == listener.width {
						view.set_width(all[i].clone())
						break
					}
				}
			}
			.drag_start {
				view.set_selection(SelectedMemoryRange{ kind: .drag_underway, value: Drag{ start_address: listener.address, end_address: listener.address } })
			}
			.drag_over {
				view.set_selection(SelectedMemoryRange{ kind: .drag_underway, value: Drag{ start_address: event.drag.start_address, end_address: listener.address } })
			}
			.drop {
				view.set_selection(SelectedMemoryRange{ kind: .drag_complete, value: Drag{ start_address: event.drag.start_address, end_address: listener.address } })
			}
			.right_down { view.deploy_memory_context_menu(listener.range, event.position, mut runtime) }
			.scroll {
				mut g := view.view_state()
				defer { g.drop() }
				mut s := g.state()
				current := runtime.scroll_offset(&s.scroll_handle)
				delta := if event.delta_is_lines {
					event.delta_y * runtime.line_height()
				} else {
					event.delta_y
				}
				s.set_offset(Point{ x: current.x, y: current.y + delta }, mut runtime)
			}
			.drag_move { view.handle_memory_drag(event.position, mut runtime) }
		}
	}
	if listener.action == .right_down { runtime.stop_propagation() }
	if listener.action == .drag_start {
		return DispatchResult{ handled: true, drag_images: [runtime.create_empty_drag_image()] }
	}
	return DispatchResult{ handled: alive }
}

pub struct Node implements Owned {
pub:
	kind                NodeKind
	id                  string
	numeric_id          u64
	text                string
	color               ColorRole
	style               Style
	tooltip             string
	icon_size           IconSize
	divider_vertical    bool
	selected_next_count int
	anchor              Anchor
	position            ?Point
	deferred            bool
	priority            int
	scroll_axes_both    bool
	scroll_track_color  ColorRole
	tracked_entity      u64
	editor_style        ?EditorStyle
	handles             []Handle
	state_handles       []ViewStateHandle
	children            []Node
	listeners           []Listener
	lists               []MemoryList
}

pub struct MemoryList implements Owned {
pub:
	id                       string = 'debugger-memory-view'
	row_count                u64
	snapshot                 ViewState
	session                  Handle
	target                   WeakHandle
	unconstrained_horizontal bool = true
	listener                 Listener
}

pub fn (view &MemoryView) snapshot() ViewState {
	mut guard := view.view_state()
	defer { guard.drop() }
	return guard.state().clone()
}

pub fn (view &MemoryView) render_memory() MemoryList {
	snapshot := view.snapshot()
	row_count := snapshot.row_count()
	return MemoryList{ row_count: row_count, snapshot: snapshot, session: view.session.clone(), target: view.identity.downgrade(), listener: Listener{ action: .scroll, target: view.identity.downgrade() } }
}

pub fn (list &MemoryList) render_range(start u64, end u64, view &MemoryView, mut runtime Runtime) []Node {
	width := u64(list.snapshot.line_width.width)
	memory_start := (list.snapshot.base_row + start) * width
	memory_end := (list.snapshot.base_row + end) * width - 1
	memory := runtime.read_memory(&list.session, AddressRange{ start: memory_start, end: memory_end })
	mut rows := []Node{}
	mut cursor := 0
	for ix in start .. end {
		last := if cursor + int(width) < memory.len { cursor + int(width) } else { memory.len }
		line := memory[cursor..last].clone()
		rows << render_single_memory_view_line(&line, ix, list.target.clone(), view)
		cursor = last
	}
	return rows
}

pub fn editor_style(editor &Handle, mut runtime Runtime) EditorStyle {
	read_only := runtime.editor_snapshot(editor).read_only
	settings := runtime.theme_settings()
	return EditorStyle{ color: if read_only { .muted } else { .text }, font_family: settings.buffer_font.clone(), font_features: settings.font_features.clone(), font_weight: settings.font_weight, local_player: settings.local_player.clone() }
}

pub fn (view &MemoryView) render_query_bar(mut runtime Runtime) Node {
	return Node{ kind: .editor, handles: [view.query_editor.clone()], editor_style: editor_style(&view.query_editor, mut runtime) }
}

pub fn (view &MemoryView) render_width_picker() Node {
	mut snapshot := view.snapshot()
	defer { snapshot.scroll_handle.drop() }
	all := widths()
	mut entries := []Node{}
	mut select_next_count := 0
	for i in 0 .. all.len {
		width := u8(all[i].width)
		if width == snapshot.line_width.width { select_next_count = i + 1 }
		entries << Node{ kind: .menu_item, text: all[i].label.clone(), listeners: [Listener{ action: .set_width, target: view.identity.downgrade(), width: width }] }
	}
	return Node{ kind: .dropdown, id: 'memory-view-width-picker', text: snapshot.line_width.label.clone(), children: entries, selected_next_count: select_next_count, style: Style{ outlined: true }, anchor: .bottom_left, handles: [view.width_picker_handle.clone()] }
}

pub fn render_single_memory_view_line(memory &[]MemoryCell, ix u64, weak WeakHandle, view &MemoryView) Node {
	mut owned_weak := weak
	defer { owned_weak.drop() }
	if !owned_weak.matches(view.identity.id()) { return Node{ kind: .div } }
	mut state := view.snapshot()
	defer { state.scroll_handle.drop() }
	base_address := (state.base_row + ix) * u64(state.line_width.width)
	id := ix * u64(state.line_width.width)
	address := Node{ kind: .div, style: Style{ padding_x_rem: 0.25, border_right_px: 1, border_color: .muted }, children: [Node{ kind: .label, text: '${base_address:016X}', color: .muted, style: Style{ buffer_font: true, small_text: true } }] }
	mut raw_cells := []Node{}
	mut ascii_cells := []Node{}
	for cell_ix in 0 .. memory.len {
		cell := memory[cell_ix]
		cell_address := base_address + u64(cell_ix)
		selected := if selection := state.selection {
			selection.contains(cell_address)
		} else {
			false
		}
		mut listeners := []Listener{}
		if selected {
			if selection := state.selection {
				if !selection.is_dragging() {
					listeners << Listener{ action: .right_down, target: owned_weak.clone(), range: selection.value.memory_range() }
				}
			}
		}
		listeners << Listener{ action: .drag_start, target: owned_weak.clone(), address: cell_address }
		listeners << Listener{ action: .drop, target: owned_weak.clone(), address: cell_address }
		listeners << Listener{ action: .drag_over, target: owned_weak.clone(), address: cell_address }
		raw_text := if b := cell.byte { '${b:02X}' } else { '??' }
		color := if cell.byte == none { ColorRole.muted } else { ColorRole.text }
		raw_cells << Node{ kind: .div, id: 'memory-view-row-raw-memory-cell', numeric_id: u64(cell_ix), style: Style{ padding_x_rem: 0.125, background: if selected {
			?ColorRole(.selected)
		} else {
			none
		}, background_opacity: 0.2 }, children: [Node{ kind: .label, text: raw_text, color: color, style: Style{ buffer_font: true, small_text: true } }], listeners: listeners }
		b := cell.byte or { 0 }
		visible := if b >= 33 && b <= 126 { rune(b).str() } else { '·' }
		ascii_cells << Node{ kind: .div, style: Style{ padding_x_rem: 0.125, background: if selected {
			?ColorRole(.selected)
		} else {
			none
		}, background_opacity: 0.2 }, children: [Node{ kind: .label, text: visible, color: color, style: Style{ buffer_font: true, small_text: true } }] }
	}
	return Node{
		kind:       .row
		id:         'memory-view-row-full'
		numeric_id: id
		style:      Style{ full_size: true, gap_rem: 0.5 }
		children:   [
			address,
			Node{ kind: .row, id: 'memory-view-row-raw-memory', numeric_id: id, style: Style{ padding_x_rem: 0.25 }, children: raw_cells },
			Node{ kind: .row, id: 'memory-view-row-ascii-memory', numeric_id: id, style: Style{ full_height: true, padding_x_rem: 0.25, margin_right_rem: 1, border_x_px: 1, border_color: .muted }, children: ascii_cells },
		]
	}
}

pub fn (view &MemoryView) render(mut runtime Runtime) Node {
	icon := if view.is_writing_memory { 'Pencil' } else { 'LocationEdit' }
	tooltip := if view.is_writing_memory {
		'Edit Memory at a Selected Address'
	} else {
		'Change Address of Currently Viewed Memory'
	}
	editor := runtime.editor_snapshot(&view.query_editor)
	query := Node{ kind: .row, style: Style{ padding_x_rem: 0.25, height_rem: 1.5, full_width: true, rounded_small: true, gap_rem: 0.25, border_px: 1, border_color: if editor.contains_focused {
		.border_focused
	} else {
		.border_variant
	}, background: .editor_background }, children: [
		Node{ kind: .div, id: 'memory-view-editor-icon', tooltip: tooltip, children: [Node{ kind: .icon, text: icon, icon_size: .xsmall }] },
		Node{ kind: .divider, divider_vertical: true },
		view.render_query_bar(mut runtime),
	] }
	top := Node{ kind: .row, style: Style{ full_width: true, margin_bottom_rem: 0.25, gap_rem: 0.25 }, children: [
		query,
		view.render_width_picker(),
	] }
	mut memory_children := [Node{ kind: .uniform_list, style: Style{ full_size: true }, lists: [view.render_memory()] }]
	for i in 0 .. view.open_context_menu.len {
		menu := &view.open_context_menu[i]
		memory_children << Node{ kind: .menu_overlay, position: menu.position, anchor: .top_left, deferred: true, priority: 1, handles: [menu.menu.clone()] }
	}
	content := Node{ kind: .column, style: Style{ full_size: true }, listeners: [Listener{ action: .drag_move, target: view.identity.downgrade() }], children: memory_children, scroll_axes_both: true, scroll_track_color: .panel_background, tracked_entity: view.identity.id(), state_handles: [view.state_handle.clone()] }
	mut listeners := []Listener{}
	for action in [ActionKind.cancel, .go_to_address, .confirm, .toggle_data_breakpoint, .page_down,
		.page_up] {
		listeners << Listener{ action: action, target: view.identity.downgrade() }
	}
	return Node{ kind: .column, id: 'Memory-view', style: Style{ padding_rem: 0.25, full_size: true }, listeners: listeners, handles: [view.focus.clone()], children: [
		top,
		Node{ kind: .divider },
		content,
	] }
}
