// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

pub fn (mut s Sidebar) render_list_entry(index int) !Node {
	before := s.bindings.keys()
	result := s.render_list_entry_impl(index) or {
		s.release_bindings_created_after(before)
		return err
	}
	return result
}

fn (mut s Sidebar) render_list_entry_impl(index int) !Node {
	entry := s.entry_snapshot(index) or { return node('Div', '') }
	selected := s.world.window.focused == .sidebar && s.selection() == ?int(index)
	mut active := false
	if a := s.active_entry_snapshot() { active = a.matches_entry(&entry) }
	mut rendered := node('Div', '')
	match entry.kind {
		.project_header {
			if index !in s.state.project_header_menu_handles {
				s.state.project_header_menu_handles[index] = s.allocate_id()
			}
			if index !in s.state.project_header_new_thread_menu_handles {
				s.state.project_header_new_thread_menu_handles[index] = s.allocate_id()
			}
			rendered = s.render_project_header(index, false, entry.header, selected)!
		}
		.thread_row { rendered = s.render_thread(index, entry.thread_row.get(), active, selected)! }
		.terminal { rendered = s.render_terminal(index, entry.terminal, active, selected)! }
	}
	if index > 0 && entry.kind == .project_header {
		return Node{
			kind:       'VFlex'
			properties: {
				'width':        'full'
				'border_top':   '1'
				'border_color': 'border'
			}
			children:   [rendered]
		}
	}
	return rendered
}

pub fn (s &Sidebar) render_remote_project_icon(index int, host ?RemoteConnection) ?Node {
	remote := host or { return none }
	name := match remote.kind {
		.wsl { 'Linux' }
		.docker { 'Box' }
		else { 'Server' }
	}
	return Node{
		kind:       'Div'
		id:         'remote-project-icon-${index}'
		properties: {
			'tooltip': 'Remote Project'
		}
		children:   [icon(name, 'XSmall', 'Muted')]
	}
}

pub fn (mut s Sidebar) render_project_header(index int, sticky bool, header ProjectHeader, selected bool) !Node {
	before := s.bindings.keys()
	result := s.render_project_header_impl(index, sticky, header, selected) or {
		s.release_bindings_created_after(before)
		return err
	}
	return result
}

fn (mut s Sidebar) render_project_header_impl(index int, sticky bool, header ProjectHeader, selected bool) !Node {
	prefix := if sticky { 'sticky-' } else { '' }
	group := '${prefix}header-group-${index}'
	collapsed := s.is_group_collapsed(&header.key)
	filter := s.has_filter_query()
	opaque := s.world.window.opaque && s.world.window.panel_alpha >= 1
	mut title := label(header.label.clone(), if header.is_active { 'Default' } else { 'Muted' })
	if header.highlight_positions.len > 0 {
		title.kind = 'HighlightedLabel'
		title.highlight_positions = header.highlight_positions.clone()
	}
	if !opaque { title.properties['truncate'] = 'true' }
	mut left := Node{
		kind:       'HFlex'
		properties: {
			'relative':  'true'
			'min_width': '0'
			'width':     'full'
			'gap':       '1'
		}
		children:   [title]
	}
	if remote := s.render_remote_project_icon(index, header.key.remote_snapshot()) {
		left.children << remote
	}
	if collapsed {
		if header.has_running_threads {
			mut spinner := icon('LoadCircle', 'XSmall', 'Muted')
			spinner.properties['rotate_animation_seconds'] = '2'
			left.children << spinner
		}
		if header.waiting_thread_count > 0 {
			tooltip := if header.waiting_thread_count == 1 {
				'1 thread is waiting for confirmation'
			} else {
				'${header.waiting_thread_count} threads are waiting for confirmation'
			}
			left.children << Node{
				kind:       'Div'
				id:         '${prefix}waiting-indicator-${index}'
				properties: {
					'tooltip': tooltip
				}
				children:   [icon('Warning', 'XSmall', 'Warning')]
			}
		}
		if header.has_notifications && !header.has_running_threads && header.waiting_thread_count == 0 {
			left.children << icon('Circle', 'Small', 'Accent')
		}
	}
	if !filter {
		mut disclosure := Node{
			kind:     'Div'
			children: [icon(if collapsed {
				'ChevronRight'
			} else {
				'ChevronDown'
			}, 'Small', 'Muted')]
		}
		if !selected { disclosure.properties['visible_on_hover'] = group }
		left.children << disclosure
	}
	mut row := Node{
		kind:       'HFlex'
		id:         '${prefix}project-header-${index}'
		properties: {
			'group':                     group
			'relative':                  'true'
			'height_px':                 s.world.window.tab_content_height.str()
			'width':                     'full'
			'padding_left':              '2'
			'padding_right':             '1.5'
			'justify':                   'between'
			'border':                    '1'
			'border_right':              '2'
			'border_color':              if selected {
				'panel_focused_border'
			} else {
				'transparent_black'
			}
			'block_mouse_except_scroll': 'true'
		}
		children:   [left]
	}
	if !filter {
		row.properties['cursor'] = 'pointer'
		row.properties['hover_background'] = 'ghost_element_hover'
		row.properties['group_active_background'] = 'ghost_element_active'
	}
	base := if sticky {
		'background.blend(panel_background_for_overlay)'
	} else {
		'background.blend(panel_background)'
	}
	gradient := Node{
		kind:       'GradientFade'
		properties: {
			'base_background':   base
			'hover_background':  base + '.blend(ghost_element_hover)'
			'active_background': base + '.blend(ghost_element_active)'
			'width_px':          '92'
			'right_px':          '-2'
			'gradient_stop':     '0.7'
			'group_name':        if filter { '' } else { group }
		}
	}
	if opaque { row.children << gradient.clone() }
	mut controls := Node{ kind: 'HFlex' }
	if opaque { controls.children << gradient }
	controls.children << Node{
		kind:       'HFlex'
		properties: {
			'gap':           '1px'
			'padding_right': '1.5'
		}
		children:   [
			s.render_new_thread_button(index, prefix, header.key.clone(), group)!,
			s.render_project_header_ellipsis_menu(index, prefix, header.key.clone(), header.is_active, header.has_threads, group),
		]
		events:     {
			'mouse_down:left': s.bind(ActionBinding{ kind: .stop_propagation })
		}
	}
	row.children << controls
	row.events['mouse_down:right'] = s.bind(ActionBinding{ kind: .header_context, menu: s.state.project_header_menu_handles[index] or { 0 } })
	row.events['click'] = s.bind(ActionBinding{ kind: .header_click, key: header.key })
	if !collapsed && !header.has_threads {
		return Node{
			kind:       'VFlex'
			properties: {
				'width': 'full'
			}
			children:   [row, Node{
				kind:       'HFlex'
				properties: {
					'padding_x':      '2'
					'padding_top':    '1'
					'padding_bottom': '2'
					'gap_px':         '7'
				}
				children:   [icon('Circle', 'Small', 'icon_placeholder.opacity(0.1)'), Node{
					kind:       'Label'
					text:       'No threads yet'
					properties: {
						'size':  'Small'
						'color': 'Placeholder'
					}
				}]
			}]
		}
	}
	return row.clone()
}

