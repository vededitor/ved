// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

pub enum NodeKind {
	column
	row
	container
	label
	icon
	icon_button
	button
	list
	entity
	kernel_selector
}

pub struct Node implements IClone {
	list_state  ?Handle
	focus       ?Handle
	picker      ?Handle
	cell        ?Cell
	lazy_editor ?NotebookEditor
pub mut:
	kind           NodeKind
	id             string
	text           string
	icon           string
	color          string
	disabled       bool
	tooltip        string
	tooltip_action string
	key_binding    string
	styles         []string
	children       []Node
	bindings       []Binding
}

pub enum BindingKind {
	invoke
	dispatch
	change_kernel
}

pub struct Binding implements IClone {
	view ?WeakNotebookEditor
	host ?Host
pub:
	kind   BindingKind
	action Action
}

fn (binding &Binding) upgrade() ?NotebookEditor {
	if value := binding.view { return value.upgrade() }
	return none
}

fn (binding &Binding) host_clone() ?Host {
	if value := binding.host { return value.clone() }
	return none
}

pub fn (binding &Binding) invoke() ! {
	match binding.kind {
		.invoke {
			if editor := binding.upgrade() {
				defer { drop_owned(editor) }
				editor.invoke(binding.action)!
			}
		}
		.dispatch {
			if host := binding.host_clone() {
				defer { drop_owned(host) }
				host.emit(Command{ action: .dispatch_action, ui_action: binding.action })!
			}
		}
		.change_kernel { return error('notebookui: kernel selection requires a specification') }
	}
}

pub fn (binding &Binding) choose(specification KernelSpecification) ! {
	if binding.kind != .change_kernel {
		return error('notebookui: this binding is not a kernel selector')
	}
	if editor := binding.upgrade() {
		defer { drop_owned(editor) }
		editor.change_kernel(specification)!
	}
}

fn (node &Node) lazy_editor_clone() ?NotebookEditor {
	if value := node.lazy_editor { return value.clone() }
	return none
}

pub fn (node &Node) render_item(index uint) !Node {
	editor := node.lazy_editor_clone() or { return error('notebookui: node is not a lazy cell list') }
	defer { drop_owned(editor) }
	order := editor.cell_order()
	defer { drop_owned(order) }
	assert index < uint(order.len)
	cell := editor.cell_by_id(&order[int(index)]) or { panic('notebookui: cell order references a missing cell') }
	defer { drop_owned(cell) }
	return editor.render_cell(index, &cell)
}

pub fn (node &Node) cell_clone() ?Cell {
	if value := node.cell { return value.clone() }
	return none
}

pub fn button_group() Node {
	return Node{
		kind:   .column
		styles: ['gap:Base04.rems', 'items_center', 'width:24px', 'overflow_hidden', 'rounded:5px',
			'background:theme.title_bar_background', 'padding:1px', 'border:1px',
			'border_color:theme.border']
	}
}

pub fn render_notebook_control(id string, icon string) Node {
	return Node{ kind: .icon_button, id: id, icon: icon, styles: ['width:20px'] }
}

fn notebook_control(editor &NotebookEditor, id string, icon string, tooltip string, action_name string, action Action, disabled bool) Node {
	mut node := render_notebook_control(id, icon)
	node.tooltip = tooltip
	node.tooltip_action = action_name
	node.disabled = disabled
	node.bindings << Binding{ kind: .dispatch, action: action, host: editor.host().clone() }
	result := node.clone()
	drop_owned(node)
	return result
}

