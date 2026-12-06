// SPDX-License-Identifier: GPL-3.0-or-later
module uidatatable

import sync.arc

pub struct TableRenderContext {
pub mut:
	striped                 bool
	show_row_borders        bool = true
	show_row_hover          bool = true
	total_row_count         int
	column_widths           ?[]Length
	map_row                 SharedCallback[RowMapper]
	use_ui_font             bool = true
	disable_base_cell_style bool
	pinned_cols             int
	column_filter           ?[]bool
	h_scroll_handle         ?u64
}

pub fn new_render_context(table &Table, scroll ?u64) TableRenderContext {
	mut widths := table.column_width_config.widths_to_render()
	if mut values := widths {
		if filter := table.filter {
			mut total := f32(0)
			mut kept := f32(0)
			for i, w in values {
				if w.kind == .fraction {
					total += w.value
					if i >= filter.len || !filter[i] { kept += w.value }
				}
			}
			if kept > 0 {
				for i, w in values {
					if w.kind == .fraction && (i >= filter.len || !filter[i]) {
						values[i] = fraction(w.value * total / kept)
					}
				}
			}
			widths = values.clone()
		}
	}
	return TableRenderContext{ striped: table.striped_rows, show_row_borders: table.show_row_borders, show_row_hover: table.show_row_hover, total_row_count: table.rows.len(), column_widths: widths, map_row: table.map_row_callback.clone(), use_ui_font: table.use_ui_font, disable_base_cell_style: table.disable_base_cell_style, pinned_cols: table.pinned_cols, column_filter: table.filter, h_scroll_handle: scroll }
}

pub fn for_column_widths(widths ?[]Length, font bool) TableRenderContext {
	return TableRenderContext{ column_widths: widths, use_ui_font: font }
}

pub fn (context TableRenderContext) with_column_filter(filter ?[]bool) TableRenderContext {
	mut value := context
	value.column_filter = filter
	return value
}

pub fn is_pinned_layout(pinned int, cols int) bool { return pinned > 0 && pinned < cols }

pub fn column_is_visible(filter ?[]bool, index int) bool {
	if values := filter { return index >= values.len || !values[index] }
	return true
}

fn width_at(context &TableRenderContext, index int) ?Length {
	if widths := context.column_widths { return widths[index] }
	return none
}

fn set_width(mut element Element, width ?Length) {
	if w := width {
		element.attr('width_kind', w.kind.str())
		element.attr('width', w.value.str())
	} else {
		element.flag('flex_1', true)
	}
}

pub fn base_cell_style(width ?Length) Element {
	mut el := node('cell')
	set_width(mut el, width)
	el.attr('padding_x', '1.5')
	el.flag('nowrap', true)
	el.flag('ellipsis', true)
	el.flag('overflow_hidden', true)
	return el
}

pub fn base_cell_style_text(width ?Length, font bool) Element {
	mut el := base_cell_style(width)
	el.flag('ui_font', font)
	return el
}

pub fn render_cell(width ?Length, cell Element, context &TableRenderContext) Element {
	mut el := if context.disable_base_cell_style {
		node('cell')
	} else {
		base_cell_style_text(width, context.use_ui_font)
	}
	if context.disable_base_cell_style {
		set_width(mut el, width)
		el.flag('overflow_hidden', true)
	} else {
		el.attr('padding_x', '1')
		el.attr('padding_y', '0.5')
	}
	el.child(cell)
	return el
}

pub fn render_header_cell(header Element, width ?Length, index int, id &string, behaviors &[]ResizeBehavior, font bool) Element {
	mut el := base_cell_style_text(width, font)
	el.attr('padding_x', '1')
	el.attr('padding_y', '0.5')
	el.attr('id', '${id}-${index}')
	el.attr('column_index', index.str())
	el.flag('double_click_reset', index < behaviors.len && behaviors[index].resizable)
	el.child(header)
	return el
}

fn render_section(cells []Element, context &TableRenderContext, is_last bool, shrink bool) Element {
	mut el := node('section')
	el.flag('flex_row', true)
	el.flag('shrink_0', shrink)
	if !context.striped && context.show_row_borders {
		el.attr('border_bottom', '1')
		el.attr('border_color', if is_last { 'transparent' } else { 'border' })
	}
	el.children = cells
	return el
}

