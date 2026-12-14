// vtest vflags: -ownership
module mermaidaccentcolors

fn element(name string, attrs map[string]string) Element {
	mut values := []Attribute{}
	for key, value in attrs { values << Attribute{ key: key.clone(), value: value.clone() } }
	return Element{ name: name, attributes: values }
}

fn make_event(kind EventKind, name string, attrs map[string]string) Event {
	return Event{ kind: kind, element: element(name, attrs) }
}

fn css_class(event &Event) string {
	attr := event.element.attribute('class') or { panic(err) }
	if !attr.present { return '' }
	return normalize_attribute(&attr.raw) or { panic(err) }
}

fn next_ok(mut iterator AccentColors) Event {
	item := iterator.next() or { panic('missing event') }
	if failure := item.error_text { panic(failure) }
	return item.event
}

fn test_tracker_geometry_growth_and_first_overlap_match() {
	mut tracker := NodeTracker{}
	tracker.start_node(10, 20, 4, 2)
	path := element('path', {
		'd': 'M 1,-8 L 2,3'
	})
	tracker.update_half_height(&path)
	tracker.maybe_finish_node()
	tracker.maybe_finish_node()
	tracker.start_node(10, 20, 1, 5)
	tracker.maybe_finish_node()
	near := element('text', {
		'x': '26'
		'y': '33'
	})
	assert tracker.lookup_accent(&near)? == 2
	outside := element('text', {
		'x': '26.1'
		'y': '20'
	})
	assert tracker.lookup_accent(&outside) == none
	assert tracker.rects.len == 2 && tracker.rects[0].half_height == 8
}

fn test_translate_and_path_parsing_reject_wrong_shape_and_invalid_numbers() {
	translated := element('g', {
		'transform': 'translate( 1.5, -2 )'
	})
	value := parse_translate(&translated)?
	assert value.x == 1.5 && value.y == -2
	for raw in ['translate(1)', ' translate(1,2)', 'translate(1,2,3)', 'rotate(1,2)', 'translate(x,2)'] {
		candidate := element('g', {
			'transform': raw.clone()
		})
		assert parse_translate(&candidate) == none
	}
	normalized := element('path', {
		'd': 'M&#32;2,-9 L 2,3'
	})
	assert parse_path_half_height(&normalized)? == 9
	wrong := element('path', {
		'd': 'm 2,3'
	})
	assert parse_path_half_height(&wrong) == none
}

fn test_normalization_and_augmentation_keep_raw_unrelated_attributes() {
	raw := 'A\r\nB\tC&#9;&amp;&quot;'
	assert normalize_attribute(&raw)! == 'A B C\t&"'
	source := Element{
		name:       'g'
		attributes: [
			Attribute{ key: 'ns:class', value: 'one&amp;two' },
			Attribute{ key: 'title', value: '&lt;unchanged&gt;' },
		]
	}
	added := 'three & four'
	result := add_class(&source, &added)!
	assert result.attributes[0].key == 'class'
	assert normalize_attribute(&result.attributes[0].value)! == 'one&two three & four'
	assert result.attributes[1].value == '&lt;unchanged&gt;'
	assert source.attributes[0].value == 'one&amp;two'
	bad := '&missing;'
	if _ := normalize_attribute(&bad) {
		assert false
	}
	invalid := '&#0;'
	if _ := normalize_attribute(&invalid) {
		assert false
	}
	duplicate := Element{ name: 'g', attributes: [Attribute{ key: 'id' }, Attribute{ key: 'id' }] }
	if _ := add_class(&duplicate, &added) {
		assert false
	}
}

fn test_add_to_event_preserves_start_and_empty() {
	for kind in [EventKind.start, .empty] {
		source := make_event(kind, 'path', map[string]string{})
		name := 'zed-accent-2'
		result := add_to_event(&source, &source.element, &name)!
		assert result.kind == kind
		assert css_class(&result) == name
	}
	assert accent_class_name(18) == 'zed-accent-2'
	assert chart_color_class_name(15) == 'zed-chart-7'
}

fn test_stack_fallback_overlay_and_raw_value_semantics() {
	stack := [accent(1, true), no_accent(), accent(4, false), no_accent()]
	assert current_stack_accent(&stack)? == 4
	assert stack[0].tracks_node() && !stack[2].tracks_node()
	assert current_stack_accent(&[]AccentStackEntry{}) == none
	fallback := element('g', {
		'data-merman-foreignobject': 'fallback'
	})
	assert is_foreign_object_fallback_group(&fallback)!
	encoded := element('g', {
		'data-merman-foreignobject': '&#102;allback'
	})
	assert !is_foreign_object_fallback_group(&encoded)!
}

