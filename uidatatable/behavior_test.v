// vtest vflags: -ownership
module uidatatable

import sync.arc

fn test_independent_resize_coordinate_and_minimum() {
	mut state := new_resizable_columns(3, [pixels(100), rems(5), pixels(70)], [
		ResizeBehavior{true, 2},
		ResizeBehavior{true, 3},
		ResizeBehavior{false, none},
	])
	state.on_drag_move(1, 160, 10, -30, 10)
	assert state.widths[1].value == 80
	assert state.widths[0].value == 100
	state.drag_to(1, 105, 10)
	assert state.widths[1].value == 30
	state.reset_column_to_initial_width(1)
	assert state.widths[1].kind == .rems
	state.set_column_configuration(2, pixels(45), ResizeBehavior{true, none})
	state.drag_to(2, 130, 10)
	assert state.widths[2].value == -20
	assert state.pinned_width(2, 10) == 150
	assert state.scrollable_width(2, 10) == -20
}

fn test_pin_fallback_and_filter() {
	assert !is_pinned_layout(0, 3)
	assert !is_pinned_layout(3, 3)
	assert is_pinned_layout(1, 3)
	filter := ?[]bool([true, false])
	assert !column_is_visible(filter, 0)
	assert column_is_visible(filter, 2)
	context := TableRenderContext{
		pinned_cols:     2
		column_filter:   [true, false, false]
		column_widths:   [
			pixels(10),
			pixels(20),
			pixels(30),
		]
		total_row_count: 1
	}
	row := render_table_row(0, [text('hidden'), text('fixed'), text('scroll')], &context)
	assert row.children[0].children.len == 2
	assert row.children[0].children[0].children.len == 1
	assert row.children[0].children[0].children[0].children[0].text == 'fixed'
	header := render_table_header([text('hidden'), text('fixed'), text('scroll')], &context, &[
		ResizeBehavior{true, none},
		ResizeBehavior{true, none},
		ResizeBehavior{true, none},
	], 7)
	assert header.children[0].children[0].attributes['column_index'] == '1'
	assert header.children[1].children[0].children[0].attributes['column_index'] == '2'
}

fn test_fraction_width_redistribution_and_sizing() {
	table := new_table(3).column_filter([false, true, false]).width_config(explicit([
		fraction(0.2),
		fraction(0.3),
		fraction(0.5),
	]))
	context := new_render_context(&table, none)
	widths := context.column_widths or { panic('missing widths') }
	assert widths[0].value > 0.285 && widths[0].value < 0.287
	assert widths[2].value > 0.714 && widths[2].value < 0.715
	config := auto_with_table_width(pixels(100))
	assert config.list_horizontal_sizing(16) == .unconstrained
	auto_config := auto()
	assert auto_config.list_horizontal_sizing(16) == .fit_list
}

fn test_virtual_rows_are_lazy_and_plain_rows_ignored() {
	rendered := new_table(1).row([text('ignored')]).uniform_list('list', 10, uniform_function(fn (start int, end int) [][]Element {
		mut result := [][]Element{}
		for i in start .. end { result << [text(i.str())] }
		return result
	})).row([text('also ignored')]).render(16)
	assert rendered.contents.len() == 10
	rows := rendered.render_range(4, 6)
	assert rows.len == 2
	assert rows[0].children[0].attributes['id'] == 'table_row-4'
	variable := new_table(1).variable_row_height_list(5, 42, variable_function(fn (index int) []Element {
		return [text('${index}\nline')]
	})).render(16)
	assert variable.contents.len() == 5
	assert variable.render_range(2, 3).len == 1
}

fn test_styles_mapping_and_empty_callback() {
	rendered := new_table(1).striped().disable_base_style().no_ui_font().hide_row_hover().map_row(row_function(fn (index int, row Element) Element {
		mut result := row.clone()
		result.attributes['mapped'] = index.str()
		return result
	})).row([text('a')]).row([text('b')]).render(16)
	rows := rendered.render_range(1, 2)
	assert rows[0].children[0].attributes['background'] == 'text@0.05'
	assert rows[0].children[0].attributes['mapped'] == '1'
	assert 'hover' !in rows[0].children[0].attributes
	empty := new_table(2).empty_table_callback(empty_function(fn () Element { return text('Empty') })).render(16)
	assert empty.element.children.last().children[0].text == 'Empty'
	assert preview().len == 5
}