pub fn (mut s Sidebar) render_new_thread_button(index int, prefix string, key ProjectGroupKey, group string) !Node {
	before := s.bindings.keys()
	result := s.render_new_thread_button_impl(index, prefix, key, group) or {
		s.release_bindings_created_after(before)
		return err
	}
	return result
}

fn (mut s Sidebar) render_new_thread_button_impl(index int, prefix string, key ProjectGroupKey, group string) !Node {
	menu := s.state.project_header_new_thread_menu_handles[index] or { 0 }
	open := s.world.window.deployed_menus[menu] or { false }
	mut trigger := button('${prefix}project-header-new-thread-${index}', 'Plus', 'Start New Agent Thread | NewThread | focus:${s.state.focus_handle}', 0)
	trigger.events.clear()
	trigger.properties['selected_style'] = 'Tinted(Accent)'
	if !open && !s.has_filter_query() {
		trigger.properties['hover_background'] = 'element_background'
		trigger.properties['active_background'] = 'element_active'
	}
	if !open { trigger.properties['visible_on_hover'] = group }
	open_ids := s.group_workspaces(&key)
	if open_ids.len == 0 {
		trigger.events['click'] = s.bind(ActionBinding{ kind: .new_entry_in_group, key: key })
		return trigger
	}
	menu_binding := s.bind(ActionBinding{ kind: .open_new_menu, key: key, workspace_ids: open_ids, menu: menu })
	return Node{
		kind:       'PopoverMenu'
		id:         '${prefix}project-header-new-thread-menu-${index}'
		properties: {
			'handle':      menu.str()
			'anchor':      'TopRight'
			'offset_x_px': '0'
			'offset_y_px': '1'
		}
		events:     {
			'open': s.bind(ActionBinding{ kind: .notify })
			'menu': menu_binding
		}
		children:   [trigger]
	}
}

pub fn (mut s Sidebar) render_project_header_ellipsis_menu(index int, prefix string, key ProjectGroupKey, active bool, has_threads bool, group string) Node {
	menu := s.state.project_header_menu_handles[index] or { 0 }
	open := s.world.window.deployed_menus[menu] or { false }
	mut trigger := button('${prefix}-ellipsis-menu-${index}', 'Ellipsis', '', 0)
	trigger.events.clear()
	trigger.properties['selected_style'] = 'Tinted(Accent)'
	if !open && !s.has_filter_query() {
		trigger.properties['hover_background'] = 'element_background'
		trigger.properties['active_background'] = 'element_active'
	}
	if !open { trigger.properties['visible_on_hover'] = group }
	binding := s.bind(ActionBinding{ kind: .open_header_menu, key: key.clone(), menu: menu, is_active: active, has_threads: has_threads, show_multi_projects: s.world.multi_workspace_alive && key.remote_snapshot() == none && s.world.groups.len >= 2 })
	return Node{
		kind:       'PopoverMenu'
		id:         '${prefix}project-header-menu-${index}'
		properties: {
			'handle':      menu.str()
			'anchor':      'TopRight'
			'offset_x_px': '0'
			'offset_y_px': '1'
		}
		children:   [trigger]
		events:     {
			'open': s.bind(ActionBinding{ kind: .notify })
			'menu': binding
		}
	}
}

pub fn (mut s Sidebar) open_menu(binding_id u64) !RenderFrame {
	binding := s.binding_snapshot(binding_id) or { return error('menu callback was released') }
	if !binding.independent_sidebar && (!s.alive || binding.generation != s.generation) {
		return error('menu owner was released')
	}
	before := s.bindings.keys()
	root := match binding.kind {
		.open_new_menu {
			s.build_new_thread_menu(binding) or {
				s.release_bindings_created_after(before)
				return err
			}
		}
		.open_header_menu {
			s.build_project_header_menu(binding) or {
				s.release_bindings_created_after(before)
				return err
			}
		}
		.open_worktree_submenu {
			s.build_worktree_creation_submenu(binding) or {
				s.release_bindings_created_after(before)
				return err
			}
		}
		else { return error('binding is not a menu constructor') }
	}
	return s.retain_native_menu(root)
}

