// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/editor/src/element/header.rs.
module editorheader

pub fn file_status_label_color(status ?FileStatus) LabelColor {
	if value := status {
		if value.conflicted { return .conflict }
		if value.modified { return .modified }
		if value.deleted { return .disabled }
		if value.created { return .created }
	}
	return .normal
}

pub fn render_buffer_header(editor &Entity, excerpt &Excerpt, folded bool, selected bool,
	sticky bool, jump JumpData, mut host Host) Node {
	hover_state := host.keyed_hover_state(excerpt.buffer_id)
	hovered := host.hover_value(&hover_state)
	snapshot := host.header_snapshot(editor, excerpt)
	mut config := host.configuration()
	defer { config.drop() }
	theme := host.theme()
	status := if snapshot.all_diff_hunks_expanded { snapshot.status } else { ?FileStatus(none) }
	mut diff := ?DiffCount(none)
	if snapshot.all_diff_hunks_expanded {
		if count := snapshot.diff {
			if count.added > 0 || count.removed > 0 { diff = count }
		}
	}
	mut indicator := []Node{}
	if snapshot.buffer_present {
		if snapshot.buffer_conflict {
			indicator << Node{
				kind:        .indicator
				properties:  {
					'shape': 'dot'
				}
				label_color: .warning
			}
		} else if snapshot.buffer_dirty {
			indicator << Node{
				kind:        .indicator
				properties:  {
					'shape': 'dot'
				}
				label_color: .accent
			}
		}
	}
	relative := host.resolve_file_path(&snapshot.buffer_snapshot, snapshot.visible_worktrees > 1)
	can_open := snapshot.file.len == 0 || snapshot.file[0].can_open
	mut parent := []string{}
	mut filename := config.default_title.clone()
	if path := relative {
		filename = path.clone()
		if snapshot.file.len > 0 {
			if name := host.file_name(&path, snapshot.file[0].path_style) {
				filename = name.clone()
				if path.ends_with(name) && path.len > name.len {
					parent << path[..path.len - name.len].clone()
				}
			}
		}
	}
	// On transparent windows, only render an opaque `editor_subheader_background` so it masks
	// the editor content beneath it without creating a darker bar. Sticky shadows still require
	// an opaque window to avoid rendering as a halo.
	opaque_window := theme.opaque_window
	show_background := opaque_window || theme.opaque_subheader
	show_open := can_open && relative != none && (selected || hovered)
	mut border_colors := [
		if selected && folded && snapshot.focus_contains_focused {
			theme.border_focused.clone()
		} else {
			theme.border.clone()
		},
		theme.element_hover.clone(),
	]
	mut border_properties := {
		'group':               'buffer-header-group'
		'size':                'full'
		'flex_basis_fraction': '0.667'
		'padding_left':        '1'
		'padding_right':       '2'
		'rounded':             'sm'
		'gap':                 '1.5'
		'border_width':        '1'
		'border_color':        '0'
		'hover_background':    '1'
	}
	if sticky && opaque_window { border_properties['shadow'] = 'md' }
	if show_background {
		border_properties['background'] = '2'
		border_colors << theme.editor_subheader_background.clone()
	}
	mut chevrons := []Node{}
	if chevron := host.chevron_icon(!folded) { chevrons << Node{ kind: .icon, text: chevron } }
	mut children := [Node{
		kind:       .div
		properties: {
			'hover_background': '0'
			'rounded':          'xs'
		}
		color:      [theme.element_selected.clone()]
		children:   [
			Node{
				kind:       .button_like
				id:         'toggle-buffer-fold'
				properties: {
					'style':            'transparent'
					'height_px_to_rem': '28'
					'width_px_to_rem':  '28'
				}
				children:   chevrons
				tooltip:    [Tooltip{ label: if folded { 'Unfold Excerpt' } else { 'Fold Excerpt' }, action: 'ToggleFold', meta: '${host.alt_click_text()} to toggle all', focus: [snapshot.focus.clone()] }]
				actions:    [Action{ kind: .toggle_fold, owners: [editor.clone()], buffer_id: excerpt.buffer_id, folded: folded }]
			},
		]
	}]
	for index in 0 .. snapshot.addons.len {
		if control := host.addon_control(&snapshot.addons[index], excerpt, &snapshot.buffer_snapshot) {
			children << Node{ kind: .native, native: [control] }
			break
		}
	}
	if !snapshot.read_only {
		children << Node{
			kind:       .h_flex
			properties: {
				'size':        '3'
				'justify':     'center'
				'flex_shrink': '0'
			}
			children:   indicator
		}
	}
	mut name_children := []Node{}
	if config.file_icons {
		icon := host.file_icon(&filename) or { '' }
		name_children << Node{ kind: .icon, text: icon, label_color: .muted }
	}
	mut name_properties := {
		'single_line': 'true'
		'font':        'buffer'
	}
	mut deleted := false
	if value := status { deleted = value.deleted }
	if deleted { name_properties['strikethrough'] = 'true' }
	name_children << Node{
		kind:        .label
		text:        filename.clone()
		properties:  name_properties
		label_color: file_status_label_color(status)
		native:      [config.buffer_font.clone()]
	}
	full_path := if parent.len > 0 { parent[0] + filename } else { filename.clone() }
	mut left := [Node{
		kind:     .button_like
		id:       'filename-button'
		children: name_children
		tooltip:  [Tooltip{ label: 'Open File', meta: full_path }]
		actions:  [Action{ kind: .open_file, listeners: [editor.downgrade()], jump: jump }]
	}]
	if parent.len > 0 {
		left << Node{
			kind:       .label
			text:       parent[0].clone()
			properties: {
				'font':     'buffer'
				'truncate': 'start'
			}
			color:      [if deleted {
				theme.text_disabled.clone()
			} else {
				theme.text_muted.clone()
			}]
			native:     [config.buffer_font.clone()]
		}
	}
	if !snapshot.editable { left << Node{ kind: .icon, text: 'FileLock', label_color: .muted } }
	if selected && snapshot.breadcrumbs.len > 0 {
		left << Node{ kind: .native, native: [host.render_breadcrumbs(&snapshot.breadcrumbs[0], &config.buffer_font, editor, true)] }
	}
	mut right := []Node{}
	if count := diff {
		right << Node{
			kind:       .rem_size
			properties: {
				'rem_size': config.ui_font_size.str()
			}
			children:   [
				Node{
					kind:       .diff_stat
					id:         'buffer-header-diff-stat:${excerpt.buffer_id}'
					properties: {
						'added':   count.added.str()
						'removed': count.removed.str()
					}
				},
			]
		}
	}
	if show_open {
		mut properties := {
			'style':         'outlined_custom'
			'outline_color': '0'
			'layer':         'elevated_surface'
		}
		mut bindings := []Entity{}
		if selected {
			properties['key_binding'] = 'OpenExcerpts'
			bindings << snapshot.focus.clone()
		}
		right << Node{
			kind:       .button
			id:         'open-file-button'
			text:       'Open File'
			properties: properties
			color:      [theme.border.with_opacity(0.6)]
			native:     bindings
			actions:    [Action{ kind: .open_file, listeners: [editor.downgrade()], jump: jump }]
		}
	}
	children << Node{
		kind:       .h_flex
		id:         'path_header_block'
		properties: {
			'cursor':    'pointer'
			'min_width': '0'
			'size':      'full'
			'gap':       '1'
			'justify':   'between'
			'overflow':  'hidden'
		}
		children:   [
			Node{
				kind:       .h_flex
				properties: {
					'min_width': '0'
					'flex':      '1'
					'gap':       '0.5'
					'overflow':  'hidden'
				}
				children:   left
			},
			Node{
				kind:       .h_flex
				properties: {
					'gap': '2'
				}
				children:   right
			},
		]
		actions:    [Action{ kind: .stop_mouse },
			Action{ kind: .path_click, listeners: [editor.downgrade()], buffer_id: excerpt.buffer_id, folded: folded, jump: jump }]
	}
	header := Node{
		kind:       .div
		id:         'buffer-header:${excerpt.buffer_id}'
		properties: {
			'padding': config.header_padding.str()
			'width':   'full'
			'height':  (f64(config.file_header_height) * config.window_line_height).str()
		}
		hover:      [HoverAction{ state: hover_state }]
		children:   [Node{ kind: .h_flex, properties: border_properties, color: border_colors, children: children }]
	}
	mut files := []FileRef{}
	if snapshot.file.len > 0 { files << snapshot.file[0].clone() }
	return Node{
		kind:     .right_click_menu
		id:       'buffer-header-context-menu:${excerpt.buffer_id}'
		children: [header]
		menu:     [MenuFactory{ editor: editor.clone(), focus: snapshot.focus.clone(), file: files, buffer_snapshot: snapshot.buffer_snapshot.clone() }]
	}
}

