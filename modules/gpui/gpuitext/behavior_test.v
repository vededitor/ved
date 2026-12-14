module gpuitext

import math
import sync.arc
import modules.gpui.gpuistyle

struct MockGeometry implements Drop {
	length int
	width  f32
	wrap   int
	rows   int
}

fn (geometry &MockGeometry) len() int { return geometry.length }

fn (geometry &MockGeometry) size(height f32) Size {
	return Size{geometry.width, f32(geometry.rows) * height}
}

fn (geometry &MockGeometry) index_for_position(position Point, height f32) TextIndex {
	row := int(math.floor(position.y / height))
	column := int(math.floor(position.x / 10))
	index := if geometry.wrap > 0 { row * geometry.wrap + column } else { column }
	return TextIndex{if index < 0 {
		0
	} else if index > geometry.length {
		geometry.length
	} else {
		index
	}, position.x >= 0 && position.y >= 0 && row < geometry.rows && position.x <= geometry.width && index <= geometry.length}
}

fn (geometry &MockGeometry) position_for_index(index int, height f32) ?Point {
	if index < 0 || index > geometry.length { return none }
	return if geometry.wrap > 0 {
		Point{f32(index % geometry.wrap) * 10, f32(index / geometry.wrap) * height}
	} else {
		Point{f32(index) * 10, 0}
	}
}

struct MockTextHost {
mut:
	style               TextStyle
	measures            []TextMeasure
	shapes              int
	truncations         int
	wrapped_truncations int
	shape_fails         bool
	paint_fails         bool
	honest_width        ?f32
	paint_events        []string
	errors              []string
	generation          u64 = 1
}

fn mock_host() MockTextHost {
	mut style := gpuistyle.default_text_style()
	style.font_size = gpuistyle.pixels(10)
	style.line_height = gpuistyle.pixels(20)
	return MockTextHost{ style: style }
}

fn (host &MockTextHost) text_style() TextStyle { return host.style.clone() }

fn (_ &MockTextHost) rem_size() f32 { return 16 }

fn (_ &MockTextHost) scale_factor() f32 { return 1 }

fn (host &MockTextHost) font_generation() u64 { return host.generation }

fn (_ &MockTextHost) pixel_snap(value f32) f32 { return f32(math.round(value)) }

fn (mut host MockTextHost) request_keyed_measure(measure TextMeasure) LayoutId {
	host.measures << measure
	return LayoutId(host.measures.len)
}

fn (mut host MockTextHost) shape_text(text SharedString, _ f32, _ &[]TextRun, wrap_width ?f32, line_clamp ?int) ![]WrappedLine {
	host.shapes++
	if host.shape_fails { return error('shaping failed') }
	mut result := []WrappedLine{}
	content := text.str()
	for raw in content.split('\n') {
		mut boundaries := []int{}
		mut wrap := 0
		if width := wrap_width {
			wrap = int(width / 10)
			if wrap > 0 {
				for index := wrap; index < raw.len; index += wrap { boundaries << index }
			}
		}
		width := host.honest_width or {
			if wrap > 0 {
				f32(if raw.len < wrap { raw.len } else { wrap }) * 10
			} else {
				f32(raw.len) * 10
			}
		}
		rows := boundaries.len + 1
		result << WrappedLine{ layout: arc.new(WrappedLineLayout{ geometry: MockGeometry{raw.len, width, wrap, rows}, wrap_boundaries: boundaries }), text: gpuistyle.shared_string(raw.clone()) }
		if limit := line_clamp {
			if result.len >= limit { break }
		}
	}
	return result
}

fn (mut host MockTextHost) truncate_line(_ SharedString, _ gpuistyle.Font, _ f32, _ f32, _ &SharedString, _ &[]TextRun, _ TruncateFrom) TruncatedText {
	host.truncations++
	return TruncatedText{gpuistyle.shared_string('cut'.to_owned()), [host.style.to_run(3)]}
}

