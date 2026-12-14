// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of code_context_menus.rs:1852-2174.
module codecontextmenus

import sync.arc

pub struct ActionResource implements Owned, Drop {
pub:
	id      u64
	kind    string
	release fn (&ActionResource) = action_no_release
}

fn action_no_release(_ &ActionResource) {}

@[markused]
pub fn (mut resource ActionResource) drop() {
	resource.release(&resource)
	unsafe { resource.kind.free() }
}

pub struct ActionHandle implements Owned, IClone, Drop {
	owner arc.Arc[ActionResource]
}

pub fn action_handle(resource ActionResource) ActionHandle {
	return ActionHandle{ owner: arc.new(resource) }
}

pub fn (handle &ActionHandle) clone() ActionHandle {
	return ActionHandle{ owner: handle.owner.clone() }
}

pub fn (handle &'a ActionHandle) resource['a]() &'a ActionResource { return handle.owner.get() }

pub fn (handle &ActionHandle) strong_count() u64 { return handle.owner.strong_count() }

pub fn (mut handle ActionHandle) drop() { handle.owner.drop() }

pub struct WeakActionHandle implements Owned, IClone, Drop {
	owner arc.Weak[ActionResource]
}

pub fn (handle &ActionHandle) downgrade() WeakActionHandle {
	return WeakActionHandle{ owner: handle.owner.downgrade() }
}

pub fn (weak &WeakActionHandle) upgrade() ?ActionHandle {
	if value := weak.owner.upgrade() { return ActionHandle{ owner: value } }
	return none
}

pub fn (weak &WeakActionHandle) clone() WeakActionHandle {
	return WeakActionHandle{ owner: weak.owner.clone() }
}

pub fn (mut weak WeakActionHandle) drop() { weak.owner.drop() }

// Native owners retain complete foreign values. Local fields expose the
// projections read by this file, without reducing object lifetimes to IDs.
pub struct TaskSourceKind implements Owned, IClone {
pub:
	native ActionHandle
}

pub struct ResolvedTask implements Owned, IClone {
pub:
	resolved_label string
	native         ActionHandle
}

pub struct TaskEntry implements Owned, IClone {
pub:
	kind TaskSourceKind
	task ResolvedTask
}

pub struct ResolvedTasks implements Owned, IClone {
pub:
	templates []TaskEntry
	native    []ActionHandle
}

pub struct CodeAction implements Owned, IClone {
pub:
	title  string
	native ActionHandle
}

pub struct AvailableCodeAction implements Owned, IClone {
pub:
	action   CodeAction
	provider ActionHandle
}

pub struct DebugScenario implements Owned, IClone {
pub:
	label  string
	native ActionHandle
}

pub struct AvailableActions implements Owned {
pub:
	entries []AvailableCodeAction
}

pub struct ActionContentsInit implements Owned {
pub:
	tasks_present   bool
	tasks           ResolvedTasks
	actions_present bool
	actions         []AvailableCodeAction
	debug_scenarios []DebugScenario
	context         ActionHandle
}

pub struct CodeActionContents implements Owned, IClone, Drop {
mut:
	has_tasks       bool
	task_owner      arc.Arc[ResolvedTasks]
	has_actions     bool
	action_owner    arc.Arc[AvailableActions]
	debug_scenarios []DebugScenario
pub:
	context ActionHandle
}

pub fn code_action_contents(init ActionContentsInit) CodeActionContents {
	// Keep the consuming boundary explicit: current V may clean a partially
	// moved request aggregate before its remaining fields reach the result.
	result := CodeActionContents{
		has_tasks:       init.tasks_present
		task_owner:      arc.new(init.tasks.clone())
		has_actions:     init.actions_present
		action_owner:    arc.new(AvailableActions{ entries: init.actions.clone() })
		debug_scenarios: init.debug_scenarios.clone()
		context:         init.context.clone()
	}
	drop_owned(init)
	return result
}

pub fn (contents &CodeActionContents) clone() CodeActionContents {
	return CodeActionContents{
		has_tasks:       contents.has_tasks
		task_owner:      contents.task_owner.clone()
		has_actions:     contents.has_actions
		action_owner:    contents.action_owner.clone()
		debug_scenarios: contents.debug_scenarios.clone()
		context:         contents.context.clone()
	}
}

