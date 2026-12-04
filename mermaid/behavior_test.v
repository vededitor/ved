// vtest vflags: -ownership
module mermaid

import math
import sync.arc

struct TestHost {
	MissingHost
mut:
	jobs           []RenderJob
	resets         []CopyReset
	parse_calls    int
	render_calls   int
	notifications  int
	dropped        []u64
	zoom           f32 = 1
	zoom_callbacks int
	stopped        int
	code_visible   bool
	copied         bool
	clipboard      string
}

fn (mut h TestHost) enqueue_render(job RenderJob) ! { h.jobs << job }

fn (mut h TestHost) render_to_svg(contents &string, _ &MermaidTheme) !string {
	if contents.contains('invalid') { return error('invalid diagram') }
	return contents.clone()
}

fn (mut h TestHost) parse_svg(_ &string) !ParsedSvg {
	h.parse_calls++
	return ParsedSvg{ id: u64(h.parse_calls) }
}

fn (mut h TestHost) render_parsed(_ &ParsedSvg, scale f32) !RenderImage {
	h.render_calls++
	return RenderImage{ id: u64(h.render_calls), width: u32(400 * scale), height: u32(200 * scale) }
}

fn (mut h TestHost) drop_image(image arc.Arc[RenderImage]) { h.dropped << image.get().id }

fn (mut h TestHost) notify(_ u64) { h.notifications++ }

fn (mut h TestHost) text_color_for_background(color u32) u32 { return ~color }

fn (mut h TestHost) font_name_with_fallbacks(family &string, fallback string) string {
	return '${family}, ${fallback}'
}

fn (mut h TestHost) zoom_level(_ u64, _ int) f32 { return h.zoom }

fn (mut h TestHost) set_zoom_level(_ u64, _ int, zoom f32) {
	h.zoom = f32(math.min(math.max(zoom, 1), 2))
}

fn (mut h TestHost) on_zoom(_ u64) { h.zoom_callbacks++ }

fn (mut h TestHost) stop_propagation() { h.stopped++ }

fn (mut h TestHost) showing_code(_ u64, _ int) bool { return h.code_visible }

fn (mut h TestHost) toggle_tab(_ u64, _ int) { h.code_visible = !h.code_visible }

fn (mut h TestHost) insert_copied(_ u64, _ &string) { h.copied = true }

fn (mut h TestHost) remove_copied(_ u64, _ &string) { h.copied = false }

fn (mut h TestHost) write_clipboard(code string) { h.clipboard = code }

fn (mut h TestHost) schedule_copy_reset(reset CopyReset, delay_ms u64) ! {
	assert delay_ms == 2000
	h.resets << reset
}

fn (mut h TestHost) scroll_handle(_ u64, source_offset int) u64 { return u64(source_offset + 1) }

fn run_next(mut host TestHost) {
	job := host.jobs.pop()
	job.execute(mut host)
}

fn test_info_supported_types_and_extraction() {
	info := 'mermaid 2'
	assert parse_mermaid_info(&info) == ?u32(10)
	large := 'mermaid 9999'
	assert parse_mermaid_info(&large) == ?u32(500)
	invalid := 'mermaid nope'
	assert parse_mermaid_info(&invalid) == ?u32(100)
	source := 'graph TD\n'
	events := [MarkdownEvent{ source_range: Range{0, source.len}, is_code_block_start: true, fenced_closed: true, kind: .fenced_lang, info: 'mermaid 150', content_range: Range{0, source.len} }]
	diagrams := extract_mermaid_diagrams(&source, &events)
	assert diagrams.len == 1
	assert diagrams[0].contents.contents == 'graph TD'
	assert diagrams[0].contents.scale == 150
	unsupported := 'sankey-beta\nA,B,1'
	assert !is_supported_diagram_type(&unsupported)
	allowed := '  SEQUENCEDIAGRAM\nA->B: Hi'
	assert is_supported_diagram_type(&allowed)
}