pub fn render_table_row(index int, items []Element, context &TableRenderContext) Element {
	mut row := node('row')
	row.attr('id', 'table_row-${index}')
	row.flag('flex_row', true)
	row.flag('full_size', true)
	if index % 2 == 1 && context.striped { row.attr('background', 'text@0.05') }
	if context.show_row_hover { row.attr('hover', 'element_hover@0.6') }
	mut absolute := false
	if widths := context.column_widths {
		absolute = true
		for width in widths {
			if width.kind !in [.pixels, .rems] {
				absolute = false
				break
			}
		}
	}
	mut pinned := []Element{}
	mut scrollable := []Element{}
	split := is_pinned_layout(context.pinned_cols, items.len) && absolute
	for col, item in items {
		if !column_is_visible(context.column_filter, col) { continue }
		cell := render_cell(width_at(context, col), item.clone(), context)
		if split && col < context.pinned_cols { pinned << cell } else { scrollable << cell }
	}
	last := index == context.total_row_count - 1
	if split {
		row.child(render_section(pinned, context, last, true))
		mut scroll := node('row_scrollable')
		scroll.attr('id', 'table-row-scrollable-${index}')
		scroll.flag('flex_grow', true)
		scroll.flag('overflow_x_scroll', true)
		scroll.flag('restrict_axis', true)
		if handle := context.h_scroll_handle { scroll.attr('scroll_handle', handle.str()) }
		scroll.child(render_section(scrollable, context, last, false))
		row.child(scroll)
	} else {
		mut section := render_section(scrollable, context, last, false)
		section.flag('full_size', !absolute)
		row.child(section)
	}
	mapped := if context.map_row.has_value() {
		context.map_row.owners[0].get().map(index, row)
	} else {
		row
	}
	mut wrapper := node('row_wrapper')
	wrapper.flag('full_size', true)
	wrapper.child(mapped)
	return wrapper
}

pub fn render_table_header(headers []Element, context &TableRenderContext, behaviors &[]ResizeBehavior, entity ?u64) Element {
	mut outer := node('header')
	outer.flag('flex_row', true)
	outer.attr('padding_y', '1')
	outer.flag('full_width', true)
	outer.attr('border_bottom', '1')
	outer.attr('border_color', 'border_variant')
	id := if e := entity { 'table-${e}' } else { 'table-' }
	mut pinned := node('header_pinned')
	pinned.flag('flex_row', true)
	pinned.flag('shrink_0', true)
	mut inner := node('header_inner')
	inner.flag('flex_row', true)
	split := is_pinned_layout(context.pinned_cols, headers.len)
	for col, header in headers {
		if !column_is_visible(context.column_filter, col) { continue }
		cell := render_header_cell(header.clone(), width_at(context, col), col, &id, behaviors, context.use_ui_font)
		if split && col < context.pinned_cols { pinned.child(cell) } else { inner.child(cell) }
	}
	if split {
		outer.child(pinned)
		mut scroll := node('header_scrollable')
		scroll.attr('id', 'table-header-scrollable')
		scroll.flag('overflow_x_scroll', true)
		scroll.flag('flex_grow', true)
		scroll.flag('restrict_axis', true)
		if handle := context.h_scroll_handle { scroll.attr('scroll_handle', handle.str()) }
		scroll.child(inner)
		outer.child(scroll)
	} else {
		outer.children = inner.children
	}
	return outer
}

pub fn build_resize_dividers(widths &[]Length, behaviors &[]ResizeBehavior, start int, end int, interactive bool, rem_size f32, state_id u64) []Element {
	mut result := []Element{}
	mut accumulated := f32(0)
	for col in start .. end {
		accumulated += widths[col].to_pixels(rem_size)
		mut el := node('resize_divider')
		el.attr('column_index', col.str())
		el.attr('state_id', state_id.str())
		el.attr('left', (if col == end - 1 { accumulated - 1 } else { accumulated }).str())
		el.flag('absolute', true)
		el.flag('interactive', interactive && behaviors[col].resizable)
		el.flag('reset_callback', true)
		result << el
	}
	return result
}

pub fn render_resize_handles_resizable(handle &ColumnsHandle, pinned_count int, scroll ?u64, rem_size f32) Element {
	state := handle.read()
	count := state.cols()
	pinned := if pinned_count < count { pinned_count } else { count }
	id := handle.owner.get().id
	if pinned == 0 {
		mut el := node('resize_handles')
		el.flag('absolute_inset', true)
		el.flag('full_width', true)
		el.children = build_resize_dividers(&state.widths, &state.behaviors, 0, count, true, rem_size, id)
		return el
	}
	mut fixed := node('resize_handles_pinned')
	fixed.flag('absolute', true)
	fixed.attr('width', state.pinned_width(pinned, rem_size).str())
	fixed.children = build_resize_dividers(&state.widths, &state.behaviors, 0, pinned, false, rem_size, id)
	mut inner := node('resize_handles_inner')
	inner.attr('width', state.scrollable_width(pinned, rem_size).str())
	inner.children = build_resize_dividers(&state.widths, &state.behaviors, pinned, count, true, rem_size, id)
	mut scrolling := node('resize_handles')
	scrolling.flag('absolute_inset', true)
	scrolling.attr('left', state.pinned_width(pinned, rem_size).str())
	scrolling.flag('overflow_x_scroll', true)
	scrolling.flag('restrict_axis', true)
	if s := scroll { scrolling.attr('scroll_handle', s.str()) }
	scrolling.child(inner)
	mut wrapper := node('resize_handles_wrapper')
	wrapper.flag('absolute_inset', true)
	wrapper.child(fixed)
	wrapper.child(scrolling)
	return wrapper
}

