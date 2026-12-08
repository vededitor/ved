module debugstackframes

import sync.arc

// Owning render models are consumed by the GPUI adapter. They retain every
// label, tooltip, interaction and conditional state from the source renderer.
pub struct EntryView {
pub:
	kind               EntryKind
	id                 string
	frame_id           u64
	index              int
	name               string
	name_color         string
	name_size          string = 'small'
	name_bold          bool
	source_label       ?string
	source_size        string = 'xsmall'
	source_color       string = 'muted'
	source_line_height string = 'ui-label'
	selected           bool
	stop_mouse_down    bool = true
	clickable          bool
	horizontal_scroll  bool
	restart            bool
	restart_id         string
	restart_icon       string = 'rotate-ccw'
	restart_tooltip    string = 'Restart Stack Frame'
	restart_style      string = 'hover-visible absolute right-2 overflow-hidden rounded-md border-1 selected-border background hover-ghost cursor-pointer'
	style              string = 'horizontal rounded-md justify-between full-width group-empty p-1'
	name_style         string = 'truncate gap-0.5'
	hover_style        string = 'element-hover cursor-pointer'
}

pub struct ControlStrip {
pub:
	id        string = 'filter-by-visible-worktree-stack-frame-list'
	icon      string = 'filter'
	icon_size string = 'small'
	tooltip   string
	action    string = 'ToggleUserFrames'
	toggled   bool
}

pub struct ListView {
pub:
	rows        []EntryView
	count       int
	alignment   string
	overdraw_px f32
	scroll_to   ?int
	virtualized bool   = true
	style       string = 'p-1 full-size'
}

pub struct RenderView {
pub:
	focus              arc.Arc[FocusHandle]
	list               ListView
	warning            ?string
	warning_style      string = 'warning-background bottom-border warning-border pl-1 gap-2'
	warning_icon       string = 'warning'
	warning_color      string = 'warning'
	warning_label_size string = 'small'
	actions            []string
	vertical_scrollbar bool = true
	full_size          bool = true
}

pub fn (list &StackFrameList) render_label_entry(frame &StackFrame) EntryView {
	return EntryView{ kind: .label, id: 'label-stack-frame', frame_id: frame.id, name: frame.name.clone(), name_bold: true, name_color: 'info' }
}

fn formatted_source(frame &StackFrame) ?string {
	source := source_snapshot(frame)
	mut result := ?string(none)
	if source.path != none {
		path := source.path.clone()
		result = '${path}:${frame.line}'
	} else if source.name != none {
		name := source.name.clone()
		result = '${name}:${frame.line}'
	}
	drop_owned(source)
	return result
}

pub fn (list &StackFrameList) render_normal_entry(ix int, frame &StackFrame) EntryView {
	selected := if value := list.selected_ix { value == ix } else { false }
	restart := list.session.get().supports_restart_frame && (frame.can_restart or { true })
	muted := frame.presentation_hint in [.subtle, .deemphasize]
	return EntryView{
		kind:              .normal
		id:                'stack-frame'
		frame_id:          frame.id
		index:             ix
		name:              frame.name.clone()
		name_color:        if muted {
			'muted'
		} else {
			'default'
		}
		source_label:      formatted_source(frame)
		selected:          selected
		clickable:         true
		horizontal_scroll: true
		restart:           restart
		restart_id:        'restart-stack-frame'
	}
}

pub fn (list &StackFrameList) render_collapsed_entry(ix int, frames &[]StackFrame) EntryView {
	first := frames[0].clone()
	selected := if value := list.selected_ix { value == ix } else { false }
	source := source_snapshot(&first)
	mut suffix := ''
	if source.origin != none {
		origin := source.origin.clone()
		suffix = ': ${origin}'
	}
	drop_owned(source)

	view := EntryView{ kind: .collapsed, id: 'stack-frame', frame_id: first.id, index: ix, name: 'Show ${frames.len} more${suffix}', name_color: 'muted', selected: selected, clickable: true }
	drop_owned(first)
	drop_owned(suffix)
	return view
}

pub fn (list &StackFrameList) render_entry(visible_ix int) EntryView {
	ix := if list.list_filter == .all {
		visible_ix
	} else {
		list.filter_entries_indices[visible_ix]
	}
	entry := &list.entries[ix]
	return match entry.kind {
		.label { list.render_label_entry(&entry.frame) }
		.normal { list.render_normal_entry(ix, &entry.frame) }
		.collapsed { list.render_collapsed_entry(ix, &entry.frames) }
	}
}

pub fn (list &StackFrameList) render_list() ListView {
	mut rows := []EntryView{cap: list.list_state.count}
	for ix in 0 .. list.list_state.count { rows << list.render_entry(ix) }
	return ListView{ rows: rows, count: list.list_state.count, alignment: list.list_state.alignment.clone(), overdraw_px: list.list_state.overdraw_px, scroll_to: list.list_state.scroll_to }
}

pub fn (list &StackFrameList) render_control_strip() ControlStrip {
	return ControlStrip{
		tooltip: if list.list_filter == .all {
			'Show stack frames from your project'
		} else {
			'Show all stack frames'
		}
		toggled: list.list_filter == .only_user_frames
	}
}

pub fn (mut list StackFrameList) render() RenderView {
	warning := if text := list.error_message { ?string(text.clone()) } else { none }
	return RenderView{
		focus:   list.focus_handle()
		list:    list.render_list()
		warning: warning
		actions: [
			'SelectNext',
			'SelectPrevious',
			'SelectFirst',
			'SelectLast',
			'Confirm',
		]
	}
}

pub fn (list &StackFrameList) focus_handle() arc.Arc[FocusHandle] { return list.focus.clone() }
