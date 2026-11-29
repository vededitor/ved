// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

// These fixtures implement only the native text/parser contracts exercised by
// the tests. They are not a substitute for Zed's CRDT or a production parser.
__global (
	fixture_cancelled int
	fixture_released int
	fixture_registry_version u64
	fixture_yields int
)

fn fixture_release(_ u64) { fixture_released++ }
fn fixture_cancel(_ u64) { fixture_cancelled++ }
fn fixture_now() u64 { return 100 }
fn fixture_yield(){fixture_yields++}
fn fixture_subscribe(_ u64) SharedResource { return shared_resource(900, no_release) }
fn fixture_settings(_ &BufferSnapshot, _ ?int) LanguageSettings { return LanguageSettings{} }
fn fixture_resolve(_ &Buffer) LanguageSettings { return LanguageSettings{} }
fn fixture_regex(_ &string, _ &string) bool { return false }
fn fixture_anchor(text &TextSnapshot, offset int, bias Bias) Anchor {
	return Anchor{buffer_id:text.id,offset:offset,bias:bias,timestamp:Timestamp{replica_id:text.replica_id,value:text.version.entries[text.replica_id]}}
}
fn fixture_offset(text &TextSnapshot, anchor Anchor) int {
	if anchor.minimum { return 0 }
	if anchor.maximum { return text.len() }
	return text.clip_offset(anchor.offset,.left)
}
fn fixture_resolvable(text &TextSnapshot, anchor Anchor) bool {
	return anchor.minimum || anchor.maximum || (anchor.buffer_id==text.id && text.version.observed(anchor.timestamp))
}
fn fixture_edits_since(text &TextSnapshot, version &Version) []EditDelta {
	if text.version.equals(version) { return []EditDelta{} }
	return [EditDelta{old:OffsetRange{0,text.base_text.get().len},new:OffsetRange{0,text.len()}}]
}
fn fixture_one_insertion(text &TextSnapshot, version &Version) []EditDelta {
	if text.version.equals(version) { return []EditDelta{} }
	return [EditDelta{old:OffsetRange{1,1},new:OffsetRange{1,3}}]
}
fn fixture_text(value string) TextSnapshot {
	content:=shared_text(value)
	return TextSnapshot{id:11,content:content.clone(),base_text:content,anchor_offset:fixture_offset,make_anchor:fixture_anchor,can_resolve:fixture_resolvable,edits_since:fixture_edits_since}
}
fn fixture_create(replica u32,id u64,value string,ending LineEnding,normalized bool) !TextState {
 text:=if normalized { value.clone() } else { value.replace('\r\n','\n') }
 content:=shared_text(text)
 snapshot:=TextSnapshot{id:id,replica_id:replica,content:content.clone(),base_text:content,line_ending:ending,anchor_offset:fixture_offset,make_anchor:fixture_anchor,can_resolve:fixture_resolvable,edits_since:fixture_edits_since}
 return TextState{snapshot:snapshot,native_state:[u8(0)]}
}
fn fixture_row_chunks(text &TextSnapshot,_ u32) RowChunkResult {
	return RowChunkResult{max_bytes_to_query:1024,chunks:[RowChunk{id:1,range:AnchorRange{text.anchor_before(0),text.anchor_after(text.len())}}]}
}
fn fixture_snapshot(value string) BufferSnapshot {
	text:=fixture_text(value)
	adapters:=SnapshotAdapters{yield_now:fixture_yield,row_chunks:fixture_row_chunks,settings:fixture_settings,regex_match:fixture_regex}
	return BufferSnapshot{text:text.clone(),tree_sitter_data:arc.new(new_tree_sitter_data(&text,&adapters)),adapters:adapters}
}
fn fixture_edit(mut state TextState, edits []TextEdit) !TextOperation {
	mut output:=''
	mut cursor:=0
	mut new_text:=[]string{}
	mut encoded_ranges:=''
	for edit in edits {
		assert edit.range.start>=cursor && edit.range.end<=state.snapshot.len(), 'range=${edit.range.start}..${edit.range.end},cursor=${cursor},text=${*state.snapshot.bytes()}'
		output+=*state.snapshot.view(OffsetRange{cursor,edit.range.start})
		normalized:=edit.text.replace('\r\n','\n')
		output+=normalized
		new_text<<normalized.clone()
		encoded_ranges+='${edit.range.start}:${edit.range.end};'
		cursor=edit.range.end
	}
	output+=*state.snapshot.view(OffsetRange{cursor,state.snapshot.len()})
	timestamp:=state.tick()
	mut version:=state.snapshot.version.clone()
	version.entries[timestamp.replica_id]=timestamp.value
	previous:=state.snapshot.clone()
	state.snapshot=TextSnapshot{...previous,content:shared_text(output),version:version}
	operation:=TextOperation{timestamp:timestamp,is_edit:true,new_text:new_text,bytes:encoded_ranges.bytes()}
	state.operations<<operation.clone()
	return operation
}
fn fixture_apply(mut state TextState,operations []TextOperation) ! {
	mut version:=state.snapshot.version.clone()
	for operation in operations { state.observe(operation.timestamp); version.entries[operation.timestamp.replica_id]=operation.timestamp.value }
	previous:=state.snapshot.clone()
	state.snapshot=TextSnapshot{...previous,version:version}
}
fn fixture_history(mut state TextState,request HistoryRequest) !HistoryResponse {
	match request.kind {
		.start {
			if state.native_state[0]==0 { state.transactions<<Transaction{id:Timestamp{value:state.lamport+1,replica_id:state.snapshot.replica_id},start_version:state.snapshot.version.clone()} }
			state.native_state[0]++
			return HistoryResponse{id:state.transactions.last().id}
		}
		.end {
			assert state.native_state[0]>0
			state.native_state[0]--
			if state.native_state[0]>0 { return HistoryResponse{} }
			transaction:=state.transactions.last().clone()
			if transaction.start_version.equals(&state.snapshot.version) { return HistoryResponse{} }
			return HistoryResponse{id:transaction.id,start_version:transaction.start_version.clone()}
		}
		.finalize { if state.transactions.len==0 { return HistoryResponse{} };return HistoryResponse{transaction:state.transactions.last().clone()} }
		.subscribe { return HistoryResponse{resource:shared_resource(91,no_release)} }
		else { return error('unsupported fixture history command ${request.kind}') }
	}
}
fn fixture_interpolate(syntax &SyntaxSnapshot,_ &TextSnapshot) SyntaxSnapshot { return syntax.clone() }
fn fixture_parse(input ParseInput) !ParseResult {
	root:=SyntaxNode{range:OffsetRange{0,input.text.len()},end_point:input.text.max_point(),named:true}
	return ParseResult{complete:true,syntax:SyntaxSnapshot{layers:[SyntaxLayer{language:input.language,nodes:[root]}],parsed_version:input.text.version.clone(),queries:fixture_empty_queries,captures:fixture_empty_captures}}
}
fn fixture_empty_queries(_ &SyntaxSnapshot,_ &TextSnapshot,_ OffsetRange,_ QueryKind,_ QueryOptions) []SyntaxMatch { return []SyntaxMatch{} }
fn fixture_empty_captures(_ &SyntaxSnapshot,_ &TextSnapshot,_ OffsetRange,_ QueryKind) []SyntaxCapture { return []SyntaxCapture{} }
fn fixture_normalize(text &string) NormalizedText { return NormalizedText{text:text.replace('\r\n','\n'),line_ending:if text.contains('\r\n'){.crlf}else{.lf}} }
fn fixture_diff(old &string,new &string) []TextEdit { if *old==*new{return []TextEdit{}};return [TextEdit{range:OffsetRange{0,old.len},text:new.clone()}] }
fn fixture_autoindent(plan &AutoindentPlan,_ u64) ?map[u32]IndentSize { return plan.run() }
fn fixture_decode(request DecodeRequest) !DecodedText {
	if request.bytes.len>0&&request.bytes[0]==0{return DecodedText{binary:true}}
	return DecodedText{text:request.bytes.bytestr(),encoding:request.target_encoding}
}
fn fixture_context() Context {
	return Context{adapters:NativeAdapters{text:TextAdapters{create:fixture_create,edit:fixture_edit,apply:fixture_apply,history:fixture_history},snapshot:SnapshotAdapters{yield_now:fixture_yield,row_chunks:fixture_row_chunks,settings:fixture_settings,regex_match:fixture_regex,parse:fixture_parse,interpolate:fixture_interpolate},resolve_settings:fixture_resolve,subscribe_settings:fixture_subscribe,cancel_task:fixture_cancel,now:fixture_now,normalize:fixture_normalize,text_diff:fixture_diff,decode:fixture_decode,try_autoindent:fixture_autoindent}}
}