fn menu_item(text string, binding u64) Node {
	return Node{
		kind:   'ContextMenuEntry'
		text:   text
		events: {
			'activate': binding
		}
	}
}

fn (mut s Sidebar) build_new_thread_menu(binding ActionBinding) !Node {
	mut menu := Node{ kind: 'ContextMenu', children: [Node{ kind: 'Header', text: 'New Thread In…' }] }
	active := s.active_workspace()
	for index, id in binding.workspace_ids {
		ws := s.workspace_snapshot(id) or { continue }
		mut row := menu_item(ws.menu_worktree_labels.join(' • '), s.bind(ActionBinding{ kind: .new_entry_in_workspace, workspace: id, key: binding.key.clone() }))
		row.id = 'new-thread-worktree-${index}'
		row.properties['tooltip'] = root_paths_tooltip(ws.root_paths, &s.adapters)!
		row.properties['label_separator_alpha'] = '0.25'
		if active == ?u64(id) { row.children << icon('Check', 'Small', 'Accent') }
		menu.children << row
	}
	mut has_creation := false
	for base in worktree_creation_base_workspaces(&binding.key, active, binding.workspace_ids, &s.world) {
		ws := s.workspace_snapshot(base.workspace) or { continue }
		if ws.is_via_collab || ws.repositories.len == 0 { continue }
		if !has_creation {
			menu.children << node('Separator', '')
			has_creation = true
		}
		text := if base.is_named {
			'Create New Worktree in ${ws.menu_worktree_labels.join(' • ')}…'
		} else {
			'Create New Worktree…'
		}
		menu.children << Node{
			kind:   'Submenu'
			text:   text
			events: {
				'menu': s.bind(ActionBinding{ kind: .open_worktree_submenu, workspace: ws.id })
			}
		}
	}
	return menu.clone()
}

fn (mut s Sidebar) build_worktree_creation_submenu(binding ActionBinding) !Node {
	ws := s.workspace_snapshot(binding.workspace) or { return node('ContextMenu', '') }
	multiple := ws.repositories.len > 1
	mut branch := ?string(none)
	if active := ws.active_repository_id() {
		for repo in ws.repositories {
			if repo.id == active {
				branch = repo.branch
				break
			}
		}
	}
	targets := s.adapters.worktree_create_targets(multiple, s.worktree_default_branch(ws.id), branch)!
	mut menu := node('ContextMenu', '')
	for target in targets {
		menu.children << menu_item('Based on ' + target.label, s.bind(ActionBinding{ kind: .create_worktree, workspace: ws.id, text: target.branch_target }))
	}
	return menu.clone()
}

fn (mut s Sidebar) build_project_header_menu(binding ActionBinding) !Node {
	open_ids := s.group_workspaces(&binding.key)
	mut group_index := -1
	for i, group in s.world.groups {
		if group.key == binding.key {
			group_index = i
			break
		}
	}
	show_reorder := s.world.multi_workspace_alive && s.world.groups.len >= 2
	can_up := group_index > 0
	can_down := group_index >= 0 && group_index + 1 < s.world.groups.len
	active := s.active_workspace()
	mut menu := Node{
		kind:       'ContextMenu'
		properties: {
			'persistent':      'true'
			'end_slot_action': 'menu::SecondaryConfirm'
		}
		events:     {
			'dismiss': s.bind(ActionBinding{ kind: .notify })
		}
	}
	if binding.show_multi_projects {
		mut item := menu_item('Open Project in New Window', s.bind(ActionBinding{ kind: .open_project_new_window, key: binding.key.clone() }))
		item.properties['action'] = 'MoveProjectToNewWindow'
		menu.children << item
	}
	mut focus := menu_item(if binding.has_threads { 'Focus Last Project' } else { 'Focus Project' }, s.bind(ActionBinding{ kind: .focus_group, key: binding.key.clone(), is_active: binding.is_active }))
	focus.properties['selectable'] = (!binding.is_active).str()
	focus.properties['label_color'] = if binding.is_active { 'Disabled' } else { 'Default' }
	focus.properties['end_slot'] = 'secondary-modifier -click; opacity=0.6'
	menu.children << focus
	if open_ids.len > 0 {
		menu.children << node('Separator', '')
		menu.children << Node{ kind: 'Header', text: 'Open Worktrees' }
		for i, id in open_ids {
			ws := s.workspace_snapshot(id) or { continue }
			group := 'workspace-menu-row-${i}'
			mut row := menu_item(ws.menu_worktree_labels.join(' • '), s.bind(ActionBinding{ kind: .activate_menu_workspace, workspace: id, menu: binding.menu }))
			row.id = 'open-worktree-${i}'
			row.properties['group'] = group
			row.properties['tooltip'] = root_paths_tooltip(ws.root_paths, &s.adapters)!
			row.properties['label_separator_alpha'] = '0.25'
			if active == ?u64(id) {
				row.properties['padding_right'] = '1'
				row.children << icon('Check', 'Small', 'Accent')
			} else {
				mut close := button('close-workspace-${i}', 'Close', 'Close Worktree', s.bind(ActionBinding{ kind: .close_menu_workspace, workspace: id, menu: binding.menu }))
				close.properties['visible_on_hover'] = group
				row.children << close
			}
			menu.children << row
		}
		if s.worktree_picker_workspace(&binding.key) != none {
			menu.children << node('Separator', '')
			menu.children << menu_item('Switch Worktree…', s.bind(ActionBinding{ kind: .switch_worktree, key: binding.key.clone(), menu: binding.menu }))
		}
	}
	if show_reorder {
		menu.children << node('Separator', '')
		mut up := menu_item('Move Up', s.bind(ActionBinding{ kind: .move_project_up, key: binding.key.clone(), menu: binding.menu }))
		up.properties['disabled'] = (!can_up).str()
		up.properties['action'] = 'MoveProjectUp'
		menu.children << up
		mut down := menu_item('Move Down', s.bind(ActionBinding{ kind: .move_project_down, key: binding.key.clone(), menu: binding.menu }))
		down.properties['disabled'] = (!can_down).str()
		down.properties['action'] = 'MoveProjectDown'
		menu.children << down
	}
	menu.children << node('Separator', '')
	menu.children << menu_item('Remove', s.bind(ActionBinding{ kind: .remove_project, key: binding.key.clone(), menu: binding.menu }))
	return menu.clone()
}

