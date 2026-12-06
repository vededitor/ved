module debuggerbreakpointlist

import os
import sync.arc

pub fn (entry &BreakpointEntry) id() string {
	return match entry.kind {
		LineBreakpoint {
			'source-breakpoint-control-strip-"${entry.kind.breakpoint.path.get().value}":${entry.kind.breakpoint.row}'
		}
		ExceptionBreakpoint { 'exception-breakpoint-control-strip--${entry.kind.id}' }
		DataBreakpoint { 'data-breakpoint-control-strip--${entry.kind.id}' }
	}
}

pub fn (entry &BreakpointEntry) has_log() bool {
	if entry.kind is LineBreakpoint { return entry.kind.breakpoint.message != none }
	return false
}

pub fn (entry &BreakpointEntry) has_condition() bool {
	if entry.kind is LineBreakpoint { return entry.kind.breakpoint.condition != none }
	// We don't support conditions on exception/data breakpoints
	return false
}

pub fn (entry &BreakpointEntry) has_hit_condition() bool {
	if entry.kind is LineBreakpoint { return entry.kind.breakpoint.hit_condition != none }
	return false
}

pub fn (strip &BreakpointOptionsStrip) is_toggled(mode ActiveBreakpointStripMode) bool {
	return strip.selected && strip.strip_mode == ?ActiveBreakpointStripMode(mode)
}

pub fn (strip &BreakpointOptionsStrip) on_click_callback(mode ActiveBreakpointStripMode) Click {
	return Click{ kind: .property, weak: strip.breakpoint.weak.clone(), index: strip.index, mode: mode }
}

pub fn (click &Click) invoke(mut list BreakpointList, mut cx UiContext, mut host Host) ! {
	owner := click.weak.upgrade() or { return }
	if owner.get().id != list.identity.get().id { return }
	match click.kind {
		.select { list.select_ix(click.index, mut cx) }
		.navigate {
			list.select_ix(click.index, mut cx)
			if click.paths.len > 0 { list.go_to_line_breakpoint(click.paths[0].clone(), click.row) }
		}
		.toggle_line {
			if click.paths.len > 0 {
				list.edit_line_breakpoint(click.paths[0].clone(), click.row, .invert_state, '', mut host)!
			}
		}
		.toggle_data { list.toggle_data_breakpoint(&click.id, mut host)! }
		.toggle_exception { list.toggle_exception_breakpoint(&click.id, mut cx, mut host)! }
		.property {
			if list.strip_mode != ?ActiveBreakpointStripMode(click.mode) {
				list.set_active_breakpoint_property(click.mode)
			} else if list.selected_ix == ?int(click.index) {
				list.strip_mode = none
			} else {
				cx.propagations++
			}
		}
		.stop_propagation {}
		.ignore_mouse_down {}
	}
}

pub fn (strip &BreakpointOptionsStrip) add_focus_styles(kind ActiveBreakpointStripMode, available bool, focused bool) []string {
	// Avoid layout shifts in case there's no colored border
	mut styles := ['border_1', 'rounded_sm']
	if strip.selected && strip.strip_mode == ?ActiveBreakpointStripMode(kind) {
		if focused {
			styles << 'bg:editor_background'
			styles << 'border:focused'
		} else {
			styles << 'border:default'
		}
	} else if !available {
		styles << 'border:transparent'
	}
	return styles
}