fn test_text_coordinates_utf8_and_mixed_indent() {
	text:=fixture_text('α\n\t β')
	assert text.len()==7
	assert text.clip_offset(1,.left)==0
	assert text.clip_offset(1,.right)==2
	assert text.point(6)==Point{row:1,column:2}
	assert text.offset(Point{row:1,column:3})==5
	assert *text.view(OffsetRange{3,7})=='\t β'
	assert indent_size_for_line(&text,1)==IndentSize{len:2,kind:.tab}
	assert text.max_point()==Point{row:1,column:4}
}

fn test_surrounding_word_stops_at_newlines_and_limits_lookaround() {
	snapshot:=fixture_snapshot('a'.repeat(300)+'\nword.foo')
	range,kind:=snapshot.surrounding_word(150,none)
	assert range==OffsetRange{22,278}
	assert kind or{panic('missing word kind')}==.word
	range2,_:=snapshot.surrounding_word(301,none)
	assert range2==OffsetRange{301,305}
	empty:=fixture_snapshot('')
	zero,empty_kind:=empty.surrounding_word(0,none)
	assert zero==OffsetRange{}
	assert empty_kind==none
}

fn test_words_match_rust_unicode_case_and_delimiter_rules() {
	snapshot:=fixture_snapshot('Foo food 42foo ²foo İtem item terminal')
	query:='FO'
	words:=snapshot.words_in_range(WordsQuery{fuzzy_contents:&query,skip_digits:true,range:OffsetRange{0,snapshot.text.len()}})
	assert words.len==3
	assert 'Foo' in words && 'food' in words && '²foo' in words
	assert '42foo' !in words
	all:=snapshot.words_in_range(WordsQuery{range:OffsetRange{0,snapshot.text.len()}})
	assert 'terminal' !in all
	assert '42foo' in all
	empty:=''
	assert snapshot.words_in_range(WordsQuery{fuzzy_contents:&empty,range:OffsetRange{0,snapshot.text.len()}}).len==0
	i_query:='i'
	i_words:=snapshot.words_in_range(WordsQuery{fuzzy_contents:&i_query,range:OffsetRange{0,snapshot.text.len()}})
	assert 'item' in i_words && 'İtem' !in i_words
	dotted:='İ'
	assert 'İtem' in snapshot.words_in_range(WordsQuery{fuzzy_contents:&dotted,range:OffsetRange{0,snapshot.text.len()}})
}