pub fn (mut s Sidebar) render_sticky_header() !OptionalNode {
	before := s.bindings.keys()
	result := s.render_sticky_header_impl() or {
		s.release_bindings_created_after(before)
		return err
	}
	return result
}

fn (mut s Sidebar) render_sticky_header_impl() !OptionalNode {
	state := s.snapshot()
	mut header_index := ?int(none)
	for index in state.contents.project_header_indices {
		if index <= state.list_state.scroll_item { header_index = index }
	}
	index := header_index or { return OptionalNode{} }
	if index == state.list_state.scroll_item && state.list_state.scroll_offset <= 0 {
		return OptionalNode{}
	}
	entry := s.entry_snapshot(index) or { return OptionalNode{} }
	if entry.kind != .project_header { return OptionalNode{} }
	header := s.render_project_header(index, true, entry.header, s.world.window.focused == .sidebar && s.selection() == ?int(index))!
	mut top := f64(0)
	for next in state.contents.project_header_indices {
		if next <= index { continue }
		if bounds := state.list_state.bounds[next] {
			y := bounds.y - state.list_state.viewport_y
			if y < bounds.height { top = y - bounds.height }
		}
		break
	}
	return OptionalNode{
		value: Node{
			kind:       'VFlex'
			properties: {
				'position':      'absolute'
				'top_px':        top.str()
				'left':          '0'
				'width':         'full'
				'background':    'panel_background_for_overlay'
				'border_bottom': '1'
				'border_color':  'border.opacity(0.5)'
				'shadow':        'small'
			}
			children:   [header]
		}
	}
}

pub fn (mut s Sidebar) render_rename_title_editor() Node {
	return Node{
		kind:       'Div'
		properties: {
			'height':    'full'
			'min_width': '0'
			'flex':      '1'
		}
		children:   [Node{ kind: 'Entity', id: s.state.rename_editor.str() }]
		events:     {
			'capture:Newline':       s.bind(ActionBinding{ kind: .finish_rename })
			'action:Confirm':        s.bind(ActionBinding{ kind: .finish_rename })
			'action:editor::Cancel': s.bind(ActionBinding{ kind: .finish_rename })
		}
	}
}

pub fn (mut s Sidebar) render_thread(index int, thread_row &ThreadEntry, active bool, focused bool) !Node {
	before := s.bindings.keys()
	result := s.render_thread_impl(index, thread_row, active, focused) or {
		s.release_bindings_created_after(before)
		return err
	}
	return result
}

