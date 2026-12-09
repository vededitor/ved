// vtest vflags: -ownership
module syntaxtheme

import sync.arc

fn test_duplicate_names_dotted_ancestors_and_borrowed_runs() {
	theme := new_theme([
		NamedHighlight{name:'foo',style:HighlightStyle{font_weight:f32(100)}},
		NamedHighlight{name:'foo.bar',style:HighlightStyle{font_style:FontStyle.italic}},
		NamedHighlight{name:'foo',style:HighlightStyle{font_weight:f32(300)}},
	])
	name := 'foo.bar.baz'
	assert (theme.highlight_id(&name) or { panic('missing prefix') }) == 1
	other := 'foobar'
	assert theme.highlight_id(&other) == none
	assert theme.get_capture_name(0) == none
	assert *(theme.get_capture_name(2) or { panic('missing duplicate name') }) == 'foo'
	runs := [Run{0,2,0},Run{2,4,99},Run{4,8,1}]
	mut resolved := theme.resolve_runs(&runs)
	assert (resolved.next() or { panic('missing first run') }).end == 2
	assert (resolved.next() or { panic('missing last run') }).start == 4
	assert resolved.next() == none
}

fn test_merges_preserve_all_optional_base_fields_and_arc_identity() {
	base := arc.new(new_theme([NamedHighlight{name:'keyword',style:HighlightStyle{
		color:Hsla{h:0.1,s:1,l:0.5},font_weight:f32(400),font_style:FontStyle.normal,
		background_color:Hsla{l:0.2},underline:UnderlineStyle{thickness:1},
		strikethrough:UnderlineStyle{thickness:2},fade_out:f32(0.25)
	}}]))
	same := merge(base.clone(),[]NamedHighlight{})
	assert arc.ptr_eq(&base,&same)
	merged := merge(base.clone(),[
		NamedHighlight{name:'keyword',style:HighlightStyle{font_style:FontStyle.italic}},
		NamedHighlight{name:'new',style:HighlightStyle{font_weight:f32(600)}},
	])
	name := 'keyword'
	style := merged.get().style_for_name(&name) or { panic('missing keyword') }
	assert (style.font_style or { panic('no style') }) == .italic
	assert (style.font_weight or { panic('no weight') }) == 400
	assert (style.underline or { panic('no underline') }).thickness == 1
	assert (style.strikethrough or { panic('no strike') }).thickness == 2
	assert (style.fade_out or { panic('no fade') }) == 0.25
	assert (base.get().style_for_name(&name) or { panic('missing original') }).font_style == ?FontStyle(.normal)
}

fn test_colors_json_and_bundled_one_dark() {
	red := '#ff000080'
	color := hex_to_hsla(&red)
	assert color.h == 0 && color.s == 1 && color.l == 0.5
	assert color.a > 0.50 && color.a < 0.51
	invalid := '#nothex'
	assert hex_to_hsla(&invalid) == Hsla{}
	wire := '{"themes":[{"name":"demo","style":{"syntax":{"z":{"font_weight":700},"a":{"color":"#00ff00","font_style":"oblique"}}}}]}'
	name := 'demo'
	theme := load_theme(&wire,&name)
	assert *(theme.get().get_capture_name(0) or { panic('missing first capture') }) == 'a'
	bundled := one_dark()
	assert bundled.get().highlights.len > 10
}
