// SPDX-License-Identifier: GPL-3.0-or-later
module tabularheader

import modules.ui.buttonlike as ui
import sync.arc

pub struct Theme implements Copy {
pub:
	editor_background ui.Hsla
	border_variant    ui.Hsla
}

pub struct RenderedMatch implements Owned {
pub:
	kind                 ListEntryKind
	id                   string
	index                int
	label                string
	positions            []int
	label_size           ui.LabelSize
	label_color          ui.Color
	count                string
	tooltip              string
	selected             bool
	disabled             bool
	inset                bool
	sparse_spacing       bool
	single_line          bool
	truncate             bool
	check_icon           string
	check_icon_size      ui.IconSize
	check_visible        bool
	check_color          ui.Color
	start_slot_flex_none bool
	padding_x_rem        f32
	padding_top_rem      f32
	padding_bottom_rem   f32
	border_top           f32
	border_color         ui.Hsla
}

pub fn (delegate &ColumnFilterDelegate) render_match(index int, selected bool, theme &Theme) ?RenderedMatch {
	if index < 0 || index >= delegate.filtered.len { return none }
	entry := &delegate.filtered[index]
	if entry.kind == .header {
		return RenderedMatch{ kind: .header, label: entry.label.clone(), label_size: .xsmall, label_color: .muted, padding_x_rem: 0.5, padding_top_rem: 0.5, padding_bottom_rem: 0.25, border_top: 1, border_color: theme.border_variant }
	}
	row := &delegate.rows[entry.row_index]
	value := display_text(&row.entry)
	hidden := row.hidden_by != none
	return RenderedMatch{
		kind:                 .row
		id:                   'table-filter-value'
		index:                index
		label:                value.clone()
		positions:            entry.positions.clone()
		label_size:           .small
		label_color:          if hidden {
			.disabled
		} else {
			.muted
		}
		count:                row.entry.occurred_times().str()
		tooltip:              value
		selected:             selected
		disabled:             hidden && !row.is_applied
		inset:                true
		sparse_spacing:       true
		single_line:          true
		truncate:             true
		check_icon:           'Check'
		check_icon_size:      .small
		check_visible:        row.is_applied
		check_color:          if hidden {
			.disabled
		} else {
			.accent
		}
		start_slot_flex_none: true
	}
}

pub struct RenderedFooter implements Owned {
pub:
	text                 string
	selected_rows        u64
	total_rows           u64
	width_relative       f32 = 1
	padding_x_rem        f32 = 0.5
	padding_y_rem        f32 = 0.25
	border_top           f32 = 1
	border_color         ui.Hsla
	justify_between      bool         = true
	items_center         bool         = true
	label_size           ui.LabelSize = .small
	label_color          ui.Color     = .muted
	clear_id             string       = 'table-filter-clear-all'
	clear_text           string       = 'Clear all'
	clear_label_size     ui.LabelSize = .small
	clear_color          ui.Color     = .accent
	clear_cursor_pointer bool         = true
}

pub fn (delegate &ColumnFilterDelegate) render_footer(theme &Theme, runtime &Runtime) ?RenderedFooter {
	if !runtime.has_active_filters(&delegate.view, delegate.col) { return none }
	mut selected := u64(0)
	mut total := u64(0)
	for index in 0 .. delegate.rows.len {
		row := &delegate.rows[index]
		if row.hidden_by != none { continue }
		total += row.entry.occurred_times()
		if row.is_applied { selected += row.entry.occurred_times() }
	}
	return RenderedFooter{ text: '${selected} / ${total} rows selected', selected_rows: selected, total_rows: total, border_color: theme.border_variant }
}

pub fn (mut delegate ColumnFilterDelegate) clear_footer(mut runtime Runtime) {
	runtime.clear_filters(&delegate.view, delegate.col)
	delegate.refresh_rows(mut runtime)
	delegate.notifications++
	delegate.dismissals++
}

pub struct TableView implements Owned {
pub:
	entity            arc.Arc[ViewLifetime]
	filter_sort_order FilterSortOrder
pub mut:
	applied_sorting ?AppliedSorting
	notifications   int
}

pub struct SortButton implements Owned {
pub:
	id      string = 'sort-button'
	col     AnyColumn
	text    string
	size    ui.ButtonSize = .compact
	style   ui.StyleKind
	tooltip string
}

pub fn (view &TableView) create_sort_button(col AnyColumn) SortButton {
	mut active := false
	mut text := '↕'
	mut tooltip := 'Not sorted. Click to sort A-Z'
	if sorting := view.applied_sorting {
		if sorting.col_idx == col {
			active = true
			text = if sorting.direction == .asc { '↓' } else { '↑' }
			tooltip = if sorting.direction == .asc {
				'Sorted A-Z. Click to sort Z-A'
			} else {
				'Sorted Z-A. Click to disable sorting'
			}
		}
	}
	return SortButton{ col: col, text: text, style: if active { .filled } else { .subtle }, tooltip: tooltip }
}

