module sweepprompt

import sync.arc

pub struct Point { pub: row int column int }
pub struct PointRange { pub: start Point end Point }
pub struct ByteRange { pub: start int end int }
pub struct Snapshot {
pub:
	remote_id u64
	version u64
	text string
	file_path ?string
}
pub fn (snapshot &Snapshot) offset(point Point) int {
	mut offset:=0;mut row:=0
	for offset<snapshot.text.len && row<point.row { if snapshot.text[offset]==`\n` {row++};offset++ }
	return int_min(offset+point.column,snapshot.text.len)
}
pub fn (snapshot &Snapshot) point(offset int) Point {
	mut row:=0;mut column:=0
	for i in 0..int_min(offset,snapshot.text.len) { if snapshot.text[i]==`\n` {row++;column=0} else {column++} }
	return Point{row,column}
}
pub fn (snapshot &Snapshot) offsets(range PointRange) ByteRange {return ByteRange{snapshot.offset(range.start),snapshot.offset(range.end)}}
fn int_min(a int,b int) int {return if a<b {a} else {b}}
fn int_max(a int,b int) int {return if a>b {a} else {b}}

pub struct Buffer implements Drop {
pub:
	id u64
	release fn(u64) = no_release
}
fn no_release(_ u64) {}
pub fn (mut buffer Buffer) drop() {buffer.release(buffer.id)}
pub struct RecentChangeBlock implements IClone {pub: file_path arc.Arc[string] original string updated string}
pub struct RelatedFileBlock implements IClone {pub: file_path arc.Arc[string] content string}
pub struct SweepPromptInput implements IClone {
pub:
	file_path arc.Arc[string]
	original_window string
	current_window string
	recent_changes []RecentChangeBlock
	related_files []RelatedFileBlock
}
pub struct Excerpt implements IClone {pub: order int rows ByteRange text string}
pub struct RelatedFile implements IClone {pub: path arc.Arc[string] excerpts []Excerpt}
pub struct BufferChange {pub: old_path arc.Arc[string] path arc.Arc[string] diff string}
pub struct StoredEvent {pub: old_snapshot arc.Arc[Snapshot] event arc.Arc[BufferChange]}
pub enum Provider { ollama open_ai_compatible other }
pub struct CustomSettings implements IClone {pub: endpoint string model string max_output_tokens int}
pub struct Settings {pub: provider Provider ollama ?CustomSettings open_ai_compatible ?CustomSettings}
pub struct ModelInput {
pub:
	buffer arc.Arc[Buffer]
	snapshot arc.Arc[Snapshot]
	position int
	events []string
	stored_events []StoredEvent
	related_files []RelatedFile
	trigger string
	debug bool
}
pub struct ZetaInput implements IClone {
pub:
	events []string
	related_files []RelatedFile
	active_buffer_diagnostics []string
	cursor_path arc.Arc[string]
	cursor_excerpt arc.Arc[string]
	cursor_offset_in_excerpt int
	excerpt_start_row int
	excerpt_ranges []ByteRange
	syntax_ranges ?[]ByteRange
	in_open_source_repo bool
	can_collect_data bool
	repo_url ?string
}
pub struct Request {
pub:
	provider Provider
	settings CustomSettings
	prompt string
	max_output_tokens int
	stop_tokens []string
	api_key string
}
pub struct RequestLease implements Drop {
pub:
	id u64
	release fn(u64) = no_release
}
pub fn (mut request RequestLease) drop() {request.release(request.id)}
pub struct Response {pub: text string request_id string}
pub struct Edit implements IClone {pub: range ByteRange text string}
pub struct PredictionResult implements IClone {
pub:
	request_id string
	buffer arc.Arc[Buffer]
	snapshot arc.Arc[Snapshot]
	edits []Edit
	editable_range ByteRange
	inputs ZetaInput
	trigger string
	elapsed_milliseconds i64
}
pub struct Outcome {pub: prediction ?PredictionResult}
pub struct ReadyFailure {pub: message string}
pub struct PendingPrediction {
pub:
	request RequestLease
	buffer arc.Arc[Buffer]
	snapshot arc.Arc[Snapshot]
	position int
	window_start_offset int
	editable_range ByteRange
	current_window string
	zeta_input arc.Arc[ZetaInput]
	trigger string
	debug bool
	buffer_snapshotted_at i64
}
pub type PredictionTask = PendingPrediction | ReadyFailure

