// SPDX-License-Identifier: GPL-3.0-or-later
// Exact telemetry_events wire shapes and the imported event_coalescer behavior.
module clienttelemetry

import json2
import encoding.utf8
import math
import strconv

// A number-aware intermediate tree preserves serde_json's integer precision.
// json2.Any alone selects f64 even for integer tokens.
struct WireNumber {
mut:
	number json2.Any
	raw    string
}

fn (mut number WireNumber) from_json_number(raw string) ! {
	number.raw = raw.clone()
	if !raw.contains_any('.eE') {
		if raw.starts_with('-') {
			if signed := strconv.parse_int(raw, 10, 64) {
				number.number = json2.Any(signed)
				return
			}
		} else {
			if unsigned := strconv.parse_uint(raw, 10, 64) {
				number.number = json2.Any(unsigned)
				return
			}
		}
	}
	floating := strconv.atof64(raw, allow_extra_chars: false)!
	if math.is_inf(floating, 0) || math.is_nan(floating) {
		return error('number outside finite JSON range')
	}
	number.number = json2.Any(floating)
}

type WireValue = []WireValue | bool | WireNumber | map[string]WireValue | string | json2.Null

struct WireEvent {
	event_type       string
	event_properties map[string]WireValue
}

struct WireWrapper {
	signed_in                      bool
	milliseconds_since_first_event WireNumber
	event_type                     string
	event_properties               map[string]WireValue
}

fn wire_value(value WireValue) json2.Any {
	return match value {
		WireNumber { value.number }
		[]WireValue { wire_array(value) }
		map[string]WireValue { json2.Any(wire_properties(value)) }
		string { json2.Any(value.clone()) }
		bool { json2.Any(value) }
		json2.Null { json2.Any(json2.null) }
	}
}

fn wire_array(values []WireValue) json2.Any {
	mut output := []json2.Any{}
	for item in values { output << wire_value(item) }
	return json2.Any(output)
}

fn wire_properties(properties map[string]WireValue) map[string]json2.Any {
	mut output := map[string]json2.Any{}
	for key, value in properties { output[key.clone()] = wire_value(value) }
	return output
}

pub fn (event &FlexibleEvent) clone() FlexibleEvent {
	text := json2.encode(event)
	return parse_flexible_event(&text) or { panic(err) }
}

pub fn (event &EventWrapper) clone() EventWrapper {
	text := json2.encode(event)
	return parse_event_wrapper(&text) or { panic(err) }
}

pub fn parse_flexible_event(text &string) !FlexibleEvent {
	object := json2.decode[map[string]json2.Any](*text, strict: true)!
	known := ['event_type', 'event_properties']
	reject_duplicate_fields(text, &known)!
	event_type := object['event_type'] or { return error('missing event_type') }
	properties := object['event_properties'] or { return error('missing event_properties') }
	if event_type !is string || properties !is map[string]json2.Any {
		return error('invalid FlexibleEvent fields')
	}
	wire := json2.decode[WireEvent](*text, strict: true)!
	return FlexibleEvent{ event_type: wire.event_type.clone(), event_properties: wire_properties(wire.event_properties) }
}

pub fn parse_event_wrapper(text &string) !EventWrapper {
	object := json2.decode[map[string]json2.Any](*text, strict: true)!
	known := ['signed_in', 'milliseconds_since_first_event', 'type', 'event_type', 'event_properties']
	reject_duplicate_fields(text, &known)!
	has_milliseconds := 'milliseconds_since_first_event' in object
	kind := object['type'] or { return error('missing type') }
	signed_in := object['signed_in'] or { return error('missing signed_in') }
	if !has_milliseconds || kind.str() != 'Flexible' || signed_in !is bool {
		return error('invalid EventWrapper fields')
	}
	_ = parse_flexible_event(text)!
	wire := json2.decode[WireWrapper](*text, strict: true)!
	if wire.milliseconds_since_first_event.raw.contains_any('.eE') {
		return error('event milliseconds must be an i64 integer')
	}
	milliseconds := strconv.parse_int(wire.milliseconds_since_first_event.raw, 10, 64)!
	return EventWrapper{ signed_in: wire.signed_in, milliseconds_since_first_event: milliseconds, event_type: wire.event_type.clone(), event_properties: wire_properties(wire.event_properties) }
}