pub fn (strip &BreakpointOptionsStrip) render(focused bool) Ui {
	mut children := []Ui{}
	for mode in [ActiveBreakpointStripMode.log, .condition, .hit_condition] {
		has := match mode {
			.log { strip.breakpoint.has_log() }
			.condition { strip.breakpoint.has_condition() }
			.hit_condition { strip.breakpoint.has_hit_condition() }
		}
		if !has && !strip.selected { continue }
		available := match mode {
			.log { strip.props.has(.log) }
			.condition { strip.props.has(.condition) }
			.hit_condition { strip.props.has(.hit_condition) }
		}
		label := match mode {
			.log { 'Set Log Message' }
			.condition { 'Set Condition' }
			.hit_condition { 'Set Hit Condition' }
		}
		meta := match mode {
			.log { 'Set log message to display (instead of stopping) when a breakpoint is hit.' }
			.condition {
				'Set condition to evaluate when a breakpoint is hit. Program execution will stop only when the condition is met.'
			}
			.hit_condition {
				'Set expression that controls how many hits of the breakpoint are ignored.'
			}
		}
		icon := match mode {
			.log { 'Notepad' }
			.condition { 'SplitAlt' }
			.hit_condition { 'ArrowDown10' }
		}
		suffix := match mode {
			.log { 'log-toggle' }
			.condition { 'condition-toggle' }
			.hit_condition { 'hit-condition-toggle' }
		}
		children << Ui{ kind: 'div', styles: strip.add_focus_styles(mode, available, focused), children: [Ui{ kind: 'icon_button', id: '${strip.breakpoint.id()}-${suffix}', icon: icon, color: if has {
			'Default'
		} else {
			'Muted'
		}, styles: ['Square', 'Small', if has && strip.is_toggled(mode) {
			'Filled'
		} else {
			'Subtle'
		}], disabled: !available, selected: strip.is_toggled(mode), indicator: has, clicks: [strip.on_click_callback(mode)], tooltip: label, meta: meta }] }
	}
	return Ui{ kind: 'h_flex', styles: ['gap_px', 'justify_end'], children: children }
}

pub fn (line &LineBreakpoint) render(props SupportedBreakpointProperties, mode ?ActiveBreakpointStripMode, ix int, selected bool, focused bool, weak arc.Weak[Resource]) Ui {
	dir := line.dir or { '' }
	key := '${dir}/${line.name}:${line.line}'
	enabled := line.breakpoint.state == .enabled
	mut labels := [Ui{ kind: 'label', label: '${line.name}:${line.line}', styles: [
		'Small',
		'UiLabel',
	] }]
	if parent := line.dir {
		labels << Ui{ kind: 'label', label: parent.clone(), color: 'Muted', styles: [
			'Small',
			'UiLabel',
			'truncate',
		] }
	}
	strip := BreakpointOptionsStrip{ props: props, breakpoint: BreakpointEntry{ kind: line.clone(), weak: weak.clone() }, selected: selected, strip_mode: mode, index: ix }
	return Ui{ kind: 'list_item', id: 'breakpoint-ui-item-${key}', selected: selected, styles: ['inset'], clicks: [
		Click{ kind: .select, weak: weak.clone(), index: ix },
		Click{ kind: .stop_propagation, weak: weak.clone() },
	], children: [
		Ui{ kind: 'indicator', id: 'breakpoint-ui-toggle-${key}', icon: if enabled {
			'DebugBreakpoint'
		} else {
			'DebugDisabledBreakpoint'
		}, color: 'Debugger', styles: ['XSmall'], tooltip: if enabled {
			'Disable Breakpoint'
		} else {
			'Enable Breakpoint'
		}, clicks: [Click{ kind: .toggle_line, weak: weak.clone(), paths: [line.breakpoint.path.clone()], row: line.breakpoint.row },
			Click{ kind: .ignore_mouse_down, weak: weak.clone() }] },
		Ui{ kind: 'h_flex', id: 'breakpoint-ui-on-click-go-to-line-${key}', styles: ['w_full',
			'gap_1', 'min_h:26px', 'justify_between'], clicks: [Click{ kind: .navigate, weak: weak.clone(), index: ix, paths: [line.breakpoint.path.clone()], row: line.breakpoint.row }], children: [Ui{ kind: 'h_flex', id: 'label-container', styles: ['gap_0p5'], tooltip: if line.dir != none {
			'Worktree parent path: ${dir}'
		} else {
			''
		}, children: labels }, strip.render(focused)] },
	] }
}

pub fn (data &DataBreakpoint) render(props SupportedBreakpointProperties, mode ?ActiveBreakpointStripMode, ix int, selected bool, focused bool, weak arc.Weak[Resource]) Ui {
	strip := BreakpointOptionsStrip{ props: props, breakpoint: BreakpointEntry{ kind: data.clone(), weak: weak.clone() }, selected: selected, strip_mode: mode, index: ix }
	return Ui{ kind: 'list_item', id: 'data-breakpoint-ui-item-${data.id}', selected: selected, styles: ['inset'], children: [
		Ui{ kind: 'indicator', id: 'data-breakpoint-ui-item-${data.id}-click-handler', icon: 'Binary', color: if data.enabled {
			'Debugger'
		} else {
			'Muted'
		}, styles: ['Small'], tooltip: if data.enabled {
			'Disable Data Breakpoint'
		} else {
			'Enable Data Breakpoint'
		}, clicks: [Click{ kind: .toggle_data, weak: weak.clone(), id: data.id.clone() }] },
		Ui{ kind: 'h_flex', styles: ['w_full', 'gap_1', 'min_h:26px', 'justify_between'], children: [Ui{ kind: 'v_flex', id: 'data-breakpoint-label-${ix}', styles: [
			'py_1',
			'gap_1',
			'justify_center',
		], children: [Ui{ kind: 'label', label: data.label.clone(), styles: ['Small', 'UiLabel'] }] },
			strip.render(focused)] },
	] }
}