// External editor/network/executor boundaries. start_request schedules the
// owned request; await_response waits on its handle. finish_prediction is the
// UI continuation, run by the embedding task scheduler after it is ready.
pub interface Context {
mut:
	settings() Settings
	load_api_key(provider Provider) string
	now_milliseconds() i64
	fixed_window(snapshot &Snapshot,cursor Point,above int,below int) PointRange
	filter_related(files []RelatedFile,path &string,rows ByteRange) []RelatedFile
	range_to_version(snapshot &Snapshot,range ByteRange,version u64) ByteRange
	anchor_range_inside(snapshot &Snapshot,range ByteRange) ByteRange
	debug_started(buffer arc.Weak[Buffer],position int,prompt string)
	debug_finished(buffer arc.Weak[Buffer],position int,output string)
	start_request(request Request) RequestLease
	await_response(request &RequestLease) !Response
	compute_edits(current string,response &string,start int,snapshot &Snapshot) []Edit
	finalize(result PredictionResult) !PredictionResult
}

pub fn request_prediction(input ModelInput,mut cx Context) PredictionTask {
	settings:=cx.settings()
	provider:=settings.provider
	custom_option:=match provider {.ollama {if cfg:=settings.ollama {?CustomSettings(cfg.clone())} else {none}} .open_ai_compatible {if cfg:=settings.open_ai_compatible {?CustomSettings(cfg.clone())} else {none}} else {none}}
	custom:=custom_option or {return ReadyFailure{'Unsupported edit prediction provider for Sweep prompt mode'}}
	api_key:=cx.load_api_key(provider)
	started:=cx.now_milliseconds()
	snapshot:=input.snapshot.clone()
	buffer:=input.buffer.clone()
	cursor:=snapshot.get().point(input.position)
	window:=cx.fixed_window(snapshot.get(),cursor,10,10)
	path:=prompt_file_path(snapshot.get())
	filtered:=cx.filter_related(input.related_files.clone(),path.get(),ByteRange{window.start.row,window.end.row+1})
	prompt_input:=build_prompt_input(&path,window,snapshot.get(),&input.stored_events,filtered.clone(),mut cx)
	validate_prompt_input(&prompt_input) or {return ReadyFailure{err.msg().clone()}}
	prompt:=build_prompt(&prompt_input)
	if input.debug {cx.debug_started(buffer.downgrade(),input.position,prompt.clone())}
	offsets:=snapshot.get().offsets(window)
	editable_range:=cx.anchor_range_inside(snapshot.get(),offsets)
	zeta_input:=ZetaInput{
		events:input.events.clone(),related_files:filtered,cursor_path:path,
		cursor_excerpt:arc.new(prompt_input.current_window.clone()),
		cursor_offset_in_excerpt:int_max(input.position-offsets.start,0),excerpt_start_row:window.start.row,
	}
	request:=cx.start_request(Request{provider:provider,settings:custom.clone(),prompt:prompt,max_output_tokens:custom.max_output_tokens,stop_tokens:['<|file_sep|>','</s>'],api_key:api_key})
	return PendingPrediction{request:request,buffer:buffer,snapshot:snapshot,position:input.position,window_start_offset:offsets.start,editable_range:editable_range,current_window:prompt_input.current_window.clone(),zeta_input:arc.new(zeta_input),trigger:input.trigger.clone(),debug:input.debug,buffer_snapshotted_at:started}
}
pub fn finish_prediction(task PredictionTask,mut cx Context) !Outcome {
	match task {
		ReadyFailure {return error(task.message.clone())}
		PendingPrediction {
			response:=cx.await_response(&task.request) or {return error('sweep prompt request failed: '+err.msg())}
			received:=cx.now_milliseconds()
			text:=clean_response_text(&response.text)
			if task.debug {cx.debug_finished(task.buffer.downgrade(),task.position,text.clone())}
			if text=='' || text==task.current_window {return Outcome{}}
			edits:=cx.compute_edits(task.current_window.clone(),&text,task.window_start_offset,task.snapshot.get())
			if edits.len==0 {return Outcome{}}
			result:=cx.finalize(PredictionResult{request_id:response.request_id.clone(),buffer:task.buffer.clone(),snapshot:task.snapshot.clone(),edits:edits,editable_range:task.editable_range,inputs:task.zeta_input.get().clone(),trigger:task.trigger.clone(),elapsed_milliseconds:received-task.buffer_snapshotted_at})!
			return Outcome{prediction:result}
		}
	}
}

