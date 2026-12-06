// Modified translation of crates/dev_container/src/oci.rs.
// Upstream dev_container Cargo manifest does not declare a per-crate license.
module containeroci

import sync.arc
import json2

pub struct TokenResponse { pub: token string @[required] }
pub struct DockerManifestsResponse { pub: layers []ManifestLayer @[required] }
pub struct ManifestLayer { pub: digest string @[required] }

enum ResponseStage { initial sending reading finished }
pub struct ResponsePoll[T] { pub: ready bool; value ?T }

// The Rust future borrows its inputs. V retains owned string copies and Arc
// leases, so suspension cannot expose a caller's replaced/dropped local storage.
// No IO or logging happens until the first poll. Drop cancels in-flight work.
pub struct ResponseTask[T] implements Owned, Drop {
mut:
 client arc.Arc[HttpServices]
 token string
 url string
 token_wrapper bool
 stage ResponseStage
 sending Resource
 response arc.Arc[HttpResponse] = arc.new(HttpResponse{})
}

/// Gets a bearer token for pulling from a container registry repository.
///
/// This uses the registry's `/token` endpoint directly, which works for
/// `ghcr.io` and other registries that follow the same convention.  For
/// registries that require a full `WWW-Authenticate` negotiation flow this
/// would need to be extended.
pub fn get_oci_token(registry &string, repository_path &string, client &arc.Arc[HttpServices]) ResponseTask[TokenResponse] {
 url := 'https://${*registry}/token?service=${*registry}&scope=repository:${*repository_path}:pull'
 return ResponseTask[TokenResponse]{client:client.clone(),token:'',url:url,token_wrapper:true}
}
pub fn get_latest_oci_manifest(token &string, registry &string, repository_path &string, client &arc.Arc[HttpServices], id ?string) ResponseTask[DockerManifestsResponse] {
 latest := 'latest'
 return get_oci_manifest(registry,repository_path,token,client,&latest,id)
}
pub fn get_oci_manifest(registry &string, repository_path &string, token &string, client &arc.Arc[HttpServices], version &string, id ?string) ResponseTask[DockerManifestsResponse] {
 url := if identity := id { 'https://${*registry}/v2/${*repository_path}/${identity}/manifests/${*version}' } else { 'https://${*registry}/v2/${*repository_path}/manifests/${*version}' }
 return get_deserialized_response[DockerManifestsResponse](token,&url,client)
}
pub fn get_deserializable_oci_blob[T](token &string, registry &string, repository_path &string, blob_digest &string, client &arc.Arc[HttpServices]) ResponseTask[T] {
 url := 'https://${*registry}/v2/${*repository_path}/blobs/${*blob_digest}'
 return get_deserialized_response[T](token,&url,client)
}
pub fn get_deserialized_response[T](token &string, url &string, client &arc.Arc[HttpServices]) ResponseTask[T] {
 return ResponseTask[T]{client:client.clone(),token:token.clone(),url:url.clone()}
}
pub fn (mut task ResponseTask[T]) poll() !ResponsePoll[T] {
 for {
  match task.stage {
   .initial {
    if task.token_wrapper {
     message := 'Fetching OCI token from: ${task.url}'
     task.client.get().diagnostics.debug(&message)
    }
    accept := 'application/vnd.oci.image.manifest.v1+json'
    request := task.client.get().client.build_get(&task.url,&task.token,&accept) or { return task.fail('Failed to create request: ${err.msg()}') }
    task.sending = task.client.get().client.start_send(request) or { return task.fail('Failed to send request to ${task.url}: ${err.msg()}') }
    task.stage = .sending
   }
   .sending {
    mut result := task.client.get().client.poll_send(&task.sending) or { return task.fail('Failed to send request to ${task.url}: ${err.msg()}') }
    if !result.ready { return ResponsePoll[T]{} }
    task.response = result.response.clone()
    result.response.drop()
    task.sending.drop()
    task.stage = .reading
   }
   .reading {
    result := task.client.get().client.poll_read_to_string(task.response.get()) or { return task.fail('Failed to read response body from ${task.url}: ${err.msg()}') }
    if !result.ready { return ResponsePoll[T]{} }
    status := task.response.get().status
    task.response.drop()
    if status < 200 || status >= 300 { return task.fail('OCI request to ${task.url} returned HTTP ${status}: ${body_prefix(&result.output)}') }
    normalized := normalize_lenient_json(&result.output) or { return task.fail('Failed to deserialize response from ${task.url}: ${err.msg()} (body: ${body_prefix(&result.output)})') }
    value := json2.decode[T](normalized,strict:true) or { return task.fail('Failed to deserialize response from ${task.url}: ${err.msg()} (body: ${body_prefix(&result.output)})') }
    validate_decoded_fields(&value,&normalized) or { return task.fail('Failed to deserialize response from ${task.url}: ${err.msg()} (body: ${body_prefix(&result.output)})') }
    task.stage = .finished
    return ResponsePoll[T]{ready:true,value:value}
   }
   .finished { return error('OCI task has already completed') }
  }
 }
 return error('unreachable response state')
}
fn (mut task ResponseTask[T]) fail(message string) IError {
 if task.token_wrapper {
  detail := 'OCI token request failed for ${task.url}: ${message}'
  task.client.get().diagnostics.error(&detail)
 }
 task.sending.drop()
 task.response.drop()
 task.stage = .finished
 return error(message)
}
pub fn (mut task ResponseTask[T]) drop() {
 task.sending.drop()
 task.response.drop()
 task.client.drop()
 unsafe { task.token.free(); task.url.free() }
 task.token = ''; task.url = ''
}

