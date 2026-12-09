// vtest vflags: -ownership
module linuxpower

struct FakeConnection {
mut:
	next_id u64
	step int
	resources []u64
	released []u64
	subscriptions int
	queries int
}

fn (mut c FakeConnection) allocate() u64 {
	c.next_id++
	c.resources << c.next_id
	return c.next_id
}
fn (mut c FakeConnection) proxy(service &Service, cache bool) !u64 {
	assert !cache
	assert service.name == if c.next_id == 0 { 'org.freedesktop.UPower.PowerProfiles' } else { 'net.hadess.PowerProfiles' }
	return c.allocate()
}
fn (mut c FakeConnection) properties_proxy(service &Service) !u64 { return c.allocate() }
fn (mut c FakeConnection) properties_changed(id u64) !u64 { c.subscriptions++; return c.allocate() }
fn (mut c FakeConnection) owner_changed(id u64) !u64 { c.subscriptions++; return c.allocate() }
fn (mut c FakeConnection) active_profile(id u64) !string {
	assert c.subscriptions == 4
	c.queries++
	if c.step == 0 { return error('service unavailable') }
	if c.step in [1, 2] { return 'balanced' }
	if c.step == 3 {
		if id == 1 { return error('modern service restarted') }
		return 'performance'
	}
	return if id == 1 { 'custom' } else { 'performance' }
}
fn (mut c FakeConnection) next_change(streams &[]u64) !bool {
	assert streams.len == 4
	c.step++
	return c.step < 5
}
fn (mut c FakeConnection) release(id u64) { c.released << id }
fn (mut c FakeConnection) debug_query_error(id u64, text &string) {}

struct CaptureObserver {
mut:
	values []PowerMode
	fail_on_balanced bool
}
fn (mut observer CaptureObserver) on_change(mode PowerMode) ! {
	observer.values << mode
	if observer.fail_on_balanced && mode == .balanced { return error('observer stopped') }
}

fn test_monitor_preference_change_deduplication_and_closed_streams() {
	mut connection := FakeConnection{}
	mut observer := CaptureObserver{}
	monitor_power_mode(mut connection, mut observer) or {
		assert err.msg() == 'power profile notification streams closed'
	}
	assert observer.values == [.unknown, .balanced, .high_power, .unknown, .unknown]
	assert connection.queries == 7
	assert connection.released == [u64(8), 7, 6, 5, 4, 3, 2, 1]
}

fn test_callback_failure_stops_monitor_and_releases_resources() {
	mut connection := FakeConnection{}
	mut observer := CaptureObserver{fail_on_balanced: true}
	monitor_power_mode(mut connection, mut observer) or { assert err.msg() == 'observer stopped' }
	assert observer.values == [.unknown, .balanced]
	assert connection.step == 1
	assert connection.released.len == 8
	mut missing := MissingConnection{}
	mut unused := CaptureObserver{}
	monitor_power_mode(mut missing, mut unused) or { assert err.msg().contains('missing D-Bus') }
	assert unused.values.len == 0
}

fn test_profile_mapping_preserves_unknown() {
	for name, expected in {'power-saver': PowerMode.low_power, 'balanced': .balanced, 'performance': .high_power, 'custom': .unknown, '': .unknown} {
		assert power_mode(&name) == expected
	}
}
