module predictioncontextretrieval

import sync.arc
import strconv

#include "@VMODROOT/modules/agent/edit_prediction/predictioncontextretrieval/lease_probe.h"
fn C.retrieval_probe_reset()
fn C.retrieval_probe_release(u64)
fn C.retrieval_probe_count(u64) u32
fn released(id u64) {C.retrieval_probe_release(id)}

fn make_excerpt(start u32, end u32, text string, order u64, source ContextSource) RelatedExcerpt {
	return RelatedExcerpt{RowRange{start,end},arc.new(text),order,source}
}
fn test_context_source_expansion_preserves_first_seen_order() {
	kinds := [ContextRetrievalType.bm25,.lsp,.all,.oracle_file,.none,.bm25]
	assert context_sources_for_types(&kinds)==[ContextSource.bm25,.lsp,.cursor_excerpt,.current_file,.edit_history,.edit_history_file,.git_log,.oracle_file]
	assert ContextRetrievalType.edit_history_file.str()=='edit-history-file'
	assert ContextRetrievalType.none.context_sources().len==0
	assert ContextRetrievalType.all.context_sources().len==7
}
fn test_coalescing_ranges_text_priority_and_malformed_ranges() {
	mut values := [make_excerpt(2,4,'two\nthree\n',1,.edit_history),make_excerpt(0,2,'zero\none\n',4,.bm25),make_excerpt(4,6,'four\nfive\n',2,.oracle_snippet)]
	coalesce_touching_excerpts(mut values)
	assert values.len==1 && values[0].row_range==RowRange{0,6}
	assert *values[0].text.get()=='zero\none\ntwo\nthree\nfour\nfive\n'
	assert values[0].order==1 && values[0].context_source==.edit_history
	mut unterminated := [make_excerpt(0,2,'α\nβ\n界',3,.git_log),make_excerpt(2,4,'界\nlast\n',2,.bm25)]
	coalesce_touching_excerpts(mut unterminated)
	assert *unterminated[0].text.get()=='α\nβ\n界\nlast\n'
	mut malformed := [make_excerpt(0,4,'one\ntwo\n',5,.bm25),make_excerpt(1,6,'short',0,.oracle_file)]
	coalesce_touching_excerpts(mut malformed)
	assert malformed.len==2 && malformed[0].order==5
	mut contained := [make_excerpt(0,4,'a\nb\nc\nd\n',7,.bm25),make_excerpt(1,3,'b\nc\n',0,.oracle_file)]
	coalesce_touching_excerpts(mut contained)
	assert contained.len==1 && contained[0].order==0 && contained[0].context_source==.oracle_file
	text := 'a\r\nb\n'
	assert (line_start_offset(&text,1) or {panic('missing line')})==3 && (line_start_offset(&text,2) or {panic('missing line')})==5
	assert line_start_offset(&text,3)==none
}
fn test_file_merging_combines_sources_and_preserves_owned_snapshots() {
	path:=arc.new('src/main.v'.to_owned())
	mut files:=[RelatedFile{path:path.clone(),max_row:3,excerpts:[make_excerpt(0,1,'a\n',2,.current_file)],in_open_source_repo:true}]
	new:=[RelatedFile{path:path.clone(),max_row:9,excerpts:[make_excerpt(1,2,'b\n',1,.bm25)],in_open_source_repo:false}]
	merge_context_files(mut files,new)
	assert files.len==1 && files[0].max_row==9 && !files[0].in_open_source_repo
	assert files[0].excerpts.len==1 && *files[0].excerpts[0].text.get()=='a\nb\n'
	assert *path.get()=='src/main.v'
}