fn test_divider_last_pixel_and_pinned_noninteractive() {
	widths := [pixels(20), pixels(30), pixels(40)]
	behaviors := [ResizeBehavior{true, none}, ResizeBehavior{false, none}, ResizeBehavior{true, none}]
	fixed := build_resize_dividers(&widths, &behaviors, 0, 2, false, 16, 9)
	assert fixed[0].attributes['left'] == '20.0'
	assert fixed[1].attributes['left'] == '49.0'
	assert fixed[0].attributes['interactive'] == 'false'
	moving := build_resize_dividers(&widths, &behaviors, 2, 3, true, 16, 9)
	assert moving[0].attributes['left'] == '39.0'
	assert moving[0].attributes['interactive'] == 'true'
}

fn native_offset(_ u64) Point { return Point{1, 2} }

fn native_set(_ u64, _ Point) {}

fn native_notify(_ u64) {}

fn native_release(_ u64) {}

fn make_listener() InteractionListener {
	state := new_interaction(NativeInteraction{ id: 1, get_offset: native_offset, set_offset: native_set, notify: native_notify, release: native_release })
	return listener(&state, fn (_ &NativeInteraction, _ &Event) {})
}

fn test_weak_listener_does_not_keep_entity_alive() {
	handler := make_listener()
	assert !handler.call(&Event{ name: 'scroll' })
}

__global callback_release_count int

struct CapturedElementResource implements Drop {
pub mut:
	token string
}

fn (_ &CapturedElementResource) identity() u64 { return 73 }

@[markused]
fn (mut capture CapturedElementResource) drop() {
	callback_release_count++
	capture.token = ''
}

struct CapturedMapper {
	owner arc.Arc[ElementResource]
}

fn (mapper &CapturedMapper) map(index int, row Element) Element {
	mut mapped := row.clone()
	mapped.attributes['capture'] = mapper.owner.get().identity().str()
	mapped.attributes['captured_row'] = index.str()
	mapped.retained << mapper.owner.clone()
	return mapped
}

fn context_after_table_drops() TableRenderContext {
	capture := arc.new(ElementResource(CapturedElementResource{ token: 'captured'.to_owned() }))
	table := new_table(1).map_row(CapturedMapper{capture})
	return new_render_context(&table, none)
}

fn row_after_contexts_drop() Element {
	context := context_after_table_drops()
	copied := context.clone()
	return render_table_row(3, [text('cell')], &copied)
}

fn test_rc_callback_capture_survives_table_and_context_and_drops_once() {
	before := callback_release_count
	if true {
		row := row_after_contexts_drop()
		assert row.children[0].attributes['capture'] == '73'
		assert row.children[0].attributes['captured_row'] == '3'
		assert callback_release_count == before
		another := row.clone()
		assert another.children[0].retained[0].get().identity() == 73
	}
	assert callback_release_count == before + 1
}

struct CapturedUniformRenderer {
	owner arc.Arc[ElementResource]
}

fn (renderer &CapturedUniformRenderer) render(start int, end int) [][]Element {
	mut rows := [][]Element{}
	for i in start .. end { rows << [text('${renderer.owner.get().identity()}-${i}')] }
	return rows
}

struct CapturedEmptyRenderer {
	owner arc.Arc[ElementResource]
}

fn (renderer &CapturedEmptyRenderer) render() Element {
	mut element := text('empty')
	element.retained << renderer.owner.clone()
	return element
}

fn make_captured_virtual_table() RenderedTable {
	resource := arc.new(ElementResource(CapturedElementResource{ token: 'virtual'.to_owned() }))
	return new_table(1).uniform_list('captured', 5, CapturedUniformRenderer{resource}).render(16)
}

fn make_captured_empty_table() RenderedTable {
	resource := arc.new(ElementResource(CapturedElementResource{ token: 'empty'.to_owned() }))
	return new_table(1).empty_table_callback(CapturedEmptyRenderer{resource}).render(16)
}

fn test_virtual_and_empty_callbacks_retain_owned_captures() {
	before := callback_release_count
	if true {
		virtual := make_captured_virtual_table()
		assert callback_release_count == before
		rows := virtual.render_range(2, 3)
		assert rows[0].children[0].children[0].children[0].children[0].text == '73-2'
	}
	assert callback_release_count == before + 1
	if true {
		empty := make_captured_empty_table()
		last := empty.element.children.len - 1
		assert empty.element.children[last].children[0].retained[0].get().identity() == 73
		assert empty.element.children[last].children[0].retained[0].strong_count() == 1
		assert callback_release_count == before + 1
	}
	assert callback_release_count == before + 2
}
