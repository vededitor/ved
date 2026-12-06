// Typed adapters for http/http_client, AsyncRead, async_tar and fs.
module containeroci

import sync.arc

pub type CloseNative = fn (voidptr)
fn close_empty(pointer voidptr) { _ = pointer }

// Owns one native send/read/extraction operation. Dropping a pending operation
// cancels it and frees its captures; the close callback must not throw.
pub struct Resource implements Owned, Drop {
mut:
 pointer voidptr
 close CloseNative = close_empty
}
pub fn native_resource(pointer voidptr, close CloseNative) Resource {
 assert pointer != unsafe { nil }
 return Resource{pointer:pointer,close:close}
}
pub fn (resource &Resource) native_handle() voidptr { return resource.pointer }
pub fn (mut resource Resource) drop() {
 if resource.pointer != unsafe { nil } { resource.close(resource.pointer); resource.pointer = unsafe { nil } }
}

pub struct Request { pub: url string; authorization string; accept string }
pub struct HttpResponse implements Owned, Drop {
pub:
 status u16
pub mut:
 body Resource
}
pub fn (mut response HttpResponse) drop() { response.body.drop() }
pub struct SendPoll { pub: ready bool; response arc.Arc[HttpResponse] = arc.new(HttpResponse{}) }
pub struct ReadPoll { pub: ready bool; output string }

// Polls never block. The native operation retains its cursor/callback state.
// Ready send results own their response; a pending read lives in response.body.
pub interface HttpClient {
 build_get(url &string, token &string, accept &string) !Request
 start_send(request Request) !Resource
 poll_send(operation &Resource) !SendPoll
 poll_read_to_string(response &HttpResponse) !ReadPoll
}
pub interface FileSystem {
 // Extraction owns a strong response lease, keeping its borrowed tar stream
 // alive across suspension. Closing the operation releases that lease.
 start_extract(destination &string, response arc.Arc[HttpResponse]) !Resource
 poll_extract(operation &Resource) !bool
}
pub interface DiagnosticSink { debug(message &string); error(message &string) }
pub struct NullDiagnostics {}
pub fn (sink &NullDiagnostics) debug(message &string) { _ = message }
pub fn (sink &NullDiagnostics) error(message &string) { _ = message }
pub struct HttpServices { pub: client HttpClient; diagnostics DiagnosticSink = NullDiagnostics{} }
pub struct FsServices { pub: fs FileSystem }
pub fn http_services(client HttpClient) arc.Arc[HttpServices] { return arc.new(HttpServices{client:client}) }
pub fn http_services_with_log(client HttpClient, diagnostics DiagnosticSink) arc.Arc[HttpServices] { return arc.new(HttpServices{client:client,diagnostics:diagnostics}) }
pub fn fs_services(fs FileSystem) arc.Arc[FsServices] { return arc.new(FsServices{fs:fs}) }

pub struct MissingHttpClient {}
pub fn (client &MissingHttpClient) build_get(url &string, token &string, accept &string) !Request {
 _ = url; _ = token; _ = accept
 return error('HTTP request builder adapter is not connected')
}
pub fn (client &MissingHttpClient) start_send(request Request) !Resource { _ = request; return error('HTTP client adapter is not connected') }
pub fn (client &MissingHttpClient) poll_send(operation &Resource) !SendPoll { _ = operation; return error('HTTP client adapter is not connected') }
pub fn (client &MissingHttpClient) poll_read_to_string(response &HttpResponse) !ReadPoll { _ = response; return error('HTTP body adapter is not connected') }
pub struct MissingFileSystem {}
pub fn (fs &MissingFileSystem) start_extract(destination &string, response arc.Arc[HttpResponse]) !Resource { _ = destination; mut held := response; held.drop(); return error('tar extraction adapter is not connected') }
pub fn (fs &MissingFileSystem) poll_extract(operation &Resource) !bool { _ = operation; return error('tar extraction adapter is not connected') }
pub enum FailureKind { resource_fetch_failed filesystem_error }
pub struct DevContainerFailure { pub: kind FailureKind }
pub fn (failure &DevContainerFailure) msg() string { return if failure.kind == .resource_fetch_failed { 'resource fetch failed' } else { 'filesystem error' } }
pub fn (failure &DevContainerFailure) code() int { return if failure.kind == .resource_fetch_failed { 1 } else { 2 } }