fn (mut s Sidebar) render_thread_impl(index int, thread_row &ThreadEntry, active bool, focused bool) !Node {
	row := list_entry_from_thread(thread_row.clone())
	title := thread_row.metadata.display_title()
	hovered := s.state.hovered_thread_index == ?int(index)
	draft := thread_row.draft != none
	empty := thread_row.draft == ?DraftKind(.empty)
	stop := thread_row.status in [.running, .waiting_for_confirmation, .unconfirmed]
	rename := s.rename_target_snapshot() == ?RenameTarget(RenameTarget{.thread_row, thread_row.metadata.thread_id})
	timestamp := if empty {
		''
	} else {
		s.adapters.timestamp(thread_display_time(&thread_row.metadata))!
	}
	mut item := Node{
		kind:                'ThreadItem'
		id:                  'thread-entry-${index}'
		text:                title.clone()
		properties:          {
			'base_bg':          'panel_background'
			'icon':             if draft { 'Circle' } else { thread_row.icon }
			'status':           thread_row.status.str()
			'timestamp':        timestamp
			'title_generating': (thread_row.is_title_generating || thread_row.metadata.thread_id in s.state.regenerating_titles).str()
			'notified':         s.state.contents.is_thread_notified(thread_row.metadata.thread_id).str()
			'selected':         active.str()
			'focused':          focused.str()
			'hovered':          hovered.str()
		}
		worktrees:           apply_worktree_label_mode(thread_row.worktrees.clone(), s.world.settings.worktree_label_mode)
		highlight_positions: thread_row.highlight_positions.clone()
	}
	if draft {
		item.properties['icon_color'] = 'icon_muted.opacity(0.2)'
	} else if svg := thread_row.svg_snapshot() {
		item.properties['icon_external_svg'] = svg.clone()
	}
	if thread_row.diff_stats.lines_added > 0 {
		item.properties['added'] = thread_row.diff_stats.lines_added.str()
	}
	if thread_row.diff_stats.lines_removed > 0 {
		item.properties['removed'] = thread_row.diff_stats.lines_removed.str()
	}
	item.events['hover'] = s.bind(ActionBinding{ kind: .hover, index: index })
	item.events['click'] = s.bind(ActionBinding{ kind: .activate_row, row: row.clone() })
	if rename {
		item.properties['truncated'] = 'false'
		mut editor := s.render_rename_title_editor()
		editor.properties['slot'] = 'title'
		item.children << editor
	}
	if hovered && !rename {
		mut actions := Node{
			kind:       'HFlex'
			properties: {
				'slot': 'action'
				'gap':  '0.5'
			}
			children:   [button('rename-thread-${index}', 'Pencil', 'Rename Thread | RenameSelectedThread | focus:${s.state.focus_handle}', s.bind(ActionBinding{ kind: .rename, row: row.clone(), index: index, text: title.clone() }))]
		}
		if stop {
			mut action := button('stop-thread', 'Stop', if thread_row.status == .unconfirmed {
				'Request Stop (Activity Unconfirmed)'
			} else {
				'Stop Generation'
			}, s.bind(ActionBinding{ kind: .stop_thread, thread_id: thread_row.metadata.thread_id }))
			action.properties['icon_color'] = 'Error'
			action.properties['style'] = 'Tinted(Error)'
			actions.children << action
		} else if thread_row.draft == ?DraftKind(.with_content) {
			actions.children << button('discard_thread', 'Close', 'Discard Draft', s.bind(ActionBinding{ kind: .remove_draft, thread_id: thread_row.metadata.thread_id, row: row.clone() }))
		} else if !draft {
			actions.children << button('archive-thread', 'Archive', 'Archive Thread | ArchiveSelectedThread | focus:${s.state.focus_handle}', s.bind(ActionBinding{ kind: .archive_thread, session_id: thread_row.metadata.session_snapshot() }))
		}
		for mut action in actions.children {
			if action.id != 'stop-thread' {
				action.properties['hover_background'] = 'element_background'
				action.properties['active_background'] = 'element_active'
			}
		}
		item.children << actions
	}
	if draft || thread_row.metadata.session_id == none { return item.clone() }
	sid := thread_row.metadata.session_snapshot() or { return item.clone() }
	zed := thread_row.metadata.agent_id == 'Zed Agent'
	mut menu := Node{ kind: 'ContextMenu', children: [menu_item('Rename Title', s.bind(ActionBinding{ kind: .rename, row: row.clone(), index: index, text: title }))] }
	if zed {
		menu.children << menu_item('Regenerate Thread Title', s.bind(ActionBinding{ kind: .regenerate_title, session_id: sid, thread_id: thread_row.metadata.thread_id, row: row.clone() }))
	}
	if thread_row.is_live || zed {
		menu.children << menu_item('Open Thread as Markdown', s.bind(ActionBinding{ kind: .open_markdown, session_id: sid, thread_id: thread_row.metadata.thread_id, row: row.clone(), is_zed_thread: zed, active_workspace: s.active_workspace() }))
	}
	menu.children << node('Separator', '')
	menu.children << menu_item('Archive Thread', s.bind(ActionBinding{ kind: .archive_thread, session_id: sid }))
	return Node{
		kind:     'RightClickMenu'
		id:       'thread-context-menu-${index}'
		children: [
			item,
			menu,
		]
	}
}

pub fn (mut s Sidebar) render_terminal(index int, terminal TerminalEntry, active bool, focused bool) !Node {
	before := s.bindings.keys()
	result := s.render_terminal_impl(index, terminal, active, focused) or {
		s.release_bindings_created_after(before)
		return err
	}
	return result
}

fn (mut s Sidebar) render_terminal_impl(index int, terminal TerminalEntry, active bool, focused bool) !Node {
	row := list_entry_from_terminal(terminal.clone())
	hovered := s.state.hovered_thread_index == ?int(index)
	rename := s.rename_target_snapshot() == ?RenameTarget(RenameTarget{.terminal, terminal.metadata.terminal_id})
	mut title := terminal.metadata.display_title()
	mut positions := terminal.highlight_positions.clone()
	mut glyph := ?string(none)
	split := split_leading_icon_char(title.clone(), positions.clone(), &s.adapters)!
	if result := split.value {
		glyph = result.icon
		title = result.title
		positions = result.highlight_positions
	}
	mut item := Node{
		kind:                'ThreadItem'
		id:                  'terminal-${terminal.metadata.terminal_id}'
		text:                title
		properties:          {
			'base_bg':   'panel_background'
			'icon':      'Terminal'
			'timestamp': s.adapters.timestamp(terminal.metadata.created_at)!
			'notified':  terminal.has_notification.str()
			'selected':  active.str()
			'focused':   focused.str()
			'hovered':   hovered.str()
		}
		worktrees:           apply_worktree_label_mode(terminal.worktrees.clone(), s.world.settings.worktree_label_mode)
		highlight_positions: positions
		events:              {
			'hover': s.bind(ActionBinding{ kind: .hover, index: index })
			'click': s.bind(ActionBinding{ kind: .activate_row, row: row.clone() })
		}
	}
	if value := glyph { item.properties['icon_char'] = value }
	if rename {
		item.properties['truncated'] = 'false'
		mut editor := s.render_rename_title_editor()
		editor.properties['slot'] = 'title'
		item.children << editor
	}
	if hovered && !rename {
		mut close := button('close-terminal', 'Close', 'Close Terminal | ArchiveSelectedThread | focus:${s.state.focus_handle}', s.bind(ActionBinding{ kind: .close_terminal, row: row.clone() }))
		close.properties['slot'] = 'action'
		close.properties['icon_color'] = 'Muted'
		close.properties['hover_background'] = 'element_background'
		close.properties['active_background'] = 'element_active'
		item.children << close
	}
	return Node{
		kind:     'RightClickMenu'
		id:       'terminal-context-menu-${index}'
		children: [
			item,
			Node{ kind: 'ContextMenu', children: [menu_item('Rename Title', s.bind(ActionBinding{ kind: .rename, row: row, index: index, text: terminal.metadata.editable_title() }))] },
		]
	}
}

