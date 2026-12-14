// SPDX-License-Identifier: GPL-3.0-or-later
module mousecontextmenu

import sync.arc

pub struct Point {
pub:
	x f32
	y f32
}

pub struct DisplayPoint {
pub:
	row    int
	column int
}

pub struct DisplayRange {
pub:
	start DisplayPoint
	end   DisplayPoint
}

pub struct Selections implements IClone {
pub:
	disjoint []DisplayRange
	pending  ?DisplayRange
	newest   DisplayRange
}

pub enum PositionKind {
	screen
	editor
}

pub struct MenuPosition {
pub:
	/// When the editor is scrolled, the context menu stays on the exact
	/// same position on the screen, never disappearing.
	screen Point
	/// When the editor is scrolled, the context menu follows the position it is associated with.
	/// Disappears when the position is no longer visible.
	kind   PositionKind
	source u64
	offset Point
}

pub struct Lease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct Resource implements IClone {
	owner arc.Arc[Lease]
}

pub fn resource(id u64, release fn (u64)) Resource { return Resource{arc.new(Lease{id, release})} }

pub fn (r &Resource) id() u64 { return r.owner.get().id }

pub struct MouseContextMenu implements IClone {
pub:
	position                 MenuPosition
	context_menu             Resource
	selection_init           DisplayRange
	dismiss_subscription     Resource
	cursor_move_subscription Resource
}

pub fn (menu &MouseContextMenu) str() string {
	return 'MouseContextMenu { position: ${menu.position}, context_menu: ${menu.context_menu.id()} }'
}

pub enum Event {
	other
	local_selections_changed
	remote_selections_changed
}

pub enum SubscriptionKind {
	dismiss
	cursor_move
}

pub struct Snapshot implements IClone {
pub:
	last_origin        ?Point
	gutter_width       f32
	em_width           f32
	line_height        f32
	selections         Selections
	has_reveal_target  bool
	has_selections     bool
	has_git_repo       bool
	evaluate_selection bool
	run_to_cursor      bool
	format_selections  bool
	disable_ai         bool
	markdown           bool
	svg                bool
	reveal_label       string
}

pub struct MenuItem implements IClone {
pub:
	label     string
	action    string
	separator bool
	disabled  bool
}

pub struct MenuPresentation {
pub:
	items                []MenuItem
	focus                ?u64
	on_blur_subscription bool = true
}

// GPUI and editor services remain typed missing-module adapters. The host must
// retain each consumed Resource for its callback/subscription lifetime and route
// callbacks through dismiss/on_selection_changed, never through a raw pointer.
pub interface Runtime {
mut:
	is_editor_focused() bool
	focus_editor()
	snapshot() !Snapshot
	source_anchor(point DisplayPoint) u64
	pixel_point(source u64) ?Point
	focused() ?u64
	menu_contains_focused(menu &Resource) bool
	focus_menu_after_two_frames(menu Resource)
	subscribe(menu &Resource, kind SubscriptionKind) !Resource
	build_menu(presentation MenuPresentation) !Resource
	custom_menu(point DisplayPoint) !OptionalResource
	move_cursor_without_scroll(point DisplayPoint)
	notify()
}

pub struct Editor {
pub:
	full_mode       bool = true
	has_project     bool
	has_custom_menu bool
pub mut:
	menu []MouseContextMenu
}

pub fn pinned_to_editor(source u64, position Point, context_menu Resource, snapshot &Snapshot,
	mut runtime Runtime) !OptionalMenu {
	origin := snapshot.last_origin or { return OptionalMenu{} }
	source_position := runtime.pixel_point(source) or { return OptionalMenu{} }
	menu_position := MenuPosition{
		kind:   .editor
		source: source
		offset: Point{position.x - source_position.x - origin.x - snapshot.gutter_width, position.y - source_position.y - origin.y}
	}
	created := new(menu_position, context_menu, snapshot.selections.newest, mut runtime)!
	return OptionalMenu{[created]}
}

pub fn new(position MenuPosition, context_menu Resource, selection_init DisplayRange,
	mut runtime Runtime) !MouseContextMenu {
	// Since `ContextMenu` is rendered in a deferred fashion its focus
	// handle is not linked to the Editor's until after the deferred draw
	// callback runs.
	// We need to wait for that to happen before focusing it, so that
	// calling `contains_focused` on the editor's focus handle returns
	// `true` when the `ContextMenu` is focused.
	runtime.focus_menu_after_two_frames(context_menu.clone())
	dismiss_subscription := runtime.subscribe(&context_menu, .dismiss)!
	cursor := runtime.subscribe(&context_menu, .cursor_move)!
	return MouseContextMenu{position, context_menu, selection_init, dismiss_subscription, cursor}
}

pub fn dismiss(mut editor Editor, mut runtime Runtime) {
	if editor.menu.len > 0 {
		restore_focus := runtime.menu_contains_focused(&editor.menu[0].context_menu)
		editor.menu.clear()
		if restore_focus { runtime.focus_editor() }
	}
}