pub fn (mut contents CodeActionContents) drop() {
	contents.task_owner.drop()
	contents.action_owner.drop()
	contents.context.drop()
	contents.debug_scenarios = []DebugScenario{}
}

pub fn (contents &'a CodeActionContents) tasks['a]() ?&'a ResolvedTasks {
	if contents.has_tasks { return contents.task_owner.get() }
	return none
}

pub fn (contents &CodeActionContents) len() u64 {
	return u64(if contents.has_tasks { contents.task_owner.get().templates.len } else { 0 }) +
		u64(if contents.has_actions { contents.action_owner.get().entries.len } else { 0 }) + u64(contents.debug_scenarios.len)
}

pub fn (contents &CodeActionContents) is_empty() bool { return contents.len() == 0 }

pub enum CodeActionItemKind {
	task
	code_action
	debug_scenario
}

pub struct CodeActionsItem implements Owned, IClone, Drop {
pub mut:
	kind     CodeActionItemKind
	task     []TaskEntry
	action   []AvailableCodeAction
	scenario []DebugScenario
}

pub fn (mut item CodeActionsItem) drop() {
	item.task = []TaskEntry{}
	item.action = []AvailableCodeAction{}
	item.scenario = []DebugScenario{}
}

pub fn (contents &CodeActionContents) get(index u64) ?CodeActionsItem {
	mut position := index
	if contents.has_tasks {
		tasks := contents.task_owner.get()
		if position < u64(tasks.templates.len) {
			return CodeActionsItem{ kind: .task, task: [tasks.templates[int(position)].clone()] }
		}
		position -= u64(tasks.templates.len)
	}
	if contents.has_actions {
		actions := contents.action_owner.get()
		if position < u64(actions.entries.len) {
			return CodeActionsItem{ kind: .code_action, action: [actions.entries[int(position)].clone()] }
		}
		position -= u64(actions.entries.len)
	}
	if position < u64(contents.debug_scenarios.len) {
		return CodeActionsItem{ kind: .debug_scenario, scenario: [contents.debug_scenarios[int(position)].clone()] }
	}
	return none
}

pub struct CodeActionIterator implements Owned, Drop {
mut:
	contents CodeActionContents
	index    u64
}

pub fn (contents &CodeActionContents) iter() CodeActionIterator {
	return CodeActionIterator{ contents: contents.clone() }
}

pub fn (mut iterator CodeActionIterator) next() ?CodeActionsItem {
	item := iterator.contents.get(iterator.index) or { return none }
	iterator.index++
	return item
}

pub fn (mut iterator CodeActionIterator) drop() { iterator.contents.drop() }

pub fn (item &CodeActionsItem) label() string {
	return match item.kind {
		.task { item.task[0].task.resolved_label.clone() }
		.code_action { item.action[0].action.title.clone() }
		.debug_scenario { item.scenario[0].label.clone() }
	}
}

pub fn (item &CodeActionsItem) menu_label() string {
	return match item.kind {
		.task { item.task[0].task.resolved_label.replace('\n', '') }
		.code_action { item.action[0].action.title.replace('\n', '') }
		.debug_scenario { 'debug: ${item.scenario[0].label}' }
	}
}

pub enum ContextMenuOriginKind {
	cursor
	gutter_indicator
	quick_action_bar
}

pub struct ContextMenuOrigin implements Copy {
pub:
	kind ContextMenuOriginKind
	row  u32
}

pub enum CodeActionSourceKind {
	indicator
	run_menu
	quick_action_bar
}

pub struct CodeActionSource implements Copy {
pub:
	kind CodeActionSourceKind
	row  u32
}

pub struct ActionSize implements Copy {
pub:
	width  f32
	height f32
}

pub enum ActionScrollStrategy {
	top
}

pub enum ActionTruncateFrom {
	end
}

pub struct ActionConfirmation implements Owned, Drop {
pub mut:
	tasks []ActionHandle
}

pub fn (mut confirmation ActionConfirmation) drop() { confirmation.tasks = []ActionHandle{} }

