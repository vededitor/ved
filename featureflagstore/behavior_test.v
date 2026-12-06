module featureflagstore

import sync.arc

fn false_flag() bool { return false }
fn true_flag() bool { return true }
fn demo_type() u64 { return 1 }
fn enum_type() u64 { return 2 }
fn off_value() FeatureFlagValue { return FeatureFlagValue{value_tag:0,override_key:'off'.to_owned(),label:'Off'.to_owned()} }
fn on_value() FeatureFlagValue { return FeatureFlagValue{value_tag:1,override_key:'on'.to_owned(),label:'On'.to_owned()} }
fn presence_values() []FeatureFlagValue { return [off_value(),on_value()] }
fn presence_wire(wire &string) ?FeatureFlagValue { if wire.len == 0 { return none }; return on_value() }
fn low_value() FeatureFlagValue { return FeatureFlagValue{value_tag:0,override_key:'low'.to_owned(),label:'Low'.to_owned()} }
fn high_value() FeatureFlagValue { return FeatureFlagValue{value_tag:1,override_key:'high'.to_owned(),label:'High'.to_owned()} }
fn intensity_values() []FeatureFlagValue { return [low_value(),high_value()] }
fn invalid_wire(_ &string) ?FeatureFlagValue { return none }
fn demo() FeatureFlagDescriptor {
	return FeatureFlagDescriptor{name:'demo'.to_owned(),value_variants:presence_values,on_variant:on_value,default_variant:off_value,enabled_for_all:false_flag,enabled_for_staff:false_flag,type_id:demo_type,from_wire:presence_wire}
}
fn enum_flag(all bool, staff bool) FeatureFlagDescriptor {
	return FeatureFlagDescriptor{name:'intensity'.to_owned(),value_variants:intensity_values,on_variant:low_value,default_variant:low_value,enabled_for_all:if all {true_flag}else{false_flag},enabled_for_staff:if staff {true_flag}else{false_flag},type_id:enum_type,from_wire:invalid_wire}
}