pub fn (editor &NotebookEditor) render_notebook_controls() !Node {
	has_outputs := editor.has_outputs()!
	mut outer := Node{
		kind:   .column
		id:     'notebook-controls'
		styles: [
			'max_width:24px',
			'items_center',
			'gap:Base16.rems',
			'justify_between',
			'flex_none',
			'h_full',
			'py:Base12.px',
		]
	}
	mut top := Node{ kind: .column, styles: ['gap:Base08.rems'] }
	mut execution := button_group()
	execution.children << notebook_control(editor, 'run-all-cells', 'PlayFilled', 'Execute all cells', 'RunAll', .run_all, false)
	execution.children << notebook_control(editor, 'clear-all-outputs', 'ListX', 'Clear all outputs', 'ClearOutputs', .clear_outputs, !has_outputs)
	top.children << execution
	mut movement := button_group()
	movement.children << notebook_control(editor, 'move-cell-up', 'ArrowUp', 'Move cell up', 'MoveCellUp', .move_cell_up, false)
	movement.children << notebook_control(editor, 'move-cell-down', 'ArrowDown', 'Move cell down', 'MoveCellDown', .move_cell_down, false)
	top.children << movement
	mut insert := button_group()
	insert.children << notebook_control(editor, 'new-markdown-cell', 'Plus', 'Add markdown block', 'AddMarkdownBlock', .add_markdown, false)
	insert.children << notebook_control(editor, 'new-code-cell', 'Code', 'Add code block', 'AddCodeBlock', .add_code, false)
	top.children << insert
	mut deletion := button_group()
	order := editor.cell_order()
	defer { drop_owned(order) }
	deletion.children << notebook_control(editor, 'delete-cell', 'Trash', 'Delete cell', 'DeleteCell', .delete_cell, order.len == 0)
	top.children << deletion
	outer.children << top
	mut bottom := Node{ kind: .column, styles: ['gap:Base08.rems', 'items_center'] }
	mut more := render_notebook_control('more-menu', 'Ellipsis')
	more.tooltip = 'More options'
	bottom.children << more
	status := editor.kernel_status()!
	color := match status {
		.idle { 'Success' }
		.busy { 'Warning' }
		.starting { 'Muted' }
		.error { 'Error' }
		.shutting_down { 'Muted' }
		.shutdown { 'Disabled' }
		.restarting { 'Warning' }
	}
	name := editor.kernel_name()
	mut kernel := button_group()
	kernel.children << Node{ kind: .icon_button, id: 'repl', icon: 'ReplNeutral', color: color, tooltip: '${name} (${status.display()}). Click to change kernel.', bindings: [Binding{ kind: .invoke, action: .toggle_kernel_picker, view: editor.downgrade() }] }
	bottom.children << kernel
	outer.children << bottom
	result := outer.clone()
	drop_owned(outer)
	return result
}

fn (editor &NotebookEditor) kernel_name() string {
	current := editor.kernel_specification()
	defer { drop_owned(current) }
	if specification := current.get_clone() { return specification.name.clone() }
	return 'Select Kernel'
}

pub fn (editor &NotebookEditor) render_kernel_status_bar() !Node {
	status := editor.kernel_status()!
	name := editor.kernel_name()
	icon := match status {
		.idle { 'Circle' }
		.busy, .starting, .shutting_down, .restarting { 'ArrowCircle' }
		.error { 'XCircle' }
		.shutdown { 'Circle' }
	}
	color := match status {
		.idle { 'Success' }
		.busy, .restarting { 'Warning' }
		.starting, .shutting_down, .shutdown { 'Muted' }
		.error { 'Error' }
	}
	spinning := status in [.busy, .starting, .shutting_down, .restarting]
	// The source constructs this animated element but does not insert it into the UI.
	mut status_icon_element := Node{ kind: .icon, icon: icon.clone(), color: color.clone(), styles: ['size:Small'] }
	if spinning { status_icon_element.styles << 'rotate_animation:2' }
	drop_owned(status_icon_element)
	mut outer := Node{
		kind:   .row
		id:     'kernel-status-bar'
		styles: ['w_full', 'px_3', 'py_1', 'gap_2', 'items_center', 'justify_between',
			'background:theme.status_bar_background']
	}
	outer.children << Node{ kind: .kernel_selector, id: 'kernel-selector-container', picker: editor.inner.get().picker.clone(), tooltip: 'Kernel: ${name} (${status.display()}). Click to change.', styles: ['worktree:${editor.inner.get().worktree_id}'], bindings: [Binding{ kind: .change_kernel, view: editor.downgrade() }], children: [Node{ kind: .button, id: 'kernel-selector', text: name.clone(), styles: ['label_size:Small'], children: [Node{ kind: .icon, icon: icon.clone(), color: color.clone(), styles: ['size:Small'] }] }] }
	outer.children << Node{
		kind:     .row
		styles:   ['gap_1']
		children: [
			Node{ kind: .icon_button, id: 'restart-kernel', icon: 'RotateCw', styles: ['icon_size:Small'], tooltip: 'Restart Kernel', tooltip_action: 'RestartKernel', bindings: [Binding{ kind: .invoke, action: .restart_kernel, view: editor.downgrade() }] },
			Node{ kind: .icon_button, id: 'interrupt-kernel', icon: 'Stop', styles: ['icon_size:Small'], tooltip: 'Interrupt Kernel', tooltip_action: 'InterruptKernel', disabled: status != .busy, bindings: [Binding{ kind: .invoke, action: .interrupt_kernel, view: editor.downgrade() }] },
		]
	}
	result := outer.clone()
	drop_owned(outer)
	return result
}