fn test_chunks_preserve_highlight_stack_utf8_and_bitmaps_when_seeking() {
	text:=fixture_text('ab\tα\nxyz')
	captures:=[CaptureHighlight{range:OffsetRange{0,9},highlight:u32(1)},CaptureHighlight{range:OffsetRange{2,6},highlight:u32(2)},CaptureHighlight{range:OffsetRange{3,5}}]
	mut chunks:=new_buffer_chunks(&text,OffsetRange{0,text.len()},captures,true,false,none)
	mut joined:=''
	mut colored:=map[int]u32{}
	mut offset:=0
	for {chunk:=chunks.next() or{break};joined+=*chunk.text;if id:=chunk.syntax_highlight_id {for i in 0..chunk.text.len{colored[offset+i]=id}};if (*chunk.text).contains('\t'){assert chunk.tabs.has(0)};if (*chunk.text).contains('α'){assert chunk.chars.has(0);assert !chunk.chars.has(1)};offset+=chunk.text.len}
	assert joined==*text.bytes()
	assert colored[0]==1 && colored[2]==2 && colored[5]==2 && colored[6]==1
	chunks.seek(OffsetRange{2,6})
	mut selected:=''
	for {chunk:=chunks.next() or{break};selected+=*chunk.text;assert chunk.syntax_highlight_id or{panic('no highlight')}==2}
	assert selected=='\tα\n'
	assert chunks.offset()==6
}

fn test_edit_coalescing_transactions_and_retained_snapshots() {
	mut cx:=fixture_context()
	mut buffer:=local('abcdef',11,mut cx) or{panic(err)}
	before:=buffer.snapshot()
	changes:=changed_buffers()
	buffer.record_changes(&changes)
	buffer.record_changes(&changes)
	assert buffer.changed_buffer_sets.len==1
	id:=buffer.edit([TextEdit{range:OffsetRange{2,1},text:'X'},TextEdit{range:OffsetRange{2,3},text:'Y'},TextEdit{range:OffsetRange{5,5}}],none,mut cx) or{panic('no edit')}
	assert id.value==1
	assert *buffer.as_text_snapshot().bytes()=='aXYdef'
	assert *before.text.bytes()=='abcdef'
	assert buffer.text.operations[0].bytes.bytestr()=='1:3;'
	assert changes.contains(11)
	assert buffer.is_dirty()
	assert buffer.transaction_depth==0
	assert cx.notifications==1
	events:=cx.take_events()
	assert events.len==3
	assert events[0].kind==.edited && events[1].kind==.dirty_changed && events[2].kind==.operation
	buffer.edit_non_coalesce([TextEdit{range:OffsetRange{1,2},text:'A'},TextEdit{range:OffsetRange{2,3},text:'B'}],none,mut cx)
	assert buffer.text.operations.last().bytes.bytestr()=='1:2;2:3;'
	assert *buffer.as_text_snapshot().bytes()=='aABdef'
}

fn test_final_newline_and_trailing_whitespace_workers_keep_original_text() {
	mut cx:=fixture_context()
	mut buffer:=local('a \n\n  ',11,mut cx) or{panic(err)}
	work:=buffer.remove_trailing_whitespace(none)
	diff:=buffer.ensure_final_newline(none)
	assert diff.edits.len==1 && diff.edits[0].range==OffsetRange{1,6} && diff.edits[0].text=='\n'
	rows:=[RowRange{0,1}]
	assert buffer.ensure_final_newline(&rows).edits.len==0
	buffer.set_text('changed',mut cx)
	trim:=work.run()
	assert trim.edits.len==2
	assert trim.edits[0].range==OffsetRange{1,2}
	assert trim.edits[1].range==OffsetRange{4,6}
	assert !trim.base_version.equals(&buffer.text.snapshot.version)
	diff_work:=buffer.diff('x\r\ny',&cx)
	buffer.set_text('later',mut cx)
	computed:=diff_work.run()
	assert computed.line_ending==.crlf && computed.edits[0].text=='x\ny'
	assert computed.edits[0].range.end==7
}