fn test_cache_render_fallback_and_rerasterize() {
	entity := arc.new(MarkdownHandle{ id: 1 })
	theme := MermaidTheme{}
	contents := DiagramContents{ contents: 'graph TD' }
	diagrams := [ParsedDiagram{ source_offset: 0, contents: contents.clone() },
		ParsedDiagram{ source_offset: 20, contents: contents.clone() }]
	mut state := MermaidState{}
	mut host := TestHost{}
	state.update(&diagrams, fn (_ int) f32 { return 1.0 }, &entity, &theme, mut host) or { panic(err) }
	assert host.jobs.len == 1
	assert state.has_pending_render()
	run_next(mut host)
	assert !state.has_pending_render()
	natural := state.natural_size(&contents) or { panic('missing natural size') }
	assert natural == Size{200, 100}
	state.rerasterize_diagram(&contents, 2, &entity, mut host) or { panic(err) }
	assert state.has_pending_render()
	style := MarkdownStyle{}
	rendered := render_mermaid_diagram(&diagrams[0], &state, &style, entity.clone(), 0, false, 2, .visible, none, mut host)
	assert rendered.children[0].kind == 'h_flex'
	assert rendered.children[1].properties['scrollbars'] == 'always_visible_horizontal'
	run_next(mut host)
	assert host.parse_calls == 1
	assert host.render_calls == 2
	assert state.natural_size(&contents) or { panic('no size') } == Size{200, 100}
	assert host.dropped.len == 1
	state.rerasterize_diagram(&contents, 2.0001, &entity, mut host) or { panic(err) }
	assert host.jobs.len == 0
	state.clear(mut host)
	assert !state.has_pending_render()
}

fn test_zoom_callbacks_and_copy_timer() {
	entity := arc.new(MarkdownHandle{ id: 9 })
	action := on_mermaid_zoom_scroll(entity.clone(), 0, ZoomCallback{ id: 1 })
	mut host := TestHost{}
	action.scroll(ScrollEvent{ y: -3, control: true }, mut host)
	assert host.zoom_callbacks == 0
	action.scroll(ScrollEvent{ y: 10, precise_pixels: true, control: true }, mut host)
	assert math.abs(host.zoom - 1.05) < 0.00001
	assert host.zoom_callbacks == 1
	assert host.stopped == 2
	action.scroll(ScrollEvent{ y: 10 }, mut host)
	assert host.stopped == 2
	copy_action := Action{ entity: entity.clone(), kind: .copy_code, code: 'graph TD', element_id: 'copy' }
	copy_action.click(mut host) or { panic(err) }
	assert host.copied
	assert host.clipboard == 'graph TD'
	reset := host.resets.pop()
	reset.run(mut host)
	assert !host.copied
}

fn test_dropping_cached_task_cancels_queued_render() {
	entity := arc.new(MarkdownHandle{ id: 1 })
	theme := MermaidTheme{}
	diagrams := [ParsedDiagram{ contents: DiagramContents{ contents: 'graph TD' } }]
	mut state := MermaidState{}
	mut host := TestHost{}
	state.update(&diagrams, fn (_ int) f32 { return 1 }, &entity, &theme, mut host) or { panic(err) }
	state.clear(mut host)
	run_next(mut host)
	assert host.render_calls == 0
}

fn test_render_cell_releases_nested_image_and_svg_owners() {
	mut image := arc.new(RenderImage{ id: 41, width: 2, height: 3 })
	mut parsed := arc.new(ParsedSvg{ id: 42 })
	assert image.strong_count() == 1
	assert parsed.strong_count() == 1
	mut cell := new_render_cell(parsed.clone())
	cell.get().complete(image.clone(), none, '')
	assert image.strong_count() == 2
	assert parsed.strong_count() == 2
	snapshot := cell.get().snapshot()
	assert image.strong_count() == 3
	assert parsed.strong_count() == 3
	drop_owned(snapshot)
	assert image.strong_count() == 2
	assert parsed.strong_count() == 2
	cell.drop()
	assert image.strong_count() == 1
	assert parsed.strong_count() == 1
	image.drop()
	parsed.drop()
}
