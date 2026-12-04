// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

pub struct Resource implements Owned, Drop {
pub:
	release fn (u64) = no_release
pub mut:
	id u64
}

fn no_release(_ u64) {}

fn (mut resource Resource) drop() {
	if resource.id != 0 {
		resource.release(resource.id)
		resource.id = 0
	}
}

pub struct Header implements IClone {
pub:
	name  string
	value string
}

pub struct HttpRequest implements Owned {
pub:
	method  string
	url     string
	headers []Header
	body    string
}

pub struct UriInfo implements Owned {
pub:
	host ?string
}

pub struct HttpResponse implements Owned, Drop {
pub:
	status int
pub mut:
	headers []Header
	bodies  []Resource
}

pub struct SendPoll implements Owned {
pub:
	pending bool
pub mut:
	responses []HttpResponse
}

pub struct BodyPoll implements Owned {
pub:
	pending bool
	text    string
}

pub struct LinePoll implements Owned {
pub:
	pending bool
	end     bool
	text    string
}

// Native transport methods correspond to the imported HTTP builder, send
// future, AsyncReadExt::read_to_string and AsyncBufReadExt::lines operations.
// Poll callbacks must retain unfinished native state in their owned resource.
pub struct Host implements Copy {
pub:
	validate   fn (&HttpRequest) !UriInfo            = missing_validate
	start_send fn (&Resource, HttpRequest) !Resource = missing_start_send
	poll_send  fn (&Resource) !SendPoll              = missing_poll_send
	poll_body  fn (&Resource) !BodyPoll              = missing_poll_body
	poll_line  fn (&Resource) !LinePoll              = missing_poll_line
	log_error  fn (&string) = no_log
}

@[heap]
pub struct HttpClient implements Owned, Drop {
pub:
	host Host
pub mut:
	resource Resource
}

// The native client is borrowed by this module; retain its implicit destructor
// when only a consuming caller's scope exit refers to it.
@[markused]
fn (mut client HttpClient) drop() { client.resource.drop() }

fn missing_validate(_ &HttpRequest) !UriInfo {
	return error('missing HTTP request-builder adapter')
}

fn missing_start_send(_ &Resource, request HttpRequest) !Resource {
	drop_owned(request)
	return error('missing HTTP send adapter')
}

fn missing_poll_send(_ &Resource) !SendPoll { return error('missing HTTP send-future adapter') }

fn missing_poll_body(_ &Resource) !BodyPoll {
	return error('missing AsyncRead read_to_string adapter')
}

fn missing_poll_line(_ &Resource) !LinePoll { return error('missing AsyncBufRead lines adapter') }

fn no_log(_ &string) {}

fn release_resources(mut values []Resource) { drop_owned(values) }

fn release_headers(mut values []Header) { drop_owned(values) }

fn release_responses(mut values []HttpResponse) { drop_owned(values) }

fn release_events(mut values []StreamEvent) { drop_owned(values) }

struct StringCell implements Owned {
	text string
}

fn release_string(mut value StringCell) { drop_owned(value) }

fn (mut response HttpResponse) drop() {
	for response.bodies.len > 0 {
		mut body := response.bodies.pop()
		body.drop()
	}
	release_resources(mut response.bodies)
	release_headers(mut response.headers)
}

pub enum RequestErrorKind {
	other
	http_send
	http_response_error
	deserialize_response
	read_response
}

pub struct RequestError implements Owned {
pub:
	kind        RequestErrorKind
	provider    string
	host        string
	message     string
	status_code int
	body        string
	headers     []Header
	// Retain the owned native/decoder cause until its returned error is dropped.
	causes []IError
}
