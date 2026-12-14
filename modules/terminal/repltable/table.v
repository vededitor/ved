// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/repl/src/outputs/table.rs.
module repltable

import json2
import strings
import modules.foundation.utilmarkdown

// The host measures one unwrapped run with the current buffer font and size.
pub interface TextSystem {
mut:
	table_text_width(text &string) f32
}

pub struct Field {
pub:
	name string
	kind string
}

pub struct TableView implements Owned {
pub:
	fields []Field
	widths []f32
	has_data bool
	rows [][]string
	cached_clipboard_content string
}

// serde_json prints the outer collection directly and tags nested Values.
fn debug_value(value &json2.Any, nested bool) string {
	match value {
		[]json2.Any {
			mut items := []string{cap: value.len}
			for item in value { items << debug_value(&item, true) }
			prefix := if nested { 'Array ' } else { '' }
			return prefix + '[' + items.join(', ') + ']'
		}
		map[string]json2.Any {
			mut keys := value.keys()
			keys.sort()
			mut entries := []string{cap: keys.len}
			for key in keys {
				item := value[key] or { continue }
				entries << json2.encode(key) + ': ' + debug_value(&item, true)
			}
			prefix := if nested { 'Object ' } else { '' }
			return prefix + '{' + entries.join(', ') + '}'
		}
		json2.Null { return if nested { 'Null' } else { '' } }
		string { return if nested { 'String(' + json2.encode(value.clone()) + ')' } else { value.clone() } }
		bool { return if nested { 'Bool(${value})' } else { value.str() } }
		else {
			text := value.json_str()
			return if nested { 'Number(${text})' } else { text }
		}
	}
}

fn cell_content(row &json2.Any, field &string) string {
	if row is map[string]json2.Any {
		if value := row[*field] { return debug_value(&value, false) }
	}
	return ''
}

fn schema_fields(resource &map[string]json2.Any) ![]Field {
	schema := resource['schema'] or { return error('Missing table schema') }
	if schema !is map[string]json2.Any { return error('Expected a table schema object') }
	fields := schema['fields'] or { return error('Missing table fields') }
	if fields !is []json2.Any { return error('Expected a table fields array') }
	mut result := []Field{cap: fields.len}
	for field in fields {
		if field !is map[string]json2.Any { return error('Expected a table field object') }
		name := field['name'] or { return error('Missing table field name') }
		kind := field['type'] or { json2.Any('any') }
		if name !is string { return error('Invalid table field name') }
		if kind !is string { return error('Invalid table field type') }
		result << Field{name: name.clone(), kind: kind.clone()}
	}
	return result
}

// Snapshot the formatted cells once for layout, clipboard and later rerenders.
pub fn new(resource &string, mut system TextSystem) !TableView {
	table := json2.decode[map[string]json2.Any](resource.clone())!
	fields := schema_fields(&table)!
	mut widths := []f32{cap: fields.len}
	for field in fields { widths << system.table_text_width(&field.name) }
	data := table['data'] or { json2.Any(json2.null) }
	mut rows := [][]string{}
	if data is []json2.Any {
		for record in data {
			mut row := []string{cap: fields.len}
			for i, field in fields {
				text := cell_content(&record, &field.name)
				width := system.table_text_width(&text)
				if width > widths[i] { widths[i] = width }
				row << text
			}
			rows << row
		}
	} else if data !is json2.Null {
		return error('Expected a table data array')
	}
	clipboard := create_clipboard_content(&fields, &rows)
	return TableView{
		fields: fields
		widths: widths
		has_data: data is []json2.Any
		rows: rows
		cached_clipboard_content: clipboard
	}
}

fn create_clipboard_content(fields &[]Field, rows &[][]string) string {
	mut out := strings.new_builder(128)
	out.write_string('| ')
	for i, field in *fields {
		if i > 0 { out.write_string(' | ') }
		out.write_string(field.name)
	}
	out.write_string(' |\n|---')
	for i := 1; i < fields.len; i++ { out.write_string('|---') }
	out.write_string('|\n')
	for row in *rows {
		out.write_string('| ')
		for i, value in row {
			if i > 0 { out.write_string(' | ') }
			out.write_string(utilmarkdown.new_escaped(&value).str())
		}
		out.write_string(' |\n')
	}
	return out.str()
}

pub struct Theme implements Copy {
pub:
	line_height f32
	border u32
	border_focused u32
}

pub struct Cell {
pub:
	text string
	align_end bool
	width f32
	min_width f32
	padding_x_units int = 2
	padding_y f32
	border_px int = 1
	border_color u32
	background ?u32
}

pub struct Row {
pub:
	is_header bool
	width f32
	cells []Cell
}

pub struct Layout {
pub:
	id string
	overflow_x_scroll bool
	full_width bool
	rows []Row
}

const table_y_padding_multiple = f32(0.5)
const cell_extra_width = f32(22)

pub fn (view &TableView) render_row(values &[]string, is_header bool, theme Theme) Row {
	mut cells := []Cell{cap: view.fields.len}
	mut total := f32(0)
	for i, field in view.fields {
		width := view.widths[i] + cell_extra_width
		total += width
		cells << Cell{
			text: if is_header { field.name.clone() } else if i < values.len { values[i].clone() } else { '' }
			align_end: field.kind in ['number', 'integer', 'date', 'time', 'datetime', 'year', 'duration', 'yearmonth']
			width: width
			min_width: width
			padding_y: (table_y_padding_multiple / 2) * theme.line_height
			border_color: theme.border
			background: if is_header { ?u32(theme.border_focused) } else { none }
		}
	}
	return Row{is_header: is_header, width: total, cells: cells}
}

pub fn (view &TableView) render(theme Theme) Layout {
	if !view.has_data { return Layout{} }
	empty := []string{}
	mut rows := []Row{cap: view.rows.len + 1}
	rows << view.render_row(&empty, true, theme)
	for i in 0 .. view.rows.len { rows << view.render_row(&view.rows[i], false, theme) }
	return Layout{id: 'table', overflow_x_scroll: true, full_width: true, rows: rows}
}

pub fn (view &TableView) clipboard_content() ?string {
	return view.cached_clipboard_content.clone()
}

pub fn (_ &TableView) has_clipboard_content() bool { return true }