pub struct RenderedTable {
pub:
	element        Element
	context        TableRenderContext
	contents       TableContents
	interaction    ?arc.Arc[NativeInteraction]
	resize_columns ?ColumnsHandle
	rem_size       f32
}

pub fn (table Table) render(rem_size f32) RenderedTable {
	mut t := table
	interaction := if weak := t.interaction {
		weak.upgrade()
	} else {
		?arc.Arc[NativeInteraction](none)
	}
	pinned := is_pinned_layout(t.pinned_cols, t.cols)
	hscroll := if pinned {
		if state := clone_interaction(&interaction) {
			?u64(state.get().horizontal_scroll)
		} else {
			?u64(none)
		}
	} else {
		?u64(none)
	}
	context := new_render_context(&t, hscroll)
	// The render context now shares the Rc callback; release the consumed builder owner.
	t.map_row_callback = SharedCallback[RowMapper]{}
	width := if pinned { ?Length(none) } else { t.column_width_config.table_width(rem_size) }
	sizing := if pinned {
		HorizontalSizing.fit_list
	} else {
		t.column_width_config.list_horizontal_sizing(rem_size)
	}
	mut el := node('table')
	el.flag('full_height', true)
	el.flag('flex_column', true)
	if w := width { set_width(mut el, w) }
	mut behaviors := []ResizeBehavior{}
	if columns := t.column_width_config.columns {
		state := columns.read()
		behaviors = state.behaviors.clone()
	}
	entity := if state := clone_interaction(&interaction) {
		?u64(state.get().id)
	} else {
		?u64(none)
	}
	if header := t.headers { el.child(render_table_header(header, &context, &behaviors, entity)) }
	mut content := node('content')
	content.flag('flex_grow', true)
	content.flag('full_width', true)
	content.flag('relative', true)
	content.flag('overflow_hidden', true)
	match t.rows.kind {
		.rows {
			for i, items in t.rows.rows {
				content.child(render_table_row(i, items.clone(), &context))
			}
		}
		.uniform {
			mut list := node('uniform_list')
			list.attr('id', t.rows.element_id.clone())
			list.attr('row_count', t.rows.row_count.str())
			list.attr('horizontal_sizing', sizing.str())
			list.attr('sizing', 'auto')
			list.flag('full_size', true)
			if state := clone_interaction(&interaction) {
				list.attr('scroll_handle', state.get().vertical_scroll.str())
			}
			content.child(list)
		}
		.variable {
			mut list := node('variable_list')
			list.attr('list_state', t.rows.list_state.str())
			list.attr('row_count', t.rows.row_count.str())
			list.attr('sizing', 'auto')
			list.flag('full_size', true)
			content.child(list)
		}
	}
	mut resize_columns := ?ColumnsHandle(none)
	if interaction != none {
		if handle := t.column_width_config.columns {
			if t.column_width_config.kind == .resizable {
				content.child(render_resize_handles_resizable(&handle, if pinned {
					t.pinned_cols
				} else {
					0
				}, hscroll, rem_size))
			} else if t.column_width_config.kind == .redistributable {
				mut handles := node('redistributable_resize_handles')
				handles.attr('state_id', handle.owner.get().id.str())
				content.child(handles)
				el.flag('bind_redistributable', true)
			}
			resize_columns = handle.clone()
		}
	}
	el.child(content)
	if t.rows.is_empty() {
		if t.empty_callback.has_value() {
			mut empty := node('empty')
			empty.flag('full_size', true)
			empty.attr('padding', '3')
			empty.attr('align', 'start')
			empty.attr('justify', 'center')
			empty.child(t.empty_callback.owners[0].get().render())
			el.child(empty)
		}
	}
	// Generated empty-state elements own any captures they retain.
	t.empty_callback = SharedCallback[EmptyRenderer]{}
	if state := clone_interaction(&interaction) {
		native := state.get()
		el.attr('id', 'table-${native.id}')
		el.attr('focus_handle', native.focus.str())
		el.flag('restrict_axis', true)
		el.attr('scrollbars', t.custom_scrollbar or { 'both' })
		el.attr('scrollbar_handle', if t.rows.kind == .variable {
			t.rows.list_state.str()
		} else {
			native.vertical_scroll.str()
		})
		if t.column_width_config.kind == .resizable {
			el.attr('horizontal_scroll_handle', native.horizontal_scroll.str())
			el.flag('horizontal_container', !pinned)
			if handle := clone_columns(&resize_columns) {
				columns := handle.read()
				el.attr('horizontal_scrollbar_left', columns.pinned_width(if pinned {
					t.pinned_cols
				} else {
					0
				}, rem_size).str())
			}
		}
	}
	return RenderedTable{ element: el, context: context, contents: t.rows, interaction: interaction, resize_columns: resize_columns, rem_size: rem_size }
}