pub fn (exception &ExceptionBreakpoint) render(props SupportedBreakpointProperties, mode ?ActiveBreakpointStripMode, ix int, selected bool, focused bool, weak arc.Weak[Resource]) Ui {
	strip := BreakpointOptionsStrip{ props: props, breakpoint: BreakpointEntry{ kind: exception.clone(), weak: weak.clone() }, selected: selected, strip_mode: mode, index: ix }
	return Ui{ kind: 'list_item', id: 'exception-breakpoint-ui-item-${exception.id}', selected: selected, styles: ['inset'], clicks: [
		Click{ kind: .select, weak: weak.clone(), index: ix },
		Click{ kind: .stop_propagation, weak: weak.clone() },
	], children: [
		Ui{ kind: 'indicator', id: 'exception-breakpoint-ui-item-${exception.id}-click-handler', icon: 'Flame', color: if exception.enabled {
			'Debugger'
		} else {
			'Muted'
		}, styles: ['Small'], tooltip: if exception.enabled {
			'Disable Exception Breakpoint'
		} else {
			'Enable Exception Breakpoint'
		}, clicks: [Click{ kind: .toggle_exception, weak: weak.clone(), id: exception.id.clone() }] },
		Ui{ kind: 'h_flex', styles: ['w_full', 'gap_1', 'min_h:26px', 'justify_between'], children: [Ui{ kind: 'v_flex', id: 'exception-breakpoint-label-${ix}', styles: [
			'py_1',
			'gap_1',
			'justify_center',
		], tooltip: exception.description or { '' }, children: [Ui{ kind: 'label', label: exception.label.clone(), styles: [
			'Small',
			'UiLabel',
		] }] }, strip.render(focused)] },
	] }
}

pub fn (entry &BreakpointEntry) render(mode ?ActiveBreakpointStripMode, props SupportedBreakpointProperties, ix int, selected bool, focused bool) Ui {
	return match entry.kind {
		LineBreakpoint { entry.kind.render(props, mode, ix, selected, focused, entry.weak.clone()) }
		ExceptionBreakpoint {
			entry.kind.render(props.for_exception_breakpoints(), mode, ix, selected, focused, entry.weak.clone())
		}
		DataBreakpoint {
			entry.kind.render(props.for_data_breakpoints(), mode, ix, selected, focused, entry.weak.clone())
		}
	}
}

pub fn (list &BreakpointList) render_list(props SupportedBreakpointProperties, focused bool, first int, last int) Ui {
	mut entries := []Ui{}
	for i in first .. last {
		if i >= 0 && i < list.breakpoints.len {
			entries << list.breakpoints[i].render(list.strip_mode, props, i, list.selected_ix == ?int(i), focused)
		}
	}
	return Ui{ kind: 'uniform_list', id: 'breakpoint-list', index: list.max_width_index or { -1 }, styles: [
		'horizontal:Unconstrained',
		'track_scroll',
		'flex_1',
	], children: entries }
}

