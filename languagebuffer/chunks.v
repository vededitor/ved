// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

pub struct Bitmap128 {
pub mut:
	low u64
	high u64
}
fn (mut bits Bitmap128) insert(index int){if index<64{bits.low|=u64(1)<<u32(index)}else{bits.high|=u64(1)<<u32(index-64)}}
pub fn (bits Bitmap128) has(index int) bool {if index<0||index>=128{return false};return if index<64{bits.low&(u64(1)<<u32(index))!=0}else{bits.high&(u64(1)<<u32(index-64))!=0}}
struct InternalChunk[^a] {
pub:
	text &^a string
	syntax_highlight_id ?u32
	highlight_style ?Style
	diagnostic_severity ?DiagnosticSeverity
	tabs Bitmap128
	chars Bitmap128
	newlines Bitmap128
	is_unnecessary bool
	is_tab bool
	is_inlay bool
	underline bool
}
pub struct CaptureHighlight {
pub:
	range OffsetRange
	highlight ?u32
}
struct DiagnosticEndpoint {
	offset int
	is_start bool
	underline bool
	severity DiagnosticSeverity
	unnecessary bool
}
struct HighlightStackEntry {
	end int
	highlight u32
}
struct InternalBufferChunks[^a] {
	text &^a TextSnapshot
	snapshot ?&^a BufferSnapshot
mut:
	current_range OffsetRange
	query_range OffsetRange
	captures []CaptureHighlight
	capture_index int
	stack []HighlightStackEntry
	cached bool
	runs []HighlightRun
	run_index int
	diagnostics bool
	language_aware bool
	endpoints []DiagnosticEndpoint
	endpoint_index int
	error_depth int
	warning_depth int
	information_depth int
	hint_depth int
	unnecessary_depth int
	underline bool = true
}