struct TestHost {
mut:
	edits []SettingsEdit
	touches int
	cancellations int
	dropped arc.Atomic[int]
}
struct TestSubscription { host NativeHandle }
fn host_state(handle &NativeHandle) &TestHost { return unsafe { &TestHost(handle.payload()) } }
fn destroy_host(payload voidptr) {
	mut state := unsafe { &TestHost(payload) }
	for state.edits.len > 0 { mut edit := state.edits.pop(); edit.drop() }
	unsafe { state.edits.free() }
	_ = state.dropped.add(1)
	state.dropped.drop()
	unsafe { free(state) }
}
fn destroy_subscription(payload voidptr) {
	mut resource := unsafe { &TestSubscription(payload) }
	mut state := host_state(&resource.host)
	state.cancellations++
	resource.host.drop()
	unsafe { free(resource) }
}
fn native_observe(host &NativeHandle, observer SettingsObserver) Subscription {
	return Subscription{token:native_handle(&TestSubscription{host:host.clone()},destroy_subscription),observer:observer}
}
fn native_update(host &NativeHandle, edit SettingsEdit) {
	mut state := host_state(host)
	state.edits << edit
}
fn native_touch(host &NativeHandle) {
	mut state := host_state(host)
	state.touches++
}
fn backend(host NativeHandle) AppBackend {
	return AppBackend{owner:host,observe_settings:native_observe,update_settings_file:native_update,touch_store:native_touch}
}
fn fixture_host(dropped arc.Atomic[int]) NativeHandle {
	return native_handle(&TestHost{dropped:dropped},destroy_host)
}
fn flush_edits(host &NativeHandle, mut content SettingsContent) {
	mut state := host_state(host)
	mut reversed := []SettingsEdit{}
	for state.edits.len > 0 { reversed << state.edits.pop() }
	for reversed.len > 0 {
		mut edit := reversed.pop()
		edit.apply(mut content)
		edit.drop()
	}
}
fn test_inventory_deduplicates_type_identity_and_preserves_first_registration() {
	mut inventory := Inventory{}
	register_feature_flag(mut inventory,demo())
	register_feature_flag(mut inventory,enum_flag(false,true))
	register_feature_flag(mut inventory,demo())
	flags := known_flags(&inventory)
	assert flags.len == 2 && flags[0].name == 'demo' && flags[1].name == 'intensity'
	assert flags[0].variants() == [FeatureFlagVariant{override_key:'off',label:'Off'},FeatureFlagVariant{override_key:'on',label:'On'}]
	assert flags[0].on_variant_key() == 'on' && flags[0].default_variant_key() == 'off'
}
fn test_staff_debug_disable_staff_matrix_and_early_defaults() {
	flag := enum_flag(false,true)
	forced := enum_flag(true,true)
	for debug in [false,true] {
		for disabled in [false,true] {
			for staff in [false,true] {
				policy := RuntimePolicy{debug_assertions:debug,disable_staff:disabled}
				mut store := new_store(policy)
				store.set_staff(staff)
				assert store.is_staff() == staff
				assert store.overrides_enabled() == ((debug || staff) && !disabled)
				assert has_flag_default(&flag,policy) == (debug && !disabled)
				assert has_flag_default(&forced,policy)
			}
		}
	}
	assert is_forced_on(&forced) && !is_forced_on(&flag)
}
fn test_server_flags_replace_old_data_preserve_staff_and_received_state() {
	mut store := new_store(RuntimePolicy{})
	assert !store.server_flags_received() && !store.is_staff()
	store.update_server_flags(true,['demo'.to_owned(),'demo'.to_owned(),'old'.to_owned()])
	assert store.server_flags_received() && store.is_staff() && store.server_flags.len == 2
	assert store.server_flags['demo'] == 'demo'
	store.update_server_flags(false,['new'.to_owned()])
	assert !store.is_staff() && store.server_flags_received() && store.server_flags.len == 1
	assert 'old' !in store.server_flags && store.server_flags['new'] == 'new'
}
fn test_server_presence_and_off_override_precedence() {
	dropped := arc.new_atomic(0)
	host := fixture_host(dropped.clone())
	mut app := new_app(SettingsSnapshot{},RuntimePolicy{debug_assertions:true},backend(host.clone()))
	flag := demo()
	assert !app.store.has_flag(&flag,&app)
	app.store.update_server_flags(false,['demo'.to_owned()])
	assert app.store.has_flag(&flag,&app)
	app.replace_settings(SettingsSnapshot{overrides:{'demo'.to_owned():'off'.to_owned()}})
	assert !app.store.has_flag(&flag,&app)
	value := app.store.try_flag_value(&flag,&app) or { panic('missing override') }
	assert value.value_tag == 0
	assert app.store.resolved_key(&flag,&app) == 'off'
}
fn test_forced_on_wins_and_enum_override_selects_specific_value() {
	dropped := arc.new_atomic(0)
	host := fixture_host(dropped.clone())
	app := new_app(SettingsSnapshot{overrides:{'intensity'.to_owned():'high'.to_owned()}},RuntimePolicy{debug_assertions:true},backend(host.clone()))
	forced := enum_flag(true,true)
	value := app.store.try_flag_value(&forced,&app) or { panic('missing forced value') }
	assert value.value_tag == 0 && app.store.has_flag(&forced,&app)
	assert app.store.resolved_key(&forced,&app) == 'low'
	flag := enum_flag(false,true)
	override_value := app.store.try_flag_value(&flag,&app) or { panic('missing enum override') }
	assert override_value.value_tag == 1 && !app.store.has_flag(&flag,&app)
	assert app.store.resolved_key(&flag,&app) == 'high'
}
fn test_invalid_override_returns_none_but_ui_resolution_continues() {
	dropped := arc.new_atomic(0)
	host := fixture_host(dropped.clone())
	mut app := new_app(SettingsSnapshot{overrides:{'intensity'.to_owned():'invalid'.to_owned()}},RuntimePolicy{debug_assertions:true},backend(host.clone()))
	flag := enum_flag(false,true)
	app.store.update_server_flags(true,['intensity'.to_owned()])
	assert app.store.try_flag_value(&flag,&app) == none
	assert app.store.resolved_key(&flag,&app) == 'low'
	app.replace_settings(SettingsSnapshot{})
	server_only := enum_flag(false,false)
	assert app.store.try_flag_value(&server_only,&app) == none
	assert app.store.resolved_key(&server_only,&app) == 'low'
}
fn test_release_nonstaff_and_disable_staff_ignore_overrides() {
	dropped := arc.new_atomic(0)
	host := fixture_host(dropped.clone())
	flag := demo()
	for policy in [RuntimePolicy{},RuntimePolicy{debug_assertions:true,disable_staff:true}] {
		mut app := new_app(SettingsSnapshot{overrides:{'demo'.to_owned():'on'.to_owned()}},policy,backend(host.clone()))
		assert app.store.try_flag_value(&flag,&app) == none
		assert app.store.resolved_key(&flag,&app) == 'off'
		app.store.update_server_flags(true,['demo'.to_owned()])
		assert app.store.has_flag(&flag,&app)
	}
}
fn test_override_lookup_reads_current_snapshot_without_mutating_store() {
	dropped := arc.new_atomic(0)
	host := fixture_host(dropped.clone())
	app := new_app(SettingsSnapshot{overrides:{'demo'.to_owned():'on'.to_owned()}},RuntimePolicy{},backend(host.clone()))
	name := 'demo'.to_owned()
	view := override_for(&name,&app)
	assert view.is_some() && view.value() or { panic('missing override') } == 'on'
	assert name == 'demo'
	absent := 'missing'
	assert !override_for(&absent,&app).is_some()
	assert !app.store.server_flags_received()
}
fn test_subscription_replacement_cancels_previous_and_notifies_without_ready() {
	dropped := arc.new_atomic(0)
	host := fixture_host(dropped.clone())
	mut app := new_app(SettingsSnapshot{},RuntimePolicy{},backend(host.clone()))
	init(mut app)
	assert host_state(&host).touches == 0
	app.replace_settings(SettingsSnapshot{})
	assert host_state(&host).touches == 1 && !app.store.server_flags_received()
	init(mut app)
	assert host_state(&host).cancellations == 1
	app.replace_settings(SettingsSnapshot{})
	assert host_state(&host).touches == 2
}
fn test_deferred_owned_settings_edits_keep_name_key_and_fs_alive() {
	dropped := arc.new_atomic(0)
	host := fixture_host(dropped.clone())
	app := new_app(SettingsSnapshot{},RuntimePolicy{},backend(host.clone()))
	fs := fixture_host(dropped.clone())
	name := 'demo'.to_owned()
	set_override(&name,'on'.to_owned(),fs.clone(),&app)
	assert host_state(&host).edits.len == 1 && fs.owner.strong_count() == 2
	assert name == 'demo'
	mut content := SettingsContent{}
	flush_edits(&host,mut content)
	assert content.has_feature_flags && content.feature_flags['demo'] == 'on'
	assert fs.owner.strong_count() == 1
	clear_override(&name,fs.clone(),&app)
	flush_edits(&host,mut content)
	assert content.has_feature_flags && content.feature_flags.len == 0
	mut absent := SettingsContent{}
	clear_override(&name,fs.clone(),&app)
	flush_edits(&host,mut absent)
	assert !absent.has_feature_flags
}
fn cleanup_scope(dropped arc.Atomic[int]) (arc.Weak[NativeResource],arc.Weak[NativeResource]) {
	host := fixture_host(dropped.clone())
	fs := fixture_host(dropped)
	weak_host := host.owner.downgrade()
	weak_fs := fs.owner.downgrade()
	mut app := new_app(SettingsSnapshot{},RuntimePolicy{},backend(host.clone()))
	init(mut app)
	name := 'queued'.to_owned()
	set_override(&name,'owned value'.to_owned(),fs.clone(),&app)
	// Cancellation drops queued edits together with the native host; their Fs
	// Arc is released without running the edit callback.
	return weak_host,weak_fs
}
fn test_scope_cleanup_releases_subscriptions_pending_captures_and_native_arcs() {
	dropped := arc.new_atomic(0)
	host,fs := cleanup_scope(dropped.clone())
	assert host.upgrade() == none && fs.upgrade() == none
	assert dropped.load() == 2
}

