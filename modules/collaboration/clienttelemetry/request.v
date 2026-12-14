// SPDX-License-Identifier: GPL-3.0-or-later
module clienttelemetry

import encoding.utf8
import json2
import modules.foundation.utiljson

struct RawBatch {
	events string @[raw]
}

fn optional_text(fields &map[string]json2.Any, key string) ?string {
	value := fields[key] or { return none }
	if value is json2.Null { return none }
	if value is string { return value.clone() }
	return none
}

pub fn parse_event_request(bytes &[]u8) !EventRequestBody {
	if !utf8.validate(bytes.data, bytes.len) { return error('invalid UTF-8') }
	text := bytes.bytestr()
	fields := json2.decode[map[string]json2.Any](text, strict: true)!
	known := ['system_id', 'installation_id', 'session_id', 'metrics_id', 'is_staff',
		'app_version', 'os_name', 'os_version', 'desktop_environment', 'architecture',
		'release_channel', 'events']
	utiljson.reject_duplicate_fields(&text, &known)!
	for key in ['system_id', 'installation_id', 'session_id', 'metrics_id', 'os_version',
		'desktop_environment', 'release_channel'] {
		if item := fields[key] {
			if item !is string && item !is json2.Null { return error('invalid ' + key) }
		}
	}
	mut staff := ?bool(none)
	if value := fields['is_staff'] {
		if value is bool { staff = value }
		else if value !is json2.Null { return error('invalid is_staff') }
	}
	validate_events(&fields)!
	// Preserve number tokens and duplicate keys for the individual event parser.
	// The batch is already validated as an array of objects.
	raw := json2.decode[RawBatch](text, strict: true)!.events
	mut events := []EventWrapper{}
	mut depth := 0
	mut event_start := 0
	mut quoted := false
	for i := 0; i < raw.len; i++ {
		if quoted && raw[i] == `\\` { i++; continue }
		if raw[i] == `"` { quoted = !quoted; continue }
		if quoted { continue }
		if raw[i] == `{` {
			if depth == 0 { event_start = i }
			depth++
		} else if raw[i] == `}` {
			depth--
			if depth == 0 {
				event := raw[event_start..i + 1]
				events << parse_event_wrapper(&event)!
			}
		}
	}
	return EventRequestBody{
		system_id: optional_text(&fields, 'system_id')
		installation_id: optional_text(&fields, 'installation_id')
		session_id: optional_text(&fields, 'session_id')
		metrics_id: optional_text(&fields, 'metrics_id')
		is_staff: staff
		app_version: optional_text(&fields, 'app_version') or { return error('missing app_version') }
		os_name: optional_text(&fields, 'os_name') or { return error('missing os_name') }
		os_version: optional_text(&fields, 'os_version')
		desktop_environment: optional_text(&fields, 'desktop_environment')
		architecture: optional_text(&fields, 'architecture') or { return error('missing architecture') }
		release_channel: optional_text(&fields, 'release_channel')
		events: events
	}
}

fn validate_events(fields &map[string]json2.Any) ! {
	items := fields['events'] or { return error('missing events') }
	if items !is []json2.Any { return error('invalid events') }
	for item in items {
		if item !is map[string]json2.Any { return error('invalid event') }
	}
}
