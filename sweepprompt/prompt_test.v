module sweepprompt
import sync.arc
fn test_prompt_blocks_and_reserved_validation() {
	path:=arc.new('a.rs'.to_owned())
	input:=SweepPromptInput{file_path:path.clone(),original_window:'old',current_window:'new\n',recent_changes:[RecentChangeBlock{path.clone(),'x','y'}],related_files:[RelatedFileBlock{arc.new('b.rs'.to_owned()),'related'}]}
	validate_prompt_input(&input) or {panic(err)}
	assert build_prompt(&input)=='<|file_sep|>b.rs\nrelated\n<|file_sep|>a.rs.diff\noriginal:\nx\nupdated:\ny\n<|file_sep|>original/a.rs\nold\n<|file_sep|>current/a.rs\nnew\n<|file_sep|>updated/a.rs\n'
	field:='related file content';bad:='x</s>y'
	if _:=validate_prompt_field(&field,&bad) {assert false} else {assert err.msg()=='sweep prompt related file content contains reserved tokens'}
}
fn test_response_stop_order_and_diff_lines() {
	response:='answer</s>ignored<|file_sep|>also ignored'
	assert clean_response_text(&response)=='answer'
	diff:='--- old\n+++ new\n@@ -1 +1 @@\n-shared old\n+new\n context\n\\ No newline at end of file\n'
	old,new:=parse_unified_diff(&diff)
	assert old==['shared old','context'] && new==['new','context']
	bare_cr:='-old\rinside\r\n+new\rinside\n context\r'
	before,after:=parse_unified_diff(&bare_cr)
	assert before==['old\rinside','context\r'] && after==['new\rinside','context\r']
	assert limit_change_lines(['a','b','c','d','e'],4)=='a\nb\n...\ne'
	assert limit_change_lines(['a'],0)=='...'
}
fn test_recent_changes_rename_limit_and_chronological_order() {
	snapshot:=arc.new(Snapshot{text:'x'})
	mut events:=[]StoredEvent{}
	for i in 0..5 {
		events<<StoredEvent{snapshot.clone(),arc.new(BufferChange{old_path:arc.new('old'.to_owned()),path:arc.new('new${i}'),diff:''})}
	}
	blocks:=build_recent_change_blocks(&events)
	assert blocks.len==3
	assert *blocks[0].file_path.get()=='new2' && *blocks[2].file_path.get()=='new4'
	assert blocks[0].original=='path: old' && blocks[0].updated=='path: new2'
}
fn test_related_excerpt_sort_and_untitled_path() {
	files:=[RelatedFile{arc.new('a'.to_owned()),[Excerpt{2,ByteRange{4,5},'last'},Excerpt{1,ByteRange{5,6},'middle'},Excerpt{1,ByteRange{1,2},'first'}]}]
	blocks:=build_related_file_blocks(files)
	assert blocks[0].content=='first\nmiddle\nlast'
	snapshot:=Snapshot{}
	assert *prompt_file_path(&snapshot).get()=='untitled'
}
struct FakeContext {
mut:
	provider Provider = .ollama
	response string = 'new</s>rest'
	now i64
	started int
	finished int
	requests int
	last_prompt string
	stop_tokens []string
}
fn (mut cx FakeContext) settings() Settings {return Settings{provider:cx.provider,ollama:CustomSettings{model:'model',max_output_tokens:30}}}
fn (mut cx FakeContext) load_api_key(_ Provider) string {return 'key'.to_owned()}
fn (mut cx FakeContext) now_milliseconds() i64 {cx.now+=10;return cx.now}
fn (mut cx FakeContext) fixed_window(snapshot &Snapshot,_ Point,_ int,_ int) PointRange {return PointRange{Point{},snapshot.point(snapshot.text.len)}}
fn (mut cx FakeContext) filter_related(files []RelatedFile,_ &string,_ ByteRange) []RelatedFile {return files}
fn (mut cx FakeContext) range_to_version(_ &Snapshot,range ByteRange,_ u64) ByteRange {return range}
fn (mut cx FakeContext) anchor_range_inside(_ &Snapshot,range ByteRange) ByteRange {return range}
fn (mut cx FakeContext) debug_started(_ arc.Weak[Buffer],_ int,_ string) {cx.started++}
fn (mut cx FakeContext) debug_finished(_ arc.Weak[Buffer],_ int,_ string) {cx.finished++}
fn (mut cx FakeContext) start_request(request Request) RequestLease {cx.requests++;cx.last_prompt=request.prompt.clone();cx.stop_tokens=request.stop_tokens.clone();return RequestLease{id:1}}
fn (mut cx FakeContext) await_response(_ &RequestLease) !Response {return Response{cx.response.clone(),'id'}}
fn (mut cx FakeContext) compute_edits(current string,response &string,start int,_ &Snapshot) []Edit {return [Edit{ByteRange{start,start+current.len},response.clone()}]}
fn (mut cx FakeContext) finalize(result PredictionResult) !PredictionResult {return result}
fn make_input(text string) ModelInput {return ModelInput{buffer:arc.new(Buffer{id:1}),snapshot:arc.new(Snapshot{remote_id:3,text:text,file_path:'a.rs'}),position:1,trigger:'typing',debug:true}}
fn test_request_continuation_no_change_and_metadata() {
	mut cx:=FakeContext{}
	task:=request_prediction(make_input('old'),mut cx)
	assert cx.requests==1 && cx.started==1 && cx.finished==0
	assert cx.stop_tokens==['<|file_sep|>','</s>']
	outcome:=finish_prediction(task,mut cx) or {panic(err)}
	result:=outcome.result() or {panic('missing')}
	assert result.request_id=='id' && result.elapsed_milliseconds==10
	assert result.edits.len==1 && result.edits[0].text=='new'
	assert result.inputs.cursor_offset_in_excerpt==1
	assert !result.inputs.in_open_source_repo && !result.inputs.can_collect_data
	assert cx.finished==1
	cx.response='same'
	same:=finish_prediction(request_prediction(make_input('same'),mut cx),mut cx) or {panic(err)}
	assert same.prediction==none
}
fn test_ready_failures_do_not_send_http() {
	mut cx:=FakeContext{provider:.other}
	task:=request_prediction(make_input('old'),mut cx)
	if _:=finish_prediction(task,mut cx) {assert false} else {assert err.msg().contains('Unsupported edit prediction provider')}
	assert cx.requests==0
	cx.provider=.ollama
	bad:=request_prediction(make_input('</s>'),mut cx)
	if _:=finish_prediction(bad,mut cx) {assert false} else {assert err.msg().contains('reserved tokens')}
	assert cx.requests==0
}
