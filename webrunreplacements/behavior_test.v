module webrunreplacements

fn source_glyph(index int, x f32, id u32, color bool) ShapedGlyph {
	return ShapedGlyph{id:id,position:Point{x:x,y:2},index:index,is_emoji:color}
}
fn fixture_glyph(index int) ShapedGlyph { return source_glyph(index * 2,f32(index) * 10,u32(index),false) }
fn make_layout(lengths []int) LineLayout {
	mut index := 0
	mut runs := []ShapedRun{cap:16}
	for font_id, length in lengths {
		mut glyphs := []ShapedGlyph{cap:32}
		for offset in 0 .. length { glyphs << fixture_glyph(index + offset) }
		index += length
		runs << shaped_run(u64(font_id),glyphs)
	}
	return LineLayout{runs:runs,width:f32(index)*10,font_size:14,ascent:11,descent:3,len:index*2}
}
fn replacement(start int, end int, font_id u64, delta f32) Replacement {
	mut value := fixture_glyph(start)
	value.id = 999
	value.position.x++
	value.position.y = 7
	value.is_emoji = true
	return Replacement{glyph_range:Range{start:start,end:end},font_id:font_id,glyph:value,width_delta:delta}
}
struct FlatGlyph implements Copy { font_id u64; glyph ShapedGlyph }
fn flattened(layout &LineLayout) []FlatGlyph {
	mut result := []FlatGlyph{}
	for run_index in 0 .. layout.runs.len {
		for glyph_index in 0 .. layout.runs[run_index].glyph_count() {
			result << FlatGlyph{font_id:layout.runs[run_index].font_id,glyph:layout.runs[run_index].glyph(glyph_index)}
		}
	}
	return result
}
fn reference(mut layout LineLayout, replacements []Replacement) {
	original := flattened(layout)
	mut output := []ShapedRun{}
	mut current := 0
	mut consumed_end := 0
	mut shift := f32(0)
	for index, original_glyph in original {
		if index < consumed_end { continue }
		mut value := original_glyph.glyph
		mut font_id := original_glyph.font_id
		if current < replacements.len && replacements[current].glyph_range.start == index {
			consumed_end = replacements[current].glyph_range.end
			font_id = replacements[current].font_id
			delta := replacements[current].width_delta
			value = replacements[current].glyph
			value.position.x += shift
			shift += delta
			current++
		} else { value.position.x += shift }
		if output.len > 0 && output[output.len - 1].font_id == font_id {
			output[output.len - 1].buffers[0] << value
		} else { output << shaped_run(font_id,[value]) }
	}
	layout.runs = output
	layout.width += shift
}
fn assert_equal(actual &LineLayout, expected &LineLayout) {
	assert flattened(actual) == flattened(expected)
	assert actual.width == expected.width
	assert actual.font_size == expected.font_size && actual.ascent == expected.ascent
	assert actual.descent == expected.descent && actual.len == expected.len
}
fn test_candidates_capture_byte_bounds_and_next_glyph_without_flattening() {
	text := '中a文 '
	mut layout := make_layout([2,0,2])
	layout.width = 50
	layout.runs[0].replace_glyphs([source_glyph(0,0,0,false),source_glyph(3,10,1,false)])
	layout.runs[2].replace_glyphs([source_glyph(4,25,0,false),source_glyph(7,40,3,false)])
	fonts := [FontRun{len:text.len,font_id:7}]
	candidates := collect_candidates(&text,&fonts,&layout)
	assert candidates.len == 2
	assert candidates[0].source == Range{start:0,end:3}
	assert candidates[0].font_id == 7
	first := candidates[0].glyphs or { panic('missing span') }
	assert first == GlyphSpan{range:Range{start:0,end:1},position:Point{x:0,y:2},end_x:10,contiguous:true,missing:true,native_color:false}
	last := candidates[1].glyphs or { panic('missing span') }
	assert candidates[1].source == Range{start:4,end:7}
	assert last.range == Range{start:2,end:3} && last.position.x == 25 && last.end_x == 40
}
fn test_candidates_keep_graphemes_across_same_font_boundaries() {
	text := 'が'
	mut layout := make_layout([1,1])
	layout.runs[0].replace_glyphs([source_glyph(0,0,0,false)])
	layout.runs[1].replace_glyphs([source_glyph(3,10,0,false)])
	mut fonts := [FontRun{len:3,font_id:7},FontRun{len:3,font_id:7}]
	candidates := collect_candidates(&text,&fonts,&layout)
	assert candidates.len == 1
	span := candidates[0].glyphs or { panic('missing span') }
	assert span.range == Range{start:0,end:2} && span.contiguous && span.position.x == 0 && span.end_x == layout.width
	fonts[1].font_id = 8
	assert collect_candidates(&text,&fonts,&layout).len == 0
}
fn test_candidates_handle_nonmonotonic_and_disjoint_source_indices() {
	text := '中文'
	mut layout := make_layout([3])
	layout.width = 50
	layout.runs[0].replace_glyphs([source_glyph(3,0,0,false),source_glyph(0,20,0,false),source_glyph(3,30,0,false)])
	fonts := [FontRun{len:6,font_id:7}]
	candidates := collect_candidates(&text,&fonts,&layout)
	first := candidates[0].glyphs or { panic('missing first span') }
	last := candidates[1].glyphs or { panic('missing last span') }
	assert first.range == Range{start:1,end:2} && first.position.x == 20 && first.end_x == 30 && first.contiguous
	assert last.range == Range{start:0,end:3} && last.position.x == 0 && last.end_x == 50 && !last.contiguous
}
fn test_candidates_preserve_native_coverage_and_color() {
	text := '😀'
	fonts := [FontRun{len:text.len,font_id:7}]
	mut layout := make_layout([1])
	for id in [u32(0),1] {
		for color in [false,true] {
			layout.runs[0].replace_glyphs([source_glyph(0,0,id,color)])
			candidates := collect_candidates(&text,&fonts,&layout)
			span := candidates[0].glyphs or { panic('missing span') }
			assert candidates[0].color && candidates[0].is_emoji
			assert span.missing == (id == 0) && span.native_color == color
		}
	}
	layout.runs[0].replace_glyphs([]ShapedGlyph{})
	candidates := collect_candidates(&text,&fonts,&layout)
	assert candidates[0].glyphs == none
}
fn test_candidate_empty_fonts_partial_coverage_and_zero_runs() {
	text := '中文😀'
	layout := make_layout([]int{})
	empty := []FontRun{}
	assert collect_candidates(&text,&empty,&layout).len == 0
	fonts := [FontRun{len:0,font_id:0},FontRun{len:3,font_id:1},FontRun{len:0,font_id:2}]
	candidates := collect_candidates(&text,&fonts,&layout)
	assert candidates.len == 1 && candidates[0].source.end == 3 && candidates[0].font_id == 1
}
fn test_no_replacements_preserves_empty_runs_and_allocations() {
	mut layout := make_layout([0,3,0])
	pointer := layout.runs.data
	glyph_pointer := layout.runs[1].buffers[0].data
	apply_replacements(mut layout,[]Replacement{})
	assert layout.runs.len == 3
	assert layout.runs.data == pointer && layout.runs[1].buffers[0].data == glyph_pointer
	expected := make_layout([0,3,0])
	assert_equal(&layout,&expected)
	mut empty := make_layout([]int{})
	apply_replacements(mut empty,[]Replacement{})
	assert empty.runs.len == 0
}
fn test_whole_run_reuses_outer_and_glyph_allocations() {
	mut layout := make_layout([8])
	pointer := layout.runs.data
	capacity := layout.runs.cap
	glyph_pointer := layout.runs[0].buffers[0].data
	glyph_capacity := layout.runs[0].buffers[0].cap
	apply_replacements(mut layout,[replacement(0,8,9,-20)])
	assert layout.runs.data == pointer && layout.runs.cap == capacity
	assert layout.runs[0].buffers[0].data == glyph_pointer && layout.runs[0].buffers[0].cap == glyph_capacity
	assert layout.runs[0].font_id == 9 && layout.runs[0].glyph_count() == 1
}
fn test_splits_reuse_prefix_unaffected_and_emptied_buffers() {
	mut actual := make_layout([4,4,3])
	outer := actual.runs.data
	prefix := actual.runs[0].buffers[0].data
	emptied := actual.runs[1].buffers[0].data
	emptied_capacity := actual.runs[1].buffers[0].cap
	unaffected := actual.runs[2].buffers[0].data
	apply_replacements(mut actual,[replacement(2,8,9,-3)])
	assert actual.runs.data == outer && actual.runs[0].buffers[0].data == prefix
	assert actual.runs[1].buffers[0].data == emptied && actual.runs[1].buffers[0].cap == emptied_capacity
	assert actual.runs[2].buffers[0].data == unaffected
	mut expected := make_layout([4,4,3])
	reference(mut expected,[replacement(2,8,9,-3)])
	assert_equal(&actual,&expected)
}
fn split_replacements() []Replacement { return [replacement(1,2,9,3),replacement(3,5,8,-7),replacement(6,10,9,2)] }
fn test_multiple_splits_and_cumulative_shifts() {
	mut actual := make_layout([7,2,3])
	outer := actual.runs.data
	mut expected := make_layout([7,2,3])
	apply_replacements(mut actual,split_replacements())
	reference(mut expected,split_replacements())
	assert_equal(&actual,&expected)
	assert actual.runs.data == outer
}
fn choice_replacements(choices int) []Replacement {
	mut result := []Replacement{}
	for index in 0 .. 4 {
		choice := (choices >> (2 * index)) & 3
		match choice {
			1 { result << replacement(index,index+1,0,2) }
			2 { result << replacement(index,index+1,9,-3) }
			3 { if result.len > 0 && result[result.len-1].glyph_range.end == index { result[result.len-1].glyph_range.end++ } }
			else {}
		}
	}
	return result
}
fn test_exhaustive_small_streams_match_flattened_reference() {
	mut cases := 0
	for first in 0 .. 5 {
		for second in 0 .. 5-first {
			for choices in 0 .. 256 {
				mut actual := make_layout([first,0,second,4-first-second])
				mut expected := make_layout([first,0,second,4-first-second])
				apply_replacements(mut actual,choice_replacements(choices))
				reference(mut expected,choice_replacements(choices))
				assert_equal(&actual,&expected)
				cases++
			}
		}
	}
	assert cases == 3840
}
