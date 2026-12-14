module wasmhostv060

fn test_ipv4_and_ipv6_projection() {
 input:=TcpArguments{host:0x7f000001,port:4711,timeout:50}
 latest:=tcp_arguments_to_latest(input)
 assert latest.host.ipv4==[u8(127),0,0,1]!
 assert tcp_arguments_from_latest(latest) or {panic(err)} == input
 six:=LatestTcpArguments{host:IpAddress{kind:.ipv6,ipv6:[u16(0),0,0,0,0,0,0,1]!},port:4711}
 if _:=tcp_arguments_from_latest(six){assert false}else{assert err.msg().contains('IPv6 host ::1')}
 reduced:=tcp_arguments_template_from_latest(LatestTcpArgumentsTemplate{host:six.host,port:99,timeout:400})
 assert reduced.host==none
 assert reduced.port or {u16(0)} == 99
 assert reduced.timeout or {u64(0)} ==400
}
fn test_owned_nested_conversion() {
 value:=DebugScenario{label:'task'.to_owned(),adapter:'lldb'.to_owned(),build:BuildTaskByName{name:'build'.to_owned()},config:'{"program":"app"}'.to_owned(),tcp_connection:TcpArgumentsTemplate{host:u32(0xc0a80101),port:u16(55)}}
 latest:=debug_scenario_to_latest(value)
 back:=debug_scenario_from_latest(latest)
 assert back.label=='task'
 assert back.config=='{"program":"app"}'
 build:=back.build or {panic('missing build')}
 assert build is BuildTaskByName
 assert build.name=='build'
 connection:=back.tcp_connection or {panic('missing connection')}
 assert connection.host or {u32(0)}==0xc0a80101
}
fn test_code_labels_and_lsp_payloads() {
 label:=code_label_to_latest(CodeLabel{code:'let a'.to_owned(),spans:[CodeLabelSpan(CodeLabelSpanLiteral{text:'x'.to_owned(),highlight_name:'type'.to_owned()})],filter_range:Range{start:4,end:5}})
 assert label.code=='let a'
 assert label.spans.len==1
 span:=label.spans[0]
 assert span is LatestCodeLabelSpanLiteral
 assert span.text=='x'
 assert label.filter_range.start==4
 completion:=completion_from_latest(LatestCompletion{label:'foo'.to_owned(),label_details:LatestCompletionLabelDetails{detail:'bar'.to_owned()},kind:CompletionKind{tag:.other,other:945},insert_text_format:InsertTextFormat{tag:.other,other:64}})
 assert completion.label=='foo'
 details:=completion.label_details or {panic('details')}
 assert details.detail or {''}=='bar'
 kind:=completion.kind or {panic('kind')}
 assert kind.other==945
}
fn no_release(_ u64) {}
fn ready_tcp(_ &Handle) CallPoll[LatestTcpArguments] { return ready[LatestTcpArguments](LatestTcpArguments{host:IpAddress{kind:.ipv6,ipv6:[u16(0),0,0,0,0,0,0,1]!},port:3}) }
fn test_mapped_task_keeps_guest_errors_distinct() {
 mut future:=mapped[LatestTcpArguments,TcpArguments](task[LatestTcpArguments](handle(1,no_release),ready_tcp),tcp_arguments_from_latest)
 result:=future.poll()
 assert result.state==.failed
 assert result.message.contains('extension must be updated')
}
#include "@VMODROOT/modules/extensions/wasmhostv060/fixture.h"
fn C.wasm060_reset()
fn C.wasm060_release(u64)
fn C.wasm060_release_count() int
fn record_release(id u64){C.wasm060_release(id)}
fn pending_tcp(_ &Handle) CallPoll[LatestTcpArguments]{return CallPoll[LatestTcpArguments]{state:.pending}}
fn cancellation_scope(){mut future:=mapped[LatestTcpArguments,TcpArguments](task[LatestTcpArguments](handle(1,record_release),pending_tcp),tcp_arguments_from_latest);assert future.poll().state==.pending}
fn handle_scope(){owner:=handle(1,record_release);copy:=owner.clone();assert owner.owner.strong_count()==2;assert copy.id()==1}
fn test_pending_cancellation_and_last_shared_release(){C.wasm060_reset();cancellation_scope();assert C.wasm060_release_count()==1;handle_scope();assert C.wasm060_release_count()==2}
