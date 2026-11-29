// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

pub fn (operation &Operation) lamport_timestamp() Timestamp {
	if operation.kind==.buffer{panic('buffer operations should never be deferred at this layer')}
	return operation.timestamp
}
pub fn (buffer &Buffer) serialize_ops(since ?Version) []Operation {
	mut result:=buffer.deferred_ops.clone()
	mut replica_ids:=buffer.remote_selections.keys();replica_ids.sort()
	for id in replica_ids {set:=unsafe { &buffer.remote_selections[id] };result<<Operation{kind:.selections,selections:set.selections.get().clone(),timestamp:set.timestamp,line_mode:set.line_mode,cursor_shape:set.cursor_shape}}
	mut server_ids:=buffer.diagnostics.keys();server_ids.sort()
	for id in server_ids {result<<Operation{kind:.diagnostics,server_id:id,diagnostics:buffer.diagnostics[id].entries.clone(),timestamp:buffer.diagnostics_timestamp}}
	for id,triggers in buffer.completion_triggers_per_server {result<<Operation{kind:.completion_triggers,server_id:id,triggers:triggers.clone(),timestamp:buffer.completion_triggers_timestamp}}
	version:=since or{Version{}}
	for i in 0..buffer.text.operations.len {operation:=&buffer.text.operations[i];if !version.observed(operation.timestamp){result<<Operation{kind:.buffer,text:operation.clone(),timestamp:operation.timestamp}}}
	result.sort_with_compare(fn(a &Operation,b &Operation) int{at:=if a.kind==.buffer{a.text.timestamp}else{a.timestamp};bt:=if b.kind==.buffer{b.text.timestamp}else{b.timestamp};return at.cmp(bt)})
	return result
}
fn (mut buffer Buffer) send_operation(operation Operation,is_local bool,mut cx Context){buffer.was_changed();cx.emit(BufferEvent{kind:.operation,operation:operation,is_local:is_local})}
pub fn (mut buffer Buffer) update_diagnostics(server u64,diagnostics DiagnosticSet,mut cx Context){
	timestamp:=buffer.text.tick()
	op:=Operation{kind:.diagnostics,server_id:server,diagnostics:diagnostics.entries.clone(),timestamp:timestamp}
	buffer.apply_diagnostic_update(server,diagnostics,timestamp,mut cx)
	buffer.send_operation(op,true,mut cx)
}
fn (mut buffer Buffer) apply_diagnostic_update(server u64,diagnostics DiagnosticSet,timestamp Timestamp,mut cx Context){
	if timestamp.cmp(buffer.diagnostics_timestamp)>0 {
		if diagnostics.entries.len==0{buffer.diagnostics.delete(server)}else{buffer.diagnostics[server]=diagnostics}
		buffer.diagnostics_timestamp=timestamp;buffer.non_text_updates++;buffer.text.observe(timestamp);cx.notify();cx.emit(BufferEvent{kind:.diagnostics_updated})
	}
}
pub fn (mut buffer Buffer) set_active_selections(selections []Selection,line_mode bool,cursor CursorShape,mut cx Context){
	timestamp:=buffer.text.tick()
	buffer.remote_selections[buffer.text.snapshot.replica_id]=SelectionSet{selections:arc.new(selections.clone()),timestamp:timestamp,line_mode:line_mode,cursor_shape:cursor}
	buffer.send_operation(Operation{kind:.selections,selections:selections,timestamp:timestamp,line_mode:line_mode,cursor_shape:cursor},true,mut cx)
	buffer.non_text_updates++;cx.notify()
}
fn (buffer &Buffer) local_selections_empty() bool {if set:=buffer.remote_selections[buffer.text.snapshot.replica_id]{return set.selections.get().len==0};return false}
pub fn (mut buffer Buffer) remove_active_selections(mut cx Context){if !buffer.local_selections_empty(){buffer.set_active_selections([]Selection{},false,.bar,mut cx)}}
pub fn (mut buffer Buffer) set_agent_selections(selections []Selection,line_mode bool,cursor CursorShape,mut cx Context){
	timestamp:=buffer.text.tick();buffer.remote_selections[agent_replica]=SelectionSet{selections:arc.new(selections),timestamp:timestamp,line_mode:line_mode,cursor_shape:cursor};buffer.non_text_updates++;buffer.was_changed();cx.notify()
}
pub fn (mut buffer Buffer) remove_agent_selections(mut cx Context){buffer.set_agent_selections([]Selection{},false,.bar,mut cx)}
pub fn (mut buffer Buffer) remove_peer(replica u32,mut cx Context){buffer.remote_selections.delete(replica);cx.notify()}
fn union_triggers(values &map[u64][]string) []string {mut set:=map[string]bool{};for _,items in values {for item in items{set[*item]=true}};mut result:=set.keys();result.sort();return result}
pub fn (mut buffer Buffer) set_completion_triggers(server u64,triggers []string,mut cx Context){
	buffer.completion_triggers_timestamp=buffer.text.tick()
	mut sorted:=triggers;sorted.sort();mut unique:=[]string{}
	for value in sorted{if unique.len==0||unique.last()!=value{unique<<value.clone()}}
	if unique.len==0{buffer.completion_triggers_per_server.delete(server)}else{buffer.completion_triggers_per_server[server]=unique.clone()}
	buffer.completion_triggers_value=union_triggers(&buffer.completion_triggers_per_server)
	buffer.send_operation(Operation{kind:.completion_triggers,server_id:server,triggers:unique,timestamp:buffer.completion_triggers_timestamp},true,mut cx);cx.notify()
}
pub fn (buffer &^a Buffer) completion_triggers[^a]() &^a []string{return &buffer.completion_triggers_value}
pub fn (buffer &Buffer) has_deferred_ops() bool{return buffer.deferred_ops.len>0||buffer.text.has_deferred}
fn (buffer &Buffer) can_apply_op(operation &Operation) bool{
	match operation.kind {
		.buffer {panic('buffer operations should never be applied at this layer')}
		.diagnostics{for entry in operation.diagnostics{if !buffer.text.snapshot.can_resolve(&buffer.text.snapshot,entry.range.start)||!buffer.text.snapshot.can_resolve(&buffer.text.snapshot,entry.range.end){return false}}}
		.selections{for selection in operation.selections{if !buffer.text.snapshot.can_resolve(&buffer.text.snapshot,selection.start)||!buffer.text.snapshot.can_resolve(&buffer.text.snapshot,selection.end){return false}}}
		else{}
	};return true
}
fn (mut buffer Buffer) apply_op(operation Operation,mut cx Context){
	match operation.kind {
		.buffer{panic('buffer operations should never be applied at this layer')}
		.diagnostics{buffer.apply_diagnostic_update(operation.server_id,DiagnosticSet{entries:operation.diagnostics},operation.timestamp,mut cx)}
		.selections{
			if previous:=buffer.remote_selections[operation.timestamp.replica_id]{if previous.timestamp.cmp(operation.timestamp)>0{return}}
			buffer.remote_selections[operation.timestamp.replica_id]=SelectionSet{selections:arc.new(operation.selections),timestamp:operation.timestamp,line_mode:operation.line_mode,cursor_shape:operation.cursor_shape}
			buffer.text.observe(operation.timestamp);buffer.non_text_updates++
		}
		.completion_triggers{
			if operation.triggers.len==0{buffer.completion_triggers_per_server.delete(operation.server_id)}else{buffer.completion_triggers_per_server[operation.server_id]=operation.triggers}
			buffer.completion_triggers_value=union_triggers(&buffer.completion_triggers_per_server);buffer.text.observe(operation.timestamp)
		}
		.line_ending{buffer.text.snapshot=buffer.text.snapshot.with_line_ending(operation.line_ending);buffer.text.observe(operation.timestamp)}
	}
}
pub fn (mut buffer Buffer) apply_ops(operations []Operation,mut cx Context){
	buffer.pending_autoindent.clear()
	dirty:=buffer.is_dirty();version:=buffer.text.snapshot.version.clone();mut deferred:=[]Operation{};mut text_operations:=[]TextOperation{}
	for i in 0..operations.len {
		op:=&operations[i]
		if op.kind==.buffer{text_operations<<op.text.clone()}else if buffer.can_apply_op(op){buffer.apply_op(op.clone(),mut cx)}else{deferred<<op.clone()}
	}
	for i in 0..text_operations.len{buffer.send_operation(Operation{kind:.buffer,text:text_operations[i].clone()},false,mut cx)}
	cx.adapters.text.apply(mut buffer.text,text_operations) or{panic(err)}
	buffer.deferred_ops<<deferred
	buffer.deferred_ops.sort_with_compare(fn(a &Operation,b &Operation)int{return a.timestamp.cmp(b.timestamp)})
	buffer.flush_deferred_ops(mut cx)
	buffer.did_edit(&version,dirty,.remote,mut cx);cx.notify()
}
fn (mut buffer Buffer) flush_deferred_ops(mut cx Context){
	pending:=buffer.deferred_ops;buffer.deferred_ops=[]Operation{}
	for i in 0..pending.len {operation:=&pending[i];if buffer.can_apply_op(operation){buffer.apply_op(operation.clone(),mut cx)}else{buffer.deferred_ops<<operation.clone()}}
}