pub fn (mut s Sidebar) render_filter_input() Node {
	return Node{
		kind:       'Div'
		properties: {
			'min_width': '0'
			'flex':      '1'
		}
		events:     {
			'capture:Newline': s.bind(ActionBinding{ kind: .editor_confirm })
		}
		children:   [Node{
			kind:       'Entity'
			id:         s.state.filter_editor.str()
			properties: {
				'placeholder': 'Search threads…'
			}
		}]
	}
}

pub fn (mut s Sidebar) render_recent_projects_button() Node {
	workspace := s.active_workspace()
	mut groups := []string{}
	for group in s.world.groups { groups << group.key.token() }
	mut focus := u64(0)
	if id := workspace {
		if ws := s.workspace_snapshot(id) { focus = ws.focus_handle }
	}
	if focus == 0 { focus = s.allocate_id() }
	return Node{
		kind:        'PopoverMenu'
		id:          'sidebar-recent-projects-menu'
		properties:  {
			'handle':                s.state.recent_projects_popover_handle.str()
			'anchor':                'BottomRight'
			'offset_x_px':           '-2'
			'offset_y_px':           '-2'
			'workspace_weak':        (workspace or { 0 }).str()
			'window_project_groups': groups.join('\n')
			'focus_handle':          focus.str()
		}
		native_call: NativeCall{ operation: .new_recent_projects_popover, workspace: workspace or { 0 }, entity: focus }
		children:    [button('open-project', 'FolderAdd', 'Add Project | OpenRecent', s.bind(ActionBinding{ kind: .recent_projects }))]
	}
}

pub fn (s &Sidebar) render_no_results() Node {
	return Node{
		kind:       'VFlex'
		id:         'sidebar-no-results'
		properties: {
			'padding':     '4'
			'size':        'full'
			'align_items': 'center'
			'justify':     'center'
		}
		children:   [Node{
			kind:       'Label'
			text:       if s.has_filter_query() {
				'No threads match your search.'
			} else {
				'No threads yet'
			}
			properties: {
				'size':  'Small'
				'color': 'Muted'
			}
		}]
	}
}

pub fn (mut s Sidebar) render_empty_state() Node {
	return Node{
		kind:       'ProjectEmptyState'
		text:       'Threads Sidebar'
		properties: {
			'focus_handle': s.focus_handle().str()
			'keybinding':   'workspace::Open'
		}
		events:     {
			'open_project': s.bind(ActionBinding{ kind: .open_project })
			'clone_repo':   s.bind(ActionBinding{ kind: .clone_repo })
		}
	}
}

pub fn (s &Sidebar) render_left_window_controls() ?Node {
	if !s.world.window.left_controls { return none }
	return Node{ kind: 'NativeWindowControls', text: 'left', native_call: NativeCall{ operation: .window_controls, text: 'left', source: 'CloseWindow' } }
}

pub fn (s &Sidebar) render_right_window_controls() ?Node {
	if !s.world.window.right_controls { return none }
	return Node{ kind: 'NativeWindowControls', text: 'right', native_call: NativeCall{ operation: .window_controls, text: 'right', source: 'CloseWindow' } }
}

pub fn (mut s Sidebar) render_sidebar_header(no_open_projects bool) Node {
	w := s.world.window
	mut header := Node{
		kind:       'HFlex'
		properties: {
			'debug_selector': 'sidebar-header'
			'height_px':      (if w.titlebar_visible { w.titlebar_height } else { w.tab_height }).str()
			'gap':            '1'
		}
	}
	if !w.titlebar_visible {
		header.properties['margin_top_px'] = '1'
	} else if w.client_decorations {
		header.properties['titlebar_insets'] = 'left=${w.left_controls},right=${w.right_controls},no_bottom_border=${no_open_projects}'
	} else {
		header.properties['margin_top_px'] = '1'
		header.properties['padding_bottom_px'] = '1'
	}
	if control := s.render_left_window_controls() { header.children << control }
	if w.traffic_lights {
		header.properties['padding_left_px'] = w.traffic_light_padding.str()
	} else if !w.left_controls {
		header.properties['padding_left'] = '1.5'
	}
	if !w.right_controls { header.properties['padding_right'] = '1.5' }
	if !no_open_projects {
		header.properties['border_bottom'] = '1'
		header.properties['border_color'] = 'border'
		if w.traffic_lights {
			header.children << Node{
				kind:       'Divider'
				properties: {
					'orientation': 'vertical'
					'color':       'Border'
				}
			}
		}
		header.children << Node{
			kind:       'Div'
			properties: {
				'debug_selector': 'sidebar-header-search'
				'margin_left':    '1'
			}
			children:   [icon('MagnifyingGlass', 'Small', 'Muted')]
		}
		header.children << s.render_filter_input()
		mut actions := Node{
			kind:       'HFlex'
			properties: {
				'gap': '1'
			}
		}
		if s.selection() != none && w.focused != .filter {
			actions.children << Node{ kind: 'KeyBinding', text: 'FocusSidebarFilter' }
		}
		if s.has_filter_query() {
			actions.children << button('clear_filter', 'Close', 'Clear Search', s.bind(ActionBinding{ kind: .clear_filter }))
		}
		header.children << actions
	}
	if control := s.render_right_window_controls() {
		if no_open_projects { header.properties['justify'] = 'end' }
		header.children << control
	}
	return header.clone()
}