fn test_apply_diff_shifts_nonconflicting_edits_and_discards_conflicts() {
	mut cx:=fixture_context()
	mut buffer:=local('aXXbcdef',11,mut cx) or{panic(err)}
	previous:=buffer.text.snapshot.clone()
	buffer.text.snapshot=TextSnapshot{...previous,version:Version{entries:{u32(0):u64(1)}},edits_since:fixture_one_insertion}
	buffer.text.lamport=1
	buffer.apply_diff(Diff{edits:[TextEdit{range:OffsetRange{1,2},text:'ignored'},TextEdit{range:OffsetRange{4,5},text:'Z'}]},mut cx)
	assert *buffer.as_text_snapshot().bytes()=='aXXbcdZf'
	assert buffer.text.operations.last().bytes.bytestr()=='6:7;'
}

fn fixture_diagnostic(text &TextSnapshot,start int,end int,severity DiagnosticSeverity,group u64,unnecessary bool) DiagnosticEntry {
	return DiagnosticEntry{range:AnchorRange{text.anchor_before(start),text.anchor_after(end)},diagnostic:Diagnostic{severity:severity,group_id:group,primary:true,is_unnecessary:unnecessary}}
}

fn test_diagnostic_order_groups_and_chunk_severity() {
	base:=fixture_snapshot('abcdefgh')
	first:=fixture_diagnostic(&base.text,1,6,.warning,5,false)
	second:=fixture_diagnostic(&base.text,2,4,.error,6,false)
	unnecessary:=fixture_diagnostic(&base.text,0,2,.hint,7,true)
	snapshot:=BufferSnapshot{...base.clone(),diagnostics:{u64(3):DiagnosticSet{entries:[first,second]},u64(1):DiagnosticSet{entries:[unnecessary]}}}
	mut diagnostics:=snapshot.diagnostics_in_range(OffsetRange{0,8},false)
	first_result:=diagnostics.next() or{panic('expected diagnostic')}
	assert first_result.server_id==1
	entry:=diagnostics.next() or{panic("expected diagnostic")}
	assert entry.get().diagnostic.group_id==5
	third_result:=diagnostics.next() or{panic('expected diagnostic')}
	assert third_result.copy_value().diagnostic.group_id==6
	assert diagnostics.next()==none
	mut groups:=snapshot.diagnostic_groups(none)
	first_group:=groups.next() or{panic('expected group')}
	assert first_group.server_id==1
	second_group:=groups.next() or{panic('expected group')}
	assert second_group.entry_owned(0).diagnostic.group_id==5
	mut chunks:=snapshot.chunks(OffsetRange{0,8},LanguageAwareStyling{diagnostics:true})
	mut offset:=0
	for {chunk:=chunks.next() or{break};if offset==0{assert chunk.is_unnecessary;assert chunk.diagnostic_severity or{panic('severity')}==.hint};if offset==2{assert !chunk.is_unnecessary;assert chunk.diagnostic_severity or{panic('severity')}==.error};if offset==4{assert chunk.diagnostic_severity or{panic('severity')}==.warning};offset+=chunk.text.len()}
	assert offset==8
}

fn test_deferred_metadata_stale_selection_and_completion_union() {
	mut cx:=fixture_context()
	mut buffer:=local('text',11,mut cx) or{panic(err)}
	anchor:=Anchor{buffer_id:11,offset:1,timestamp:Timestamp{replica_id:9,value:3}}
	selection:=Selection{id:1,start:anchor,end:anchor}
	buffer.apply_ops([Operation{kind:.selections,timestamp:Timestamp{replica_id:9,value:4},selections:[selection]}],mut cx)
	assert buffer.has_deferred_ops() && buffer.remote_selections.len==0
	buffer.apply_ops([Operation{kind:.buffer,text:TextOperation{timestamp:Timestamp{replica_id:9,value:3}}}],mut cx)
	assert !buffer.has_deferred_ops()
	assert buffer.remote_selections[9].timestamp.value==4
	buffer.apply_ops([Operation{kind:.selections,timestamp:Timestamp{replica_id:9,value:2}}],mut cx)
	assert buffer.remote_selections[9].selections.get().len==1
	buffer.set_completion_triggers(2,['.',':','.'],mut cx)
	buffer.set_completion_triggers(3,[':','!'],mut cx)
	assert *buffer.completion_triggers()==['!', '.', ':']
	buffer.set_completion_triggers(2,[]string{},mut cx)
	assert *buffer.completion_triggers()==['!', ':']
	serialized:=buffer.serialize_ops(none)
	for i in 1..serialized.len {a:=&serialized[i-1];b:=&serialized[i];at:=if a.kind==.buffer{a.text.timestamp}else{a.timestamp};bt:=if b.kind==.buffer{b.text.timestamp}else{b.timestamp};assert at.cmp(bt)<=0}
}

