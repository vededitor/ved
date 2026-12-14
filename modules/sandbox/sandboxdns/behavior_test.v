// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxdns

import sync.arc
import sync.stdatomic

#include "@VMODROOT/modules/sandbox/sandboxdns/ownership_checks/runtime.h"
fn C.dns_reset(int)
fn C.dns_set(int,int,int)
fn C.dns_get(int,int) int
fn C.dns_increment(int,int) int
fn C.dns_put_input(int,int,int)
fn C.dns_get_input(int,int) int
fn C.dns_put_output(int,int,int)
fn C.dns_get_output(int,int) int
fn C.dns_release(int)
fn C.dns_release_count(int) int

fn fixture_release(id int) { C.dns_release(id) }
fn fixture_normalize(name &string) string { return name.trim_right('.').to_lower() }
fn fixture_verdict(id int, _ &string) NameVerdict {
 return match C.dns_get(id,0) { 0 { NameVerdict.deny } 1 { NameVerdict.ask } else { NameVerdict.allow } }
}
fn fixture_lookup(id int, _ &string) bool { C.dns_increment(id,1); return C.dns_get(id,2) != 0 }
fn fixture_now(id int) i64 { return i64(C.dns_get(id,3)) }
fn fixture_host(id int) Host { return Host{context: resource(id, fixture_release), verdict: fixture_verdict, lookup: fixture_lookup, now_ms: fixture_now, normalize: fixture_normalize} }
fn fixture_query(name string, kind u16) []u8 {
 mut bytes := [u8(0x12),0x34,1,0,0,1,0,0,0,0,0,0]
 bytes << encode_name(&name)
 append_u16(mut bytes,kind)
 append_u16(mut bytes,class_in)
 return bytes
}
fn input_bytes(id int, bytes &[]u8) {
 C.dns_set(id,10,bytes.len)
 C.dns_set(id,11,0)
 for index in 0 .. bytes.len { C.dns_put_input(id,index,int(bytes[index])) }
}
fn output_bytes(id int) []u8 {
 mut bytes := []u8{}
 for index in 0 .. C.dns_get(id,12) { bytes << u8(C.dns_get_output(id,index)) }
 return bytes
}
fn fixture_log(id int, _ &string) { C.dns_increment(id,4) }
fn fixture_closed(id int) bool { return C.dns_get(id,5) != 0 }
fn fixture_receive(id int, _ int, mut bytes []u8) !Datagram {
 call := C.dns_increment(id,6)
 if call == 1 && C.dns_get(id,7) != 0 { return error_with_code('interrupted',4) }
 C.dns_set(id,5,1)
 count := C.dns_get(id,10)
 for index in 0 .. count { bytes[index]=u8(C.dns_get_input(id,index)) }
 return Datagram{present: true,length: count,source: SocketAddress{port: 12345,scope_id: 7},destination: IpAddress{ipv6: true,octets: [u8(1),0,0,0,0,0,0,0,0,0,0,0,0,0,0,2]!}}
}
fn fixture_send(id int, _ int, bytes &[]u8, source SocketAddress, destination IpAddress) ! {
 assert source.port == 12345 && source.scope_id == 7
 assert destination.ipv6 && destination.octets[15] == 2
 C.dns_increment(id,8)
 C.dns_set(id,12,bytes.len)
 for index in 0 .. bytes.len { C.dns_put_output(id,index,int(bytes[index])) }
 if C.dns_get(id,9) != 0 { return error('send failed') }
}
fn fixture_spawn(id int, name &string, job Job) ! {
 assert *name in ['zed-sandbox-dns-query','zed-sandbox-dns-tcp']
 C.dns_increment(id,13)
 if C.dns_get(id,14) != 0 { drop_owned(job); return error('thread creation failed') }
 job.run()
}
fn fixture_timeout(id int, _ int, duration i64) ! { C.dns_set(id,15,int(duration)); if C.dns_get(id,16) != 0 { return error('timeout failed') } }
fn fixture_read(id int, _ int, length int) ![]u8 {
 cursor := C.dns_get(id,11)
 if cursor + length > C.dns_get(id,10) { return error('end of stream') }
 mut bytes := []u8{}
 for index in cursor .. cursor+length { bytes << u8(C.dns_get_input(id,index)) }
 C.dns_set(id,11,cursor+length)
 return bytes
}
fn fixture_write(id int, _ int, bytes &[]u8) ! {
 C.dns_increment(id,17)
 if C.dns_get(id,18) != 0 { return error('write failed') }
 cursor := C.dns_get(id,12)
 for index in 0 .. bytes.len { C.dns_put_output(id,cursor+index,int(bytes[index])) }
 C.dns_set(id,12,cursor+bytes.len)
}
fn fixture_duplicate(id int, _ int) !Resource {
 C.dns_increment(id,19)
 if C.dns_get(id,20) != 0 { return error('dup failed') }
 return resource(200+id,fixture_release)
}
fn fixture_accept(id int, _ int) !Resource {
 call := C.dns_increment(id,21)
 if call == 1 { return error_with_code('interrupted',4) }
 C.dns_set(id,5,1)
 return resource(300+id,fixture_release)
}
fn fixture_runtime(id int) Runtime {
 return Runtime{context: resource(100+id,fixture_release),closed: fixture_closed,receive: fixture_receive,send: fixture_send,duplicate: fixture_duplicate,accept: fixture_accept,timeout: fixture_timeout,read_exact: fixture_read,write_all: fixture_write,spawn_job: fixture_spawn,log: fixture_log}
}