pub fn (editor &NotebookEditor) cell_list() Node {
	return Node{ kind: .list, id: 'notebook-cells', styles: ['size_full'], list_state: editor.list(), lazy_editor: editor.clone() }
}

pub fn (editor &NotebookEditor) render_empty_state() Node {
	return Node{
		kind:     .column
		id:       'empty-state'
		styles:   ['size_full', 'items_center', 'justify_center', 'gap_3']
		children: [
			Node{ kind: .label, text: 'This notebook is empty.', color: 'Muted' },
			Node{
				kind:     .row
				styles:   ['gap_2']
				children: [
					Node{ kind: .button, id: 'empty-state-add-code', text: 'Add code cell', icon: 'Code', key_binding: 'AddCodeBlock', focus: editor.focus_handle(), bindings: [Binding{ kind: .invoke, action: .add_code, view: editor.downgrade() }] },
					Node{ kind: .button, id: 'empty-state-add-markdown', text: 'Add markdown cell', icon: 'FileMarkdown', styles: ['style:Subtle'], key_binding: 'AddMarkdownBlock', focus: editor.focus_handle(), bindings: [Binding{ kind: .invoke, action: .add_markdown, view: editor.downgrade() }] },
				]
			},
		]
	}
}

pub fn (editor &NotebookEditor) cell_position(index uint) CellPosition {
	if index == 0 { return .first }
	if index == editor.cell_count() - 1 { return .last }
	return .middle
}

pub fn (editor &NotebookEditor) render_cell(index uint, cell &Cell) !Node {
	position := editor.cell_position(index)
	selected := index == editor.selected_index()
	host := editor.host()
	host.emit(Command{ action: .render_cell, target: cell.entity.clone(), position: position, flag: selected })!
	return Node{ kind: .entity, cell: cell.clone() }
}

pub fn (editor &NotebookEditor) render() !Node {
	host := editor.host()
	os := host.platform_os(host.resource.get())!
	mut root := Node{
		kind:   .column
		id:     'notebook-editor'
		focus:  editor.focus_handle()
		styles: [
			'size_full',
			'default_key_context_os:${os}',
			'key_context:NotebookEditor',
			'notebook_mode:${if editor.mode() == .command { 'command' } else { 'edit' }}',
		]
	}
	actions := [Action.open_notebook, .clear_outputs, .run, .run_and_advance, .run_all, .move_cell_up,
		.move_cell_down, .add_markdown, .add_code, .delete_cell, .enter_edit_mode, .enter_command_mode,
		.select_next, .select_previous, .select_first, .select_last, .move_down, .move_up,
		.notebook_move_down, .notebook_move_up, .restart_kernel, .interrupt_kernel]
	for action in actions {
		root.bindings << Binding{ kind: .invoke, action: action, view: editor.downgrade() }
	}
	order := editor.cell_order()
	defer { drop_owned(order) }
	content := if order.len == 0 { editor.render_empty_state() } else { editor.cell_list() }
	root.children << Node{
		kind:     .row
		styles:   ['flex_1', 'w_full', 'h_full', 'gap_2']
		children: [
			Node{ kind: .container, styles: ['flex_1', 'h_full'], children: [content] },
			editor.render_notebook_controls()!,
		]
	}
	root.children << editor.render_kernel_status_bar()!
	result := root.clone()
	drop_owned(root)
	return result
}

pub fn (node &Node) focus_clone() ?Handle {
	if value := node.focus { return value.clone() }
	return none
}

pub fn (node &Node) picker_clone() ?Handle {
	if value := node.picker { return value.clone() }
	return none
}

pub fn (node &Node) list_clone() ?Handle {
	if value := node.list_state { return value.clone() }
	return none
}