fn fixture_ticket_after_owner_drops() TaskTicket {
	mut cx:=fixture_context()
	mut buffer:=local('source',11,mut cx) or{panic(err)}
	buffer.set_language_async(language(LanguageData{name:'parse',has_grammar:true}),mut cx)
	jobs:=cx.take_parse_jobs()
	assert jobs.len==1
	assert jobs[0].ticket.is_alive()
	return jobs[0].ticket.clone()
}

fn test_parse_task_weak_ticket_cancels_once_and_success_keeps_snapshots() {
	fixture_cancelled=0
	ticket:=fixture_ticket_after_owner_drops()
	assert !ticket.is_alive()
	assert fixture_cancelled==1
	mut cx:=fixture_context()
	mut buffer:=local('source',11,mut cx) or{panic(err)}
	buffer.set_language_async(language(LanguageData{name:'parse',has_grammar:true}),mut cx)
	watch:=buffer.parse_status()
	assert watch.status()==.parsing
	mut jobs:=cx.take_parse_jobs()
	job:=jobs.pop()
	id:=job.ticket.id
	syntax:=job.run(&cx.adapters.snapshot) or{panic(err)}
	assert buffer.complete_parse(id,syntax,mut cx)
	assert watch.is_ready()
	assert fixture_cancelled==1
	assert buffer.snapshot().syntax.layers.len==1
	assert !buffer.complete_parse(id,SyntaxSnapshot{},mut cx)
}

fn fixture_file_bytes(file &FileData) ![]u8 { return file.proto_value.clone() }
fn fixture_receiver_after_owner_drops() CompletionReceiver {
	mut cx:=fixture_context()
	mut buffer:=local('old',11,mut cx) or{panic(err)}
	buffer.file_updated(file_handle(FileData{local:true,path:'file',state:DiskState{kind:.present},load_bytes:fixture_file_bytes,proto_value:[u8(0xef),0xbb,0xbf,120]}),mut cx)
	return buffer.reload(mut cx)
}

fn test_reload_cancellation_oneshot_and_byte_header_rules() {
	fixture_cancelled=0
	receiver:=fixture_receiver_after_owner_drops()
	assert receiver.result().closed && !receiver.result().done
	assert fixture_cancelled==1
	mut cx:=fixture_context()
	mut buffer:=local('old',11,mut cx) or{panic(err)}
	buffer.file_updated(file_handle(FileData{local:true,path:'file',state:DiskState{kind:.present},load_bytes:fixture_file_bytes,proto_value:[u8(0xef),0xbb,0xbf,120]}),mut cx)
	received:=buffer.reload_with_encoding('Windows-1252',mut cx)
	mut jobs:=cx.take_reload_jobs()
	job:=jobs.pop()
	assert job.force_non_unicode
	id:=job.ticket.id
	output:=job.run(&cx.adapters) or{panic(err)}
	assert !output.has_bom
	assert buffer.fail_reload(id,'fixture failure')
	assert received.result().done && received.result().error_message=='fixture failure'
	assert !received.result().closed
}

fn fixture_retained_snapshot() BufferSnapshot {
	mut cx:=fixture_context()
	mut buffer:=local('kept',11,mut cx) or{panic(err)}
	buffer.language_value=language(LanguageData{resource:shared_resource(7,fixture_release),name:'retained'})
	return buffer.snapshot()
}
fn fixture_release_snapshot_clones() {
	snapshot:=fixture_retained_snapshot()
	copy:=snapshot.clone()
	assert fixture_released==0
	retained:=copy.language() or{panic('missing')}
	assert retained.get().name=='retained'
	assert retained.owner.strong_count()==3
	assert *copy.text.bytes()=='kept'
}

fn test_snapshot_arc_owner_releases_exactly_once_after_final_clone() {
	fixture_released=0
	fixture_release_snapshot_clones()
	assert fixture_released==1
}

fn test_first_line_preview_trims_preserving_earliest_highlight() {
	text:=HighlightedText{text:'   foo\nnext',highlights:[StyledRange{range:OffsetRange{1,8},style:Style{bold:true}}]}
	preview,more:=text.first_line_preview()
	assert more && preview.text=='  foo'
	assert preview.highlights.len==1 && preview.highlights[0].range==OffsetRange{0,5}
	plain,more2:=HighlightedText{text:' \t\u00a0x'}.first_line_preview()
	assert !more2 && plain.text=='x'
}