fn capture_highlights(text &TextSnapshot,syntax &SyntaxSnapshot,range OffsetRange) []CaptureHighlight {
	mut result:=[]CaptureHighlight{}
	for capture in syntax.captures(syntax,text,range,.highlights){
		layer:=&syntax.layers[capture.layer];node:=&layer.nodes[capture.node]
		mut highlight:=?u32(none)
		if id:=layer.language.get().highlight_map[capture.index]{highlight=id}
		result<<CaptureHighlight{range:node.range,highlight:highlight}
	}
	return result
}
pub fn (snapshot &BufferSnapshot) get_highlights(range OffsetRange) []CaptureHighlight{return capture_highlights(&snapshot.text,&snapshot.syntax,range)}
pub fn (snapshot &BufferSnapshot) compute_chunk_highlights(range OffsetRange) []HighlightRun {
	captures:=snapshot.get_highlights(range)
	mut boundaries:=[range.start,range.end]
	for capture in captures{boundaries<<max(range.start,min(range.end,capture.range.start));boundaries<<max(range.start,min(range.end,capture.range.end))}
	boundaries.sort();mut result:=[]HighlightRun{}
	for i in 1..boundaries.len{
		start:=boundaries[i-1];end:=boundaries[i];if end<=start{continue}
		mut selected:=?u32(none)
		for capture in captures{if capture.range.start<=start&&capture.range.end>=end{if highlight:=capture.highlight{selected=highlight}}}
		if highlight:=selected{if result.len>0&&result.last().highlight==highlight&&result.last().range.end==start{result[result.len-1].range.end=end}else{result<<HighlightRun{range:OffsetRange{start,end},highlight:highlight}}}
	}
	return result
}
pub fn (snapshot &BufferSnapshot) cached_highlight_runs(range OffsetRange) ?[]HighlightRun {
	language:=snapshot.language_value or{return none};if !language.get().has_grammar{return none}
	if range.len()==0{return []HighlightRun{}}
	data:=snapshot.tree_sitter_data.get();mut result:=[]HighlightRun{}
	for chunk in data.chunks{
		span:=chunk.range.to_offset(&snapshot.text)
		if span.end<=range.start||span.start>=range.end{continue}
		if span.len()>data.max_bytes_per_chunk{return none}
		mut found:=false;mut runs:=[]HighlightRun{}
		rlock data.cache{if stored:=data.cache.runs[chunk.id]{runs=stored.clone();found=true}}
		if !found{runs=snapshot.compute_chunk_highlights(span);lock data.cache{data.cache.runs[chunk.id]=runs.clone()}}
		for run in runs{if run.range.end<=range.start{continue};if run.range.start>=range.end{break};if result.len>0&&result.last().highlight==run.highlight&&result.last().range.end==run.range.start{result[result.len-1].range.end=run.range.end}else{result<<run}}
	}
	return result
}
fn (snapshot &^a BufferSnapshot) raw_chunks[^a](range OffsetRange,styling LanguageAwareStyling) InternalBufferChunks[^a]{
	if styling.tree_sitter{if runs:=snapshot.cached_highlight_runs(range){return chunks_with_cached_highlights(&snapshot.text,range,runs,styling.diagnostics,snapshot)}}
	captures:=if styling.tree_sitter{snapshot.get_highlights(range)}else{[]CaptureHighlight{}}
	return new_buffer_chunks(&snapshot.text,range,captures,styling.tree_sitter,styling.diagnostics,snapshot)
}
fn new_buffer_chunks[^a](text &^a TextSnapshot,range OffsetRange,captures []CaptureHighlight,language_aware bool,diagnostics bool,snapshot ?&^a BufferSnapshot) InternalBufferChunks[^a]{
 mut chunks:=InternalBufferChunks[^a]{text:text,snapshot:snapshot,current_range:range,query_range:range,captures:captures,language_aware:language_aware,diagnostics:diagnostics}
 chunks.initialize_diagnostic_endpoints()
 return chunks
}
fn chunks_with_cached_highlights[^a](text &^a TextSnapshot,range OffsetRange,runs []HighlightRun,diagnostics bool,snapshot &^a BufferSnapshot) InternalBufferChunks[^a]{
 mut chunks:=InternalBufferChunks[^a]{text:text,snapshot:snapshot,current_range:range,query_range:range,runs:runs,cached:true,language_aware:true,diagnostics:diagnostics}
 chunks.initialize_diagnostic_endpoints()
 return chunks
}
fn init_buffer_chunks[^a](text &^a TextSnapshot,range OffsetRange,captures []CaptureHighlight,runs []HighlightRun,cached bool,language_aware bool,diagnostics bool,snapshot ?&^a BufferSnapshot) InternalBufferChunks[^a]{
	mut chunks:=InternalBufferChunks[^a]{text:text,snapshot:snapshot,current_range:range,query_range:range,captures:captures,runs:runs,cached:cached,language_aware:language_aware,diagnostics:diagnostics}
	chunks.initialize_diagnostic_endpoints();return chunks
}
pub fn (chunks &InternalBufferChunks[^a]) offset[^a]() int{return chunks.current_range.start}
pub fn (chunks &InternalBufferChunks[^a]) range[^a]() OffsetRange{return chunks.current_range}
pub fn (mut chunks InternalBufferChunks[^a]) seek[^a](range OffsetRange){
	old:=chunks.query_range;chunks.current_range=range
	if chunks.cached{
		if old.contains_inclusive(range){chunks.run_index=0;for chunks.run_index<chunks.runs.len&&chunks.runs[chunks.run_index].range.end<=range.start{chunks.run_index++}}
		else if snapshot:=chunks.snapshot{
			if runs:=snapshot.cached_highlight_runs(range){chunks.runs=runs;chunks.run_index=0}else{chunks.cached=false;chunks.captures=snapshot.get_highlights(range);chunks.capture_index=0;chunks.stack.clear()}
		}else{panic('Attempted to seek on a language-aware buffer iterator without associated buffer snapshot')}
	}else if chunks.language_aware{
		if !old.contains_inclusive(range){if snapshot:=chunks.snapshot{chunks.captures=snapshot.get_highlights(range)}else{panic('Attempted to seek on a language-aware buffer iterator without associated buffer snapshot')}}
		chunks.capture_index=0;chunks.stack.clear()
	}
	chunks.query_range=range;chunks.initialize_diagnostic_endpoints()
}
fn (mut chunks InternalBufferChunks[^a]) initialize_diagnostic_endpoints[^a](){
	chunks.endpoints.clear();chunks.endpoint_index=0;chunks.error_depth=0;chunks.warning_depth=0;chunks.information_depth=0;chunks.hint_depth=0;chunks.unnecessary_depth=0
	if !chunks.diagnostics{return}
	if snapshot:=chunks.snapshot{mut entries:=snapshot.diagnostics_in_range(chunks.current_range,false);for{entry:=entries.next() or{break};diagnostic:=&entry.get().diagnostic;chunks.endpoints<<DiagnosticEndpoint{offset:entry.range.start,is_start:true,underline:diagnostic.underline,severity:diagnostic.severity,unnecessary:diagnostic.is_unnecessary};chunks.endpoints<<DiagnosticEndpoint{offset:entry.range.end,is_start:false,underline:diagnostic.underline,severity:diagnostic.severity,unnecessary:diagnostic.is_unnecessary}}}
	chunks.endpoints.sort_with_compare(fn(a &DiagnosticEndpoint,b &DiagnosticEndpoint)int{if a.offset!=b.offset{return a.offset-b.offset};return if a.is_start==b.is_start{0}else if a.is_start{-1}else{1}})
}
fn (mut chunks InternalBufferChunks[^a]) update_diagnostic_depths[^a](endpoint DiagnosticEndpoint){
	delta:=if endpoint.is_start{1}else{-1}
	match endpoint.severity{.error{chunks.error_depth+=delta}.warning{chunks.warning_depth+=delta}.information{chunks.information_depth+=delta}.hint{chunks.hint_depth+=delta}.unknown{}}
	if endpoint.unnecessary{chunks.unnecessary_depth+=delta}
}
fn (chunks &InternalBufferChunks[^a]) current_diagnostic_severity[^a]() ?DiagnosticSeverity{if chunks.error_depth>0{return .error};if chunks.warning_depth>0{return .warning};if chunks.information_depth>0{return .information};if chunks.hint_depth>0{return .hint};return none}
fn (chunks &InternalBufferChunks[^a]) current_code_is_unnecessary[^a]() bool{return chunks.unnecessary_depth>0}
pub fn (mut chunks InternalBufferChunks[^a]) next[^a]() ?InternalChunk[^a]{
	start:=chunks.current_range.start
	if start>=chunks.current_range.end||start>=chunks.text.len(){return none}
	mut next_capture:=2147483647
	if chunks.language_aware&&!chunks.cached{
		for chunks.stack.len>0&&chunks.stack.last().end<=start{chunks.stack.delete_last()}
		for chunks.capture_index<chunks.captures.len{
			capture:=chunks.captures[chunks.capture_index]
			if start<capture.range.start{next_capture=capture.range.start;break}
			if id:=capture.highlight{if capture.range.end>start{chunks.stack<<HighlightStackEntry{end:capture.range.end,highlight:id}}}
			chunks.capture_index++
		}
	}
	if chunks.cached{
		for chunks.run_index<chunks.runs.len&&chunks.runs[chunks.run_index].range.end<=start{chunks.run_index++}
		if chunks.run_index<chunks.runs.len&&start<chunks.runs[chunks.run_index].range.start{next_capture=chunks.runs[chunks.run_index].range.start}
	}
	mut next_diagnostic:=2147483647
	for chunks.endpoint_index<chunks.endpoints.len{
		endpoint:=chunks.endpoints[chunks.endpoint_index]
		if endpoint.offset>start{next_diagnostic=endpoint.offset;break}
		chunks.update_diagnostic_depths(endpoint);chunks.endpoint_index++;chunks.underline=endpoint.underline
	}
	// A contiguous immutable TextSnapshot is partitioned into at most 128-byte
	// chunks, keeping the same byte-indexed bitmap contract as text::Chunks.
	mut end:=chunks.text.clip_offset(min(chunks.current_range.end,start+128),.left)
	end=min(end,min(next_capture,next_diagnostic));mut highlight:=?u32(none)
	if chunks.stack.len>0{entry:=chunks.stack.last();end=min(end,entry.end);highlight=entry.highlight}
	if chunks.cached&&chunks.run_index<chunks.runs.len{run:=chunks.runs[chunks.run_index];if run.range.start<=start{end=min(end,run.range.end);highlight=run.highlight}}
	assert end>start
	mut chars:=Bitmap128{};mut tabs:=Bitmap128{};mut newlines:=Bitmap128{}
	for i in start..end{byte:=(*chunks.text.bytes())[i];if byte&0xc0!=0x80{chars.insert(i-start)};if byte==`\t`{tabs.insert(i-start)};if byte==`\n`{newlines.insert(i-start)}}
	chunks.current_range.start=end
	return InternalChunk[^a]{text:chunks.text.view(OffsetRange{start,end}),syntax_highlight_id:highlight,diagnostic_severity:chunks.current_diagnostic_severity(),underline:chunks.underline,is_unnecessary:chunks.current_code_is_unnecessary(),chars:chars,tabs:tabs,newlines:newlines}
}