fn test_diagram_detection_checks_class_order_and_sequence_default() {
	cases := ['x flowchart mindmap', 'mindmapDiagram', 'classDiagram', 'statediagram', 'journey',
		'unknown']
	expected := [DiagramType.flowchart, .mindmap, .class_diagram, .state_diagram, .unhandled,
		.sequence_diagram]
	for index in 0 .. cases.len {
		node := element('svg', {
			'class': cases[index].clone()
		})
		assert detect_diagram_type(&node) == expected[index]
	}
	no_class := element('svg', map[string]string{})
	assert detect_diagram_type(&no_class) == .sequence_diagram
}

fn test_legend_colors_stop_at_eight_and_empty_group_does_not_open_plot() {
	theme := MermaidTheme{}
	mut events := []Event{}
	for _ in 0 .. 9 {
		events << make_event(.start, 'g', {
			'class': 'legend'
		})
		events << make_event(.empty, 'rect', map[string]string{})
		events << make_event(.end, 'g', map[string]string{})
	}
	events << make_event(.empty, 'g', {
		'class': 'plot'
	})
	events << make_event(.empty, 'rect', map[string]string{})
	mut iterator := process(array_source(events), &theme)
	for index in 0 .. 9 {
		_ := next_ok(mut iterator)
		rectangle := next_ok(mut iterator)
		assert css_class(&rectangle) == if index < 8 { 'zed-chart-${index}' } else { '' }
		_ := next_ok(mut iterator)
	}
	_ := next_ok(mut iterator)
	outside := next_ok(mut iterator)
	assert css_class(&outside) == ''
	assert iterator.next() == none
}

fn test_plot_depth_ignores_self_closing_groups_and_only_first_stroke_path() {
	theme := MermaidTheme{}
	events := [
		make_event(.start, 'g', {
			'class': 'plot'
		})
		make_event(.empty, 'g', map[string]string{})
		make_event(.empty, 'rect', map[string]string{})
		make_event(.start, 'g', map[string]string{})
		make_event(.empty, 'path', {
			'stroke': 'red'
		})
		make_event(.empty, 'path', {
			'stroke': 'blue'
		})
		make_event(.end, 'g', map[string]string{})
		make_event(.end, 'g', map[string]string{})
		make_event(.empty, 'rect', map[string]string{})
	]
	mut iterator := process(array_source(events), &theme)
	_ := next_ok(mut iterator)
	_ := next_ok(mut iterator)
	rect := next_ok(mut iterator)
	assert css_class(&rect) == 'zed-chart-0'
	_ := next_ok(mut iterator)
	first := next_ok(mut iterator)
	assert css_class(&first) == 'zed-chart-1'
	second := next_ok(mut iterator)
	assert css_class(&second) == ''
	_ := next_ok(mut iterator)
	_ := next_ok(mut iterator)
	outside := next_ok(mut iterator)
	assert css_class(&outside) == '' && !iterator.in_plot
}

fn test_pie_colors_wrap_and_quadrant_points_follow_theme_count() {
	theme := MermaidTheme{ accent_colors: ['red', 'green', 'blue'] }
	mut events := []Event{}
	for _ in 0 .. 10 {
		events << make_event(.empty, 'path', {
			'class': 'pieCircle'
		})
	}
	for _ in 0 .. 4 {
		events << make_event(.empty, 'g', {
			'class': 'data-point'
		})
	}
	mut iterator := process(array_source(events), &theme)
	for index in 0 .. 10 {
		pie := next_ok(mut iterator)
		assert css_class(&pie) == 'pieCircle zed-chart-${index % 8}'
	}
	for index in 0 .. 4 {
		point := next_ok(mut iterator)
		assert css_class(&point) == 'data-point zed-accent-${index % 3}'
	}
	assert theme.accent_colors.len == 3
}

fn observed_handler(mut state HandlerState, incoming Event) !Event {
	state.counters['calls']++
	if incoming.element.name == 'bad' { return error('handler failed') }
	if incoming.element.name == 'svg' {
		name := 'handler-${state.diagram}-${state.accent_count}'
		return add_to_event(&incoming, &incoming.element, &name)
	}
	return incoming
}