pub fn (mut s Sidebar) render_sidebar_toggle_button() Node {
	right := s.side() == .right
	mut trigger := button('sidebar-close-toggle', if right {
		'ThreadsSidebarRightOpen'
	} else {
		'ThreadsSidebarLeftOpen'
	}, 'Toggle Sidebar | ToggleWorkspaceSidebar\nFocus Sidebar | FocusWorkspaceSidebar', s.bind(ActionBinding{ kind: .close_sidebar }))
	trigger.properties['tooltip_second_row_border'] = 'border_variant'
	return Node{
		kind:        'SidebarSideContextMenu'
		id:          'sidebar-toggle-menu'
		properties:  {
			'anchor': if right { 'BottomRight' } else { 'BottomLeft' }
			'attach': if right { 'TopRight' } else { 'TopLeft' }
		}
		native_call: NativeCall{ operation: .sidebar_side_menu }
		children:    [trigger]
	}
}

pub fn (mut s Sidebar) render_sidebar_bottom_bar() Node {
	archive := s.state.view == .archive
	mut history := button('history', 'Clock', if archive {
		'Hide Thread History | ToggleThreadHistory'
	} else {
		'Show Thread History | ToggleThreadHistory'
	}, s.bind(ActionBinding{ kind: .toggle_archive }))
	history.properties['toggle_state'] = archive.str()
	return Node{
		kind:       'HFlex'
		properties: {
			'padding':          '1'
			'gap':              '1'
			'flex_row_reverse': (s.side() == .right).str()
			'border_top':       '1'
			'border_color':     'border'
		}
		children:   [s.render_sidebar_toggle_button(), history, Node{
			kind:       'Div'
			properties: {
				'flex': '1'
			}
		}, s.render_recent_projects_button()]
	}
}

pub fn render_import_onboarding_banner(id string, title string, description string, button_label string, dismiss u64, import_action u64) Node {
	return Node{
		kind:       'VFlex'
		properties: {
			'min_width':    '0'
			'width':        'full'
			'padding':      '2'
			'border_top':   '1'
			'border_color': 'border'
			'background':   'linear_gradient(360,text_accent.opacity(0.06)@1,text_accent.opacity(0)@0)'
		}
		children:   [
			Node{
				kind:       'HFlex'
				properties: {
					'min_width':   '0'
					'width':       'full'
					'gap':         '1'
					'align_items': 'start'
					'justify':     'between'
				}
				children:   [
					Node{
						kind:       'Div'
						properties: {
							'min_width': '0'
							'flex':      '1'
						}
						children:   [Node{
							kind:       'Label'
							text:       title
							properties: {
								'size': 'Small'
							}
						}]
					},
					button('close-${id}-onboarding', 'Close', '', dismiss),
				]
			},
			Node{
				kind:       'Label'
				text:       description
				properties: {
					'size':          'Small'
					'color':         'Muted'
					'margin_bottom': '2'
				}
			},
			Node{
				kind:       'Button'
				id:         'import-${id}'
				text:       button_label
				properties: {
					'width':      'full'
					'style':      'OutlinedCustom(border)'
					'label_size': 'Small'
				}
				events:     {
					'click': import_action
				}
				children:   [icon('Download', 'Small', 'Muted')]
			},
		]
	}
}

pub fn (mut s Sidebar) render_acp_import_onboarding(verbose bool) Node {
	return render_import_onboarding_banner('acp', 'Looking for threads from external agents?', 'Import threads from agents like Claude Agent, Codex, and more, whether started in Zed or another client.', if verbose {
		'Import Threads from External Agents'
	} else {
		'Import Threads'
	}, s.bind(ActionBinding{ kind: .acp_dismiss }), s.bind(ActionBinding{ kind: .acp_import }))
}

pub fn (mut s Sidebar) render_cross_channel_import_onboarding(verbose bool) Node {
	channels := s.state.cross_channel_import_channels.join(' and ')
	return render_import_onboarding_banner('channel', 'Threads found from other channels', 'Import threads from ${channels} to continue where you left off.', if verbose {
		'Import Threads from Other Channels'
	} else {
		'Import Threads'
	}, s.bind(ActionBinding{ kind: .channel_dismiss }), s.bind(ActionBinding{ kind: .channel_import }))
}

pub fn (mut s Sidebar) render() !RenderFrame {
	before := s.bindings.keys()
	result := s.render_impl() or {
		s.release_bindings_created_after(before)
		return err
	}
	return result
}

