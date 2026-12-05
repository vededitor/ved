// vtest vflags: -ownership
module daptransport

import json2

fn release_test_handle(id u64) { assert id > 0 }
fn mock_handle(id u64) Handle { return handle(id, release_test_handle) }

struct MockHost {
mut:
 now u64
 connect_after int = 100
 attempts int
 process_exit bool
 process_stderr string
 process_stdout string
 lines []string
 bytes []u8
 lines_closed bool
 writes []string
 queue []Message
 dispatched []Message
 errors []string
 flushes int
 killed int
 spawned int
 piped bool
}
fn (mut host MockHost) default_timeout() u64 { return 1000 }
fn (mut host MockHost) log_dap_communications() bool { return true }
fn (mut host MockHost) now_millis() u64 { return host.now }
fn (mut host MockHost) unused_port(address &string) !u16 { assert address.len > 0; return 8000 }
fn (mut host MockHost) spawn_process(binary &DebugAdapterBinary, piped bool) !SpawnedProcess {
 assert binary.command != none
 host.spawned++
 host.piped = piped
 return SpawnedProcess{process:mock_handle(1), stdin:[mock_handle(2)], stdout:[mock_handle(3)], stderr:[mock_handle(4)]}
}
fn (mut host MockHost) spawn_adapter_log(stream Handle, kind IoKind) Handle { assert stream.id() > 0; _ = kind; return mock_handle(8) }
fn (mut host MockHost) kill_process(process &Handle) ! { assert process.id() > 0; host.killed++ }
fn (mut host MockHost) process_status(process &Handle) ![]int { assert process.id() > 0; return if host.process_exit {[1]} else {[]int{}} }
fn (mut host MockHost) process_output(process &Handle) !ProcessOutput { assert process.id() > 0; return ProcessOutput{stdout:host.process_stdout.clone(), stderr:host.process_stderr.clone()} }
fn (mut host MockHost) try_tcp_connect(address &string, port u16) ![]Duplex {
 assert address.len > 0 && port > 0
 host.attempts++
 if host.attempts >= host.connect_after { return [Duplex{input:mock_handle(5),output:mock_handle(6)}] }
 return error('connection refused')
}
fn (mut host MockHost) read_line(stream &Handle) !ReadPoll {
 assert stream.id() > 0
 if host.lines.len > 0 { return ReadPoll{state:.ready, bytes:host.lines.pop_left().bytes()} }
 return ReadPoll{state: if host.lines_closed {.closed} else {.pending}}
}
fn (mut host MockHost) read_bytes(stream &Handle, maximum int) !ReadPoll {
 assert stream.id() > 0
 if host.bytes.len == 0 { return ReadPoll{state: if host.lines_closed {.closed} else {.pending}} }
 size := if maximum < host.bytes.len { maximum } else {host.bytes.len}
 part := host.bytes[..size].clone()
 host.bytes = host.bytes[size..].clone()
 return ReadPoll{state:.ready,bytes:part}
}
fn (mut host MockHost) write_all(stream &Handle, bytes &[]u8) ! { assert stream.id() > 0; host.writes << bytes.bytestr() }
fn (mut host MockHost) flush(stream &Handle) ! { assert stream.id() > 0; host.flushes++ }
fn (mut host MockHost) create_channel() ChannelPair { return ChannelPair{sender:mock_handle(9),receiver:mock_handle(10)} }
fn (mut host MockHost) enqueue(sender &Handle, message Message) ! { assert sender.id() > 0; host.queue << message }
fn (mut host MockHost) dequeue(receiver &Handle) !MessagePoll {
 assert receiver.id() > 0
 if host.queue.len == 0 {return MessagePoll{state:.pending}}
 return MessagePoll{state:.ready,message:[host.queue.pop_left()]}
}
fn (mut host MockHost) spawn_reader(worker ReaderWorker) Handle { assert worker.stream.id() > 0; return mock_handle(11) }
fn (mut host MockHost) spawn_writer(worker WriterWorker) Handle { assert worker.stream.id() > 0; return mock_handle(12) }
fn (mut host MockHost) dispatch_message(message Message) { host.dispatched << message }
fn (mut host MockHost) log_error(message string) {host.errors << message}