fn test_fake_addresses_reuse_and_exhaustion() {
 mut names := Names{}
 one := 'one.example'
 first := names.address_for(&one) or { panic('allocation') }
 assert first == ipv4(198,18,0,1)
 assert names.address_for(&one) or { panic('repeat') } == first
 assert names.name_for(first) or { panic('reverse') } == one
 assert is_fake(ipv4(198,18,0,0))
 assert is_fake(ipv4(198,19,255,255))
 assert !is_fake(ipv4(198,20,0,0))
 assert !is_fake(ipv4(0,0,0,0))
 names.allocated = fake_size - 2
 last_name := 'last'
 last := names.address_for(&last_name) or { panic('last') }
 assert last == ipv4(198,19,255,255)
 other := 'full'
 assert names.address_for(&other) == none
 assert names.address_for(&one) or { panic('existing after full') } == first
}
fn test_wire_roundtrip_header_record_and_ttl() {
 C.dns_reset(1); C.dns_set(1,0,1)
 sandbox := new_sandbox(fixture_host(1))
 query := fixture_query('Example.COM',type_a)
 question := parse_question(&query,fixture_normalize) or { panic('question') }
 assert question.name == 'example.com' && question.end == query.len
 reply := answer(&sandbox,&query) or { panic('answer') }
 assert reply[..4] == [u8(0x12),0x34,0x81,0x80]
 assert reply[4..12] == [u8(0),1,0,1,0,0,0,0]
 assert reply[12..query.len] == query[12..]
 assert reply[query.len..query.len+12] == [u8(0xc0),12,0,1,0,1,0,0,0,10,0,4]
 assert reply[reply.len-4..] == [u8(198),18,0,1]
 assert C.dns_get(1,1) == 0
}
fn test_malformed_questions_and_protocol_branches() {
 C.dns_reset(2); C.dns_set(2,0,1)
 sandbox := new_sandbox(fixture_host(2))
 short := [u8(1),2,3]
 assert answer(&sandbox,&short) == none
 mut query := fixture_query('name',type_a)
 query[2] = 0x81
 assert answer(&sandbox,&query) == none
 query[2] = 0x09
 unsupported := answer(&sandbox,&query) or { panic('opcode') }
 assert unsupported[2] == 0x89 && unsupported[3] == 0x84 && unsupported.len == 12
 query[2] = 1; query[5] = 2
 malformed := answer(&sandbox,&query) or { panic('count') }
 assert malformed[3] & 0xf == format_error && malformed.len == 12
 query[5] = 1; query[12] = 0xc0
 assert parse_question(&query,fixture_normalize) == none
 query[12] = 4; query[13] = `.`
 assert parse_question(&query,fixture_normalize) == none
 mut wrong_class := fixture_query('name',type_a)
 wrong_class[wrong_class.len-1] = 2
 bad_class := answer(&sandbox,&wrong_class) or { panic('class') }
 assert bad_class[3] & 0xf == not_implemented && bad_class.len == wrong_class.len
 valid := fixture_query('name',type_a)
 for length in 0 .. valid.len {
  truncated := valid[..length]
  if length >= 6 { result := answer(&sandbox,&truncated) or { panic('format response') }; assert result[3] & 0xf == format_error }
  else { assert answer(&sandbox,&truncated) == none }
 }
}
fn test_policy_verdicts_ipv6_absence_and_any() {
 C.dns_reset(3)
 sandbox := new_sandbox(fixture_host(3))
 query := fixture_query('host',type_a)
 denied := answer(&sandbox,&query) or { panic('deny') }
 assert denied[3] & 0xf == name_error && C.dns_get(3,1) == 0
 C.dns_set(3,0,1)
 asked := answer(&sandbox,&query) or { panic('ask') }
 assert asked[7] == 1 && C.dns_get(3,1) == 0
 aaaa := fixture_query('host',28)
 absent := answer(&sandbox,&aaaa) or { panic('AAAA') }
 assert absent[3] & 0xf == 0 && absent[7] == 0
 any_query := fixture_query('host',type_any)
 any_reply := answer(&sandbox,&any_query) or { panic('ANY') }
 assert any_reply[7] == 1 && any_reply[any_query.len+3] == 1
 C.dns_set(3,0,2); C.dns_set(3,2,1)
 allowed := answer(&sandbox,&query) or { panic('allow') }
 assert allowed[7] == 1 && C.dns_get(3,1) == 1
 C.dns_set(3,0,0)
 denied_again := answer(&sandbox,&query) or { panic('new policy') }
 assert denied_again[3] & 0xf == name_error
}
fn test_host_cache_ttl_negative_results_and_empty_name() {
 C.dns_reset(4); C.dns_set(4,0,2); C.dns_set(4,2,1)
 sandbox := new_sandbox(fixture_host(4))
 host := 'host'
 assert exists_on_host(&sandbox,&host)
 C.dns_set(4,2,0); C.dns_set(4,3,9999)
 assert exists_on_host(&sandbox,&host) && C.dns_get(4,1) == 1
 C.dns_set(4,3,10000)
 assert !exists_on_host(&sandbox,&host) && C.dns_get(4,1) == 2
 C.dns_set(4,2,1)
 assert !exists_on_host(&sandbox,&host) && C.dns_get(4,1) == 2
 empty := ''
 assert !exists_on_host(&sandbox,&empty) && C.dns_get(4,1) == 2
 C.dns_set(4,3,20000)
 other := 'other'
 assert exists_on_host(&sandbox,&other)
 assert sandbox.state.get().names.host_lookups.len == 1
}
fn test_reverse_lookup_and_lossy_labels() {
 C.dns_reset(5); C.dns_set(5,0,1)
 sandbox := new_sandbox(fixture_host(5))
 host := 'name.example'
 assert resolve(&sandbox,&host) or { panic('allocate') } == ipv4(198,18,0,1)
 ptr_query := fixture_query('1.0.18.198.in-addr.arpa',type_ptr)
 reply := answer(&sandbox,&ptr_query) or { panic('PTR') }
 encoded := encode_name(&host)
 assert reply[reply.len-encoded.len..] == encoded
 for invalid in ['1.0.18.in-addr.arpa','1.0.18.256.in-addr.arpa','1.0.18.198.9.in-addr.arpa','-1.0.18.198.in-addr.arpa',' 1.0.18.198.in-addr.arpa','2.0.18.198.in-addr.arpa'] {
  assert reverse_lookup(&sandbox,&invalid) == none
 }
 plus := '+1.0.18.198.in-addr.arpa'
 assert reverse_lookup(&sandbox,&plus) or { panic('Rust unsigned parsing') } == host
 malformed := [u8(0x61),0xe2,0x82,0xff,0xc0,0x80,0x62]
 assert utf8_lossy(&malformed) == 'a\ufffd\ufffd\ufffd\ufffdb'
 mut query := [u8(0),1,1,0,0,1,0,0,0,0,0,0,2,0xe2,0x82,0,0,1,0,1]
 parsed := parse_question(&query,fixture_normalize) or { panic('lossy label') }
 assert parsed.name == '\ufffd'
 query[12] = 64
 assert parse_question(&query,fixture_normalize) == none
}
fn test_udp_interrupted_receive_reply_identity_and_send_failure() {
 C.dns_reset(6); C.dns_set(6,0,1); C.dns_set(6,7,1); C.dns_set(6,9,1)
 query := fixture_query('udp',type_a)
 input_bytes(6,&query)
 runtime := fixture_runtime(6)
 // Runtime context IDs are native ownership tokens, while these fixture
 // callbacks use the host ID. Share one token explicitly for this test.
 execution := arc.new(Execution{sandbox:new_sandbox(fixture_host(6)),runtime:arc.new(Runtime{context:resource(6,fixture_release),closed:runtime.closed,receive:runtime.receive,send:runtime.send,duplicate:runtime.duplicate,accept:runtime.accept,timeout:runtime.timeout,read_exact:runtime.read_exact,write_all:runtime.write_all,spawn_job:runtime.spawn_job,log:runtime.log})})
 socket := arc.new(resource(406,fixture_release))
 serve_udp(&execution,&socket)
 assert C.dns_get(6,6) == 2 && C.dns_get(6,13) == 1 && C.dns_get(6,8) == 1
 assert C.dns_get(6,4) == 1
 output := output_bytes(6)
 assert output[7] == 1
 drop_owned(socket)
 assert C.dns_release_count(406) == 1
}
fn test_udp_limit_and_spawn_failure_release_captures() {
 C.dns_reset(7); C.dns_set(7,0,1)
 runtime := Runtime{context:resource(7,fixture_release),spawn_job:fixture_spawn,send:fixture_send,log:fixture_log}
 execution := arc.new(Execution{sandbox:new_sandbox(fixture_host(7)),runtime:arc.new(runtime)})
 socket := arc.new(resource(407,fixture_release))
 in_flight := arc.new(FlightCounter{count:32})
 datagram := Datagram{present:true,source:SocketAddress{port:12345,scope_id:7},destination:IpAddress{ipv6:true,octets:[u8(1),0,0,0,0,0,0,0,0,0,0,0,0,0,0,2]!}}
 dispatch_udp(&execution,&socket,fixture_query('limited',type_a),datagram,&in_flight)
 assert C.dns_get(7,13) == 0 && C.dns_get(7,8) == 1
 assert stdatomic.load_u64(&in_flight.get().count) == 32
 stdatomic.store_u64(&in_flight.get().count,0)
 C.dns_set(7,14,1)
 dispatch_udp(&execution,&socket,fixture_query('failed',type_a),datagram,&in_flight)
 assert C.dns_get(7,13) == 1 && C.dns_get(7,4) == 1
 assert stdatomic.load_u64(&in_flight.get().count) == 1
 assert execution.strong_count() == 1 && socket.strong_count() == 1 && in_flight.strong_count() == 1
 drop_owned(socket)
 assert C.dns_release_count(407) == 1
}
fn test_tcp_framing_eof_timeout_and_owned_close() {
 C.dns_reset(8); C.dns_set(8,0,1)
 sandbox := new_sandbox(fixture_host(8))
 runtime := Runtime{context:resource(8,fixture_release),timeout:fixture_timeout,read_exact:fixture_read,write_all:fixture_write}
 query := fixture_query('tcp',type_a)
 mut input := []u8{}
 append_u16(mut input,u16(query.len)); input << query
 append_u16(mut input,u16(query.len)); input << query
 input_bytes(8,&input)
 serve_tcp_connection(&sandbox,&runtime,resource(408,fixture_release))
 assert C.dns_release_count(408) == 1
 assert C.dns_get(8,15) == 10000 && C.dns_get(8,17) == 2
 output := output_bytes(8)
 first_size := int(read_u16(&output,0) or { panic('frame') })
 assert first_size == query.len + 16
 assert output.len == 2 * (first_size+2)
 assert output[2..first_size+2] == output[first_size+4..]
 C.dns_set(8,16,1)
 serve_tcp_connection(&sandbox,&runtime,resource(409,fixture_release))
 assert C.dns_release_count(409) == 1
}
fn test_tcp_listener_clone_interrupt_and_connection_jobs() {
 C.dns_reset(9); C.dns_set(9,0,1)
 execution := arc.new(Execution{sandbox:new_sandbox(fixture_host(9)),runtime:arc.new(Runtime{context:resource(9,fixture_release),closed:fixture_closed,duplicate:fixture_duplicate,accept:fixture_accept,timeout:fixture_timeout,read_exact:fixture_read,write_all:fixture_write,spawn_job:fixture_spawn,log:fixture_log})})
 socket := arc.new(resource(410,fixture_release))
 serve_tcp(&execution,&socket)
 assert C.dns_get(9,19) == 1 && C.dns_get(9,21) == 2 && C.dns_get(9,13) == 1
 assert C.dns_release_count(209) == 1 && C.dns_release_count(309) == 1
 assert execution.strong_count() == 1 && socket.strong_count() == 1
 drop_owned(socket)
 assert C.dns_release_count(410) == 1
}
fn test_shared_sandbox_final_release_and_missing_io_error() {
 C.dns_reset(10)
 sandbox := new_sandbox(fixture_host(10))
 clone := sandbox.clone()
 drop_owned(sandbox)
 assert C.dns_release_count(10) == 0
 drop_owned(clone)
 assert C.dns_release_count(10) == 1
 runtime := Runtime{}
 mut bytes := []u8{len:4096}
 runtime.receive(0,0,mut bytes) or { assert err.msg().contains('missing net.receive_datagram'); return }
 assert false
}