pub struct ActionHost implements Owned, IClone {
pub:
	resource            ActionHandle = action_handle(ActionResource{})
	y_flipped           fn (&ActionResource, &ActionHandle) !bool                        = action_missing_flip
	scroll_to           fn (&ActionResource, &ActionHandle, u64, ActionScrollStrategy) ! = action_missing_scroll
	notify              fn (&ActionResource) !                                                = action_missing_notify
	stop_propagation    fn (&ActionResource) !                                                = action_missing_stop
	confirm_code_action fn (&ActionResource, u64) !ActionConfirmation                         = action_missing_confirm
	detach_and_log_err  fn (&ActionResource, &ActionHandle) !                                 = action_missing_detach
	should_truncate     fn (&ActionResource, &string, f32, &string, ActionTruncateFrom) !bool = action_missing_truncate
}

fn action_missing_flip(_ &ActionResource, _ &ActionHandle) !bool {
	return error('codecontextmenus: connect scroll y_flipped')
}

fn action_missing_scroll(_ &ActionResource, _ &ActionHandle, _ u64, _ ActionScrollStrategy) ! {
	return error('codecontextmenus: connect scroll_to_item')
}

fn action_missing_notify(_ &ActionResource) ! {
	return error('codecontextmenus: connect editor notify')
}

fn action_missing_stop(_ &ActionResource) ! {
	return error('codecontextmenus: connect stop_propagation')
}

fn action_missing_confirm(_ &ActionResource, _ u64) !ActionConfirmation {
	return error('codecontextmenus: connect editor confirm_code_action')
}

fn action_missing_detach(_ &ActionResource, _ &ActionHandle) ! {
	return error('codecontextmenus: connect task detach_and_log_err')
}

fn action_missing_truncate(_ &ActionResource, _ &string, _ f32, _ &string, _ ActionTruncateFrom) !bool {
	return error('codecontextmenus: connect native text line_wrapper')
}

pub struct CodeActionsMenu implements Owned, Drop {
pub:
	actions       CodeActionContents
	buffer        ActionHandle
	scroll_handle ActionHandle
	deployed_from ?CodeActionSource
pub mut:
	selected_item u64
}

pub fn (mut menu CodeActionsMenu) drop() {
	menu.actions.drop()
	menu.buffer.drop()
	menu.scroll_handle.drop()
}

pub fn (mut menu CodeActionsMenu) select_first(host &ActionHost) ! {
	menu.selected_item = if host.y_flipped(host.resource.resource(), &menu.scroll_handle)! {
		menu.actions.len() - 1
	} else {
		0
	}
	menu.scroll_and_notify(host)!
}

pub fn (mut menu CodeActionsMenu) select_last(host &ActionHost) ! {
	menu.selected_item = if host.y_flipped(host.resource.resource(), &menu.scroll_handle)! {
		0
	} else {
		menu.actions.len() - 1
	}
	menu.scroll_and_notify(host)!
}

pub fn (mut menu CodeActionsMenu) select_prev(host &ActionHost) ! {
	menu.selected_item = if host.y_flipped(host.resource.resource(), &menu.scroll_handle)! {
		menu.next_match_index()
	} else {
		menu.prev_match_index()
	}
	menu.scroll_and_notify(host)!
}

pub fn (mut menu CodeActionsMenu) select_next(host &ActionHost) ! {
	menu.selected_item = if host.y_flipped(host.resource.resource(), &menu.scroll_handle)! {
		menu.prev_match_index()
	} else {
		menu.next_match_index()
	}
	menu.scroll_and_notify(host)!
}

fn (menu &CodeActionsMenu) scroll_and_notify(host &ActionHost) ! {
	host.scroll_to(host.resource.resource(), &menu.scroll_handle, menu.selected_item, .top)!
	host.notify(host.resource.resource())!
}

pub fn (menu &CodeActionsMenu) prev_match_index() u64 {
	return if menu.selected_item > 0 { menu.selected_item - 1 } else { menu.actions.len() - 1 }
}

pub fn (menu &CodeActionsMenu) next_match_index() u64 {
	return if menu.selected_item + 1 < menu.actions.len() { menu.selected_item + 1 } else { 0 }
}

pub fn (menu &CodeActionsMenu) visible() bool { return !menu.actions.is_empty() }