fn test_message_interpolation_retains_malformed_and_unknown_variables() {
 variables := {'name':json2.Any('world'), 'count':json2.Any(7), 'flag':json2.Any(true)}
 assert interpolate_message('hello {name}: {count} {flag}', &variables) == 'hello world: 7 true'
 assert interpolate_message('a {missing} {} {{name} end{', &variables) == 'a {missing} {} {{name} end{'
 assert interpolate_message('unchanged', &variables) == 'unchanged'
 assert interpolate_message('', &variables) == ''
}
fn test_response_errors_prefer_structured_adapter_message() {
 message := Message{kind:'response',command:'launch',body:'{"error":{"format":"Missing {name} {count}","variables":{"name":"program","count":2}}}',message:'fallback'}
 process_response(message) or {assert err.msg() == 'Missing program 2'; return}
 assert false
}
fn test_response_error_falls_back_and_success_transfers() {
 response := process_response(Message{kind:'response',command:'launch',success:true}) or {panic(err)}
 assert response.success
 process_response(Message{kind:'response',command:'launch',body:'{"invalid":1}',message:'fallback'}) or {assert err.msg() == 'fallback'; return}
 assert false
}
fn test_rpc_framing_uses_utf8_byte_length() {
 assert build_rpc_message('é') == 'Content-Length: 2\r\n\r\né'
 text := encode_message(&Message{seq:3,kind:'request',command:'launch',arguments:'{"program":"x"}'}) or {panic(err)}
 decoded := decode_message(&text) or {panic(err)}
 assert decoded.seq == 3 && decoded.command == 'launch'
 assert (decoded.arguments or {''}) == '{"program":"x"}'
}
fn test_reader_preserves_partial_body_across_pending() {
 text := '{"seq":1,"type":"event","event":"stopped"}'
 mut host := MockHost{lines:['Content-Length: ${text.len}\r\n','\r\n'], bytes:text[..5].bytes()}
 mut reader := ReaderWorker{stream:mock_handle(3)}
 handlers := []LogHandler{}
 first := reader.receive_server_message(&handlers, mut host) or {panic(err)}
 assert first.state == .pending
 host.bytes = text[5..].bytes()
 next := reader.receive_server_message(&handlers, mut host) or {panic(err)}
 assert next.state == .ready && next.message[0].event == 'stopped'
 assert !reader.expecting_content
}
fn test_reader_rejects_missing_and_invalid_length() {
 mut host := MockHost{lines:['\r\n']}
 mut reader := ReaderWorker{stream:mock_handle(3)}
 handlers := []LogHandler{}
 reader.receive_server_message(&handlers, mut host) or {assert err.msg() == 'missing content length'; return}
 assert false
}
fn test_reader_rejects_bad_length() {
 mut host := MockHost{lines:['Content-Length: nope\r\n','\r\n']}
 mut reader := ReaderWorker{stream:mock_handle(3)}
 handlers := []LogHandler{}
 reader.receive_server_message(&handlers, mut host) or {assert err.msg() == 'invalid content length'; return}
 assert false
}
fn test_reader_rejects_invalid_utf8() {
 mut host := MockHost{lines:['Content-Length: 1\r\n','\r\n'],bytes:[u8(255)]}
 mut reader := ReaderWorker{stream:mock_handle(3)}
 handlers := []LogHandler{}
 reader.receive_server_message(&handlers, mut host) or {assert err.msg() == 'invalid utf8 from server'; return}
 assert false
}
fn test_writer_serialises_then_flushes() {
 mut host := MockHost{queue:[Message{seq:2,kind:'event',event:'ready'}]}
 worker := WriterWorker{stream:mock_handle(2),receiver:mock_handle(10)}
 handlers := []LogHandler{}
 state := worker.send_to_server(&handlers, mut host) or {panic(err)}
 assert state == .ready && host.flushes == 1
 assert host.writes[0].contains('Content-Length:') && host.writes[0].contains('"event":"ready"')
}
fn accept_shutdown(id u64, result ResponseResult) bool {
 assert id == 21
 assert result.failure == 'transport shutdown'
 return true
}
fn test_pending_shutdown_flushes_and_rejects_new_requests() {
 mut pending := new_pending_requests()
 pending.insert(1, ResponseSender{native:mock_handle(21),deliver:accept_shutdown}) or {panic(err)}
 pending.shutdown()
 pending.remove(1) or {assert err.msg() == 'client is closed'; return}
 assert false
}
fn test_tcp_port_and_connection_retry_deadline() {
 mut host := MockHost{connect_after:2}
 assert (tcp_port(&TcpArgumentsTemplate{},mut host) or {panic(err)}) == 8000
 assert (tcp_port(&TcpArgumentsTemplate{port:9999},mut host) or {panic(err)}) == 9999
 transport := start_tcp(&DebugAdapterBinary{connection:TcpArguments{port:8000}},mut host) or {panic(err)}
 mut task := transport.connect(mut host)
 assert (task.poll(mut host) or {panic(err)}).len == 0
 assert host.attempts == 1
 host.now = 99
 assert (task.poll(mut host) or {panic(err)}).len == 0
 assert host.attempts == 1
 host.now = 100
 ready := task.poll(mut host) or {panic(err)}
 assert ready.len == 1 && ready[0].input.id() == 5
}
fn test_tcp_timeout_and_process_exit_diagnostics() {
 mut host := MockHost{now:200}
 mut task := ConnectTask{host:'127.0.0.1',port:8000,timeout:100}
 task.poll(mut host) or {assert err.msg().contains('Connection to TCP DAP timeout'); return}
 assert false
}
fn test_tcp_process_exit_prefers_stderr() {
 mut host := MockHost{process_exit:true,process_stderr:'adapter failed',process_stdout:'ignored'}
 mut task := ConnectTask{host:'127.0.0.1',port:8000,timeout:1000,process:[mock_handle(1)]}
 task.poll(mut host) or {assert err.msg() == 'adapter failed\nerror: process exited before debugger attached.'; return}
 assert false
}
fn test_proxy_startup_retains_tail_and_reports_failure() {
 mut host := MockHost{lines:['line 1\n','line 2\n','${dap_tcp_proxy_startup_prefix}"connection refused"\n']}
 mut startup := ProxyStartup{stderr:mock_handle(4),address:'localhost:8000',deadline:1000}
 handlers := []LogHandler{}
 startup.read_tcp_proxy_startup(&handlers,mut host) or {assert err.msg() == 'connection refused\nStartup stderr:\nline 1\nline 2'; return}
 assert false
}
fn test_proxy_startup_pending_success_and_stdio_reconnect() {
 mut host := MockHost{}
 binary := DebugAdapterBinary{command:'adapter',connection:TcpArguments{host:'localhost',port:8000,stdio_proxy:'docker'}}
 mut start_task := start(&binary,mut host) or {panic(err)}
 handlers := []LogHandler{}
 assert (start_task.poll(&handlers,mut host) or {panic(err)}).len == 0
 host.lines << '${dap_tcp_proxy_startup_prefix}null\n'
 mut ready := start_task.poll(&handlers,mut host) or {panic(err)}
 assert ready.len == 1 && ready[0].kind == .stdio && host.piped
 mut task := ready[0].connect(mut host) or {panic(err)}
 assert (task.poll(mut host) or {panic(err)}).len == 1
 ready[0].connect(mut host) or {assert err.msg() == 'Cannot reconnect';return}
 assert false
}
fn test_delegate_start_and_send_lifecycle() {
 mut host := MockHost{}
 mut starter := start_delegate(&DebugAdapterBinary{command:'adapter'},mut host) or {panic(err)}
 mut values := starter.poll(mut host) or {panic(err)}
 mut delegate := values.pop()
 assert delegate.has_adapter_logs()
 mut connect := delegate.connect(mut host) or {panic(err)}
 mut streams := connect.poll(mut host) or {panic(err)}
 delegate.finish_connect(streams.pop(),mut host)
 delegate.send_message(Message{kind:'event',event:'ready'},mut host) or {panic(err)}
 assert host.queue.len == 1
}
