module contextserverhttp

import sync.arc

// Constants from the MCP specification.
pub const header_session_id = 'Mcp-Session-Id'
pub const header_protocol_version = 'MCP-Protocol-Version'
pub const event_stream_mime_type = 'text/event-stream'
pub const json_mime_type = 'application/json'

pub struct WwwAuthenticate implements IClone {pub: resource_metadata ?string scope ?string error ?string error_description ?string}
// Typed authentication failure; callers can downcast the returned IError and
// initiate OAuth when refreshing the token was unavailable or unsuccessful.
pub struct TransportError implements IError {pub: www_authenticate WwwAuthenticate}
pub fn (_ &TransportError) msg() string {return 'OAuth authorization required'}
pub fn (_ &TransportError) code() int {return 0}
pub fn (failure &TransportError) str() string {return failure.msg()}
pub struct NativeHandle implements Drop {pub: id u64 release fn(u64)=no_release mut: closed bool}
fn no_release(_ u64) {}
pub fn (mut handle NativeHandle) drop() {if !handle.closed {handle.closed=true;handle.release(handle.id)}}
pub struct Header implements IClone {pub: name string value string valid_text bool=true}
pub struct StaticHeaders {pub: values map[string]string}
pub enum Method { post delete }
pub struct Request implements IClone {pub: method Method endpoint string headers []Header body []u8}
pub struct Response {pub: status u16 status_text string headers []Header body arc.Arc[NativeHandle]}
pub struct ChannelPair {pub: sender arc.Arc[NativeHandle] receiver arc.Arc[NativeHandle]}
pub struct OptionalTokenProvider {pub: present bool handle arc.Arc[NativeHandle]=arc.new(NativeHandle{})}
pub struct ReadLine {pub: present bool text string}
pub struct Received {pub: present bool text string}
pub enum LogLevel { trace debug error }
pub struct MessageStream {pub: receiver arc.Arc[NativeHandle]}
pub fn (stream &MessageStream) next(mut host Host) !Received {return host.receive_channel(stream.receiver.get().id)}

// HTTP clients, native mutex-protected state, OAuth, channels, the executor,
// and UTF-8 body/line readers are missing sibling services. State accessors
// lock their native storage and return independent values. Header validation
// and protocol-version policy remain native rather than being approximated.
pub interface Host {
mut:
	unbounded_channel() ChannelPair
	new_shared_state() arc.Arc[NativeHandle]
	session_id(state u64) ?string
	set_session_id(state u64,value string)
	protocol_version(state u64) ?string
	set_protocol_version(state u64,value string)
	challenge(state u64) ?WwwAuthenticate
	set_challenge(state u64,value ?WwwAuthenticate)
	access_token(provider u64) ?string
	try_refresh(provider u64) !bool
	requires_protocol_version_header(version &string) bool
	parse_www_authenticate(header &string) ?WwwAuthenticate
	validate_request(request Request) !Request
	send_http(client u64,request Request) !Response
	read_body(body u64) !string
	read_line(body u64) !ReadLine
	send_channel(sender u64,message string) !
	receive_channel(receiver u64) !Received
	schedule_sse(executor u64,job SseJob)
	schedule_cleanup(executor u64,job CleanupJob)
	log(level LogLevel,message string)
}