fn (mut host MockTextHost) truncate_wrapped_line(_ SharedString, _ gpuistyle.Font, _ f32, _ f32, _ int, _ &SharedString, _ &[]TextRun, _ TruncateFrom) TruncatedText {
	host.wrapped_truncations++
	return TruncatedText{gpuistyle.shared_string('wrap'.to_owned()), [host.style.to_run(4)]}
}

fn (mut host MockTextHost) paint_line(_ &WrappedLine, origin Point, _ f32, _ gpuistyle.TextAlign, _ Bounds, pass TextPaintPass) ! {
	host.paint_events << '${pass}:${origin.y}'
	if host.paint_fails { return error('paint failed') }
}

fn (mut host MockTextHost) log_error(message string) { host.errors << message }

fn available(width f32) AvailableSize {
	return AvailableSize{ width: AvailableSpace{.definite, width}, height: AvailableSpace{ kind: .max_content } }
}

fn test_text_identity_accessibility_hash_and_borrow() {
	value := gpuistyle.shared_string('héllo'.to_owned())
	text := new_text(12, value)
	assert text.id() == ?ElementId(12)
	assert text.id_ref() != none
	assert text.a11y_role() == ?AccessibilityRole(.label)
	assert text.text().len() == 6
	mut node := AccessibilityNode{}
	text.write_a11y_info(mut node)
	assert node.value == 'héllo'
	inaccessible := new_inaccessible_text(text.text().clone())
	assert inaccessible.id() == none
	assert inaccessible.a11y_role() == none
	location := 'hello'
	assert hash_text_macro_location(&location) == u64(0xa430d84680aabd0b)
	assert text.with_id(13).id() == ?ElementId(13)
}

fn test_utf8_highlight_runs_and_font_override() {
	style := gpuistyle.default_text_style()
	text := 'aéz'
	mut runs := compute_runs(&text, &style, [HighlightRange{IndexRange{1, 3}, gpuistyle.HighlightStyle{ font_weight: 700 }}])
	assert runs.map(it.len) == [1, 2, 1]
	assert runs[1].font.weight == 700
	family := gpuistyle.shared_string('Mono'.to_owned())
	overrides := [FontFamilyOverride{IndexRange{1, 3}, family}]
	apply_font_family_overrides(mut runs, &overrides)
	assert runs[1].font.family.str() == 'Mono'
	assert runs[0].font.family.str() == '.SystemUIFont'
	assert !char_boundary(&text, 2)
	styled := new_styled_text(gpuistyle.shared_string(text.clone())).with_runs(runs)
	assert styled.text.len() == 4
}

fn test_delayed_highlights_and_overrides_consumed_at_layout() {
	mut host := mock_host()
	mut styled := new_styled_text(gpuistyle.shared_string('abc'.to_owned())).with_highlights([HighlightRange{IndexRange{0, 3}, gpuistyle.HighlightStyle{ font_weight: 700 }}]).with_font_family_overrides([FontFamilyOverride{IndexRange{0, 3}, gpuistyle.shared_string('Mono'.to_owned())}])
	assert styled.request_layout(mut host) == 1
	assert host.measures[0].runs.len == 1
	assert host.measures[0].runs[0].font.weight == 700
	assert host.measures[0].runs[0].font.family.str() == 'Mono'
	assert styled.delayed_highlights.len == 0 && styled.delayed_font_family_overrides.len == 0
}

fn test_measure_cache_final_layout_and_probe_retention() {
	mut host := mock_host()
	layout := new_text_layout()
	measure := layout.measurement(gpuistyle.shared_string('abcdef'.to_owned()), []RunList{}, &host)
	assert measure.measure(KnownSize{}, available(30), true, mut host) == Size{30, 40}
	assert host.shapes == 1
	assert measure.measure(KnownSize{}, available(30), true, mut host) == Size{30, 40}
	assert host.shapes == 1
	assert measure.measure(KnownSize{}, available(60), false, mut host) == Size{60, 20}
	assert layout.len() == 6
	assert layout.wrapped_text() == 'abc\ndef'
	assert measure.measure(KnownSize{}, available(60), true, mut host) == Size{60, 20}
	assert layout.wrapped_text() == 'abcdef'
}