pub fn on_selection_changed(mut editor Editor, event Event, newest DisplayRange, mut runtime Runtime) {
	if event != .local_selections_changed { return }
	if editor.menu.len > 0 {
		if newest == editor.menu[0].selection_init { return }
	}
	dismiss(mut editor, mut runtime)
}

pub fn display_ranges(selections &Selections) []DisplayRange {
	mut ranges := selections.disjoint.clone()
	if pending := selections.pending { ranges << pending }
	return ranges
}

fn point_less(a DisplayPoint, b DisplayPoint) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

fn contains(range DisplayRange, point DisplayPoint) bool {
	return !point_less(point, range.start) && point_less(point, range.end)
}

fn action(label string, name string, disabled bool) MenuItem {
	return MenuItem{ label: label, action: name, disabled: disabled }
}

fn separator() MenuItem { return MenuItem{ separator: true } }

pub fn default_items(snapshot &Snapshot) []MenuItem {
	mut items := []MenuItem{}
	if snapshot.run_to_cursor { items << action('Run to Cursor', 'RunToCursor', false) }
	if snapshot.evaluate_selection && snapshot.has_selections {
		items << action('Evaluate Selection', 'EvaluateSelectedText', false)
	}
	if snapshot.run_to_cursor || (snapshot.evaluate_selection && snapshot.has_selections) {
		items << separator()
	}
	items << action('Go to Definition', 'GoToDefinition', false)
	items << action('Go to Declaration', 'GoToDeclaration', false)
	items << action('Go to Type Definition', 'GoToTypeDefinition', false)
	items << action('Go to Implementation', 'GoToImplementation', false)
	items << action('Find All References', 'FindAllReferences', false)
	items << action('Show Incoming Calls', 'ShowIncomingCalls', false)
	items << action('Show Outgoing Calls', 'ShowOutgoingCalls', false)
	items << separator()
	items << action('Rename Symbol', 'Rename', false)
	items << action('Format Buffer', 'Format', false)
	if snapshot.format_selections {
		items << action('Format Selections', 'FormatSelections', false)
	}
	items << action('Show Code Actions', 'ToggleCodeActions(deployed_from:None,quick_launch:false)', false)
	if !snapshot.disable_ai && snapshot.has_selections {
		items << action('Add to Agent Thread', 'AddSelectionToThread', false)
	}
	items << separator()
	items << action('Cut', 'Cut', false)
	items << action('Copy', 'Copy', false)
	items << action('Copy and Trim', 'CopyAndTrim', false)
	items << action('Paste', 'Paste', false)
	items << separator()
	items << action(snapshot.reveal_label.clone(), 'RevealInFileManager', !snapshot.has_reveal_target)
	if snapshot.markdown { items << action('Open Markdown Preview', 'OpenMarkdownPreview', false) }
	if snapshot.svg { items << action('Open SVG Preview', 'OpenSvgPreview', false) }
	items << action('Open in Terminal', 'OpenInTerminal', !snapshot.has_reveal_target)
	items << action('Copy Permalink to Line', 'CopyPermalinkToLine', !snapshot.has_git_repo)
	items << action('View File History', 'FileHistory', !snapshot.has_git_repo)
	return items.clone()
}

pub fn deploy_context_menu(mut editor Editor, position ?Point, point DisplayPoint, mut runtime Runtime) ! {
	if !runtime.is_editor_focused() { runtime.focus_editor() }
	source := runtime.source_anchor(point)
	mut context_menu := []Resource{}
	if editor.has_custom_menu {
		custom := runtime.custom_menu(point)!
		context_menu = custom.values.clone()
		if context_menu.len == 0 { return }
	} else {
		// Don't show context menu for inline editors (only applies to default menu)
		if !editor.full_mode { return }
		// Don't show the context menu if there isn't a project associated with this editor
		if !editor.has_project { return }
		initial_snapshot := runtime.snapshot()!
		ranges := display_ranges(&initial_snapshot.selections)
		mut in_selection := false
		for range in ranges {
			if contains(range, point) {
				in_selection = true
				break
			}
		}
		if !in_selection {
			// Move the cursor to the clicked location so that dispatched actions make sense
			runtime.move_cursor_without_scroll(point)
		}
		menu_snapshot := runtime.snapshot()!
		menu_items := default_items(&menu_snapshot)
		focus := runtime.focused()
		presentation := MenuPresentation{menu_items, focus, true}
		context_menu << runtime.build_menu(presentation)!
	}
	if context_menu.len == 0 { return }
	menu_handle := context_menu[0].clone()
	snapshot := runtime.snapshot()!
	if pixel_position := position {
		pinned := pinned_to_editor(source, pixel_position, menu_handle, &snapshot, mut runtime)!
		editor.menu = pinned.values.clone()
	} else {
		menu_position := MenuPosition{ kind: .editor, source: source, offset: Point{snapshot.em_width, snapshot.line_height} }
		created := new(menu_position, menu_handle, snapshot.selections.newest, mut runtime)!
		editor.menu = [created]
	}
	runtime.notify()
}

pub struct OptionalResource {
pub:
	values []Resource
}

pub struct OptionalMenu {
pub:
	values []MouseContextMenu
}
