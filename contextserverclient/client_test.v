module contextserverclient

import sync.arc

fn native_release(_ u64) {}
struct TestHost {
 MissingHost
mut:
 jobs []IoJobs
 input []StringPoll
 stderr []StringPoll
 outbound []string
 sent []string
 logs []string
 clock u64
 closed bool
 send_fails bool
 enqueue_fails bool
 cancel bool
 shutdown bool
 yielded int
 protocol string
 binary_paths []string
}
fn (_ &TestHost) unbounded_channel() ChannelPair { return ChannelPair{sender:resource(11,native_release),receiver:resource(12,native_release)} }
fn (_ &TestHost) barrier_channel() ChannelPair { return ChannelPair{sender:resource(21,native_release),receiver:resource(22,native_release)} }
fn (_ &TestHost) background_executor(_ &Resource) arc.Arc[Resource] { return resource(31,native_release) }
fn (mut host TestHost) spawn_io(jobs IoJobs,_ &Resource,_ &Resource) []arc.Arc[Resource] { host.jobs<<jobs;return [resource(41,native_release),resource(42,native_release)] }
fn (mut host TestHost) try_send(_ &Resource,message string) ! { if host.enqueue_fails { return error('queue closed') };host.outbound<<message }
fn (mut host TestHost) send(_ &Resource,message string) ! { if host.send_fails { return error('connection refused') };host.sent<<message }
fn (mut host TestHost) receive(_ &Resource) StringPoll { if host.input.len==0 { return StringPoll{state:.pending} };result:=host.input[0].clone();host.input.delete(0);return result }
fn (mut host TestHost) receive_err(_ &Resource) StringPoll { if host.stderr.len==0 { return StringPoll{state:.pending} };result:=host.stderr[0].clone();host.stderr.delete(0);return result }
fn (mut host TestHost) receive_outbound(_ &Resource) StringPoll { if host.outbound.len>0 { result:=host.outbound[0].clone();host.outbound.delete(0);return StringPoll{state:.ready,message:result} };return StringPoll{state:if host.closed {.done} else {.pending}} }
fn (_ &TestHost) auth_challenge(_ &Resource) ?AuthChallenge { return AuthChallenge{payload:'Bearer resource_metadata="https://server/metadata"'} }
fn (host &TestHost) signal_ready(_ &Resource) bool { return host.shutdown }
fn (host &TestHost) cancel_ready(_ &Resource) bool { return host.cancel }
fn (host &TestHost) monotonic_ms() u64 { return host.clock }
fn (mut host TestHost) set_protocol_version(_ &Resource,version &string) { host.protocol=version.clone() }
fn (mut host TestHost) yield_now() { host.yielded++ }
fn (mut host TestHost) log(_ &string,message &string) { host.logs<<message.clone() }
fn (mut host TestHost) stdio_transport(binary ModelContextServerBinary,_ ?string,_ &Resource) !arc.Arc[Resource] { host.binary_paths<<binary.executable.clone();return resource(51,native_release) }
fn make_client(mut host TestHost) Client { return new_client(server_id('srv'),arc.new('server'),resource(1,native_release),none,resource(2,native_release),mut host) or { panic(err) } }
fn request_value(poll &RequestPoll) JsonValue { return owned_option(poll.result) or { panic('result missing') } }
fn request_problem(poll &RequestPoll) ClientError { return owned_option(poll.error_value) or { panic('error missing') } }
struct Answer { answer int }
struct Seen { mut: calls []string }
struct SeenCell { mut: data shared Seen }
struct NotificationRecorder { seen arc.Arc[SeenCell] label string }
fn (mut handler NotificationRecorder) call(payload JsonValue,app arc.Arc[Resource]) { assert app.get().id==2;cell:=handler.seen.get();lock cell.data { cell.data.calls<<'${handler.label}:${payload.text}' } }
struct RequestRecorder { seen arc.Arc[SeenCell] }
fn (mut handler RequestRecorder) call(id RequestId,params &JsonValue,app arc.Arc[Resource]) { assert app.get().id==2;cell:=handler.seen.get();key:=request_id_key(&id);lock cell.data { cell.data.calls<<'${key}:${params.text}' } }
fn seen_values(seen &arc.Arc[SeenCell]) []string { cell:=seen.get();rlock cell.data { return cell.data.calls.clone() } }
fn test_request_roundtrip_and_protocol_forwarding() {
 mut host:=TestHost{};client:=make_client(mut host);mut jobs:=host.jobs.pop()
 method:='ping';params:=JsonValue{text:'{"x":1}'}
 mut future:=client.request(&method,&params,mut host) or { panic(err) }
 assert future.timeout==?u64(default_request_timeout_ms)
 assert host.outbound.len==1 && host.outbound[0].contains('"id":0')
 assert future.poll(mut host).state==.pending
 assert jobs.output.handle_output(mut host)==.pending && host.sent.len==1
 host.input<<StringPoll{state:.ready,message:'{"jsonrpc":"2.0","id":0,"result":{"answer":42}}'}
 assert jobs.input.handle_input(mut host)==.pending
 result:=future.poll(mut host);assert request_value(&result).text=='{"answer":42}'
 decoded:=result.deserialize[Answer]() or { panic(err) };assert decoded.answer==42
 assert future.poll(mut host).state==.done
 version:='2025-06-18';client.set_protocol_version(&version,mut host);assert host.protocol==version
 assert client.str().contains('srv') && client.str().contains('server')
}
fn test_response_errors_timeout_and_cancellation_notification() {
 mut host:=TestHost{};client:=make_client(mut host);mut jobs:=host.jobs.pop();method:='work';params:=JsonValue{}
 mut first:=client.request_with(&method,&params,[]arc.Arc[Resource]{},none,mut host) or { panic(err) }
 host.input<<StringPoll{state:.ready,message:'{"jsonrpc":"2.0","id":0,"error":{"code":-32602,"message":"bad input"}}'}
 jobs.input.handle_input(mut host);failure:=first.poll(mut host);assert request_problem(&failure).message=='bad input'
 failure.deserialize[Answer]() or { assert err.msg()=='bad input' }
 mut timed:=client.request_with(&method,&params,[]arc.Arc[Resource]{},10,mut host) or { panic(err) }
 host.clock=9;assert timed.poll(mut host).state==.pending
 host.clock=10;timeout:=timed.poll(mut host);assert request_problem(&timeout).message=='Context server request timeout'
 mut cancelled:=client.request_with(&method,&params,[resource(9,native_release)],none,mut host) or { panic(err) }
 host.cancel=true
 canceled:=cancelled.poll(mut host);assert request_problem(&canceled).kind==.request_canceled
 canceled.deserialize[Answer]() or { assert err is RequestCanceled }
 assert host.outbound.last().contains('notifications/cancelled') && host.outbound.last().contains('"requestId":2')
}
fn test_send_failure_single_slot_diagnostic_and_shutdown_signal() {
 mut host:=TestHost{};client:=make_client(mut host);mut jobs:=host.jobs.pop();method:='work';params:=JsonValue{}
 mut first:=client.request(&method,&params,mut host) or { panic(err) }
 mut second:=client.request(&method,&params,mut host) or { panic(err) }
 signal:=client.wait_for_shutdown() or { panic('shutdown signal') }
 assert client.wait_for_shutdown()==none
 assert signal.poll(mut host).state==.pending
 host.send_fails=true;assert jobs.output.handle_output(mut host)==.done
 a:=first.poll(mut host);b:=second.poll(mut host)
 assert request_problem(&a).message=='connection refused' && request_problem(&b).message=='cancelled'
 host.shutdown=true;assert signal.poll(mut host).challenge!=none
 client.request(&method,&params,mut host) or { assert err.msg()=='server shut down' }
}
fn test_notifications_and_request_handlers_and_drop_unsubscribe() {
 mut host:=TestHost{};client:=make_client(mut host);mut jobs:=host.jobs.pop()
 seen:=arc.new(SeenCell{});method:='changed'
 first:=client.on_notification(&method,NotificationRecorder{seen:seen.clone(),label:'first'})
 second:=client.on_notification(&method,NotificationRecorder{seen:seen.clone(),label:'second'})
 host.input<<StringPoll{state:.ready,message:'{"jsonrpc":"2.0","method":"changed","params":{"x":1}}'}
 jobs.input.handle_input(mut host)
 assert seen_values(&seen)==['first:{"x":1}','second:{"x":1}']
 drop_owned(first)
 host.input<<StringPoll{state:.ready,message:'{"jsonrpc":"2.0","method":"changed"}'}
 jobs.input.handle_input(mut host)
 assert seen_values(&seen).last()=='second:null'
 request_registry:=jobs.input.requests.get();lock request_registry.data { request_registry.data.handlers['ask']=RequestRecorder{seen:seen.clone()} }
 host.input<<StringPoll{state:.ready,message:'{"jsonrpc":"2.0","id":"remote","method":"ask","params":[1]}'}
 jobs.input.handle_input(mut host)
 assert seen_values(&seen).last().ends_with(':[1]')
 drop_owned(second)
 subscriptions:=client.subscriptions.get();rlock subscriptions.data { assert subscriptions.data.handlers.len==0 && subscriptions.data.methods.len==0 }
}
fn test_channel_close_missing_response_and_stdio_redaction() {
 mut host:=TestHost{};client:=make_client(mut host);mut jobs:=host.jobs.pop();method:='work';params:=JsonValue{}
 mut future:=client.request(&method,&params,mut host) or { panic(err) }
 host.input<<StringPoll{state:.ready,message:'{"jsonrpc":"2.0","id":0}'}
 jobs.input.handle_input(mut host);result:=future.poll(mut host);assert request_problem(&result).message=='Invalid response: no result or error'
 host.input<<StringPoll{state:.ready,message:'garbage'};host.input<<StringPoll{state:.done}
 assert jobs.input.handle_input(mut host)==.done && host.yielded==1
 assert jobs.input.handle_input(mut host)==.done && host.yielded==1
 host.stderr<<StringPoll{state:.ready,message:'\u2003diagnostic \n'};host.stderr<<StringPoll{state:.done}
 assert jobs.stderr.handle_err(mut host)==.done && host.logs.last()=='context server stderr: diagnostic'
 host.closed=true;assert jobs.output.handle_output(mut host)==.done
 prefix:=StdinPrefix{bytes:'secret'.bytes()};assert prefix.str()=='StdinPrefix([REDACTED 6 bytes])'
 mut stdio_host:=TestHost{}
 binary:=ModelContextServerBinary{executable:'/usr/bin/server',args:['--mcp'],timeout_seconds:3,stdin_prefix:prefix}
 process:=stdio(server_id('child'),binary,none,resource(2,native_release),mut stdio_host) or { panic(err) }
 assert process.request_timeout==?u64(3000) && *process.name.get()=='server'
 assert !stdio_host.logs.join('\n').contains('secret')
}
fn test_dropped_output_job_cancels_pending_requests_and_registration_error_precedes_send() {
 mut host:=TestHost{};client:=make_client(mut host);jobs:=host.jobs.pop();method:='work';params:=JsonValue{}
 mut future:=client.request(&method,&params,mut host) or { panic(err) }
 drop_owned(jobs)
 result:=future.poll(mut host);assert request_problem(&result).message=='cancelled'
 host.enqueue_fails=true
 client.request(&method,&params,mut host) or { assert err.msg()=='server shut down';return }
 assert false
}