fn fixture_node(text &TextSnapshot, start int, end int, parent int, children []int) SyntaxNode {
	return SyntaxNode{range:OffsetRange{start,end},start_point:text.point(start),end_point:text.point(end),named:true,parent:parent,children:children}
}
fn fixture_outline_queries(_ &SyntaxSnapshot,_ &TextSnapshot,_ OffsetRange,kind QueryKind,_ QueryOptions) []SyntaxMatch {
	if kind==.outline {
		return [
			SyntaxMatch{captures:[SyntaxCapture{node:1,index:10}]},
			SyntaxMatch{captures:[SyntaxCapture{node:2,index:0},SyntaxCapture{node:4,index:2},SyntaxCapture{node:3,index:1},SyntaxCapture{node:5,index:3},SyntaxCapture{node:6,index:4}]},
			SyntaxMatch{captures:[SyntaxCapture{node:7,index:0},SyntaxCapture{node:9,index:2},SyntaxCapture{node:8,index:1}]},
		]
	}
	if kind==.text_objects||kind==.debug_variables {
		return [SyntaxMatch{captures:[SyntaxCapture{node:3,index:20},SyntaxCapture{node:8,index:20},SyntaxCapture{node:4,index:21}]}]
	}
	if kind==.redactions||kind==.injections {
		return [SyntaxMatch{captures:[SyntaxCapture{node:3,index:30}]},SyntaxMatch{captures:[SyntaxCapture{node:4,index:999}]},SyntaxMatch{captures:[SyntaxCapture{node:8,index:30}]}]
	}
	return []SyntaxMatch{}
}
fn fixture_outline_snapshot() BufferSnapshot {
	base:=fixture_snapshot('// doc\nfn outer() {\n fn inner() {}\n}\n')
	text:=&base.text
	outer:=text.bytes().index('fn outer') or{panic('outer')}
	inner:=text.bytes().index('fn inner') or{panic('inner')}
	open:=text.bytes().index('{') or{panic('open')}
	close:=text.len()-2
	lang:=language(LanguageData{name:'fixture',has_grammar:true,outline_config:OutlineConfig{item_capture:0,name_capture:1,context_capture:2,open_capture:3,close_capture:4,annotation_capture:10},text_objects:{u32(20):'names',u32(21):'keyword'},debug_objects:{u32(20):'names',u32(21):'keyword'},redaction_capture:30,content_capture:30})
	nodes:=[fixture_node(text,0,text.len(),-1,[1,2]),fixture_node(text,0,6,0,[]int{}),fixture_node(text,outer,close+1,0,[4,3,5,7,6]),fixture_node(text,outer+3,outer+8,2,[]int{}),fixture_node(text,outer,outer+2,2,[]int{}),fixture_node(text,open,open+1,2,[]int{}),fixture_node(text,close,close+1,2,[]int{}),fixture_node(text,inner,inner+13,2,[9,8]),fixture_node(text,inner+3,inner+8,7,[]int{}),fixture_node(text,inner,inner+2,7,[]int{})]
	return BufferSnapshot{...base.clone(),language_value:lang.clone(),syntax:SyntaxSnapshot{layers:[SyntaxLayer{language:lang,nodes:nodes}],queries:fixture_outline_queries,captures:fixture_empty_captures}}
}

fn test_outline_depth_annotation_name_selection_and_body_endpoints() {
	snapshot:=fixture_outline_snapshot()
	items:=snapshot.outline_items_as_offsets_containing(OffsetRange{0,snapshot.text.len()},true,none)
	assert items.len==2
	assert items[0].text=='fn outer' && items[1].text=='fn inner'
	assert items[0].depth==0 && items[1].depth==1
	assert items[0].annotation_range or{panic('annotation')}==OffsetRange{0,6}
	assert items[1].annotation_range==none
	assert items[0].name_ranges==[OffsetRange{3,8}]
	assert *snapshot.text.view(items[0].selection_range)=='outer'
	body:=items[0].body_range or{panic('body')}
	assert (*snapshot.text.bytes())[body.start-1]==`{` && (*snapshot.text.bytes())[body.end]==`}`
	position:=snapshot.text.bytes().index('inner') or{panic('inner')}
	symbols:=snapshot.symbols_containing(position+2,none)
	assert symbols.len==2 && symbols[1].item.text=='fn inner'
	assert symbols[0].range.start.bias==.right && symbols[0].range.end.bias==.left
	assert snapshot.outline_ranges_containing(OffsetRange{position,position+1}).len==2
	assert snapshot.outline(none).items.len==2
}

fn test_query_capture_unions_reverse_order_and_first_missing_capture_termination() {
	snapshot:=fixture_outline_snapshot()
	range:=OffsetRange{0,snapshot.text.len()}
	objects:=snapshot.text_object_ranges(range,QueryOptions{})
	assert objects.len==2 && objects[0].kind=='keyword' && objects[1].kind=='names'
	assert *snapshot.text.view(objects[0].range)=='fn'
	assert objects[1].range.start==10
	assert snapshot.debug_variables_query(range)==objects
	redactions:=snapshot.redacted_ranges(range)
	assert redactions.len==1 && *snapshot.text.view(redactions[0])=='outer'
	injections:=snapshot.injections_intersecting_range(range)
	assert injections.len==1 && injections[0].language.get().name=='fixture'
	assert snapshot.syntax_layer_at(snapshot.text.len())==none
	assert snapshot.language_at(snapshot.text.len()) or{panic('language')} .get().name=='fixture'
}