// Session state is shared behind native synchronous mutexes. The protocol
// version is set after initialize and echoed for MCP 2025-06-18 and newer.
// Static headers apply to every request; an optional token provider supplies
// bearer authentication. The challenge always describes the latest send.
pub struct HttpTransport['a] implements Drop {
mut:
	host &'a Host
	http_client arc.Arc[NativeHandle]
	endpoint arc.Arc[string]
	state arc.Arc[NativeHandle]
	executor arc.Arc[NativeHandle]
	response_tx arc.Arc[NativeHandle]
	response_rx arc.Arc[NativeHandle]
	error_tx arc.Arc[NativeHandle]
	error_rx arc.Arc[NativeHandle]
	headers arc.Arc[StaticHeaders]
	token_provider OptionalTokenProvider
	closed bool
}
pub fn new['a](client arc.Arc[NativeHandle],endpoint string,headers map[string]string,executor arc.Arc[NativeHandle],mut host Host) HttpTransport['a] {
	return new_with_token_provider(client,endpoint,headers,executor,OptionalTokenProvider{},mut host)
}
pub fn new_with_token_provider['a](client arc.Arc[NativeHandle],endpoint string,headers map[string]string,executor arc.Arc[NativeHandle],provider OptionalTokenProvider,mut host Host) HttpTransport['a] {
	mut responses:=host.unbounded_channel()
	defer {responses.sender.drop();responses.receiver.drop()}
	mut errors:=host.unbounded_channel()
	defer {errors.sender.drop();errors.receiver.drop()}
	mut state:=host.new_shared_state()
	defer {state.drop()}
	return HttpTransport['a]{host:&host,http_client:client,endpoint:arc.new(endpoint),state:state.clone(),executor:executor,response_tx:responses.sender.clone(),response_rx:responses.receiver.clone(),error_tx:errors.sender.clone(),error_rx:errors.receiver.clone(),headers:arc.new(StaticHeaders{headers}),token_provider:provider}
}
fn first_header(headers &[]Header,name string) ?string {
	for i in 0..headers.len {
		header:=&(*headers)[i]
		if header.name.to_lower()==name.to_lower() {if header.valid_text {return header.value.clone()};return none}
	}
	return none
}
fn (transport &HttpTransport['a]) provider_id['a]() ?u64 {
	if transport.token_provider.present {return transport.token_provider.handle.get().id}
	return none
}
// Build POST with content type, accepted response types, static authentication,
// bearer credentials, session and the negotiated protocol version.
pub fn (mut transport HttpTransport['a]) build_request['a](message &[]u8) !Request {
	mut headers:=[Header{'Content-Type',json_mime_type,true},Header{'Accept','${json_mime_type}, ${event_stream_mime_type}',true}]
	for key,value in transport.headers.get().values {headers<<Header{key.clone(),value.clone(),true}}
	// Attach a bearer token when the provider has one.
	if provider:=transport.provider_id() {if token:=transport.host.access_token(provider) {headers<<Header{'Authorization','Bearer '+token,true}}}
	// Attach an existing session; the initial initialize request has none.
	if session:=transport.host.session_id(transport.state.get().id) {headers<<Header{header_session_id,session,true}}
	// Echo the negotiated version after initialization when its policy requires it.
	if version:=transport.host.protocol_version(transport.state.get().id) {if transport.host.requires_protocol_version_header(&version) {headers<<Header{header_protocol_version,version,true}}}
	return transport.host.validate_request(Request{.post,transport.endpoint.get().clone(),headers,message.clone()})
}
// Preserve the challenge after the failed send tears down its client, while
// returning an owning typed error to the immediate caller.
pub fn (mut transport HttpTransport['a]) auth_required['a](challenge WwwAuthenticate) TransportError {
	transport.host.set_challenge(transport.state.get().id,challenge.clone())
	return TransportError{challenge}
}
pub fn (mut transport HttpTransport['a]) send_message['a](message string) ! {
	// A restarted server/client generation must not see an earlier challenge.
	transport.host.set_challenge(transport.state.get().id,none)
	is_notification:=!message.contains('"id":') || message.contains('notifications/initialized')
	// Restored expired sessions can refresh before incurring an initial 401.
	if provider:=transport.provider_id() {if transport.host.access_token(provider)==none {_=transport.host.try_refresh(provider) or {false}}}
	bytes:=message.bytes()
	request:=transport.build_request(&bytes)!
	mut response:=transport.host.send_http(transport.http_client.get().id,request)!
	defer {response.body.drop()}
	// Refresh once on 401 and retry with the refreshed bearer token.
	if response.status==401 {
		header:=first_header(&response.headers,'www-authenticate') or {'Bearer'.to_owned()}
		challenge:=transport.host.parse_www_authenticate(&header) or {WwwAuthenticate{}}
		if provider:=transport.provider_id() {
			if transport.host.try_refresh(provider) or {false} {
				// Retry the same message. A second 401 reports the original challenge.
				retry:=transport.build_request(&bytes)!
				response.body.drop()
				response=transport.host.send_http(transport.http_client.get().id,retry)!
				if response.status==401 {return transport.auth_required(challenge)}
			} else {return transport.auth_required(challenge)}
		} else {return transport.auth_required(challenge)}
	}
	// Dispatch successful responses by content type; report other HTTP statuses
	// through the transport's error stream, rather than failing the send itself.
	if response.status>=200 && response.status<300 {
		content_type:=first_header(&response.headers,'content-type')
		// Record a response session ID before processing its body.
		if session:=first_header(&response.headers,header_session_id) {
			transport.host.set_session_id(transport.state.get().id,session.clone())
			transport.host.log(.debug,'Session ID set: '+session)
		}
		if content_type_is(&content_type,json_mime_type) {
			// Read and immediately forward only nonempty JSON bodies.
			body:=transport.host.read_body(response.body.get().id)!
			if body.len>0 {transport.host.send_channel(transport.response_tx.get().id,body) or {return error('Failed to send JSON response')}}
		} else if content_type_is(&content_type,event_stream_mime_type) {
			// The detached reader owns the response and both sender handles.
			transport.setup_sse_stream(clone_response(&response))!
		} else if is_notification && response.status==202 {
			// 202 without a recognized content type acknowledges a notification.
			transport.host.log(.debug,'Notification accepted')
		} else {return error('Unexpected content type: '+debug_optional_header(&content_type))}
	} else if response.status==202 {
		// Retain the source's explicit accepted-status arm (success handles 202).
		transport.host.log(.debug,'Notification accepted')
	} else {
		error_body:=transport.host.read_body(response.body.get().id)!
		transport.host.send_channel(transport.error_tx.get().id,'HTTP ${response.status_text}: ${error_body}') or {return error('Failed to send error')}
	}
}
fn content_type_is['a](value ?&'a string,prefix string) bool {if text:=value {return text.starts_with(prefix)};return false}
fn debug_optional_header['a](value ?&'a string) string {
	if text:=value {
		mut escaped:=''
		for byte in text.bytes() {
			match byte {`\\` {escaped+='\\\\'} `"` {escaped+='\\"'} `\t` {escaped+='\\t'} else {escaped+=byte.ascii_str()}}
		}
		return 'Some("'+escaped+'")'
	}
	return 'None'
}
fn clone_response(response &Response) Response {return Response{response.status,response.status_text.clone(),response.headers.clone(),response.body.clone()}}
pub struct SseJob {pub: response Response response_tx arc.Arc[NativeHandle] error_tx arc.Arc[NativeHandle]}
// Set up a detached task; its response body and sender Arcs outlive the transport.
pub fn (mut transport HttpTransport['a]) setup_sse_stream['a](response Response) ! {
	transport.host.schedule_sse(transport.executor.get().id,SseJob{response,transport.response_tx.clone(),transport.error_tx.clone()})
}
pub enum SseStepKind { none ping message }
pub struct SseStep {pub: kind SseStepKind message string}
pub struct SseState {pub mut: data []string in_message bool}
// Rust char::is_whitespace uses precisely the Unicode White_Space property.
fn rust_whitespace(ch rune) bool {
	return (ch>=0x09 && ch<=0x0d) || ch==0x20 || ch==0x85 || ch==0xa0 || ch==0x1680 || (ch>=0x2000 && ch<=0x200a) || ch==0x2028 || ch==0x2029 || ch==0x202f || ch==0x205f || ch==0x3000
}
pub fn trim_sse_data(value &string) string {
	mut start:=0;mut end:=0;mut offset:=0;mut found:=false
	for ch in value.runes() {width:=ch.length_in_bytes();if !rust_whitespace(ch) {if !found {start=offset;found=true};end=offset+width};offset+=width}
	return if found {value[start..end]} else {''.to_owned()}
}
pub fn (mut state SseState) finish_event() {state.data.clear();state.in_message=false}
pub fn (mut state SseState) process_line(line string) SseStep {
	if line=='' {
		// Empty lines end events. Keep the data until the channel send finishes.
		if state.data.len>0 {
			message:=state.data.join('\n')
			// Filter empty/whitespace and ping messages.
			if trim_sse_data(&message)!='' && message!='ping' {return SseStep{.message,message}}
		}
		state.finish_event()
	} else if line.starts_with('data:') {
		// Strip a single data prefix, trim it, and ignore empty data lines.
		raw:=line[5..]
		data:=trim_sse_data(&raw)
		if data!='' {
			if data=='ping' {return SseStep{kind:.ping}}
			state.data<<data
			state.in_message=true
		}
	} else if line.starts_with('event:') || line.starts_with('id:') || line.starts_with('retry:') {
		// Other SSE fields are deliberately ignored, including retry directives.
		return SseStep{}
	} else if state.in_message {
		// Preserve continuation lines exactly; only data-prefixed lines are trimmed.
		state.data<<line
	}
	return SseStep{}
}
pub fn run_sse(job SseJob,mut host Host) {
	mut owned:=job
	defer {owned.response.body.drop();owned.response_tx.drop();owned.error_tx.drop()}
	mut state:=SseState{}
	for {
		line:=host.read_line(owned.response.body.get().id) or {
			host.send_channel(owned.error_tx.get().id,'SSE stream error: '+err.msg()) or {}
			break
		}
		if !line.present {break}
		step:=state.process_line(line.text.clone())
		match step.kind {
			.message {
				host.send_channel(owned.response_tx.get().id,step.message) or {host.log(.error,'Failed to send SSE message: '+err.msg());break}
				state.finish_event()
			}
			.ping {host.log(.trace,'Received SSE ping')}
			.none {}
		}
	}
	// An unfinished event at EOF is intentionally not flushed.
}
pub fn (mut transport HttpTransport['a]) send['a](message string) ! {transport.send_message(message)!}
pub fn (transport &HttpTransport['a]) receive['a]() MessageStream {return MessageStream{transport.response_rx.clone()}}
pub fn (transport &HttpTransport['a]) receive_err['a]() MessageStream {return MessageStream{transport.error_rx.clone()}}
pub fn (mut transport HttpTransport['a]) set_protocol_version['a](version &string) {transport.host.set_protocol_version(transport.state.get().id,version.clone())}
pub fn (mut transport HttpTransport['a]) auth_challenge['a]() ?WwwAuthenticate {return transport.host.challenge(transport.state.get().id)}
pub struct CleanupJob {
pub:
	client arc.Arc[NativeHandle]
	endpoint arc.Arc[string]
	session_id string
	protocol_version ?string
	headers arc.Arc[StaticHeaders]
	access_token ?string
}
fn cleanup_headers(job &CleanupJob,mut host Host) []Header {
	mut headers:=[Header{header_session_id,job.session_id.clone(),true}]
	// Add static authentication headers and the latest available bearer token.
	for key,value in job.headers.get().values {headers<<Header{key.clone(),value.clone(),true}}
	if token:=job.access_token {headers<<Header{'Authorization','Bearer '+token,true}}
	// DELETE echoes the negotiated version under the same policy as POST.
	if version:=job.protocol_version {if host.requires_protocol_version_header(&version) {headers<<Header{header_protocol_version,version.clone(),true}}}
	return headers.clone()
}
pub fn run_cleanup(job CleanupJob,mut host Host) {
	mut owned:=job
	defer {owned.client.drop();owned.endpoint.drop();owned.headers.drop()}
	request:=host.validate_request(Request{.delete,owned.endpoint.get().clone(),cleanup_headers(&owned,mut host),[]u8{}}) or {return}
	mut response:=host.send_http(owned.client.get().id,request) or {return}
	defer {response.body.drop()}
}
pub fn (mut transport HttpTransport['a]) drop['a]() {
	if transport.closed {return}
	transport.closed=true
	// Best-effort session cleanup runs independently after the transport drops.
	mut client:=transport.http_client.clone()
	defer {client.drop()}
	mut endpoint:=transport.endpoint.clone()
	defer {endpoint.drop()}
	session:=transport.host.session_id(transport.state.get().id)
	version:=transport.host.protocol_version(transport.state.get().id)
	mut headers:=transport.headers.clone()
	defer {headers.drop()}
	token:=if provider:=transport.provider_id() {transport.host.access_token(provider)} else {none}
	if id:=session {
		transport.host.schedule_cleanup(transport.executor.get().id,CleanupJob{client.clone(),endpoint.clone(),id.clone(),version,headers.clone(),token})
	}
	// V custom Drop suppresses automatic field destruction: release every owning
	// Arc explicitly. Strings and maps live inside Arcs with ordinary field cleanup.
	transport.http_client.drop();transport.endpoint.drop();transport.state.drop();transport.executor.drop()
	transport.response_tx.drop();transport.response_rx.drop();transport.error_tx.drop();transport.error_rx.drop()
	transport.headers.drop();transport.token_provider.handle.drop()
}