pub fn (action &HoverAction) handle(hovered bool, mut host Host) {
	if host.hover_value(&action.state) != hovered {
		host.set_hover(&action.state, hovered)
		host.notify(&action.state)
	}
}

pub fn (action &Action) handle(event MouseEvent, mut host Host) {
	if action.kind == .stop_mouse {
		if event.left { host.stop_propagation() }
		return
	}
	if action.owners.len > 0 {
		action.invoke(&action.owners[0], event, mut host)
		return
	}
	if action.listeners.len == 0 { return }
	mut owner := action.listeners[0].upgrade() or { return }
	defer { owner.release() }
	action.invoke(&owner, event, mut host)
}

fn (action &Action) invoke(editor &Entity, event MouseEvent, mut host Host) {
	match action.kind {
		.toggle_fold {
			if event.alt {
				host.toggle_fold_all(editor)
			} else if action.folded {
				host.unfold_buffer(editor, action.buffer_id)
			} else {
				host.fold_buffer(editor, action.buffer_id)
			}
		}
		.open_file { host.open_excerpts(editor, action.jump, event.secondary) }
		.path_click {
			if event.alt {
				host.open_excerpts(editor, action.jump, event.secondary)
				return
			}
			if action.folded {
				host.unfold_buffer(editor, action.buffer_id)
			} else {
				host.fold_buffer(editor, action.buffer_id)
			}
		}
		.copy_path { host.write_clipboard(action.text.clone()) }
		.reveal_project { host.reveal_in_project_panel(editor, action.entry_id) }
		.open_terminal { host.open_terminal(action.text.clone(), false) }
		.stop_mouse {}
	}
}