enum TarStage { initial sending extracting finished }
pub struct TarballTask implements Owned, Drop {
mut:
 client arc.Arc[HttpServices]
 fs arc.Arc[FsServices]
 token string
 url string
 accept string
 destination string
 stage TarStage
 sending Resource
 response arc.Arc[HttpResponse] = arc.new(HttpResponse{})
 extraction Resource
}
pub fn download_oci_tarball(token &string, registry &string, repository_path &string, blob_digest &string, accept_header &string, dest_dir &string, client &arc.Arc[HttpServices], fs &arc.Arc[FsServices], id ?string) TarballTask {
 url := if identity := id { 'https://${*registry}/v2/${*repository_path}/${identity}/blobs/${*blob_digest}' } else { 'https://${*registry}/v2/${*repository_path}/blobs/${*blob_digest}' }
 return TarballTask{client:client.clone(),fs:fs.clone(),token:token.clone(),url:url,accept:accept_header.clone(),destination:dest_dir.clone()}
}
pub fn (mut task TarballTask) poll() !bool {
 for {
  match task.stage {
   .initial {
    request := task.client.get().client.build_get(&task.url,&task.token,&task.accept) or { return task.fail(.resource_fetch_failed,'Failed to create blob request: ${err.msg()}') }
    task.sending = task.client.get().client.start_send(request) or { return task.fail(.resource_fetch_failed,'Failed to download feature blob: ${err.msg()}') }
    task.stage = .sending
   }
   .sending {
    mut result := task.client.get().client.poll_send(&task.sending) or { return task.fail(.resource_fetch_failed,'Failed to download feature blob: ${err.msg()}') }
    if !result.ready { return false }
    task.response = result.response.clone()
    result.response.drop()
    task.sending.drop()
    status := task.response.get().status
    if status < 200 || status >= 300 {
     // A newly created BufReader has an empty buffer before its first read.
     return task.fail(.resource_fetch_failed,'Feature blob download returned HTTP ${status}: ')
    }
    task.extraction = task.fs.get().fs.start_extract(&task.destination,task.response.clone()) or { return task.fail(.filesystem_error,'Failed to extract feature tarball: ${err.msg()}') }
    task.stage = .extracting
   }
   .extracting {
    ready := task.fs.get().fs.poll_extract(&task.extraction) or { return task.fail(.filesystem_error,'Failed to extract feature tarball: ${err.msg()}') }
    if !ready { return false }
    task.extraction.drop()
    task.response.drop()
    task.stage = .finished
    return true
   }
   .finished { return error('OCI tarball task has already completed') }
  }
 }
 return error('unreachable tarball state')
}
fn (mut task TarballTask) fail(kind FailureKind,message string) IError {
 task.client.get().diagnostics.error(&message)
 task.extraction.drop()
 task.response.drop()
 task.sending.drop()
 task.stage = .finished
 return IError(DevContainerFailure{kind:kind})
}
pub fn (mut task TarballTask) drop() {
 task.extraction.drop()
 task.response.drop()
 task.sending.drop()
 task.fs.drop()
 task.client.drop()
 unsafe { task.token.free(); task.url.free(); task.accept.free(); task.destination.free() }
 task.token = ''; task.url = ''; task.accept = ''; task.destination = ''
}
fn body_prefix(body &string) string {
 end := if body.len < 500 { body.len } else { 500 }
 // Rust's byte slice requires its endpoint to be a UTF-8 character boundary.
 if end < body.len { assert ((*body)[end] & 0xc0) != 0x80 }
 return (*body)[..end]
}

// serde_json_lenient accepts comments and trailing commas. Keep strict JSON
// strings, keys, numbers and required fields; JSON5 would accept extra syntax.
pub fn normalize_lenient_json(input &string) !string {
 mut bytes := input.bytes()
 mut in_string := false
 mut escaped := false
 mut index := 0
 for index < bytes.len {
  c := bytes[index]
  if in_string {
   if escaped { escaped = false } else if c == `\\` { escaped = true } else if c == `"` { in_string = false }
   index++; continue
  }
  if c == `"` { in_string = true; index++; continue }
  if c == `/` && index + 1 < bytes.len && bytes[index+1] == `/` {
   for index < bytes.len && bytes[index] != `\n` { bytes[index] = ` `; index++ }
   continue
  }
  if c == `/` && index + 1 < bytes.len && bytes[index+1] == `*` {
   bytes[index] = ` `; bytes[index+1] = ` `; index += 2
   mut closed := false
   for index < bytes.len {
    if bytes[index] == `*` && index + 1 < bytes.len && bytes[index+1] == `/` {
     bytes[index] = ` `; bytes[index+1] = ` `; index += 2; closed = true; break
    }
    if bytes[index] !in [u8(`\n`),`\r`] { bytes[index] = ` ` }
    index++
   }
   if !closed { return error('unterminated JSON comment') }
   continue
  }
  index++
 }
 in_string = false; escaped = false
 for at in 0..bytes.len {
  c := bytes[at]
  if in_string {
   if escaped { escaped = false } else if c == `\\` { escaped = true } else if c == `"` { in_string = false }
   continue
  }
  if c == `"` { in_string = true; continue }
  if c == `,` {
   mut next := at + 1
   for next < bytes.len && bytes[next] in [u8(` `),`\t`,`\n`,`\r`] { next++ }
   if next < bytes.len && bytes[next] in [u8(`]`),`}`] {
    mut previous := at - 1
    for previous >= 0 && bytes[previous] in [u8(` `),`\t`,`\n`,`\r`] { previous-- }
    if previous < 0 || bytes[previous] in [u8(`[`),`{`,`,`, `:`] { return error('trailing comma requires a preceding JSON value') }
    bytes[at] = ` `
   }
  }
 }
 return bytes.bytestr()
}
