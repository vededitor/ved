module watcherdiagnostics

// Preserve the source serde representation: u128 values are JSON numbers and
// Arc events serialize as their payloads, rather than V's two-limb structure.
fn quoted(value &string) string {
	hex := '0123456789abcdef'
	mut out := '"'
	for ch in value.bytes() {
		match ch {
			`"` { out += '\\"' }
			`\\` { out += '\\\\' }
			`\n` { out += '\\n' }
			`\r` { out += '\\r' }
			`\t` { out += '\\t' }
			8 { out += '\\b' }
			12 { out += '\\f' }
			else {
				if ch < 32 { out += '\\u00' + hex[ch >> 4].ascii_str() + hex[ch & 15].ascii_str() }
				else { out += ch.ascii_str() }
			}
		}
	}
	return out + '"'
}
fn backend_json(backend OsWatcherKind) string { return if backend == .native { '"Native"'.to_owned() } else { '"Poll"'.to_owned() } }
pub fn event_json(event &WatchDiagnosticEvent) string {
	mut paths := []string{}
	for path in event.paths { paths << quoted(&path) }
	kind := if value := event.event_kind { quoted(&value) } else { 'null'.to_owned() }
	return '{"timestamp_unix_millis":${event.timestamp_unix_millis.str()},"backend":${backend_json(event.backend)},"operation":${quoted(&event.operation)},"event_kind":${kind},"paths":[${paths.join(',')}],"detail":${quoted(&event.detail)},"rescan":${event.rescan}}'
}
pub fn snapshot_json(snapshot &WatchSnapshot) string {
	mut watchers := []string{}
	for watcher in snapshot.watchers {
		mut roots := []string{}
		for root in watcher.roots { roots << '{"path":${quoted(&root.path)},"registrations":${root.registrations}}' }
		cooldown := if value := watcher.cooldown_remaining_millis { value.str() } else { 'null'.to_owned() }
		watchers << '{"backend":${backend_json(watcher.backend)},"recursive":${watcher.recursive},"roots":[${roots.join(',')}],"cooldown_remaining_millis":${cooldown}}'
	}
	mut events := []string{}
	for event in snapshot.events { events << event_json(event.get()) }
	return '{"started_at_unix_millis":${snapshot.started_at_unix_millis.str()},"captured_at_unix_millis":${snapshot.captured_at_unix_millis.str()},"capacity":${snapshot.capacity},"dropped_events":${snapshot.dropped_events},"watchers":[${watchers.join(',')}],"events":[${events.join(',')}]}'
}
