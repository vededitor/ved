// vtest vflags: -ownership
module containeroci

import sync.arc
#include <stdlib.h>
fn C.malloc(uint) voidptr
fn C.free(voidptr)

@[heap]
struct FixtureState {
mut:
 requests []Request
 body string
 status u16 = 200
 fail string
 send_pending int
 read_pending int
 extract_pending int
 starts int
 reads int
 extracts int
 extracted_path string
 closes int
 send_closes int
 extract_closes int
 client_closes int
 debug []string
 errors []string
}
enum HandleKind { send body extraction }
@[heap]
struct HandleContext {
 state &FixtureState
 kind HandleKind
 allocation voidptr
mut:
 response arc.Arc[HttpResponse] = arc.new(HttpResponse{})
}
fn close_handle(pointer voidptr) {
 unsafe {
  mut context := &HandleContext(pointer)
  mut state := context.state
  match context.kind {
   .send { state.send_closes++ }
   .body { state.closes++ }
   .extraction { state.extract_closes++; assert context.response.get().body.native_handle() != nil; }
  }
  context.response.drop()
  C.free(context.allocation)
  free(context)
 }
}
fn fixture_resource(state &FixtureState,kind HandleKind) Resource {
 context := &HandleContext{state:state,kind:kind,allocation:C.malloc(1)}
 return native_resource(context,close_handle)
}
struct FixtureClient implements Owned, Drop {
 state &FixtureState
mut:
 allocation voidptr
}
fn (mut client FixtureClient) drop() {
 if client.allocation != unsafe { nil } {
  unsafe { C.free(client.allocation); mut state := client.state; state.client_closes++ }
  client.allocation = unsafe { nil }
 }
}
fn (client &FixtureClient) build_get(url &string, token &string, accept &string) !Request {
 if client.state.fail == 'build' { return error('builder failure') }
 return Request{url:url.clone(),authorization:'Bearer ${*token}',accept:accept.clone()}
}
fn (client &FixtureClient) start_send(request Request) !Resource {
 unsafe { mut state := client.state; state.requests << request; state.starts++ }
 if client.state.fail == 'start_send' { return error('send failure') }
 return fixture_resource(client.state,.send)
}
fn (client &FixtureClient) poll_send(operation &Resource) !SendPoll {
 assert operation.native_handle() != unsafe { nil }
 unsafe { mut state := client.state; if state.send_pending > 0 { state.send_pending--; return SendPoll{} } }
 if client.state.fail == 'send' { return error('send failure') }
 return SendPoll{ready:true,response:arc.new(HttpResponse{status:client.state.status,body:fixture_resource(client.state,.body)})}
}
fn (client &FixtureClient) poll_read_to_string(response &HttpResponse) !ReadPoll {
 assert response.body.native_handle() != unsafe { nil }
 unsafe { mut state := client.state; state.reads++; if state.read_pending > 0 { state.read_pending--; return ReadPoll{} } }
 if client.state.fail == 'read' { return error('read failure') }
 return ReadPoll{ready:true,output:client.state.body.clone()}
}
struct FixtureLog { state &FixtureState }
fn (logger &FixtureLog) debug(message &string) { unsafe { mut state := logger.state; state.debug << message.clone() } }
fn (logger &FixtureLog) error(message &string) { unsafe { mut state := logger.state; state.errors << message.clone() } }
fn services(state &FixtureState) arc.Arc[HttpServices] { return http_services_with_log(FixtureClient{state:state,allocation:C.malloc(1)},FixtureLog{state:state}) }
struct FixtureFs { state &FixtureState }
fn (fs &FixtureFs) start_extract(destination &string,response arc.Arc[HttpResponse]) !Resource {
 mut held := response
 defer { held.drop() }
 unsafe { mut state := fs.state; state.extracts++; state.extracted_path = destination.clone() }
 if fs.state.fail == 'start_extract' { return error('tar failure') }
 context := &HandleContext{state:fs.state,kind:.extraction,allocation:C.malloc(1),response:held.clone()}
 return native_resource(context,close_handle)
}
fn (fs &FixtureFs) poll_extract(operation &Resource) !bool {
 assert operation.native_handle() != unsafe { nil }
 unsafe { mut state := fs.state; if state.extract_pending > 0 { state.extract_pending--; return false } }
 if fs.state.fail == 'extract' { return error('tar failure') }
 return true
}
fn drive[T](task ResponseTask[T]) !T {
 mut owned := task
 defer { owned.drop() }
 for _ in 0..20 {
  result := owned.poll()!
  if result.ready { return result.value or { return error('missing completed result') } }
 }
 return error('fixture did not complete')
}
fn drive_tar(task TarballTask) ! {
 mut owned := task
 defer { owned.drop() }
 for _ in 0..20 { if owned.poll()! { return } }
 return error('fixture did not complete')
}
fn token_task(state &FixtureState) ResponseTask[TokenResponse] {
 client := services(state); registry := 'ghcr.io'; repository := 'org/image'
 return get_oci_token(&registry,&repository,&client)
}
fn token_call(state &FixtureState) !TokenResponse { return drive(token_task(state)) }
fn test_token_url_auth_accept_and_owned_body_release() {
 state := FixtureState{body:'{"token":"secret"}'}
 response := token_call(&state) or { panic(err) }
 assert response.token == 'secret'
 assert state.requests[0].url == 'https://ghcr.io/token?service=ghcr.io&scope=repository:org/image:pull'
 assert state.requests[0].authorization == 'Bearer '
 assert state.requests[0].accept == 'application/vnd.oci.image.manifest.v1+json'
 assert state.reads == 1
 assert state.closes == 1
 assert state.send_closes == 1
 assert state.client_closes == 1
 assert state.debug.len == 1 && state.errors.len == 0
}
fn test_manifest_latest_version_and_optional_id() {
 state := FixtureState{body:'{"layers":[{"digest":"sha256:abc"}]}'}
 client := services(&state); token := 'secret'; registry := 'registry'; repo := 'org/image'; version := 'v1'
 response := drive(get_latest_oci_manifest(&token,&registry,&repo,&client,none)) or { panic(err) }
 assert response.layers[0].digest == 'sha256:abc'
 _ := drive(get_oci_manifest(&registry,&repo,&token,&client,&version,'id')) or { panic(err) }
 assert state.requests[0].url == 'https://registry/v2/org/image/manifests/latest'
 assert state.requests[1].url == 'https://registry/v2/org/image/id/manifests/v1'
 assert state.requests[1].authorization == 'Bearer secret'
 assert state.closes == 2
}
struct BlobConfig { pub: name string @[required] }
fn test_generic_blob_and_lenient_json_subset() {
 state := FixtureState{body:'{/*comment*/"name":"http://value/*literal*/",/*tail*/}'}
 client := services(&state); token := 't'; registry := 'registry'; repo := 'org/image'; digest := 'sha256:abc'
 blob := drive(get_deserializable_oci_blob[BlobConfig](&token,&registry,&repo,&digest,&client)) or { panic(err) }
 assert blob.name == 'http://value/*literal*/'
 assert state.requests[0].url == 'https://registry/v2/org/image/blobs/sha256:abc'
 assert state.closes == 1
}
fn test_request_send_read_and_deserialization_error_context() {
 for kind in ['build','start_send','send','read','decode'] {
  state := FixtureState{fail:kind.clone(),body:'{}'}
  token_call(&state) or {
   expected := match kind { 'build' { 'Failed to create request:' } 'start_send','send' { 'Failed to send request to https://' } 'read' { 'Failed to read response body from https://' } else { 'Failed to deserialize response from https://' } }
   assert err.msg().starts_with(expected)
   assert state.closes == if kind in ['read','decode'] { 1 } else { 0 }
   assert state.client_closes == 1
   assert state.errors.len == 1
   continue
  }
  assert false
 }
}
fn test_http_error_reads_body_and_caps_excerpt() {
 state := FixtureState{status:403,body:'x'.repeat(600)}
 token_call(&state) or {
  assert err.msg().ends_with('x'.repeat(500)) && !err.msg().ends_with('x'.repeat(501))
  assert err.msg().contains('returned HTTP 403')
  assert state.reads == 1 && state.closes == 1
  return
 }
 assert false
}
fn tar_task(state &FixtureState,id ?string) TarballTask {
 client := services(state); fs := fs_services(FixtureFs{state:state})
 token := 'secret'; registry := 'registry'; repo := 'org/image'; digest := 'sha256:d'; accept := 'application/tar'; destination := '/dest'
 return download_oci_tarball(&token,&registry,&repo,&digest,&accept,&destination,&client,&fs,id)
}
fn test_tarball_stream_and_url_id_headers() {
 state := FixtureState{body:'tar data'}
 drive_tar(tar_task(&state,'feature')) or { panic(err) }
 assert state.requests[0].url == 'https://registry/v2/org/image/feature/blobs/sha256:d'
 assert state.requests[0].accept == 'application/tar'
 assert state.extracts == 1 && state.extracted_path == '/dest'
 assert state.reads == 0 && state.closes == 1 && state.extract_closes == 1 && state.client_closes == 1
}
fn test_unsuccessful_tarball_does_not_read_body() {
 state := FixtureState{status:404,body:'private error body'}
 drive_tar(tar_task(&state,none)) or {
  assert err.code() == 1
  assert state.reads == 0 && state.extracts == 0 && state.closes == 1
  assert state.errors == ['Feature blob download returned HTTP 404: ']
  return
 }
 assert false
}
fn test_tarball_failure_categories_and_body_cleanup() {
 for kind in ['build','start_send','send','start_extract','extract'] {
  state := FixtureState{fail:kind.clone(),body:'tar'}
  drive_tar(tar_task(&state,none)) or {
   assert err.code() == if kind in ['extract','start_extract'] { 2 } else { 1 }
   assert state.errors.len == 1
   assert state.closes == if kind in ['extract','start_extract'] { 1 } else { 0 }
   assert state.client_closes == 1
   continue
  }
  assert false
 }
}
fn test_lenient_json_keeps_strings_and_rejects_json5_extras() {
 for body in ["{'token':'x'}",'{token:"x"}','{"token":null}','{}','{"token":7}','{"token":"x" /*'] {
  state := FixtureState{body:body.clone()}
  token_call(&state) or { continue }
  assert false
 }
 state := FixtureState{body:'//line\n{"token":"a\\\"b",}\n'}
 response := token_call(&state) or { panic(err) }
 assert response.token == 'a"b'
}
fn cancel_unpolled(state &FixtureState) {
 token := token_task(state)
 tar := tar_task(state,none)
 assert token.stage == .initial && tar.stage == .initial
}
fn test_unpolled_futures_are_lazy_and_release_services() {
 state := FixtureState{}
 cancel_unpolled(&state)
 assert state.starts == 0
 assert state.debug.len == 0
 assert state.client_closes == 2
}
fn cancel_send(state &FixtureState) {
 mut task := token_task(state)
 result := task.poll() or { panic(err) }
 assert !result.ready && state.send_closes == 0 && state.closes == 0
}
fn cancel_body(state &FixtureState) {
 mut task := token_task(state)
 result := task.poll() or { panic(err) }
 assert !result.ready && state.send_closes == 1 && state.closes == 0
}
fn test_pending_send_and_body_are_cancelled_exactly_once() {
 send_state := FixtureState{send_pending:1}
 cancel_send(&send_state)
 assert send_state.send_closes == 1 && send_state.closes == 0 && send_state.client_closes == 1
 body_state := FixtureState{body:'{"token":"x"}',read_pending:1}
 cancel_body(&body_state)
 assert body_state.send_closes == 1 && body_state.closes == 1 && body_state.client_closes == 1
}
fn cancel_extraction(state &FixtureState) {
 mut task := tar_task(state,none)
 assert !(task.poll() or { panic(err) })
 assert state.extract_closes == 0 && state.closes == 0
}
fn test_pending_extraction_keeps_body_alive_until_cancel() {
 state := FixtureState{extract_pending:1}
 cancel_extraction(&state)
 assert state.extract_closes == 1 && state.closes == 1 && state.client_closes == 1
}
fn test_pending_operations_resume_without_restarting_requests() {
 state := FixtureState{send_pending:2,read_pending:2,body:'{"token":"ok"}'}
 mut task := token_task(&state)
 for _ in 0..4 { result := task.poll() or { panic(err) }; assert !result.ready }
 result := task.poll() or { panic(err) }
 assert result.ready && (result.value or { panic('missing') }).token == 'ok'
 assert state.starts == 1 && state.reads == 3 && state.send_closes == 1 && state.closes == 1
 task.poll() or { assert err.msg().contains('already completed'); return }
 assert false
}
fn retained_task(state &FixtureState) (ResponseTask[TokenResponse],arc.Weak[HttpServices]) {
 client := services(state); registry := 'ghcr.io'.to_owned(); repository := 'org/image'.to_owned()
 return get_oci_token(&registry,&repository,&client),client.downgrade()
}
fn finish_retained(state &FixtureState,mut task ResponseTask[TokenResponse],weak &arc.Weak[HttpServices]) {
 if mut alive := weak.upgrade() { assert alive.strong_count() == 2; alive.drop() } else { assert false }
 result := task.poll() or { panic(err) }; assert result.ready
 assert state.requests[0].url.contains('org/image')
}
fn test_future_owns_service_lease_and_input_copies() {
 state := FixtureState{body:'{"token":"retained"}'}
 mut task, weak := retained_task(&state)
 finish_retained(&state,mut task,&weak)
 task.drop()
 assert weak.upgrade() == none && state.client_closes == 1
}