pub fn (list &BreakpointList) render_control_strip() Ui {
	selection := list.selection_kind()
	mut toggle_label := ''
	mut toggle_meta := ''
	mut remove_meta := ''
	mut source := false
	if state := selection {
		toggle_label = if state.enabled { 'Disable Breakpoint' } else { 'Enable Breakpoint' }
		toggle_meta = if state.enabled {
			'Disable a breakpoint without removing it from the list'
		} else {
			'Re-enable a breakpoint'
		}
		remove_meta = match state.kind {
			.source { 'Remove breakpoint from a breakpoint list' }
			.exception { 'Exception Breakpoints cannot be removed from the breakpoint list' }
			.data { 'Remove data breakpoint from a breakpoint list' }
		}
		source = state.kind == .source
	}
	return Ui{ kind: 'h_flex', children: [
		Ui{ kind: 'icon_button', id: 'disable-breakpoint-breakpoint-list', icon: 'DebugDisabledBreakpoint', styles: [
			'Small',
			'focus_list_before_dispatch',
		], disabled: selection == none, tooltip: toggle_label, meta: toggle_meta, actions: [.toggle_enable] },
		Ui{ kind: 'icon_button', id: 'remove-breakpoint-breakpoint-list', icon: 'Trash', styles: [
			'Small',
			'focus_list_before_dispatch',
		], disabled: !source, tooltip: 'Remove Breakpoint', meta: remove_meta, actions: [.unset] },
	] }
}

pub fn (mut list BreakpointList) render(snapshot &Snapshot, cx &UiContext) Ui {
	list.breakpoints = []
	for group in snapshot.groups {
		mut order := []int{}
		for i in 0 .. group.breakpoints.len { order << i }
		for i in 1 .. order.len {
			mut j := i
			for j > 0 && group.breakpoints[order[j]].row < group.breakpoints[order[j - 1]].row {
				order[j], order[j - 1] = order[j - 1], order[j]
				j--
			}
		}
		for index in order {
			bp := &group.breakpoints[index]
			assert group.path == bp.path.get().value
			name := os.file_name(bp.path.get().value)
			if name.len == 0 || name == '.' || name == '/' { continue }
			relative := if group.worktree_visible {
				if snapshot.visible_worktrees > 1 {
					os.join_path(group.worktree_root, group.relative_path)
				} else {
					group.relative_path.clone()
				}
			} else {
				bp.path.get().value.clone()
			}
			parent := os.dir(relative)
			line := LineBreakpoint{ name: name, dir: if parent == '.' {
				none
			} else {
				?string(parent)
			}, line: bp.row + 1, breakpoint: bp.clone() }
			list.breakpoints << BreakpointEntry{ kind: line, weak: list.identity.downgrade() }
		}
	}
	if list.session.len > 0 {
		for data in snapshot.data {
			list.breakpoints << BreakpointEntry{ kind: data.clone(), weak: list.identity.downgrade() }
		}
		for exception in snapshot.exceptions {
			list.breakpoints << BreakpointEntry{ kind: exception.clone(), weak: list.identity.downgrade() }
		}
	}
	list.max_width_index = none
	mut largest := f32(-1)
	for i in 0 .. list.breakpoints.len {
		entry := &list.breakpoints[i]
		length := match entry.kind {
			LineBreakpoint {
				parent := entry.kind.dir or { '' }
				'${entry.kind.name}:${entry.kind.line}'.len + parent.len
			}
			DataBreakpoint { entry.kind.label.len }
			ExceptionBreakpoint { entry.kind.label.len }
		}
		width := f32(length) * snapshot.text_pixels
		if width >= largest {
			largest = width
			list.max_width_index = i
		}
	}
	props := if snapshot.capabilities.len > 0 {
		properties_from_capabilities(&snapshot.capabilities[0])
	} else {
		SupportedBreakpointProperties.log | .condition | .hit_condition | .exception_filter_options
	}
	mut children := [list.render_list(props, cx.list_focused, 0, list.breakpoints.len)]
	if list.strip_mode != none {
		children << Ui{ kind: 'divider', color: 'Border', styles: ['horizontal'] }
		children << Ui{ kind: 'h_flex', styles: ['p_1', 'rounded_sm', 'bg:editor_background', 'border_1',
			if cx.input_focused {
				if list.input_read_only { 'border:disabled' } else { 'border:transparent' }
			} else {
				''
			}], children: [Ui{ kind: 'editor', label: list.input_text.clone(), tooltip: list.input_placeholder.clone(), disabled: list.input_read_only }] }
	}
	return Ui{ kind: 'v_flex', id: 'breakpoint-list', actions: [.select_next, .select_previous,
		.select_first, .select_last, .dismiss, .confirm, .toggle_enable, .unset, .next_property,
		.previous_property], styles: ['key_context:BreakpointList', 'track_focus', 'size_full',
		'pt_1', 'scrollbars:Both', 'track_along:Both,panel_background', 'tracked_entity'], children: children }
}