// Test adapter supplies decoded diff records; production delegates the missing
// zeta_prompt parser through DiffLineParser, including its quoting rules.
fn fixture_parser(line &string) DiffLine {
	if line.starts_with('old ') {return DiffLine{kind:.old_path,path:line[4..]}}
	if line.starts_with('new ') {return DiffLine{kind:.new_path,path:line[4..]}}
	if line.starts_with('hunk ') {
		parts:=line[5..].split(',')
		start:=strconv.parse_uint(parts[0],10,32) or {return DiffLine{}}
		count:=strconv.parse_uint(parts[1],10,32) or {return DiffLine{}}
		return DiffLine{kind:.hunk,old_rows:RowRange{u32(start),u32(start+count)}}
	}
	return DiffLine{}
}
fn test_oracle_paths_rename_creation_deletion_and_patch_reset() {
	example:=Example{spec:ExampleSpec{expected_patches:[
		'old before\r\nnew after\r\nhunk 2,3\nold /dev/null\nnew created\nhunk 0,0\n',
		'hunk 99,1\nold before\nnew /dev/null\nhunk 8,2\n',
	]}}
	targets:=oracle_targets_from_expected_patches(&example,fixture_parser)
	assert targets.len==3
	assert *targets[0].path.get()=='before' && targets[0].row_ranges==[RowRange{2,5},RowRange{8,10}]
	assert *targets[1].path.get()=='after' && targets[1].row_ranges.len==0
	assert *targets[2].path.get()=='created' && targets[2].row_ranges==[RowRange{0,0}]
}

struct FakeHost {
mut:
	statuses []ServerStatus
	events []LspEvent
	event_index int
	debug_events []DebugEvent=[DebugEvent.other,.context_retrieval_finished]
	debug_index int
	store_ready bool=true
	loads int
	registrations int
	saves int
	timeouts []u64
	substatuses []string
	infos []string
	cleared bool
	worktree ?u64=u64(10)
	refreshed []string
	editable_calls int
	sources []ContextSource
	seen_targets []OracleTarget
	lsp_files []RelatedFile
	editable_files []RelatedFile
}
fn (mut host FakeHost) load_project(mut example Example, _ arc.Arc[AppState]) ! {
	host.loads++
	if example.state==none {example.state=LoadedState{arc.new(Project{id:5,release:released}),arc.new(Buffer{id:6,release:released}),2}}
}
fn (_ &FakeHost) start_context_progress() arc.Arc[Progress] {return arc.new(Progress{id:1,release:released})}
fn (host &FakeHost) prediction_store_initialized() bool {return host.store_ready}
fn (mut host FakeHost) register_lsp_buffer(_ &Project,_ &Buffer) Lease {host.registrations++;return Lease{id:2,release:released}}
fn (host &FakeHost) server_statuses(_ &Project,_ &Buffer) []ServerStatus {return host.statuses.clone()}
fn (mut host FakeHost) start_timeout(seconds u64) Lease {host.timeouts<<seconds;return Lease{id:4,release:released}}
fn (_ &FakeHost) subscribe_lsp(_ &Project) Lease {return Lease{id:3,release:released}}
fn (mut host FakeHost) next_lsp_event(_ &Lease,_ &Lease) LspEvent {
	if host.event_index>=host.events.len {return LspEvent{kind:.timeout}}
	i:=host.event_index;host.event_index++
	return host.events[i].clone()
}
fn (_ &FakeHost) server_name(_ &Project,id u64) string {return 'server-${id}'}
fn (mut host FakeHost) set_substatus(_ &Progress,message string) {host.substatuses<<message}
fn (mut host FakeHost) clear_substatus(_ &Progress) {assert C.retrieval_probe_count(3)==1;host.cleared=true}
fn (mut host FakeHost) set_info(_ &Progress,message string) {host.infos<<message}
fn (mut host FakeHost) save_buffer(_ &Project,_ &Buffer) ! {host.saves++}
fn (_ &FakeHost) register_prediction_buffer(_ &Project,_ &Buffer) {}
fn (_ &FakeHost) refresh_context(_ &Project,_ &Buffer,_ int) {}
fn (mut host FakeHost) next_debug_event(_ &Project) ?DebugEvent {
	if host.debug_index>=host.debug_events.len {return none}
	i:=host.debug_index;host.debug_index++
	return host.debug_events[i]
}
fn (host &FakeHost) context_for_project(_ &Project) []RelatedFile {return host.lsp_files.clone()}
fn (mut host FakeHost) collect_editable_context(_ &LoadedState,targets []OracleTarget,sources []ContextSource) ![]RelatedFile {
	if host.registrations>0 {assert C.retrieval_probe_count(2)==1}
	host.editable_calls++;host.seen_targets=targets;host.sources=sources
	return host.editable_files.clone()
}
fn (host &FakeHost) visible_worktree(_ &Project) ?u64 {return host.worktree}
fn (mut host FakeHost) refresh_worktree_entries(_ u64,paths &[]arc.Arc[string]) ! {for path in *paths {host.refreshed<<path.get().clone()}}
fn (_ &FakeHost) diff_line_parser() DiffLineParser {return fixture_parser}