fn test_lenient_trailing_comma_requires_a_preceding_value() {
 for body in ['[,]','[/*nothing*/,]','{,}','{/*nothing*/,}','[1,,]','{"token":,}'] {
  normalize_lenient_json(&body) or { continue }
  assert false
 }
 for body in ['{"token":"ok",}','{"token":"ok",/*comment*/}'] {
  state := FixtureState{body:body.clone()}
  result := token_call(&state) or { panic(err) }; assert result.token == 'ok'
 }
}
fn test_duplicate_known_fields_rejected_but_unknown_fields_ignored() {
 for body in ['{"token":"first","token":"second"}','{"token":"first","to\\u006ben":"second"}'] {
  state := FixtureState{body:body.clone()}
  token_call(&state) or { assert err.msg().contains('duplicate field'); continue }
  assert false
 }
 state := FixtureState{body:'{"unknown":1,"unknown":2,"token":"accepted"}'}
 result := token_call(&state) or { panic(err) }; assert result.token == 'accepted'
 for body in ['{"layers":[],"layers":[]}','{"layers":[{"digest":"first","digest":"second"}]}'] {
  failure := FixtureState{body:body.clone()}
  client := services(&failure); token := ''; registry := 'r'; repo := 'image'
  drive(get_latest_oci_manifest(&token,&registry,&repo,&client,none)) or { assert err.msg().contains('duplicate field'); continue }
  assert false
 }
}

struct AliasedBlob { token string @[json: 'wireToken'; required] }
fn test_generic_blob_aliased_fields_and_duplicate_detection() {
 for body in ['{"wireToken":"ok"}','{"wireToken":"first","wireToken":"last"}'] {
  state := FixtureState{body:body.clone()}
  client := services(&state); token := ''; registry := 'r'; repo := 'image'; digest := 'sha256:x'
  result := drive(get_deserializable_oci_blob[AliasedBlob](&token,&registry,&repo,&digest,&client)) or {
   assert body.contains('last') && err.msg().contains('duplicate field `wireToken`')
   continue
  }
  assert !body.contains('last') && result.token == 'ok'
 }
}
