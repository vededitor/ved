// vtest vflags: -ownership
module mermaidelementfixup

fn test_css_rewrite_preserves_borrowed_cases_and_other_properties() {
 style := 'stroke: red; background-color: WHITE; opacity: 1'
 bg := '#123'
 assert rewrite_background_style(&style, &bg)? == 'stroke: red; background-color:#123; opacity: 1'
 unchanged := 'background: white;'
 assert rewrite_background_style(&unchanged, &bg) == none
 family := 'Mono'
 fonts := ' font-family: old; stroke: blue; FONT-FAMILY: old2; '
 assert rewrite_font_style(&fonts, &family)? == 'stroke: blue; font-family: Mono;'
 ready := 'font-family: Mono; fill: red'
 assert rewrite_font_style(&ready, &family) == none
}
fn test_rect_dimensions_and_text_fill() {
 for value in ['', 'NaN', 'inf', '-1', '0'] {
  e := Element{attributes: [Attribute{name: 'width', value: value.clone()}, Attribute{name: 'height', value: '10'}]}
  assert is_bad_rect(&e)!
 }
 e := Element{attributes: [Attribute{name: 'width', value: '100%'}, Attribute{name: 'height', value: '1px'}]}
 assert !is_bad_rect(&e)!
 mut f := process([], &Theme{background_css: '#111', text_color_css: '#ddd', font_family: 'Mono'})
 text := Event{kind: .start, element: Element{name: 'text', attributes: [Attribute{name: 'fill', value: '#333'}]}}
 result := f.process_event(text)!
 actual := result.value?
 assert actual.element.attributes[0].value == '#ddd'
 assert actual.element.attributes.len == 3
}
fn test_skip_nested_invalid_rect_and_keep_stream_errors() {
 mut f := process([
  XmlResult{event: Event{kind: .start, element: Element{name: 'rect'}}},
  XmlResult{event: Event{kind: .start, element: Element{name: 'g'}}},
  XmlResult{error_message: 'reader failed'},
  XmlResult{event: Event{kind: .end}},
  XmlResult{event: Event{kind: .end}},
  XmlResult{event: Event{kind: .text, payload: 'visible'}},
 ], &Theme{})
 assert f.next()?.error_message == 'reader failed'
 assert f.next()?.event?.payload == 'visible'
 assert f.next() == none
}