fn test_truncation_honest_shape_bypass_and_wrapped_branch() {
	mut host := mock_host()
	host.style.white_space = .nowrap
	host.style.text_overflow = [gpuistyle.TextOverflow{ kind: .truncate, text: gpuistyle.shared_string('…'.to_owned()) }]
	host.honest_width = 20
	first := new_text_layout()
	measure := first.measurement(gpuistyle.shared_string('abcdef'.to_owned()), []RunList{}, &host)
	assert measure.measure(KnownSize{}, available(20), true, mut host).width == 20
	assert host.truncations == 0 && first.text() == 'abcdef'
	host.honest_width = none
	second := new_text_layout()
	other := second.measurement(gpuistyle.shared_string('abcdef'.to_owned()), []RunList{}, &host)
	other.measure(KnownSize{}, available(20), true, mut host)
	assert host.truncations == 1 && second.text() == 'cut'
	host.style.white_space = .normal
	host.style.line_clamp = 2
	third := new_text_layout()
	wrapped := third.measurement(gpuistyle.shared_string('abcdef'.to_owned()), []RunList{}, &host)
	wrapped.measure(KnownSize{}, available(20), true, mut host)
	assert host.wrapped_truncations == 1 && third.text() == 'wrap'
}

fn test_shaping_failure_measures_empty_and_logs() {
	mut host := mock_host()
	host.shape_fails = true
	layout := new_text_layout()
	measure := layout.measurement(gpuistyle.shared_string('abc'.to_owned()), []RunList{}, &host)
	assert measure.measure(KnownSize{}, available(100), true, mut host) == Size{}
	assert layout.len() == 0 && layout.text() == ''
	assert host.errors == ['shaping failed']
}

fn test_shared_measurement_reuse_and_changed_generation() {
	mut host := mock_host()
	previous_layout := new_text_layout()
	mut previous := previous_layout.measurement(gpuistyle.shared_string('abc'.to_owned()), []RunList{}, &host)
	previous.measure(KnownSize{}, available(100), true, mut host)
	previous_layout.prepaint(Bounds{0, 0, 100, 20}, previous.text.text())
	current_layout := new_text_layout()
	mut current := current_layout.measurement(gpuistyle.shared_string('abc'.to_owned()), []RunList{}, &host)
	assert current.reuse_measurement(mut previous)
	assert previous_layout.bounds() == Bounds{0, 0, 100, 20}
	assert current_layout.copy_measurement()[0].bounds == none
	old_lines := previous_layout.line_layouts()
	new_lines := current_layout.line_layouts()
	assert arc.ptr_eq(&old_lines[0], &new_lines[0])
	host.generation = 2
	next_layout := new_text_layout()
	mut changed := next_layout.measurement(gpuistyle.shared_string('abc'.to_owned()), []RunList{}, &host)
	assert !changed.reuse_measurement(mut current)
}

fn test_layout_mapping_newlines_wrapping_and_paint_passes() {
	mut host := mock_host()
	layout := new_text_layout()
	measure := layout.measurement(gpuistyle.shared_string('abcd\nef'.to_owned()), []RunList{}, &host)
	measure.measure(KnownSize{}, available(20), true, mut host)
	layout.prepaint(Bounds{10, 30, 20, 60}, measure.text.text())
	assert layout.text() == 'abcd\nef' && layout.wrapped_text() == 'ab\ncd\nef'
	assert layout.index_for_position(Point{15, 35}) == TextIndex{0, true}
	assert layout.index_for_position(Point{10, 29}) == TextIndex{0, false}
	assert layout.index_for_position(Point{10, 100}) == TextIndex{7, false}
	assert layout.position_for_index(5) == ?Point(Point{10, 70})
	assert layout.line_layout_for_index(7) != none
	layout.paint_background(mut host) or { panic(err) }
	layout.paint_foreground(mut host) or { panic(err) }
	assert host.paint_events == ['background:30.0', 'background:70.0', 'foreground:30.0',
		'foreground:70.0']
}