pub fn (menu &CodeActionsMenu) origin() ContextMenuOrigin {
	if source := menu.deployed_from {
		return if source.kind == .quick_action_bar {
			ContextMenuOrigin{ kind: .quick_action_bar }
		} else {
			ContextMenuOrigin{ kind: .gutter_indicator, row: source.row }
		}
	}
	return ContextMenuOrigin{}
}

pub struct ActionMenuRow implements Owned, IClone {
pub:
	item_ix         u64
	label           string
	inset           bool = true
	selected        bool
	overflow_x      bool = true
	min_width       f32  = 220
	max_width       f32  = 540
	overflow_hidden bool = true
	text_ellipsis   bool = true
	text_ui         bool
	text_accent     bool
}

pub fn (row &ActionMenuRow) click(host &ActionHost) ! {
	host.stop_propagation(host.resource.resource())!
	mut result := host.confirm_code_action(host.resource.resource(), row.item_ix)!
	defer { result.drop() }
	if result.tasks.len > 0 { host.detach_and_log_err(host.resource.resource(), &result.tasks[0])! }
}

pub struct ActionMenuView implements Owned, Drop {
	actions          CodeActionContents
	selected_item    u64
	quick_action_bar bool
pub:
	id              string = 'code_actions_menu'
	popover         bool   = true
	occlude         bool   = true
	max_height      f32
	scroll_handle   ActionHandle
	width_from_item ?u64
	infer_sizing    bool = true
}

pub fn (mut view ActionMenuView) drop() {
	view.actions.drop()
	view.scroll_handle.drop()
	unsafe { view.id.free() }
}

pub fn (view &ActionMenuView) item_count() u64 { return view.actions.len() }

pub fn (view &ActionMenuView) rows(range &ByteRange) []ActionMenuRow {
	mut rows := []ActionMenuRow{}
	if range.start < 0 || range.end < range.start { return rows }
	mut index := u64(range.start)
	for index < u64(range.end) && index < view.actions.len() {
		mut item := view.actions.get(index) or { break }
		label := item.menu_label()
		item.drop()
		selected := index == view.selected_item
		rows << ActionMenuRow{ item_ix: index, label: label, selected: selected, text_ui: view.quick_action_bar, text_accent: selected }
		index++
	}
	return rows
}

fn action_char_count(text &string) u64 {
	mut count := u64(0)
	for index in 0 .. text.len { if (*text)[index] & 0xc0 != 0x80 { count++ } }
	return count
}

pub fn (menu &CodeActionsMenu) render(max_height_in_lines u32, line_height f32) ActionMenuView {
	mut width_from_item := ?u64(none)
	mut width := u64(0)
	mut index := u64(0)
	for index < menu.actions.len() {
		mut item := menu.actions.get(index) or { break }
		label := if item.kind == .debug_scenario { item.menu_label() } else { item.label() }
		length := action_char_count(&label)
		// Iterator::max_by_key returns the last element when keys are equal.
		if width_from_item == none || length >= width {
			width = length
			width_from_item = index
		}
		item.drop()
		index++
	}
	return ActionMenuView{
		actions:          menu.actions.clone()
		selected_item:    menu.selected_item
		quick_action_bar: menu.origin().kind == .quick_action_bar
		max_height:       f32(max_height_in_lines) * line_height
		scroll_handle:    menu.scroll_handle.clone()
		width_from_item:  width_from_item
	}
}

pub struct ActionAsideView implements Owned, IClone {
pub:
	popover    bool = true
	label      string
	id         string = 'code_actions_menu_extended'
	padding_x  f32    = 8
	max_width  f32
	max_height f32
	occlude    bool = true
}

pub struct ActionAsideResult implements Owned, IClone {
pub:
	present bool
	view    ActionAsideView
}

pub fn (menu &CodeActionsMenu) render_aside(max_size ActionSize, host &ActionHost) !ActionAsideResult {
	mut item := menu.actions.get(menu.selected_item) or { return ActionAsideResult{} }
	defer { item.drop() }
	label := item.menu_label()
	ellipsis := '…'
	if !host.should_truncate(host.resource.resource(), &label, 540, &ellipsis, .end)! {
		return ActionAsideResult{}
	}
	return ActionAsideResult{ present: true, view: ActionAsideView{ label: label, max_width: max_size.width, max_height: max_size.height } }
}