pub fn (rendered &RenderedTable) render_range(start int, end int) []Element {
	assert start >= 0 && start <= end && end <= rendered.contents.len()
	mut result := []Element{}
	match rendered.contents.kind {
		.rows {
			for i in start .. end {
				result << render_table_row(i, rendered.contents.rows[i].clone(), &rendered.context)
			}
		}
		.uniform {
			if rendered.contents.uniform_renderer.has_value() {
				rows := rendered.contents.uniform_renderer.owners[0].get().render(start, end)
				for offset, row in rows {
					if start + offset >= end { break }
					result << render_table_row(start + offset, row.clone(), &rendered.context)
				}
			}
		}
		.variable {
			if rendered.contents.variable_renderer.has_value() {
				for i in start .. end {
					result << render_table_row(i, rendered.contents.variable_renderer.owners[0].get().render(i), &rendered.context)
				}
			}
		}
	}
	return result
}

pub fn (rendered &RenderedTable) resize_drag(state_id u64, column int, position f32, left f32) bool {
	if handle := rendered.resize_columns {
		if handle.owner.get().id != state_id { return false }
		offset := if state := rendered.interaction {
			native := state.get()
			native.get_offset(native.horizontal_scroll).x
		} else {
			f32(0)
		}
		handle.drag(column, position, left, offset, rendered.rem_size)
		return true
	}
	return false
}

pub fn scope() string { return 'Layout' }

pub fn description() string {
	return 'A table component for displaying data in rows and columns with optional styling.'
}

pub fn preview() []RenderedTable {
	return [
		new_table(3).width(pixels(400)).header([text('Name'), text('Age'), text('City')]).row([text('Alice'),
			text('28'), text('New York')]).row([text('Bob'), text('32'), text('San Francisco')]).row([text('Charlie'),
			text('25'), text('London')]).render(16),
		new_table(2).width(pixels(300)).header([text('Category'), text('Value')]).row([text('Revenue'),
			text('$100,000')]).row([text('Expenses'), text('$75,000')]).row([text('Profit'),
			text('$25,000')]).render(16),
		product_preview(false),
		product_preview(true),
		mixed_preview(),
	]
}

fn product_preview(striped bool) RenderedTable {
	mut table := new_table(3).width(pixels(400)).header([text('Product'), text('Price'), text('Stock')]).row([
		text('Laptop'),
		text('$999'),
		text('In Stock'),
	]).row([text('Phone'), text('$599'), text('Low Stock')]).row([text('Tablet'), text('$399'),
		text('Out of Stock')])
	if striped { table = table.striped().row([text('Headphones'), text('$199'), text('In Stock')]) }
	return table.render(16)
}

fn mixed_preview() RenderedTable {
	mut table := new_table(5).width(pixels(840)).header([text('Status'), text('Name'),
		text('Priority'), text('Deadline'), text('Action')])
	for i, name in ['A', 'B', 'C'] {
		mut indicator := node('indicator_dot')
		indicator.attr('color', ['success', 'warning', 'error'][i])
		mut button := node('button')
		button.text = 'View'
		button.attr('id', 'view_${name.to_lower()}')
		button.attr('style', 'filled')
		button.flag('full_width', true)
		table = table.row([indicator, text('Project ${name}'), text(['High', 'Medium', 'Low'][i]),
			text(['2023-12-31', '2024-03-15', '2024-06-30'][i]), button])
	}
	return table.render(16)
}

fn clone_interaction(value ?&arc.Arc[NativeInteraction]) ?arc.Arc[NativeInteraction] {
	if owner := value { return owner.clone() }
	return none
}

fn clone_columns(value ?&ColumnsHandle) ?ColumnsHandle {
	if handle := value { return handle.clone() }
	return none
}

pub fn (context &TableRenderContext) clone() TableRenderContext {
	mapper := context.map_row.clone()
	widths := if values := context.column_widths {
		?[]Length(values.clone())
	} else {
		?[]Length(none)
	}
	filter := if values := context.column_filter { ?[]bool(values.clone()) } else { ?[]bool(none) }
	return TableRenderContext{ striped: context.striped, show_row_borders: context.show_row_borders, show_row_hover: context.show_row_hover, total_row_count: context.total_row_count, column_widths: widths, map_row: mapper, use_ui_font: context.use_ui_font, disable_base_cell_style: context.disable_base_cell_style, pinned_cols: context.pinned_cols, column_filter: filter, h_scroll_handle: context.h_scroll_handle }
}