pub fn (factory &MenuFactory) build(mut host Host) Menu {
	mut menus := [Menu{}]
	defer { menus = []Menu{} }
	if factory.file.len > 0 {
		file := &factory.file[0]
		if source := host.menu_source(&factory.editor, file) {
			mut absolute := ?string(none)
			mut reveal := ?u64(none)
			if entry := source.entry {
				absolute = entry.canonical_path or { host.absolutize(&source.root_directory, &file.relative_path) }
				if source.root_is_dir && source.visible { reveal = entry.id }
			}
			mut parent := ?string(none)
			if path := absolute {
				parent = host.parent_path(&path)
				menus[0].entries << MenuEntry{ label: 'Copy Path', action_name: 'workspace.CopyPath', callback: [Action{ kind: .copy_path, listeners: [factory.editor.downgrade()], text: path.clone() }] }
			}
			if source.root_is_dir {
				menus[0].entries << MenuEntry{ label: 'Copy Relative Path', action_name: 'workspace.CopyRelativePath', callback: [Action{ kind: .copy_path, listeners: [factory.editor.downgrade()], text: host.display_path(&file.relative_path, file.path_style) }] }
			}
			if reveal != none || parent != none { menus[0].entries << MenuEntry{ separator: true } }
			if id := reveal {
				menus[0].entries << MenuEntry{ label: 'Reveal In Project Panel', action_name: 'RevealInProjectPanel', callback: [Action{ kind: .reveal_project, listeners: [factory.editor.downgrade()], entry_id: id }] }
			}
			if path := parent {
				menus[0].entries << MenuEntry{ label: 'Open in Terminal', action_name: 'OpenInTerminal', callback: [Action{ kind: .open_terminal, listeners: [factory.editor.downgrade()], text: path.clone() }] }
			}
		}
	}
	mut addons := host.current_addons(&factory.editor)
	defer { addons = []Entity{} }
	for index in 0 .. addons.len {
		mut addon := addons[index].clone()
		host.extend_menu(&addon, mut menus[0], &factory.buffer_snapshot)
		addon.release()
	}
	menus[0].context << factory.focus.clone()
	return menus[0].clone()
}
