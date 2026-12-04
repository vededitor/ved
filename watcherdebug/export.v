// SPDX-License-Identifier: GPL-3.0-or-later
module watcherdebug

// JSON emits u128 timestamps as decimal numbers, as serde_json does. Encoding
// them through V's ordinary struct encoder would turn them into {lo,hi} objects.
fn quoted(text &string) string {
	hex := '0123456789abcdef'
	mut result := '"'
	for byte in text.bytes() {
		match byte {
			`"` { result += '\\"' }
			`\\` { result += '\\\\' }
			`\n` { result += '\\n' }
			`\r` { result += '\\r' }
			`\t` { result += '\\t' }
			8 { result += '\\b' }
			12 { result += '\\f' }
			else {
				if byte < 32 { result += '\\u00' + hex[int(byte >> 4)].ascii_str() + hex[int(byte & 15)].ascii_str() }
				else { result += byte.ascii_str() }
			}
		}
	}
	return result + '"'
}
fn quoted_value(value string) string { return quoted(&value) }
fn strings_json(values &[]string) string {
	mut items := []string{}
	for value in *values { items << quoted(&value) }
	return '[' + items.join(',') + ']'
}
fn event_json(event &WatchDiagnosticEvent) string {
	kind := if event.event_kind != none { quoted_value(event.event_kind.clone()) } else { 'null' }
	return '{"timestamp_unix_millis":${event.timestamp_unix_millis.str()},"backend":${quoted_value(event.backend.debug_name())},"operation":${quoted(&event.operation)},"event_kind":${kind},"paths":${strings_json(&event.paths)},"detail":${quoted(&event.detail)},"rescan":${event.rescan}}'
}
fn snapshot_json(snapshot &WatchSnapshot) string {
	mut watchers := []string{}
	for watcher in snapshot.watchers {
		mut roots := []string{}
		for root in watcher.roots { roots << '{"path":${quoted(&root.path)},"registrations":${root.registrations}}' }
		cooldown := if watcher.cooldown_remaining_millis != none { watcher.cooldown_remaining_millis.str() } else { 'null' }
		watchers << '{"backend":${quoted_value(watcher.backend.debug_name())},"recursive":${watcher.recursive},"roots":[${roots.join(',')}],"cooldown_remaining_millis":${cooldown}}'
	}
	mut events := []string{}
	for event in snapshot.events { events << event_json(event.get()) }
	return '{"started_at_unix_millis":${snapshot.started_at_unix_millis.str()},"captured_at_unix_millis":${snapshot.captured_at_unix_millis.str()},"capacity":${snapshot.capacity},"dropped_events":${snapshot.dropped_events},"watchers":[${watchers.join(',')}],"events":[${events.join(',')}]}'
}
pub fn (export &Export) to_json() string {
	mut exclusions := []string{}
	for worktree in export.worktree_scan_exclusions { exclusions << '{"root":${quoted(&worktree.root)},"file_scan_exclusions":${strings_json(&worktree.file_scan_exclusions)}}' }
	raw := '{"zed_version":${quoted(&export.zed_version)},"os_name":${quoted(&export.os_name)},"os_version":${quoted(&export.os_version)},"watcher":${snapshot_json(&export.watcher)},"worktree_scan_exclusions":[${exclusions.join(',')}],"exclusion_scope":${quoted(&export.exclusion_scope)}}'
	return pretty_json(&raw)
}
fn pretty_json(raw &string) string {
	mut out := ''
	mut depth := 0
	mut in_string := false
	mut escaped := false
	bytes := raw.bytes()
	for index, byte in bytes {
		if in_string {
			out += byte.ascii_str()
			if escaped { escaped = false }
			else if byte == `\\` { escaped = true }
			else if byte == `"` { in_string = false }
			continue
		}
		match byte {
			`"` { in_string=true; out += '"' }
			`{`, `[` {
				out += byte.ascii_str()
				depth++
				if index + 1 < bytes.len && bytes[index + 1] !in [u8(`}`), `]`] { out += '\n' + '  '.repeat(depth) }
			}
			`}`, `]` {
				depth--
				if index > 0 && bytes[index - 1] !in [u8(`{`), `[`] { out += '\n' + '  '.repeat(depth) }
				out += byte.ascii_str()
			}
			`,` { out += ',\n' + '  '.repeat(depth) }
			`:` { out += ': ' }
			else { out += byte.ascii_str() }
		}
	}
	return out
}