fn test_paint_errors_are_logged_after_precondition_checks() {
	mut host := mock_host()
	layout := new_text_layout()
	if _ := layout.paint_background(mut host) {
		assert false
	} else {
		assert err.msg() == 'measurement has not been performed'
	}
	measure := layout.measurement(gpuistyle.shared_string('a'.to_owned()), []RunList{}, &host)
	measure.measure(KnownSize{}, available(100), true, mut host)
	if _ := layout.paint_foreground(mut host) {
		assert false
	} else {
		assert err.msg() == 'prepaint has not been performed'
	}
	layout.prepaint(Bounds{0, 0, 100, 20}, measure.text.text())
	host.paint_fails = true
	layout.paint(measure.text.text(), mut host)
	assert host.errors == ['paint failed', 'paint failed']
}

struct InteractionMock {
mut:
	state         InteractiveTextState
	position      Point = Point{5, 5}
	hovered       bool  = true
	down          []MouseHandler
	up            []MouseHandler
	moves         []MouseHandler
	tooltips      []TooltipHandlers
	refreshes     int
	notifications []u64
	pointing      bool
}

fn (host &InteractionMock) interactive_state(_ ElementId) InteractiveTextState {
	return host.state.clone()
}

fn (host &InteractionMock) mouse_position() Point { return host.position }

fn (_ &InteractionMock) current_view() u64 { return 77 }

fn (host &InteractionMock) is_hovered(_ Hitbox) bool { return host.hovered }

fn (_ &InteractionMock) insert_hitbox(bounds Bounds) Hitbox { return Hitbox{1, bounds} }

fn (mut host InteractionMock) set_cursor_pointing_hand(_ Hitbox) { host.pointing = true }

fn (mut host InteractionMock) on_mouse_down(handler MouseHandler) { host.down << handler }

fn (mut host InteractionMock) on_mouse_up(handler MouseHandler) { host.up << handler }

fn (mut host InteractionMock) on_mouse_move(handler MouseHandler) { host.moves << handler }

fn (mut host InteractionMock) refresh() { host.refreshes++ }

fn (mut host InteractionMock) notify(view u64) { host.notifications << view }

fn (_ &InteractionMock) set_tooltip_on_window(_ &InteractiveTextState) ?u64 { return 9 }

fn (mut host InteractionMock) register_tooltip(handler TooltipHandlers) { host.tooltips << handler }

struct ClickObserver {
	value arc.Atomic[int]
}

fn (listener &ClickObserver) click(index int, mut _ InteractionHost) {
	listener.value.store(index + 1)
}

struct HoverObserver {
	value arc.Atomic[int]
}

fn (listener &HoverObserver) hover(index ?int, _ MouseEvent, mut _ InteractionHost) {
	listener.value.store(index or { -1 })
}

struct TooltipObserver {}

fn (_ &TooltipObserver) build(index int, mut _ InteractionHost) ?TooltipView {
	return TooltipView{u64(index + 10)}
}

fn measured_styled(mut host MockTextHost) StyledText {
	mut styled := new_styled_text(gpuistyle.shared_string('abcd'.to_owned()))
	styled.request_layout(mut host)
	measure := host.measures.pop()
	measure.measure(KnownSize{}, available(100), true, mut host)
	styled.prepaint(Bounds{0, 0, 100, 20})
	return styled
}

