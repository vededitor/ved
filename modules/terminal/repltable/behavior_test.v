// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module repltable

struct Metrics {
mut:
	measured []string
}

fn (mut m Metrics) table_text_width(text &string) f32 {
	m.measured << text.clone()
	return f32(text.runes().len * 8)
}

fn test_schema_order_widths_and_cached_clipboard() {
	mut m := Metrics{}
	data := '{"schema":{"fields":[{"name":"n","type":"integer"},{"name":"a*b","type":"string"}]},"data":[{"a*b":"é*","n":123},{"n":null},42]}'
	view := new(&data, mut m)!
	assert view.widths == [f32(24), 24]
	assert view.rows == [['123', 'é*'], ['', ''], ['', '']]
	layout := view.render(Theme{line_height: 20, border: 123, border_focused: 456})
	assert layout.id == 'table'
	assert layout.full_width && layout.overflow_x_scroll
	assert layout.rows.len == 4
	assert layout.rows[0].is_header
	assert layout.rows[0].cells[1].text == 'a*b'
	assert layout.rows[0].cells[1].background? == 456
	assert layout.rows[1].width == 92
	assert layout.rows[1].cells[0].align_end
	assert !layout.rows[1].cells[1].align_end
	assert layout.rows[1].cells[0].width == 46
	assert layout.rows[1].cells[0].min_width == 46
	assert layout.rows[1].cells[0].padding_y == 5
	assert layout.rows[1].cells[0].border_color == 123
	assert layout.rows[1].cells[0].background == none
	assert view.has_clipboard_content()
	expected := '| n | a*b |\n|---|---|\n| 123 | é\\* |\n|  |  |\n|  |  |\n'
	assert view.clipboard_content()? == expected
	assert view.clipboard_content()? == expected
	assert view.render(Theme{line_height: 16}).rows[0].cells[1].padding_y == 4
	assert m.measured.len == 8
}

fn test_nested_values() {
	mut m := Metrics{}
	data := '{"schema":{"fields":[{"name":"x"}]},"data":[{"x":[1,"hi",true,null,{"k":2}]},{"x":{"a":false}},{"x":false},{"x":1.25}]}'
	view := new(&data, mut m)!
	assert view.rows[0][0] == '[Number(1), String("hi"), Bool(true), Null, Object {"k": Number(2)}]'
	assert view.rows[1][0] == '{"a": Bool(false)}'
	assert view.rows[2][0] == 'false'
	assert view.rows[3][0] == '1.25'
}

fn test_missing_and_empty_data() {
	mut m := Metrics{}
	for suffix in ['}', ',"data":null}', ',"data":[]}'] {
		data := '{"schema":{"fields":[{"name":"date","type":"datetime"}]}' + suffix
		view := new(&data, mut m)!
		assert view.clipboard_content()? == '| date |\n|---|\n'
		layout := view.render(Theme{})
		if suffix.contains('[]') {
			assert layout.rows.len == 1
			assert layout.rows[0].cells[0].align_end
		} else {
			assert layout.rows.len == 0
		}
	}
	empty := '{"schema":{"fields":[]},"data":[]}'
	view := new(&empty, mut m)!
	assert view.clipboard_content()? == '|  |\n|---|\n'
}

fn test_invalid_resource() {
	mut m := Metrics{}
	for bad in ['{', '{}', '{"schema":{"fields":[{}]}}', '{"schema":{"fields":[]},"data":1}'] {
		if _ := new(&bad, mut m) { assert false }
	}
}