pub fn (mut view TableView) click_sort(col AnyColumn, mut runtime Runtime) {
	mut next := ?AppliedSorting(AppliedSorting{ col_idx: col, direction: .asc })
	if sorting := view.applied_sorting {
		if sorting.col_idx == col {
			next = if sorting.direction == .asc {
				?AppliedSorting(AppliedSorting{ col_idx: col, direction: .desc })
			} else {
				?AppliedSorting(none)
			}
		}
	}
	view.applied_sorting = next
	runtime.apply_filter_sort(&view.entity, next)
	view.notifications++
}

pub struct FilterButton implements Owned {
pub:
	id         string = 'filter-menu'
	button_id  string = 'filter-button'
	col        AnyColumn
	view       arc.Arc[ViewLifetime]
	sort_order FilterSortOrder
	icon       string      = 'FilterFunnel'
	icon_size  ui.IconSize = .small
	style      ui.StyleKind
	toggled    bool
	tooltip    string
}

pub struct FilterPicker implements Owned {
pub mut:
	delegate ColumnFilterDelegate
pub:
	popover            bool = true
	initial_width_rems f32  = 18.75
	show_scrollbar     bool = true
	focused            bool = true
}

pub fn (view &TableView) create_filter_button(col AnyColumn, runtime &Runtime) FilterButton {
	active := runtime.has_active_filters(&view.entity, col)
	return FilterButton{
		col:        col
		view:       view.entity.clone()
		sort_order: view.filter_sort_order
		style:      if active {
			.filled
		} else {
			.subtle
		}
		toggled:    active
		tooltip:    if active {
			'Column has active filters. Click to manage'
		} else {
			'No filters applied. Click to add filters'
		}
	}
}

pub fn (button &FilterButton) open(mut runtime Runtime) ?FilterPicker {
	values := runtime.get_filters_for_column(&button.view, button.col) or {
		message := 'Failed to get filters for column: ${err}'
		runtime.log_error(&message)
		return none
	}
	delegate := new_delegate(button.col, button.view.clone(), button.sort_order, arc.new(FilterEntries{ values: values }))
	runtime.focus_picker(&button.view, button.col)
	return FilterPicker{ delegate: delegate }
}

pub struct HeaderElement implements Owned {
pub:
	group_name               string
	relative                 bool   = true
	overflow_hidden          bool   = true
	full_width               bool   = true
	items_center             bool   = true
	font_buffer              bool   = true
	text_buffer              bool   = true
	header_id                string = 'table-col-header-text'
	col                      AnyColumn
	text_flex_grow           bool = true
	text_min_width_zero      bool = true
	text_overflow_hidden     bool = true
	text_whitespace_nowrap   bool = true
	displayed_header         string
	copied_header            string
	copy_tooltip             string = 'Right click to copy column name'
	gradient_background      ui.Hsla
	gradient_width_px        f32
	gradient_hover_width_px  f32 = 100
	gradient_right_px        f32
	gradient_stop            f32  = 0.8
	buttons_absolute         bool = true
	buttons_right_zero       bool = true
	buttons_top_zero         bool = true
	buttons_full_height      bool = true
	buttons_items_center     bool = true
	buttons_gap_rems         f32  = 0.25
	buttons_visible_on_hover bool
	filter                   FilterButton
	sort                     SortButton
}

pub fn (view &TableView) create_header_element_with_sort_button(text string, col AnyColumn, theme &Theme, runtime &Runtime) HeaderElement {
	active_filter := runtime.has_active_filters(&view.entity, col)
	active_sort := if order := view.applied_sorting { order.col_idx == col } else { false }
	always_visible := active_filter || active_sort
	return HeaderElement{
		group_name:               'table-col-header-${int(col)}'
		col:                      col
		displayed_header:         display_header_text(&text)
		copied_header:            text
		gradient_background:      theme.editor_background
		gradient_width_px:        if always_visible {
			f32(100)
		} else {
			f32(20)
		}
		buttons_visible_on_hover: !always_visible
		filter:                   view.create_filter_button(col, runtime)
		sort:                     view.create_sort_button(col)
	}
}

// Same leaf conversion as the existing uilabel adapter; its helper is private.
pub fn display_header_text(text &string) string {
	mut result := []rune{}
	for character in text.runes() {
		if character == `\n` {
			result << rune(0x23ce)
		} else if character == 0x7f {
			result << rune(0x2421)
		} else if character < 0x20 {
			result << rune(0x2400 + character)
		} else {
			result << character
		}
	}
	return result.string()
}