fn test_interactive_capture_hover_down_up_and_tooltip_state() {
	mut text_host := mock_host()
	mut host := InteractionMock{ state: new_interactive_state() }
	clicked := arc.new_atomic(0)
	hovered := arc.new_atomic(-99)
	mut text := new_interactive_text(1, measured_styled(mut text_host)).on_click([IndexRange{0, 3}], ClickObserver{clicked.clone()}).on_hover(HoverObserver{hovered.clone()}).tooltip(TooltipObserver{})
	hitbox := text.prepaint(1, Bounds{0, 0, 100, 20}, mut host)
	text.paint(1, hitbox, mut host, mut text_host)
	assert host.pointing && host.down.len == 1 && host.moves.len == 1 && host.tooltips.len == 1
	move := host.moves.pop()
	move.handle(MouseEvent{ position: Point{15, 5} }, .bubble, mut host)
	assert hovered.load() == 1 && host.notifications == [u64(77)]
	down := host.down.pop()
	down.handle(MouseEvent{ position: Point{5, 5} }, .capture, mut host)
	assert host.state.mouse_down_index() == none
	down.handle(MouseEvent{ position: Point{5, 5} }, .bubble, mut host)
	assert host.state.mouse_down_index() == ?int(0)
	tooltip := host.tooltips.pop()
	assert !tooltip.hovered(&host)
	text = text.on_click([IndexRange{0, 3}], ClickObserver{clicked.clone()})
	text.paint(1, hitbox, mut host, mut text_host)
	up := host.up.pop()
	up.handle(MouseEvent{ position: Point{15, 5} }, .bubble, mut host)
	assert clicked.load() == 1 && host.state.mouse_down_index() == none
	assert tooltip.hovered(&host) && tooltip.hovered_during_prepaint(&host)
	assert (tooltip.build(mut host) or { panic('tooltip') }).view.id == 10
}

__global geometry_drops int

fn (mut geometry MockGeometry) drop() { geometry_drops++ }

fn layout_release_probe() arc.Weak[LayoutCell] {
	mut host := mock_host()
	layout := new_text_layout()
	weak := layout.cell.downgrade()
	measure := layout.measurement(gpuistyle.shared_string('abc'.to_owned()), []RunList{}, &host)
	measure.measure(KnownSize{}, available(100), true, mut host)
	layout.prepaint(Bounds{0, 0, 100, 20}, measure.text.text())
	assert layout.index_for_position(Point{5, 5}).inside
	assert layout.position_for_index(1) == ?Point(Point{10, 0})
	measure.measure(KnownSize{}, available(40), false, mut host)
	assert geometry_drops == 1
	measure.measure(KnownSize{}, available(20), true, mut host)
	assert geometry_drops == 2
	return weak
}

fn test_shared_layout_and_native_geometry_release() {
	geometry_drops = 0
	weak := layout_release_probe()
	assert weak.upgrade() == none
	assert geometry_drops == 3
	geometry_drops = 0
	truncated_native_release_probe()
	assert geometry_drops == 2
}

fn truncated_native_release_probe() {
	mut host := mock_host()
	host.style.white_space = .nowrap
	host.style.text_overflow = [gpuistyle.TextOverflow{ kind: .truncate, text: gpuistyle.shared_string('…'.to_owned()) }]
	layout := new_text_layout()
	measure := layout.measurement(gpuistyle.shared_string('abcdef'.to_owned()), []RunList{}, &host)
	measure.measure(KnownSize{}, available(20), true, mut host)
	assert host.shapes == 2
	assert geometry_drops == 1
}

fn standalone_measure(host &TextHost) TextMeasure {
	layout := new_text_layout()
	return layout.measurement(gpuistyle.shared_string('abc'.to_owned()), []RunList{}, host)
}

fn test_unique_measurement_reuse_moves_owned_lines() {
	mut host := mock_host()
	mut previous := standalone_measure(&host)
	assert previous.element_state.strong_count() == 1
	previous.measure(KnownSize{}, available(100), true, mut host)
	previous.element_state.prepaint(Bounds{0, 0, 100, 20}, previous.text.text())
	mut current := standalone_measure(&host)
	assert current.reuse_measurement(mut previous)
	assert previous.element_state.copy_measurement().len == 0
	assert current.element_state.copy_measurement()[0].bounds == none
	assert current.element_state.text() == 'abc'
	assert !current.reuse_measurement(mut previous)
}
