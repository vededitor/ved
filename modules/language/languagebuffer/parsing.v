// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

pub fn (buffer &Buffer) parse_status() ParseWatch {return buffer.parse_watch.clone()}
pub fn (buffer &Buffer) parsing_idle() ParseWatch {return buffer.parse_status()}
fn (buffer &Buffer) parsing_id() ?u64 {if buffer.parse_task.len>0{return buffer.parse_task[0].task.lease.get().id};return none}
fn (buffer &Buffer) reload_id() ?u64 {if buffer.reload_task.len>0{return buffer.reload_task[0].task.lease.get().id};return none}
pub fn (mut buffer Buffer) reparse(may_block bool,mut cx Context){
	if !buffer.text.snapshot.version.equals(buffer.tree_sitter_data.get().version()){buffer.invalidate_tree_sitter_data()}
	if buffer.parse_finishing||buffer.parsing_id()!=none{return}
	language:=buffer.language() or{return}
	text:=buffer.text_snapshot()
	mut syntax:=buffer.adapters.interpolate(&buffer.syntax,&text)
	buffer.syntax=syntax.clone()
	buffer.parse_watch.value.get().store(1)
	if may_block {
		if timeout:=buffer.sync_parse_timeout{
			if result:=buffer.adapters.parse(ParseInput{text:text.clone(),syntax:syntax.clone(),language:language.clone(),registry:buffer.language_registry(),file:buffer.file(),timeout_us:timeout}){
				if result.complete{buffer.did_finish_parsing(result.syntax,u64(300000),false,mut cx);buffer.parse_task.clear();return}
				syntax=result.syntax
			}
		}
	}
	task:=cx.task();ticket:=task.ticket()
	buffer.parse_task.clear();buffer.parse_task<<ParsingState{task:task,parsed_version:text.version.clone(),language:language.clone(),registry:buffer.language_registry()}
	cx.parse_jobs<<ParseWork{ticket:ticket,input:ParseInput{text:text,syntax:syntax,language:language,registry:buffer.language_registry(),file:buffer.file()}}
}
pub fn (mut buffer Buffer) complete_parse(id u64,syntax SyntaxSnapshot,mut cx Context) bool {
	if (buffer.parsing_id() or{return false})!=id{return false}
	if buffer.parse_task.len==0{return false};state:=buffer.parse_task.pop()
	state.task.finish()
	mut grammar_changed:=true
	if language:=buffer.language(){grammar_changed=!same_language(&language,&state.language)}
	mut registry_changed:=false
	if registry:=state.registry{registry_changed=syntax.unknown_injections&&registry.current_version()!=syntax.registry_version}
	again:=buffer.text.snapshot.version.changed_since(&state.parsed_version)||registry_changed||grammar_changed
	buffer.parse_finishing=true
	buffer.did_finish_parsing(syntax,none,again,mut cx)
	buffer.parse_finishing=false
	if again{buffer.reparse(false,mut cx)}
	return true
}
fn (mut buffer Buffer) did_finish_parsing(syntax SyntaxSnapshot,budget ?u64,parse_again bool,mut cx Context){
	buffer.non_text_updates++;buffer.syntax=syntax;buffer.was_changed()
	complete:=!parse_again||!buffer.has_language()
	if !buffer.has_language(){buffer.syntax=SyntaxSnapshot{}}
	if complete{buffer.request_autoindent(budget,mut cx);buffer.parse_watch.value.get().store(0)}
	buffer.invalidate_tree_sitter_data();cx.emit(BufferEvent{kind:.reparsed});cx.notify()
}
pub fn (mut buffer Buffer) reload(mut cx Context) CompletionReceiver {return buffer.reload_impl(none,mut cx)}
pub fn (mut buffer Buffer) reload_with_encoding(encoding string,mut cx Context) CompletionReceiver {return buffer.reload_impl(encoding,mut cx)}
fn (mut buffer Buffer) reload_impl(force ?string,mut cx Context) CompletionReceiver {
	buffer.reload_task.clear()
	sender,receiver:=completion_channel()
	// The sender closes without a value when there is no local file, matching
	// the early return of the Rust spawned task.
	file:=buffer.file() or{close_completion(sender);return receiver}
	if !file.is_local(){close_completion(sender);return receiver}
	target:=clone_optional_text(&force) or{buffer.encoding_value.clone()}
	task:=cx.task();ticket:=task.ticket()
	buffer.reload_task.clear();buffer.reload_task<<ReloadState{task:task,sender:sender,previous_version:buffer.text.snapshot.version.clone(),force_encoding:force}
	cx.reload_jobs<<ReloadWork{ticket:ticket,file:file.clone(),target_encoding:target.clone(),force_non_unicode:force!=none&&target !in ['UTF-8','UTF-16LE','UTF-16BE'],mtime:file.disk_state().mtime()}
	return receiver
}
pub fn (mut buffer Buffer) complete_reload(id u64,output ReloadOutput,mut cx Context) bool {
	if (buffer.reload_id() or{return false})!=id{return false}
	diff:=buffer.diff(output.text,&cx).run()
	return buffer.complete_reload_diff(id,diff,EncodingState{encoding:output.encoding,has_bom:output.has_bom},output.mtime,mut cx)
}
// Diff completion is separate so a host may run the expensive diff off-thread.
// A changed base version must not overwrite intervening user edits.
pub fn (mut buffer Buffer) complete_reload_diff(id u64,diff Diff,encoding EncodingState,mtime ?i64,mut cx Context) bool {
	if (buffer.reload_id() or{return false})!=id{return false}
	if buffer.reload_task.len==0{return false};state:=buffer.reload_task.pop();state.task.finish()
	if buffer.text.snapshot.version.equals(&diff.base_version){
		buffer.finalize_last_transaction(&cx)
		old:=EncodingState{encoding:buffer.encoding_value.clone(),has_bom:buffer.bom}
		buffer.apply_diff(diff,mut cx)
		buffer.encoding_value=encoding.encoding.clone();buffer.bom=encoding.has_bom
		transaction:=buffer.finalize_last_transaction(&cx)
		if tx:=clone_optional_transaction(&transaction){if old.encoding!=encoding.encoding||old.has_bom!=encoding.has_bom{buffer.reload_with_encoding_txns[timestamp_key(tx.id)]=old}}
		state.sender.complete(none,transaction,'')
		buffer.conflict=false;buffer.did_reload(buffer.text.snapshot.version.clone(),buffer.text.snapshot.line_ending,mtime,mut cx)
	}else{
		if diff.edits.len>0||buffer.text.snapshot.edits_since(&buffer.text.snapshot,&diff.base_version).len>0{buffer.conflict=true}
		buffer.did_reload(state.previous_version,buffer.text.snapshot.line_ending,buffer.saved_mtime_value,mut cx)
	}
	return true
}
pub fn (mut buffer Buffer) fail_reload(id u64,message string) bool {
	if (buffer.reload_id() or{return false})!=id{return false}
	if buffer.reload_task.len==0{return false};state:=buffer.reload_task.pop();state.task.finish();state.sender.complete(none,none,message);return true
}
