// Zed crates/gpui_wgpu/benches/layout_line.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module layoutlinebench

pub const lilex = 'editorplatform/fonts/lilex/Lilex-Regular.ttf'
pub const ibm_plex = 'editorplatform/fonts/ibm-plex-sans/IBMPlexSans-Regular.ttf'
// ~4 000 chars of typical ASCII code text, as a single display line.
//
// layout_line is handed one line at a time, already split on \n by its
// callers, so the newlines are replaced rather than kept: leaving them in would
// make this measure the multi-paragraph path instead of the common one, since
// \n is itself a bidi paragraph separator.
pub fn code_text() string {
	text := '    fn compute_run_spans(\n'+
		'        text: &str,\n'+
		'        run_offset: usize,\n'+
		'        run_len: usize,\n'+
		'        primary: FontId,\n'+
		'        fallback_chain: &[(FontId, SharedString)],\n'+
		'        covers: &impl Fn(FontId, char) -> bool,\n'+
		'    ) -> SmallVec<[RunSpan; 4]> {\n'+
		'        let mut spans = SmallVec::new();\n'+
		'        let run_end = run_offset + run_len;\n'+
		'        if run_end <= run_offset { return spans; }\n'+
		'        let run_text = &text[run_offset..run_end];\n'+
		'        let mut span_start = run_offset;\n'+
		'        let mut span_slot: Option<usize> = None;\n'+
		'        for (ch_idx, ch) in run_text.char_indices() {\n'+
		'            let abs = run_offset + ch_idx;\n'+
		'            let next = pick_covering_slot(ch, span_slot, primary, fallback_chain, covers);\n'+
		'            if next == span_slot { continue; }\n'+
		'            if abs > span_start {\n'+
		'                spans.push(RunSpan { start: span_start, end: abs, slot: span_slot });\n'+
		'            }\n'+
		'            span_start = abs;\n'+
		'            span_slot = next;\n'+
		'        }\n'+
		'        spans\n'+
		'    }\n'
	// ~3 800 chars (original corpus comment).
	return text.repeat(8).replace('\n',' ')
}
pub struct FontRun {
pub:
	len int
	font_id u64
}
pub struct BenchCase {
pub:
	name string
	text string
	runs []FontRun
}
// The V UI text shaping host loads the bundled fonts and returns native
// font IDs. It must not silently use the system font set for this benchmark.
pub interface TextSystem {
mut:
	init_without_system_fonts(default_font &string) !
	add_fonts(paths &[]string) !
	font_id(family &string,fallbacks &[]string) !u64
	layout_line(text &string,size f64,runs &[]FontRun) !
	begin_group(name &string)
	benchmark_begin(name &string)
	benchmark_end()
	finish_group()
}
pub fn cases(no_fallback u64,with_fallback u64) []BenchCase {
	text:=code_text()
	// Same text, but with a bidi paragraph separator (U+001C) and RTL content
	// forcing the per-paragraph shaping path.
	mixed:=text+'\x1cאב'
	assert !text.contains('\n'), 'fast-path corpus must contain no separator'
	return [
		BenchCase{name:'no_fallback',text:text.clone(),runs:[FontRun{len:text.len,font_id:no_fallback}]},
		BenchCase{name:'with_fallback_ascii',text:text.clone(),runs:[FontRun{len:text.len,font_id:with_fallback}]},
		BenchCase{name:'mixed_direction_paragraphs',text:mixed.clone(),runs:[FontRun{len:mixed.len,font_id:no_fallback}]},
	]
}
pub fn bench_layout_line(iterations int,mut system TextSystem) ! {
	family:='Lilex'
	system.init_without_system_fonts(&family)!
	paths:=[lilex,ibm_plex]
	system.add_fonts(&paths)!
	empty:=[]string{}
	fallbacks:=['IBM Plex Sans']
	no_fallback:=system.font_id(&family,&empty)!
	with_fallback:=system.font_id(&family,&fallbacks)!
	group:='layout_line'
	system.begin_group(&group)
	defer {system.finish_group()}
	bench_cases:=cases(no_fallback,with_fallback)
	for i in 0 .. bench_cases.len {
		c:=&bench_cases[i]
		system.benchmark_begin(&c.name)
		for _ in 0 .. iterations {
			system.layout_line(&c.text,14,&c.runs) or {system.benchmark_end();return err}
		}
		system.benchmark_end()
	}
}