pub struct PromptWriter {pub mut: text string}

pub fn build_prompt(input &SweepPromptInput) string {
	mut prompt:=PromptWriter{}
	for related in input.related_files {write_file_block(mut prompt,related.file_path.get(),&related.content)}
	for recent in input.recent_changes {
		path:=*recent.file_path.get()+'.diff'
		mut body:='original:\n'+recent.original
		if !recent.original.ends_with('\n') {body+='\n'}
		body+='updated:\n'+recent.updated
		write_file_block(mut prompt,&path,&body)
	}
	original:='original/'+*input.file_path.get()
	write_file_block(mut prompt,&original,&input.original_window)
	current:='current/'+*input.file_path.get()
	write_file_block(mut prompt,&current,&input.current_window)
	prompt.text+='<|file_sep|>updated/'+*input.file_path.get()+'\n'
	return prompt.text
}
pub fn validate_prompt_input(input &SweepPromptInput) ! {
	file_path:='file path';original_window:='original window';current_window:='current window'
	validate_prompt_field(&file_path,input.file_path.get())!
	validate_prompt_field(&original_window,&input.original_window)!
	validate_prompt_field(&current_window,&input.current_window)!
	for change in input.recent_changes {
		path_name:='recent change path';original_name:='recent change original';updated_name:='recent change updated'
		validate_prompt_field(&path_name,change.file_path.get())!
		validate_prompt_field(&original_name,&change.original)!
		validate_prompt_field(&updated_name,&change.updated)!
	}
	for related in input.related_files {
		path_name:='related file path';content_name:='related file content'
		validate_prompt_field(&path_name,related.file_path.get())!
		validate_prompt_field(&content_name,&related.content)!
	}
}
pub fn validate_prompt_field(field_name &string,value &string) ! {
	if value.contains('<|file_sep|>') || value.contains('</s>') {return error('sweep prompt '+*field_name+' contains reserved tokens')}
}
pub fn original_window_for_current_window(window PointRange,latest_event ?&StoredEvent,current &Snapshot,mut cx Context) ?string {
	event:=latest_event or {return none}
	if event.old_snapshot.get().remote_id!=current.remote_id {return none}
	range:=cx.range_to_version(current,current.offsets(window),event.old_snapshot.get().version)
	return event.old_snapshot.get().text[range.start..range.end]
}
pub fn build_prompt_input(path &arc.Arc[string],window PointRange,snapshot &Snapshot,stored_events &[]StoredEvent,related_files []RelatedFile,mut cx Context) SweepPromptInput {
	range:=snapshot.offsets(window)
	current:=snapshot.text[range.start..range.end]
	mut latest:=?&StoredEvent(none)
	for i:=stored_events.len-1;i>=0;i-- {
		if (*stored_events)[i].old_snapshot.get().remote_id==snapshot.remote_id {latest=&(*stored_events)[i];break}
	}
	original:=original_window_for_current_window(window,latest,snapshot,mut cx) or {current.clone()}
	return SweepPromptInput{file_path:path.clone(),original_window:original,current_window:current,recent_changes:build_recent_change_blocks(stored_events),related_files:build_related_file_blocks(related_files)}
}
pub fn prompt_file_path(snapshot &Snapshot) arc.Arc[string] {
	if path:=snapshot.file_path {return arc.new(path.clone())}
	return arc.new('untitled'.to_owned())
}
pub fn write_file_block(mut prompt PromptWriter,path &string,content &string) {
	prompt.text+='<|file_sep|>'+*path+'\n'+*content
	if !content.ends_with('\n') {prompt.text+='\n'}
}
struct ExcerptOrder {index int order int row int}
pub fn build_related_file_blocks(related_files []RelatedFile) []RelatedFileBlock {
	mut blocks:=[]RelatedFileBlock{}
	for file in related_files {
		mut order:=[]ExcerptOrder{}
		for index,excerpt in file.excerpts {order<<ExcerptOrder{index,excerpt.order,excerpt.rows.start}}
		order.sort_with_compare(fn(a &ExcerptOrder,b &ExcerptOrder) int {
			if a.order!=b.order {return if a.order<b.order {-1}else{1}}
			if a.row!=b.row {return if a.row<b.row {-1}else{1}}
			return if a.index<b.index {-1}else if a.index>b.index {1}else{0}
		})
		mut texts:=[]string{}
		for item in order {texts<<file.excerpts[item.index].text.clone()}
		blocks<<RelatedFileBlock{file.path.clone(),texts.join('\n')}
	}
	return blocks
}

