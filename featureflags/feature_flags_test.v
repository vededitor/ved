// vtest vflags: -ownership
module featureflags

struct FakeApp {
mut:
	present bool
	enabled bool
	staff bool
	received bool
	default_enabled bool
	observers []Observer
	deferred []DeferredCall
	values []int
	ready []bool
	enabled_calls int
	notifications []u64
	updated_flags []string
}

fn (app &FakeApp) store_exists() bool { return app.present }
fn (app &FakeApp) store_has_flag(flag &FeatureFlag) !bool { return app.enabled }
fn (app &FakeApp) store_try_flag_value(flag &FeatureFlag) !ValueResult {
	if !app.enabled { return ValueResult{} }
	return ValueResult{value: flag.on_variant()}
}
fn (app &FakeApp) store_is_staff() !bool { return app.staff }
fn (app &FakeApp) store_overrides_enabled() !bool { return app.staff }
fn (app &FakeApp) store_server_flags_received() !bool { return app.received }
fn (app &FakeApp) store_has_flag_default(flag &FeatureFlag) bool { return app.default_enabled }
fn (mut app FakeApp) store_update_flags(staff bool, flags []string) ! {
	app.present = true; app.staff = staff; app.received = true; app.updated_flags = flags
}
fn (mut app FakeApp) store_set_staff(staff bool) ! { app.present = true; app.staff = staff }
fn (mut app FakeApp) observe_global(observer Observer) ! { app.observers << observer }
fn (mut app FakeApp) defer_in(call DeferredCall) ! { app.deferred << call }
fn (mut app FakeApp) notify_view(view u64) ! { app.notifications << view }

fn deliver(mut app FakeApp) ! {
	mut pending := []Observer{}
	for app.observers.len > 0 { pending << app.observers.pop() }
	pending.reverse_in_place()
	for pending.len > 0 {
		mut observer := pending.pop()
		observer.notify(mut app)!
		app.observers << observer
	}
}

fn record_value(value FeatureFlagValue, view u64, window u64, mut app App) ! {
	if mut app is FakeApp { app.values << value.value_tag }
}
fn record_ready(event OnFlagsReady, mut app App) ! {
	if mut app is FakeApp { app.ready << event.is_staff }
}
fn record_enabled(view u64, window u64, mut app App) ! {
	if mut app is FakeApp { app.enabled_calls++ }
}

fn test_presence_defaults_and_app_fallbacks() {
	assert presence_all_variants() == [PresenceFlag.on, .off]
	assert PresenceFlag.on.deref() && !PresenceFlag.off.deref()
	wire := 'arbitrary server value'
	assert (presence_from_wire(&wire) or { PresenceFlag.off }) == PresenceFlag.on
	flag := presence_flag('sample')
	mut app := FakeApp{default_enabled: true}
	assert has_flag(&app, &flag)!
	assert flag_value(&app, &flag)!.value_tag == int(PresenceFlag.off)
	assert !is_staff(&app)!
	assert !feature_flag_overrides_enabled(&app)!
	update_flags(mut app, true, ['sample'])!
	assert app.updated_flags == ['sample'] && app.received
	assert is_staff(&app)! && feature_flag_overrides_enabled(&app)!
}

fn test_explicit_empty_labels_and_non_unicode_environment() {
	default_label := FeatureFlagValue{override_key: 'custom'}
	empty_label := FeatureFlagValue{override_key: 'custom', label: ''}
	assert default_label.label() == 'custom'
	assert empty_label.label() == ''
	assert PresenceFlag.on.as_value().label() == 'On'
	assert PresenceFlag.off.as_value().label() == 'Off'
	empty := ''
	zero := '0'
	on := '1'
	nonzero := 'false'
	invalid := [u8(0xff)].bytestr()
	assert !environment_disables_staff(&empty)
	assert !environment_disables_staff(&zero)
	assert environment_disables_staff(&on)
	assert environment_disables_staff(&nonzero)
	assert !environment_disables_staff(&invalid)
}

fn test_observers_only_emit_transitions_and_cancel_on_drop() {
	mut app := FakeApp{present: true}
	mut subscription := observe_flag(mut app, presence_flag('sample'), 8, 9, record_value)!
	deliver(mut app)!
	deliver(mut app)!
	assert app.values == [int(PresenceFlag.off)]
	app.enabled = true
	deliver(mut app)!
	deliver(mut app)!
	assert app.values == [int(PresenceFlag.off), int(PresenceFlag.on)]
	subscription.cancel()
	app.enabled = false
	deliver(mut app)!
	assert app.values.len == 2
	watch(mut app, 42)!
	deliver(mut app)!
	assert app.notifications == [u64(42)]
}

fn test_when_enabled_deferral_one_shot_and_ready_events() {
	mut app := FakeApp{present: true, enabled: true}
	when_flag_enabled(mut app, presence_flag('sample'), 1, 2, record_enabled)!
	assert app.enabled_calls == 0 && app.deferred.len == 1
	call := app.deferred.pop()
	call.run(mut app)!
	assert app.enabled_calls == 1
	app.enabled = false
	when_flag_enabled(mut app, presence_flag('sample'), 1, 2, record_enabled)!
	deliver(mut app)!
	assert app.enabled_calls == 1
	app.enabled = true
	deliver(mut app)!
	deliver(mut app)!
	assert app.enabled_calls == 2
	ready_subscription := on_flags_ready(mut app, record_ready)!
	deliver(mut app)!
	assert app.ready.len == 0
	app.received = true; app.staff = true
	deliver(mut app)!
	deliver(mut app)!
	assert app.ready == [true, true]
	assert ready_subscription.is_active()
}