// Scan only the already-validated root object. Serde rejects duplicate struct
// fields but accepts repeated keys inside an event's arbitrary property maps.
fn reject_duplicate_fields(text &string, known &[]string) ! {
	mut seen := map[string]bool{}
	mut depth := 0
	mut cursor := 0
	for cursor < text.len {
		character := (*text)[cursor]
		if character == `"` {
			key_start := cursor
			cursor++
			for cursor < text.len {
				if (*text)[cursor] == `\\` {
					cursor += 2
					continue
				}
				if (*text)[cursor] == `"` {
					cursor++
					break
				}
				cursor++
			}
			if depth == 1 {
				mut after := cursor
				for after < text.len && (*text)[after] in [` `, `\t`, `\n`, `\r`] { after++ }
				if after < text.len && (*text)[after] == `:` {
					key := json2.decode[string]((*text)[key_start..cursor].clone(), strict: true)!
					if key in *known {
						if key in seen { return error('duplicate field `${key}`') }
						seen[key] = true
					}
				}
			}
			continue
		}
		if character in [`{`, `[`] { depth++ }
		if character in [`}`, `]`] { depth-- }
		cursor++
	}
}

fn optional_string_json(value ?string) string {
	if value != none { return json2.encode(value.clone()) }
	return 'null'
}

pub fn (body &EventRequestBody) to_json() string {
	mut fields := []string{}
	fields << '"system_id":' + optional_string_json(body.system_id)
	fields << '"installation_id":' + optional_string_json(body.installation_id)
	fields << '"session_id":' + optional_string_json(body.session_id)
	fields << '"metrics_id":' + optional_string_json(body.metrics_id)
	if body.is_staff != none { fields << '"is_staff":${body.is_staff}' }
	fields << '"app_version":' + json2.encode(body.app_version.clone())
	fields << '"os_name":' + json2.encode(body.os_name.clone())
	fields << '"os_version":' + optional_string_json(body.os_version)
	if body.desktop_environment != none {
		fields << '"desktop_environment":' + json2.encode(body.desktop_environment.clone())
	}
	fields << '"architecture":' + json2.encode(body.architecture.clone())
	fields << '"release_channel":' + optional_string_json(body.release_channel)
	fields << '"events":' + json2.encode(body.events)
	return '{' + fields.join(',') + '}'
}

pub fn parse_history(content &[]u8) !HistoricalEvents {
	max_log_read := 5 * 1024 * 1024
	mut start_offset := 0
	if content.len > max_log_read {
		skip := content.len - max_log_read
		start_offset = skip
		for i in skip .. content.len {
			if (*content)[i] == `\n` {
				start_offset = i + 1
				break
			}
		}
	}
	bytes := (*content)[start_offset..].clone()
	if !utf8.validate(bytes.data, bytes.len) {
		return error('telemetry log file contains invalid UTF-8')
	}
	text := bytes.bytestr()
	mut events := []EventWrapper{}
	mut failures := 0
	for source_line in text.split('\n') {
		line := if source_line.ends_with('\r') {
			source_line[..source_line.len - 1]
		} else {
			source_line.clone()
		}
		if line.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000').len == 0 {
			continue
		}
		event := parse_event_wrapper(&line) or {
			failures++
			continue
		}
		events << event
	}
	return HistoricalEvents{ events: events, parse_error_count: failures }
}

struct PeriodData {
	environment string
	start       i64
	end         ?i64
}

pub struct EditPeriod {
pub:
	start       i64
	end         i64
	environment string
}

struct EventCoalescer {
mut:
	state []PeriodData
}

fn (mut coalescer EventCoalescer) log_event(environment &string, now i64) ?EditPeriod {
	if coalescer.state.len == 0 {
		coalescer.state << PeriodData{ environment: environment.clone(), start: now }
		return none
	}
	previous_start := coalescer.state[0].start
	previous_end := coalescer.state[0].end
	previous_environment := coalescer.state[0].environment.clone()
	period_end := previous_end or { previous_start + 1000000 }
	within_timeout := now <= period_end || u64(now) - u64(period_end) < 20000000000
	same := previous_environment == *environment
	if !within_timeout || !same {
		result := EditPeriod{
			start:       previous_start
			end:         if within_timeout {
				now
			} else {
				period_end
			}
			environment: previous_environment.clone()
		}
		coalescer.state = [PeriodData{ environment: environment.clone(), start: now }]
		return result
	}
	coalescer.state = [PeriodData{ environment: environment.clone(), start: previous_start, end: now }]
	return none
}
