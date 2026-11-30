// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

pub struct Bytes implements Owned, IClone {
pub:
	values []u8
}

pub struct Header implements IClone {
pub:
	name  string
	value string
}

pub struct AuthToken implements IClone {
pub:
	value string
}

pub enum ResponseKind {
	raw
	v3
	v4
	rejected
	settled
	experiments
}

pub struct HttpRequest implements Owned, IClone {
pub:
	method          string = 'POST'
	url             string
	headers         []Header
	body            []u8
	organization_id string
	client          NativeOwners
	token           NativeOwners
}

pub struct HttpTicket implements Owned, IClone {
pub:
	id     u64
	owners NativeOwners
}

pub struct HttpResponse implements IClone {
pub:
	status_code  int
	status_debug string
	headers      []Header
	body         []u8
	body_error   OptionalString
}

pub struct HttpReply implements Owned {
pub:
	status        TaskStatus
	error_message string
	response      []HttpResponse
	retry_token   OptionalString
}

pub struct DecodedResponse implements Owned, IClone {
pub:
	kind    ResponseKind
	json    string
	strings []string
}

pub struct ApiResult implements Owned, IClone {
pub:
	response DecodedResponse
	usage    []Usage
}

pub struct HttpTask implements Owned, IClone {
pub mut:
	status        TaskStatus
	request       HttpRequest
	ticket        []HttpTicket
	kind          ResponseKind
	app_version   string
	result        []ApiResult
	error_message string
	error_kind    ApiErrorKind
}

pub enum ApiErrorKind {
	other
	update_required
	request_timeout
}

pub struct ApiError {
pub:
	kind   ApiErrorKind
	detail string
}

pub fn (err ApiError) msg() string { return err.detail }

pub fn (err ApiError) code() int { return int(err.kind) }

pub struct RawCompletionRequest implements IClone {
pub:
	model       string
	prompt      string
	max_tokens  ?u32
	temperature ?f32
	stop        []string
	environment OptionalString
}

pub struct FeedbackBody implements IClone {
pub:
	organization_id string
	request_id      string
	rating          Rating
	inputs_json     string
	output          OptionalString
	expected_output OptionalString
	feedback        string
}

pub struct FeedbackTask implements Owned, IClone {
pub mut:
	client          NativeOwners
	organization_id OptionalString
	body            FeedbackBody
	inputs_error    OptionalString
	task            []SharedTask
	started         bool
}