pub fn build_recent_change_blocks(events &[]StoredEvent) []RecentChangeBlock {
	mut blocks:=[]RecentChangeBlock{}
	for i:=events.len-1;i>=0;i-- {
		if block:=recent_change_block_from_event(&(*events)[i]) {blocks<<block;if blocks.len==3 {break}}
	}
	blocks.reverse_in_place()
	return blocks
}
pub fn recent_change_block_from_event(stored_event &StoredEvent) ?RecentChangeBlock {
	event:=stored_event.event.get()
	mut old,mut new:=parse_unified_diff(&event.diff)
	if old.len==0 && new.len==0 {
		if *event.old_path.get()!=*event.path.get() {old<<'path: '+*event.old_path.get();new<<'path: '+*event.path.get()}
		else {return none}
	}
	return RecentChangeBlock{event.path.clone(),limit_change_lines(old,40),limit_change_lines(new,40)}
}
pub fn parse_unified_diff(diff &string) ([]string,[]string) {
	mut old:=[]string{};mut new:=[]string{}
	for line in rust_diff_lines(diff) {
		if line.starts_with('@@') || line.starts_with('---') || line.starts_with('+++') {continue}
		if line.starts_with('-') {old<<line[1..]}
		else if line.starts_with('+') {new<<line[1..]}
		else if line.starts_with(' ') {old<<line[1..];new<<line[1..]}
	}
	return old,new
}
// Rust str::lines separates LF and CRLF, retaining standalone CR content.
fn rust_diff_lines(text &string) []string {
	mut result:=[]string{};mut start:=0
	for i,ch in text.bytes() {
		if ch==`\n` {
			end:=if i>start && (*text)[i-1]==`\r` {i-1}else{i}
			result<<text[start..end];start=i+1
		}
	}
	if start<text.len {result<<text[start..]}
	return result
}
pub fn limit_change_lines(lines []string,max_lines int) string {
	if lines.len<=max_lines {return lines.join('\n')}
	head:=max_lines/2
	tail:=int_max(max_lines-head-1,0)
	mut pieces:=lines[..head].clone()
	pieces<<'...'
	pieces<<lines[lines.len-tail..].clone()
	return pieces.join('\n')
}
pub fn clean_response_text(text &string) string {
	mut cleaned:=text.clone()
	for stop in ['<|file_sep|>','</s>'] {if index:=cleaned.index(stop) {cleaned=cleaned[..index]}}
	return cleaned
}

pub fn (outcome &Outcome) result() ?PredictionResult {
	if result:=outcome.prediction {return result.clone()}
	return none
}
