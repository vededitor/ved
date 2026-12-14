// SPDX-License-Identifier: GPL-3.0-or-later
module collabeventsapi

import modules.collaboration.clienttelemetry
import modules.collaboration.collabserver
import json2
import sync.arc

fn release(_ u64) {}

fn app_state(seed ?string, stream ?string, connected bool) collabserver.AppState {
	resource := arc.new(collabserver.Resource{kind: 'test', release: release})
	mut clients := []arc.Arc[collabserver.Resource]{}
	if connected { clients << resource.clone() }
	return collabserver.AppState{
		db: resource.clone()
		executor: resource.clone()
		user_service: resource.clone()
		kinesis_client: clients
		config: collabserver.Config{
			zed_environment: arc.new('test'.to_owned())
			zed_client_checksum_seed: seed
			kinesis_stream: stream
		}
	}
}

struct Sink {
mut:
	rows []Record
	errors []string
	fail bool
}

fn (mut sink Sink) put_records(client &collabserver.Resource, stream &string, records []Record) ! {
	assert client.kind == 'test' && *stream == 'events'
	if sink.fail { return error('offline') }
	sink.rows = records
}

fn (mut sink Sink) put_record(client &collabserver.Resource, stream &string, record Record) ! {
	sink.put_records(client, stream, [record])!
}

fn (mut sink Sink) log_error(message string) { sink.errors << message }

const batch = '{"app_version":"1.2.3","os_name":"Linux","architecture":"arm64","desktop_environment":"X","os_version":"6.0","release_channel":"dev","system_id":"device","metrics_id":"user","is_staff":false,"events":[{"type":"Flexible","event_type":"open","event_properties":{"app_version":"stale","nested":{"text":"}","large":9007199254740993}},"signed_in":true,"milliseconds_since_first_event":0},{"type":"Flexible","event_type":"close","event_properties":{},"signed_in":false,"milliseconds_since_first_event":1250}]}'

fn test_routes_and_header() {
	routes := router()
	assert routes.len == 4
	for i, path in ['events', 'crashes', 'panics', 'hangs'] {
		assert routes[i].path == '/telemetry/' + path && routes[i].method == 'POST'
		assert (routes[i].handler == .events) == (i == 0)
	}
	assert post_panic() == 200
	assert name() == 'x-zed-checksum'
	header := decode(&['aB00', 'ignored'])!
	assert header.bytes == [u8(171), 0]
	for invalid in [ []string{}, ['a'], ['0x11'], ['zz'] ] {
		if _ := decode(&invalid) { assert false } else { assert err.code() == 400 }
	}
	if _ := header.encode() { assert false }
	app := app_state('seed', none, false)
	data := '{}'.bytes()
	assert calculate_json_checksum(&app.config, &data)?.hex() == '4791aae418fa49a6e9d3c86938e88f34318b4a8e213f287c4adbf1584fe9f291'
}

fn test_rows() {
	data := batch.bytes()
	request := clienttelemetry.parse_event_request(&data)!
	rows := for_snowflake(&request, 1000, 'AT', true)
	assert rows.len == 2
	assert rows[0].time == '1970-01-01T00:00:01.000Z'
	assert rows[1].time == '1970-01-01T00:00:02.250Z'
	assert rows[0].insert_id != rows[1].insert_id
	assert rows[0].insert_id.len == 36 && rows[0].insert_id[14] == `4`
	text := rows[0].bytes().bytestr()
	for field in ['"user_id":"user"', '"device_id":"device"', '"event_type":"open"',
		'"app_version":"1.2.3"', '"os_version":"6.0"', '"release_channel":"dev"',
		'"desktop_environment":"X"', '"country":"AT"', '"checksum_matched":true',
		'"signed_in":true', '"is_staff":false', '"large":9007199254740993'] {
		assert text.contains(field), text
	}
	assert rows[1].bytes().bytestr().contains('"signed_in":false')
}

fn test_batch_and_single_delivery() {
	app := app_state('seed', 'events', true)
	data := batch.bytes()
	mut sink := Sink{}
	assert post_events(&app, &ZedChecksumHeader{}, none, &data, mut sink)! == 200
	assert sink.rows.len == 2
	assert sink.rows[0].partition_key == 'device'
	assert sink.rows[0].data.bytestr().contains('"checksum_matched":false')
	new('single', 'user', true, 'device', json2.Any(5)).write(&app, mut sink)!
	assert sink.rows.len == 1 && sink.rows[0].partition_key == 'user'
	sink.fail = true
	assert post_events(&app, &ZedChecksumHeader{}, none, &data, mut sink)! == 200
	assert sink.errors == ['offline']
	new('single', none, false, none, json2.Any(5)).write(&app, mut sink) or {
		assert err.msg() == 'offline'
		return
	}
	assert false
}

fn test_request_errors_and_disabled_delivery() {
	mut sink := Sink{}
	disabled := app_state(none, none, false)
	data := batch.bytes()
	if _ := post_events(&disabled, &ZedChecksumHeader{}, none, &data, mut sink) {
		assert false
	} else {
		assert err.code() == 500 && err.msg().contains('events not enabled')
	}
	app := app_state('seed', none, true)
	empty := '{"app_version":"1","os_name":"Linux","architecture":"x","events":[]}'.bytes()
	if _ := post_events(&app, &ZedChecksumHeader{}, none, &empty, mut sink) {
		assert false
	} else {
		assert err.code() == 400 && err.msg().contains('no events')
	}
	for invalid in ['{', '{}', batch.replace('"device"', 'false'),
		batch.replace('"open"', '"open","event_type":"dup"'),
		batch.replace('"Linux"', '"Linux","os_name":"dup"'),
		batch.replace('1250', '1.5'), batch.replace('"Flexible"', '"Unknown"')] {
		body := invalid.bytes()
		if _ := post_events(&app, &ZedChecksumHeader{}, none, &body, mut sink) {
			assert false, invalid
		} else { assert err.code() == 500 }
	}
	assert sink.errors.len == 7
	assert post_events(&app, &ZedChecksumHeader{}, none, &data, mut sink)! == 200
	offline := app_state('seed', 'events', false)
	assert post_events(&offline, &ZedChecksumHeader{}, none, &data, mut sink)! == 200
	new('skip', none, false, none, json2.Any(false)).write(&offline, mut sink)!
	assert sink.rows.len == 0
}

fn test_client_roundtrip_without_identifiers() {
	request := clienttelemetry.EventRequestBody{
		app_version: '1.0.0'
		os_name: 'Linux'
		architecture: 'x86_64'
		events: [clienttelemetry.EventWrapper{event_type: 'launch'}]
	}
	body := request.to_json().bytes()
	digest := clienttelemetry.calculate_json_checksum(&body, 'seed'.bytes())?
	header := decode(&[digest])!
	app := app_state('seed', 'events', true)
	mut sink := Sink{}
	assert post_events(&app, &header, none, &body, mut sink)! == 200
	assert sink.rows.len == 1 && sink.rows[0].partition_key == ''
	text := sink.rows[0].data.bytestr()
	assert text.contains('"checksum_matched":true')
	assert text.contains('"user_id":null') && text.contains('"device_id":null')
	assert text.contains('"user_properties":null')
	assert !text.contains('"country"') && !text.contains('"desktop_environment"')
}
