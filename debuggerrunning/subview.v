// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerrunning

import sync.arc

pub fn new_subview(focus arc.Arc[debuggerrunning.Resource], inner arc.Arc[debuggerrunning.Resource], kind PaneKind, running arc.Weak[debuggerrunning.Resource], pane arc.Weak[debuggerrunning.Resource]) SubView {
	return SubView{ item_focus: focus, inner: inner, kind: kind, running: running, host_pane: pane }
}

pub fn stack_frame_subview(list arc.Arc[debuggerrunning.Resource], running arc.Weak[debuggerrunning.Resource], pane arc.Weak[debuggerrunning.Resource], host &Host) SubView {
	weak := list.downgrade()
	mut view := new_subview(host.focus_handle(list.get()), list, .frames, running, pane)
	view.with_actions(ActionBuilder{ callback: render_control_actions, captures: [weak] })
	return view
}

pub fn console_subview(console arc.Arc[debuggerrunning.Resource], running arc.Weak[debuggerrunning.Resource], pane arc.Weak[debuggerrunning.Resource], host &Host) SubView {
	weak := console.downgrade()
	mut view := new_subview(host.focus_handle(console.get()), console, .console, running, pane)
	view.with_indicator(Indicator{ callback: console_indicator, captures: [weak] })
	return view
}

pub fn breakpoint_subview(list arc.Arc[debuggerrunning.Resource], running arc.Weak[debuggerrunning.Resource], pane arc.Weak[debuggerrunning.Resource], host &Host) SubView {
	weak := list.downgrade()
	mut view := new_subview(host.focus_handle(list.get()), list, .breakpoints, running, pane)
	view.with_actions(ActionBuilder{ callback: render_control_actions, captures: [weak] })
	return view
}

fn render_control_actions(mut callback ActionBuilder, host &Host) Element {
	if callback.captures.len == 0 { return Element{} }
	if owner := callback.captures[0].upgrade() {
		defer { drop_owned(owner) }
		return host.control_strip(owner.get())
	}
	return Element{}
}

fn console_indicator(callback &Indicator, host &Host) bool {
	if callback.captures.len == 0 { return false }
	if owner := callback.captures[0].upgrade() {
		result := host.console_indicator(owner.get())
		drop_owned(owner)
		return result
	}
	return false
}

pub fn (view &SubView) view_kind() PaneKind { return view.kind }

pub fn (mut view SubView) with_indicator(indicator Indicator) { view.indicator = indicator }

pub fn (mut view SubView) with_actions(actions ActionBuilder) { view.actions = [actions] }

pub fn (mut view SubView) set_host_pane(pane arc.Weak[debuggerrunning.Resource]) {
	view.host_pane = pane
}

pub fn (view &SubView) focus_handle() arc.Arc[debuggerrunning.Resource] {
	return view.item_focus.clone()
}

/// This is used to serialize debugger pane layouts
/// A SharedString gets converted to a enum and back during serialization/deserialization.
pub fn (view &SubView) tab_content_text(_ uint) string { return view.kind.label() }

pub fn (view &SubView) tab_tooltip_text() OptionalText { return some_text(view.kind.tooltip()) }

pub fn (view &SubView) tab_content(params TabContentParams, host &Host) Element {
	label := Element{ kind: .label, text: view.kind.label(), style: Style{ small: true, text_color: params.color, ui_label_line_height: true } }
	if !params.selected && view.indicator.callback(&view.indicator, host) {
		return Element{
			kind:     .horizontal
			style:    Style{ justify_between: true, gap_2: true }
			children: [
				Element{ kind: .indicator },
				label,
			]
		}
	}
	return label
}

pub fn (view &SubView) handle_drop(active &PaneSnapshot, dropped &Dropped, window &Window, host &Host) bool {
	if dropped.tabs.len == 0 { return true }
	tab := &dropped.tabs[0]
	this_pane := view.host_pane.upgrade() or { return true }
	if !tab.is_subview {
		drop_owned(this_pane)
		return true
	}
	direction := active.drag_split_direction or {
		drop_owned(this_pane)
		return false
	}
	// Source pane may be the one currently updated, so defer the move.
	host.defer_split(DropSplitJob{ running: view.running.clone(), this_pane: this_pane, source: tab.pane.clone(), item_id: tab.item_id, direction: direction }, window)
	return true
}

pub fn (view &SubView) as_searchable(host &Host) []arc.Arc[debuggerrunning.Resource] {
	if view.kind != .terminal { return []arc.Arc[debuggerrunning.Resource]{} }
	return host.terminal_view(view.inner.get())
}

pub fn (view &SubView) render(window &Window, host &Host) Element {
	return Element{
		kind:    .vertical
		id:      'subview-container-${view.kind.label()}'
		style:   Style{
			full:         true
			border_1:     true
			border_color: if host.contains_focus(view.item_focus.get(), window) {
				Color.focused_border
			} else {
				Color.none
			}
		}
		native:  [view.inner.clone()]
		actions: [UiAction{ kind: .hover }]
	}
}

pub fn (mut view SubView) on_hover(hovered bool, host &Host) {
	view.hovered = hovered
	host.notify()
}

pub fn (mut view SubView) render_actions(host &Host) Element {
	if view.actions.len == 0 { return Element{} }
	return view.actions[0].callback(mut view.actions[0], host)
}

pub fn (job DropSplitJob) run(window &Window, host &Host) {
	defer { drop_owned(job) }
	new_pane := host.split_running(&job.running, SplitRequest{ pane: job.this_pane.clone(), direction: job.direction }, window, host) or {
		message := err.msg()
		host.log_error(&message)
		return
	}
	snapshot := host.pane_snapshot(new_pane.get())
	index := snapshot.active_index or { 0 }
	host.move_item(job.source.get(), new_pane.get(), job.item_id, index, true, window)
	drop_owned(new_pane)
}

pub fn (request SplitRequest) apply(mut running RunningState, window &Window, host &Host) !arc.Arc[debuggerrunning.Resource] {
	defer { drop_owned(request) }
	project := running.project.upgrade() or { return error('Debugger project has been dropped') }
	pane := new_debugger_pane(running.workspace.clone(), project, running.owner.downgrade(), window, host)
	running.subscribe_pane(&pane, window, host)
	host.group_split(running.panes.get(), request.pane.get(), pane.get(), request.direction)
	return pane
}

pub fn empty_terminal(window &Window, host &Host) DebugTerminal {
	focus := host.new_focus()
	subscription := host.subscribe_terminal_focus(focus.get(), window)
	return DebugTerminal{ focus: focus, subscriptions: [subscription] }
}

pub fn (terminal &DebugTerminal) on_focus(window &Window, host &Host) {
	if terminal.terminal.len > 0 {
		focus := host.focus_handle(terminal.terminal[0].get())
		host.focus(focus.get(), window)
		drop_owned(focus)
	}
}

pub fn (terminal &DebugTerminal) render() Element {
	return Element{ kind: .empty, focus: [terminal.focus.clone()], style: Style{ full: true, background: .editor_background }, native: terminal.terminal.clone() }
}

pub fn (terminal &DebugTerminal) focus_handle() arc.Arc[debuggerrunning.Resource] {
	return terminal.focus.clone()
}

pub fn (mut terminal DebugTerminal) install(view arc.Arc[debuggerrunning.Resource], host &Host) {
	terminal.terminal = [view]
	host.notify()
}