fn test_handler_routing_state_and_errors_skip_chart_processing() {
	theme := MermaidTheme{ accent_colors: ['red', 'blue'] }
	adapters := HandlerAdapters{ class_diagram: observed_handler, mindmap: observed_handler, sequence: observed_handler }
	for raw in ['flowchart', 'classDiagram', 'statediagram', 'mindmap', ''] {
		events := [make_event(.start, 'svg', {
			'class': raw.clone()
		}), make_event(.empty, 'bad', map[string]string{}), make_event(.empty, 'path', {
			'class': 'pieCircle'
		})]
		mut iterator := process_with_handlers(array_source(events), &theme, adapters)
		svg := next_ok(mut iterator)
		assert css_class(&svg).contains('handler-')
		failed := iterator.next()?
		assert failed.error_text? == 'handler failed'
		pie := next_ok(mut iterator)
		assert css_class(&pie) == 'pieCircle zed-chart-0'
		assert iterator.state.counters['calls'] == 3
	}
}

fn test_missing_handlers_report_explicit_error_but_journey_passes_through() {
	theme := MermaidTheme{}
	mut missing := process(array_source([make_event(.start, 'svg', {
		'class': 'flowchart'
	})]), &theme)
	item := missing.next()?
	assert item.error_text?.contains('adapter is not connected')
	mut journey := process(array_source([
		make_event(.start, 'svg', {
			'class': 'journey'
		}),
		make_event(.empty, 'g', {
			'class': 'data-point'
		}),
	]), &theme)
	_ := next_ok(mut journey)
	point := next_ok(mut journey)
	assert css_class(&point) == 'data-point'
}

struct ErrorSource {
mut:
	index int
}

fn (mut source ErrorSource) next() ?EventItem {
	source.index++
	if source.index == 1 { return EventItem{ error_text: 'upstream parse error' } }
	if source.index == 2 {
		return EventItem{
			event: make_event(.empty, 'path', {
				'class': 'pieCircle'
			})
		}
	}
	return none
}

fn test_iterator_propagates_input_error_and_resumes_without_incrementing_colors() {
	theme := MermaidTheme{}
	mut iterator := process(ErrorSource{}, &theme)
	failure := iterator.next()?
	assert failure.error_text? == 'upstream parse error'
	pie := next_ok(mut iterator)
	assert css_class(&pie) == 'pieCircle zed-chart-0'
	assert iterator.next() == none
}

fn iterator_after_theme_scope() AccentColors {
	theme := MermaidTheme{ accent_colors: ['red', 'green'] }
	return process(array_source([make_event(.empty, 'g', {
		'class': 'data-point'
	})]), &theme)
}

fn consume_theme(theme MermaidTheme) int { return theme.accent_colors.len }

fn test_iterator_owns_immutable_snapshot_after_theme_move_and_scope_exit() {
	mut escaped := iterator_after_theme_scope()
	point := next_ok(mut escaped)
	assert css_class(&point) == 'data-point zed-accent-0'
	theme := MermaidTheme{ accent_colors: ['red'] }
	mut retained := process(array_source([make_event(.empty, 'g', {
		'class': 'data-point'
	})]), &theme)
	assert consume_theme(theme) == 1
	retained_point := next_ok(mut retained)
	assert css_class(&retained_point) == 'data-point zed-accent-0'
}

fn test_rust_numeric_and_unicode_whitespace_parity() {
	number := element('g', {
		'transform': 'translate(\u20031.5\u2003, 2)'
	})
	assert parse_translate(&number)?.x == 1.5
	for raw in ['translate(1_000, 2)', 'translate(1, 2_0)'] {
		malformed := element('g', {
			'transform': raw.clone()
		})
		assert parse_translate(&malformed) == none
	}
	overflow := element('g', {
		'transform': 'translate(1e999, -NaN)'
	})
	parsed_overflow := parse_translate(&overflow)?
	assert parsed_overflow.x > 1.7976931348623157e308
	assert parsed_overflow.y != parsed_overflow.y
	signed_nan := element('g', {
		'transform': 'translate(+nAn, -NAN)'
	})
	parsed_nan := parse_translate(&signed_nan)?
	assert parsed_nan.x != parsed_nan.x && parsed_nan.y != parsed_nan.y
	classified := element('svg', {
		'class': 'unused\u2003flowchart'
	})
	assert detect_diagram_type(&classified) == .flowchart
	for raw in ['&#1_0;', '&#x_41;', '&#-1;', '&#x110000;'] {
		if _ := normalize_attribute(&raw) {
			assert false
		}
	}
}
