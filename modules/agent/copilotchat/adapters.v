// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

import modules.llm.chatcompletion
import sync.arc

// Native implementations supply the missing GPUI, credentials, HTTP and OAuth
// modules. Handles have exactly one releaser; sharing uses real Arc owners.
pub struct Resource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

fn no_release(_ u64) {}

@[markused]
fn (mut resource Resource) drop() {
	if !resource.released {
		resource.release(resource.id)
		resource.released = true
	}
}

pub struct DeviceFlow implements IClone {
pub:
	user_code        string
	verification_uri string
	device_code      string
	interval         u64
}

pub struct Credential implements Owned {
pub:
	present  bool
	username string
	token    []u8
}

pub struct HttpRequest implements Owned {
pub:
	method  string
	url     string
	headers map[string]string
	body    string
}

pub struct HttpResponse implements Owned {
pub:
	status int
	body   Resource
}

pub struct ReadLine implements Owned {
pub:
	end  bool
	text string
}

pub enum LogLevel {
	warning
	error
}

pub struct ExternalEvent implements Owned {
pub:
	value chatcompletion.JsonValue
}

pub struct ExternalStream implements Owned {
pub:
	resource Resource
}

pub struct Host implements Copy {
pub:
	env                 fn (&string) ?string                                = absent_env
	editor_version      fn () string                                        = unknown_version
	notify              fn (u64)                                            = no_release
	log                 fn (LogLevel, &string)                              = ignore_log
	read_credentials    fn (&Resource, &string) !Credential                 = missing_read_credentials
	write_credentials   fn (&Resource, &string, &string, &[]u8) !           = missing_write_credentials
	delete_credentials  fn (&Resource, &string) !                           = missing_delete_credentials
	request_device_code fn (&Resource, &Configuration) !DeviceFlow          = missing_device_code
	poll_access_token   fn (&Resource, &Configuration, &DeviceFlow) !string = missing_poll
	enqueue_auth        fn (AuthJob) !Resource                    = missing_enqueue
	send                fn (&Resource, HttpRequest) !HttpResponse = missing_send
	read_body           fn (&Resource) ![]u8                      = missing_body
	read_line           fn (&Resource) !ReadLine                  = missing_line
	decode_anthropic    fn (&string) !ExternalEvent               = missing_anthropic
	response_stream     fn (&Resource, &string, &string, chatcompletion.JsonValue, bool, ChatLocation) !ExternalStream = missing_responses
	set_global          fn (arc.Arc[copilotchat.ChatCell])   = missing_set_global
	get_global          fn () ?arc.Arc[copilotchat.ChatCell] = absent_global
}

fn absent_env(_ &string) ?string { return none }

fn unknown_version() string { return 'unknown' }

fn ignore_log(_ LogLevel, _ &string) {}

fn missing_read_credentials(_ &Resource, _ &string) !Credential {
	return error('native credentials reader is not installed')
}

fn missing_write_credentials(_ &Resource, _ &string, _ &string, _ &[]u8) ! {
	return error('native credentials writer is not installed')
}

fn missing_delete_credentials(_ &Resource, _ &string) ! {
	return error('native credentials deletion is not installed')
}

fn missing_device_code(_ &Resource, _ &Configuration) !DeviceFlow {
	return error('native OAuth device-code adapter is not installed')
}

fn missing_poll(_ &Resource, _ &Configuration, _ &DeviceFlow) !string {
	return error('native OAuth polling adapter is not installed')
}

fn missing_enqueue(job AuthJob) !Resource {
	drop_owned(job)
	return error('native auth scheduler is not installed')
}

fn missing_send(_ &Resource, request HttpRequest) !HttpResponse {
	drop_owned(request)
	return error('native HTTP transport is not installed')
}

fn missing_body(_ &Resource) ![]u8 { return error('native HTTP body reader is not installed') }

fn missing_line(_ &Resource) !ReadLine { return error('native HTTP line reader is not installed') }

fn missing_anthropic(_ &string) !ExternalEvent {
	return error('native Anthropic event decoder is not installed')
}

fn missing_responses(_ &Resource, _ &string, _ &string, request chatcompletion.JsonValue, _ bool, _ ChatLocation) !ExternalStream {
	drop_owned(request)
	return error('native responses stream adapter is not installed')
}

fn missing_set_global(owner arc.Arc[copilotchat.ChatCell]) { drop_owned(owner) }

fn absent_global() ?arc.Arc[copilotchat.ChatCell] { return none }