fn detached_lookup_scope() OverrideLookup {
	dropped := arc.new_atomic(0)
	host := fixture_host(dropped)
	app := new_app(SettingsSnapshot{overrides:{'demo'.to_owned():'retained value'.to_owned()}},RuntimePolicy{},backend(host.clone()))
	name := 'demo'.to_owned()
	return override_for(&name,&app)
}
fn consume_lookup(lookup OverrideLookup) { assert lookup.value() or { panic('missing') } == 'retained value' }
fn test_lookup_arc_retains_snapshot_until_last_owner_release() {
	lookup := detached_lookup_scope()
	weak := lookup.snapshot.downgrade()
	assert lookup.snapshot.strong_count() == 1
	assert lookup.value() or { panic('missing') } == 'retained value'
	consume_lookup(lookup)
	assert weak.upgrade() == none
	dropped := arc.new_atomic(0)
	host := fixture_host(dropped)
	mut app := new_app(SettingsSnapshot{overrides:{'demo'.to_owned():'before'.to_owned()}},RuntimePolicy{},backend(host.clone()))
	name := 'demo'
	before := override_for(&name,&app)
	app.replace_settings(SettingsSnapshot{overrides:{'demo'.to_owned():'after'.to_owned()}})
	after := override_for(&name,&app)
	assert before.value() or { panic('before') } == 'before'
	assert after.value() or { panic('after') } == 'after'
}