fn fixture_indent_queries(_ &SyntaxSnapshot,_ &TextSnapshot,_ OffsetRange,kind QueryKind,_ QueryOptions) []SyntaxMatch {
	if kind==.indents{return [SyntaxMatch{captures:[SyntaxCapture{node:1,index:0}]}]}
	return []SyntaxMatch{}
}

fn test_syntax_indent_ranges_and_explicit_closing_outdent() {
	base:=fixture_snapshot('if {\nbody\n}\n')
	lang:=language(LanguageData{name:'indent',has_grammar:true,indent_config:IndentConfig{indent_capture:0}})
	nodes:=[fixture_node(&base.text,0,base.text.len(),-1,[1]),fixture_node(&base.text,3,10,0,[]int{})]
	snapshot:=BufferSnapshot{...base.clone(),language_value:lang.clone(),syntax:SyntaxSnapshot{layers:[SyntaxLayer{language:lang,nodes:nodes}],queries:fixture_indent_queries,captures:fixture_empty_captures}}
	choices:=snapshot.suggest_autoindents(RowRange{1,3}) or{panic('suggestions')}
	assert choices.len==2
	assert choices[0].value or{panic('indent')} .delta==.greater
	closing:=choices[1].value or{panic('closing')}
	assert closing.basis_row==0 && closing.delta==.equal && closing.explicit_outdent
	rows:=[u32(1),2]
	indents:=snapshot.suggested_indents(&rows,IndentSize.spaces(4))
	assert indents[1]==IndentSize.spaces(4) && indents[2]==IndentSize.spaces(0)
	request:=arc.new(AutoindentRequest{before_edit:snapshot.clone(),entries:[AutoindentRequestEntry{range:AnchorRange{snapshot.text.anchor_before(5),snapshot.text.anchor_after(10)},indent_size:IndentSize.spaces(4)}]})
	plan:=AutoindentPlan{snapshot:snapshot.clone(),requests:[request]}
	fixture_yields=0
	result:=plan.run()
	assert fixture_yields==1
	assert result[1]==IndentSize.spaces(4) && result[2]==IndentSize.spaces(0)
}

fn test_reload_without_local_file_cancels_preceding_pending_task() {
	fixture_cancelled=0
	mut cx:=fixture_context()
	mut buffer:=local('old',11,mut cx) or{panic(err)}
	buffer.file_value=file_handle(FileData{local:true,load_bytes:fixture_file_bytes})
	previous:=buffer.reload(mut cx)
	jobs:=cx.take_reload_jobs()
	assert jobs.len==1 && jobs[0].ticket.is_alive()
	buffer.file_value=file_handle(FileData{local:false})
	current:=buffer.reload(mut cx)
	assert fixture_cancelled==1 && !jobs[0].ticket.is_alive()
	assert previous.result().closed, 'previous sender remains open'
	assert current.result().closed, 'current sender remains open'
	assert current.owner.strong_count()==1 && previous.owner.strong_count()==1
	assert buffer.reload_task.len==0 && cx.take_reload_jobs().len==0
}

fn fixture_live_registry(_ &LanguageRegistry) u64 { return fixture_registry_version }
fn fixture_partial_parse(input ParseInput) !ParseResult {
	if input.timeout_us!=none { return ParseResult{syntax:SyntaxSnapshot{update_count:17}} }
	assert input.syntax.update_count==17
	return ParseResult{complete:true,syntax:SyntaxSnapshot{unknown_injections:true,registry_version:0,update_count:18}}
}

fn test_parse_timeout_progress_and_live_registry_changes_reschedule() {
	fixture_registry_version=0
	base:=fixture_context()
	mut cx:=Context{adapters:NativeAdapters{...base.adapters,snapshot:SnapshotAdapters{...base.adapters.snapshot,parse:fixture_partial_parse}}}
	mut buffer:=local('source',11,mut cx) or{panic(err)}
	buffer.set_sync_parse_timeout(u64(1))
	buffer.set_language_registry(LanguageRegistry{read_version:fixture_live_registry})
	buffer.set_language(language(LanguageData{name:'parse',has_grammar:true}),mut cx)
	mut jobs:=cx.take_parse_jobs()
	assert jobs.len==1 && jobs[0].input.syntax.update_count==17
	job:=jobs.pop()
	id:=job.ticket.id
	syntax:=job.run(&cx.adapters.snapshot) or{panic(err)}
	fixture_registry_version=1
	assert buffer.complete_parse(id,syntax,mut cx)
	assert buffer.parse_status().status()==.parsing
	again:=cx.take_parse_jobs()
	assert again.len==1 && again[0].input.syntax.update_count==18
}

