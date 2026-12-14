// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/collab/src/api/events.rs at 1ee5d079.
module collabeventsapi

import modules.collaboration.clienttelemetry
import modules.collaboration.collabserver
import encoding.hex
import json2
import rand
import time

pub enum Handler { events panic_report }
pub struct Route {
pub:
	path string
	method string = 'POST'
	handler Handler
}

pub fn router() []Route {
	return [
		Route{path: '/telemetry/events', handler: .events},
		Route{path: '/telemetry/crashes', handler: .panic_report},
		Route{path: '/telemetry/panics', handler: .panic_report},
		Route{path: '/telemetry/hangs', handler: .panic_report},
	]
}

pub struct ZedChecksumHeader {
pub:
	bytes []u8
}

pub fn name() string { return 'x-zed-checksum' }

pub fn decode(values &[]string) !ZedChecksumHeader {
	if values.len == 0 { return collabserver.http(400, 'missing checksum') }
	value := (*values)[0]
	if value.len % 2 != 0 || value.starts_with('0x') || value.starts_with('0X') {
		return collabserver.http(400, 'invalid checksum')
	}
	bytes := hex.decode(value) or { return collabserver.http(400, 'invalid checksum') }
	return ZedChecksumHeader{bytes}
}

pub fn (_ &ZedChecksumHeader) encode() !string {
	return error('x-zed-checksum is a receive-only header')
}

pub fn post_panic() int {
	// as of v0.201.x crash/panic reporting is now done via Sentry.
	// The endpoint returns OK to avoid spurious errors for old clients.
	return 200
}

pub struct Record {
pub:
	partition_key string
	data []u8
}

pub interface Host {
mut:
	put_records(client &collabserver.Resource, stream &string, records []Record) !
	put_record(client &collabserver.Resource, stream &string, record Record) !
	log_error(message string)
}

pub fn post_events(app &collabserver.AppState, checksum &ZedChecksumHeader, country ?string,
	body &[]u8, mut host Host) !int {
	expected := calculate_json_checksum(&app.config, body) or {
		return collabserver.http(500, 'events not enabled')
	}
	request := clienttelemetry.parse_event_request(body) or {
		host.log_error("can't parse event json: ${err.msg()}")
		return collabserver.from_json_error(err.msg(), err.msg())
	}
	if request.events.len == 0 { return collabserver.http(400, 'no events') }
	if app.kinesis_client.len == 0 { return 200 }
	stream := app.config.kinesis_stream or { return 200 }
	first := time.utc().unix_milli() - request.events.last().milliseconds_since_first_event
	mut records := []Record{}
	for row in for_snowflake(&request, first, country, checksum.bytes == expected) {
		records << Record{partition_key: text_or_empty(request.system_id), data: row.bytes()}
	}
	host.put_records(app.kinesis_client[0].get(), &stream, records) or { host.log_error(err.msg()) }
	return 200
}

pub fn calculate_json_checksum(config &collabserver.Config, body &[]u8) ?[]u8 {
	seed := config.zed_client_checksum_seed or { return none }
	digest := clienttelemetry.calculate_json_checksum(body, seed.bytes()) or { return none }
	return hex.decode(digest) or { return none }
}

fn text_or_empty(value &?string) string {
	if item := *value { return item.clone() }
	return ''
}

fn json_text(value &?string) json2.Any {
	if item := *value { return json2.Any(item.clone()) }
	return json2.Any(json2.null)
}

fn copy_id(value &?string) ?string {
	if item := *value { return item.clone() }
	return none
}

fn for_snowflake(body &clienttelemetry.EventRequestBody, first i64, country ?string,
	matched bool) []SnowflakeRow {
	mut rows := []SnowflakeRow{cap: body.events.len}
	for event in body.events {
		mut props := event.event_properties.clone()
		props['app_version'] = body.app_version.clone()
		props['os_name'] = body.os_name.clone()
		props['os_version'] = json_text(body.os_version)
		if desktop := body.desktop_environment { props['desktop_environment'] = desktop.clone() }
		props['architecture'] = body.architecture.clone()
		props['release_channel'] = json_text(body.release_channel)
		props['signed_in'] = event.signed_in
		props['checksum_matched'] = matched
		if country != none { props['country'] = country.clone() }

		// NOTE: most amplitude user properties are read out of our event_properties
		// dictionary. See https://app.amplitude.com/data/zed/Zed/sources/detail/production/falcon%3A159998
		// for how that is configured.
		rows << make_row(first + event.milliseconds_since_first_event, event.event_type.clone(),
			copy_id(body.metrics_id), body.is_staff, copy_id(body.system_id), json2.Any(props))
	}
	return rows
}

pub struct SnowflakeRow implements Owned {
pub:
	time string
	user_id ?string @[json_null]
	device_id ?string @[json_null]
	event_type string
	event_properties json2.Any
	user_properties json2.Any
	insert_id string
}

fn make_row(timestamp i64, event_type string, metrics_id ?string, staff ?bool,
	system_id ?string, properties json2.Any) SnowflakeRow {
	mut user := json2.Any(json2.null)
	if staff != none { user = json2.Any({'is_staff': json2.Any(staff)}) }
	return SnowflakeRow{
		time: time.unix_milli(timestamp).format_rfc3339()
		user_id: metrics_id
		device_id: system_id
		event_type: event_type
		event_properties: properties
		user_properties: user
		insert_id: rand.uuid_v4()
	}
}

pub fn new(event_type string, metrics_id ?string, is_staff bool, system_id ?string,
	properties json2.Any) SnowflakeRow {
	return make_row(time.utc().unix_milli(), event_type, metrics_id, is_staff, system_id, properties)
}

fn (row &SnowflakeRow) bytes() []u8 {
	return json2.encode(*row).bytes()
}

pub fn (row SnowflakeRow) write(app &collabserver.AppState, mut host Host) ! {
	if app.kinesis_client.len == 0 { return }
	stream := app.config.kinesis_stream or { return }
	host.put_record(app.kinesis_client[0].get(), &stream, Record{
		partition_key: text_or_empty(row.user_id)
		data: row.bytes()
	})!
}