fn (mut s Sidebar) render_impl() !RenderFrame {
	sticky := s.render_sticky_header()!
	no_projects := !s.state.contents.has_open_projects
	no_results := s.state.contents.entries.len == 0
	w := s.world.window
	left := s.side() == .left
	mut root := Node{
		kind:       'VFlex'
		id:         'workspace-sidebar'
		properties: {
			'key_context':  s.dispatch_context().join(' ')
			'focus_handle': s.state.focus_handle.str()
			'font':         w.ui_font
			'background':   'background.blend(panel_background)'
			'border_color': 'border'
		}
	}
	for action in sidebar_actions() {
		root.events['action:${action.name}'] = s.bind(ActionBinding{ kind: action.kind })
	}
	if !w.client_decorations {
		root.properties['height'] = 'full'
		root.properties['width_px'] = s.state.width.str()
	} else {
		root.properties['position'] = 'absolute'
		root.properties['top_px'] = if w.tiled_top { '0' } else { '-1' }
		root.properties['bottom_px'] = if w.tiled_bottom { '0' } else { '-1' }
		if !w.tiled_top { root.properties['padding_top_px'] = '1' }
		if !w.tiled_bottom { root.properties['padding_bottom_px'] = '1' }
		if left {
			root.properties['right_px'] = '0'
			root.properties['left_px'] = if w.tiled_left { '0' } else { '-1' }
			if !w.tiled_left { root.properties['padding_left_px'] = '1' }
		} else {
			root.properties['left_px'] = '0'
			root.properties['right_px'] = if w.tiled_right { '0' } else { '-1' }
			if !w.tiled_right { root.properties['padding_right_px'] = '1' }
		}
		if left && !(w.tiled_top || w.tiled_left) {
			root.properties['round_top_left_px'] = w.corner_radius.str()
		}
		if left && !(w.tiled_bottom || w.tiled_left) {
			root.properties['round_bottom_left_px'] = w.corner_radius.str()
		}
		if !left && !(w.tiled_top || w.tiled_right) {
			root.properties['round_top_right_px'] = w.corner_radius.str()
		}
		if !left && !(w.tiled_bottom || w.tiled_right) {
			root.properties['round_bottom_right_px'] = w.corner_radius.str()
		}
	}
	root.properties[if left { 'border_right' } else { 'border_left' }] = '1'
	if s.state.view == .thread_list {
		root.children << s.render_sidebar_header(no_projects)
		if no_projects {
			root.children << s.render_empty_state()
		} else {
			mut body := Node{
				kind:       'VFlex'
				properties: {
					'relative':              'true'
					'flex':                  '1'
					'overflow':              'hidden'
					'scrollbars':            'Vertical'
					'tracked_scroll_handle': 'list_state'
				}
				children:   [Node{
					kind:       'List'
					properties: {
						'flex':        '1'
						'size':        'full'
						'alignment':   'Top'
						'overdraw_px': '1000'
						'renderer':    'Sidebar.render_list_entry'
					}
				}]
			}
			if no_results { body.children << s.render_no_results() }
			if header := sticky.value { body.children << header }
			root.children << body
		}
	} else if archive := s.archive_id() {
		root.children << Node{ kind: 'Entity', id: archive.str() }
	}
	acp := s.should_render_acp_import_onboarding()
	channel := s.should_render_cross_channel_import_onboarding()
	verbose := s.verbose_labels() or { acp && channel }
	if s.state.import_banners_use_verbose_labels == none {
		s.state.import_banners_use_verbose_labels = verbose
	}
	if acp { root.children << s.render_acp_import_onboarding(verbose) }
	if channel { root.children << s.render_cross_channel_import_onboarding(verbose) }
	root.children << s.render_sidebar_bottom_bar()
	return s.frame(root)
}

pub struct RegisteredAction implements IClone {
pub:
	name string
	kind ActionKind
}

pub fn sidebar_actions() []RegisteredAction {
	return [RegisteredAction{'SelectNext', .select_next},
		RegisteredAction{'SelectPrevious', .select_previous},
		RegisteredAction{'MoveDown', .editor_move_down}, RegisteredAction{'MoveUp', .editor_move_up},
		RegisteredAction{'SelectFirst', .select_first}, RegisteredAction{'SelectLast', .select_last},
		RegisteredAction{'Confirm', .confirm}, RegisteredAction{'SelectChild', .expand},
		RegisteredAction{'SelectParent', .collapse}, RegisteredAction{'ToggleFold', .toggle_fold},
		RegisteredAction{'FoldAll', .fold_all}, RegisteredAction{'UnfoldAll', .unfold_all},
		RegisteredAction{'Cancel', .cancel},
		RegisteredAction{'ArchiveSelectedThread', .archive_selected},
		RegisteredAction{'RenameSelectedThread', .rename_selected},
		RegisteredAction{'NewThreadInGroup', .new_thread_in_group},
		RegisteredAction{'NewTerminalThread', .new_terminal},
		RegisteredAction{'ToggleThreadHistory', .toggle_archive},
		RegisteredAction{'FocusSidebarFilter', .focus_filter},
		RegisteredAction{'ToggleThreadSwitcher', .toggle_switcher},
		RegisteredAction{'NextProject', .next_project},
		RegisteredAction{'PreviousProject', .previous_project},
		RegisteredAction{'NextThread', .next_thread},
		RegisteredAction{'PreviousThread', .previous_thread},
		RegisteredAction{'OpenRecent', .recent_projects}]
}

pub struct MacroAction implements IClone {
pub:
	namespace string
	name      string
}

pub fn registered_macro_actions() []MacroAction {
	return [MacroAction{'agents_sidebar', 'NewThreadInGroup'},
		MacroAction{'agents_sidebar', 'ToggleThreadHistory'}, MacroAction{'dev', 'DumpWorkspaceInfo'}]
}