// These helpers end the cursor and original snapshot lifetimes before a caller
// reads the yielded result. The result must own a copy or an actual Arc owner.
fn fixture_owned_chunk() Chunk {
 snapshot:=fixture_snapshot('α retained')
 mut cursor:=snapshot.chunks(OffsetRange{0,snapshot.text.len()},LanguageAwareStyling{})
 return cursor.next() or{panic('expected chunk')}
}
fn fixture_owned_diagnostic() DiagnosticRef {
 base:=fixture_snapshot('diagnostic')
 entry:=DiagnosticEntry{range:AnchorRange{base.text.anchor_before(1),base.text.anchor_after(4)},diagnostic:Diagnostic{message:'retained message',primary:true,group_id:9}}
 snapshot:=BufferSnapshot{...base.clone(),diagnostics:{u64(7):DiagnosticSet{entries:[entry]}}}
 mut cursor:=snapshot.diagnostics_in_range(OffsetRange{0,10},false)
 return cursor.next() or{panic('expected diagnostic')}
}
fn fixture_owned_group() DiagnosticGroupView {
 base:=fixture_snapshot('group')
 entry:=DiagnosticEntry{range:AnchorRange{base.text.anchor_before(0),base.text.anchor_after(5)},diagnostic:Diagnostic{message:'retained group',primary:true,group_id:3}}
 snapshot:=BufferSnapshot{...base.clone(),diagnostics:{u64(8):DiagnosticSet{entries:[entry]}}}
 mut cursor:=snapshot.diagnostic_groups(none)
 return cursor.next() or{panic('expected group')}
}
fn fixture_owned_selection() SelectionView {
 base:=fixture_snapshot('selection')
 selection:=Selection{id:4,start:base.text.anchor_before(1),end:base.text.anchor_after(4)}
 snapshot:=BufferSnapshot{...base.clone(),remote_selections:{u32(2):SelectionSet{selections:arc.new([selection]),line_mode:true}}}
 mut cursor:=snapshot.selections_in_range(AnchorRange{snapshot.text.anchor_before(0),snapshot.text.anchor_after(9)},false)
 return cursor.next() or{panic('expected selection')}
}
fn test_yielded_payloads_survive_cursor_and_original_snapshot_drop() {
 chunk:=fixture_owned_chunk()
 assert chunk.text.text.owner.strong_count()==1
 assert chunk.text.copy_value()=='α retained'
 assert chunk.text.at(0)==u8(0xce)
 entry:=fixture_owned_diagnostic()
 assert entry.server_id==7 && entry.range==OffsetRange{1,4}
 assert entry.copy_value().diagnostic.message=='retained message'
 group:=fixture_owned_group()
 assert group.server_id==8 && group.primary_index==0 && group.len()==1
 assert group.entry_owned(0).diagnostic.message=='retained group'
 selection:=fixture_owned_selection()
 assert selection.selections.strong_count()==1
 assert selection.replica_id==2 && selection.line_mode && selection.len()==1
 assert selection.at(0).id==4 && selection.copy_value()[0].end.offset==4
}
fn fixture_owned_syntax_layer() SyntaxLayerView {
 base:=fixture_snapshot('tree')
 syntax:=SyntaxSnapshot{resource:shared_resource(31,fixture_release),layers:[SyntaxLayer{language:language(LanguageData{name:'retained layer'}),nodes:[SyntaxNode{range:OffsetRange{0,4},named:true}]}]}
 snapshot:=BufferSnapshot{...base.clone(),syntax:syntax}
 mut cursor:=snapshot.syntax_layers()
 return cursor.next() or{panic('expected syntax layer')}
}
fn fixture_owned_syntax_node() SyntaxNodeView {
 base:=fixture_snapshot('node')
 syntax:=SyntaxSnapshot{resource:shared_resource(32,fixture_release),layers:[SyntaxLayer{language:language(LanguageData{name:'retained node'}),nodes:[SyntaxNode{range:OffsetRange{0,4},named:true}]}]}
 snapshot:=BufferSnapshot{...base.clone(),syntax:syntax}
 return snapshot.syntax_ancestor(OffsetRange{1,2}) or{panic('expected syntax node')}
}
fn fixture_layer_resource_count(view &SyntaxLayerView) u64 {
 if view.resources.len==0{return 0}
 return view.resources[0].owner.strong_count()
}
fn fixture_node_resource_count(view &SyntaxNodeView) u64 {
 if view.resources.len==0{return 0}
 return view.resources[0].owner.strong_count()
}
fn fixture_use_owned_syntax_results() {
 layer:=fixture_owned_syntax_layer()
 node:=fixture_owned_syntax_node()
 assert fixture_released==0
 assert layer.copy_value().nodes[0].range==OffsetRange{0,4}
 assert node.copy_value().named && node.copy_value().range==OffsetRange{0,4}
 assert fixture_layer_resource_count(&layer)==1
 assert fixture_node_resource_count(&node)==1
}
fn test_yielded_syntax_results_retain_native_tree_until_final_result_drop() {
 fixture_released=0
 fixture_use_owned_syntax_results()
 assert fixture_released==2
}