fn test_waiting_buffers_early_diagnostics_and_releases_subscription() {
	C.retrieval_probe_reset()
	mut host:=FakeHost{statuses:[ServerStatus{id:9}],events:[LspEvent{kind:.diagnostics_finished,id:9},LspEvent{kind:.work_progress,message:'indexing'},LspEvent{kind:.added,id:9,name:'rust'}]}
	state:=LoadedState{arc.new(Project{}),arc.new(Buffer{}),0}
	progress:=Progress{}
	wait_for_language_servers_to_start(&state,&progress,mut host) or {panic(err)}
	assert host.saves==1 && host.cleared && host.timeouts==[u64(300)]
	assert host.substatuses==['waiting for 1 LSPs','LSP idle: server-9','indexing','LSP started: rust']
	assert C.retrieval_probe_count(3)==1 && C.retrieval_probe_count(4)==1
}
fn test_timeout_and_error_paths_cancel_native_leases() {
	C.retrieval_probe_reset()
	mut host:=FakeHost{statuses:[ServerStatus{id:9,known:true,pending_diagnostics:true}]}
	state:=LoadedState{arc.new(Project{}),arc.new(Buffer{}),0}
	progress:=Progress{}
	if _:=wait_for_language_servers_to_start(&state,&progress,mut host) {assert false} else {assert err.msg()=='LSP wait timed out after 0 minutes'}
	assert host.saves==1 && !host.cleared && host.timeouts==[u64(30)]
	assert C.retrieval_probe_count(3)==1 && C.retrieval_probe_count(4)==1
}
fn test_retrieval_orchestration_and_existing_context_short_circuit() {
	C.retrieval_probe_reset()
	path:=arc.new('file'.to_owned())
	mut host:=FakeHost{lsp_files:[RelatedFile{path:path.clone(),excerpts:[make_excerpt(0,1,'a\n',2,.lsp)],in_open_source_repo:true}],editable_files:[RelatedFile{path:path.clone(),excerpts:[make_excerpt(1,2,'b\n',1,.oracle_file)],in_open_source_repo:true}]}
	mut example:=Example{spec:ExampleSpec{repository_url:'repo',expected_patches:['old file\nhunk 1,1\n']},prompt_inputs:PromptInputs{}}
	app:=arc.new(AppState{id:7,release:released})
	run_context_retrieval(mut example,app.clone(),[ContextRetrievalType.lsp,.oracle_file],false,mut host) or {panic(err)}
	assert host.loads==1 && host.registrations==1 && host.editable_calls==1
	assert host.refreshed==['file'] && host.infos==['1 excerpts']
	files:=example.related_files() or {panic('missing related files')}
	assert files.len==1 && *files[0].excerpts[0].text.get()=='a\nb\n'
	assert C.retrieval_probe_count(1)==1 && C.retrieval_probe_count(2)==1
	run_context_retrieval(mut example,app.clone(),[ContextRetrievalType.all],false,mut host) or {panic(err)}
	assert host.loads==1
	mut missing:=FakeHost{store_ready:false}
	if _:=run_context_retrieval(mut example,app.clone(),[],true,mut missing) {assert false} else {assert err.msg()=='EditPredictionStore not initialized'}
}
fn make_expired_buffer() arc.Weak[Buffer] {
	owner:=arc.new(Buffer{id:6,release:released})
	return owner.downgrade()
}
fn test_last_shared_owner_releases_native_buffer() {
	C.retrieval_probe_reset()
	weak:=make_expired_buffer()
	assert weak.upgrade()==none && C.retrieval_probe_count(6)==1
}
