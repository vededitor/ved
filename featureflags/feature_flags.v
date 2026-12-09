// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/feature_flags/src/feature_flags.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 982).
module featureflags

import os
import sync.arc
import encoding.utf8

// Makes the derive macro's reference to `::feature_flags::FeatureFlagValue`
// resolve when the macro is invoked inside this crate itself.
// V uses this module's qualified types; no extern-crate alias is necessary.

// The application retains one cache for the process, just as Rust LazyLock
// does. Evaluation happens on the first get(), and subsequent calls keep it.
pub struct DisableStaffCache {
mut:
	value ?bool
}

pub fn (mut cache DisableStaffCache) get() bool {
	if value := cache.value { return value }
	environment := os.getenv('ZED_DISABLE_STAFF')
	value := environment_disables_staff(&environment)
	cache.value = value
	return value
}

// std::env::var rejects non-Unicode values before applying its predicate.
fn environment_disables_staff(environment &string) bool {
	return utf8.validate_str(*environment) && environment.len > 0 && *environment != '0'
}

pub struct FeatureFlagValue implements IClone {
pub:
	// The native enum adapter assigns one distinct tag per Eq-distinct value.
	value_tag int
	override_key string
	// None inherits override_key; Some('') is an intentional empty label.
	label ?string
}

pub fn value_override_key(value &FeatureFlagValue) string { return value.override_key.clone() }

pub fn (value &FeatureFlagValue) label() string {
	if label := value.label { return label.clone() }
	return value.override_key.clone()
}

// Default value type for simple on/off feature flags.
//
// The fallback value is PresenceFlag.off so an absent/unknown flag is disabled;
// on_variant is PresenceFlag.on for staff/server/enabled_for_all resolution.
pub enum PresenceFlag {
	off
	on
}

// Presence flags deref to a bool in Rust. V exposes the same scalar read.
pub fn (value PresenceFlag) deref() bool { return value == .on }
pub fn presence_all_variants() []PresenceFlag { return [.on, .off] }
pub fn (value PresenceFlag) override_key() string { return if value == .on { 'on' } else { 'off' } }
pub fn (value PresenceFlag) label() string { return if value == .on { 'On' } else { 'Off' } }
pub fn presence_from_wire(wire &string) ?PresenceFlag { return PresenceFlag.on }
pub fn presence_on_variant() PresenceFlag { return .on }

pub fn (value PresenceFlag) as_value() FeatureFlagValue {
	return FeatureFlagValue{value_tag: int(value), override_key: value.override_key(), label: value.label()}
}

// Typed replacements for the associated value type and static trait methods.
// all_variants retains UI order. on_variant defaults to the supplied default
// value in enum_flag(); simple presence flags explicitly override that default.
pub struct FeatureFlag implements IClone {
pub:
	name string
	variants []FeatureFlagValue
	default_value FeatureFlagValue
	on_value FeatureFlagValue
	enabled_for_staff bool = true
	enabled_for_all bool
	wire_decoder WireDecoder = missing_wire_decoder
}

pub struct ValueResult {
 pub:
 value ?FeatureFlagValue
}

pub type WireDecoder = fn (&string) !ValueResult
fn missing_wire_decoder(wire &string) !ValueResult { return error('missing feature flag wire decoder') }
fn decode_presence_wire(wire &string) !ValueResult { return ValueResult{value: PresenceFlag.on.as_value()} }

pub fn enum_flag(name string, variants []FeatureFlagValue, default_value FeatureFlagValue, decoder WireDecoder) FeatureFlag {
	return FeatureFlag{name: name, variants: variants, default_value: default_value.clone(), on_value: default_value, wire_decoder: decoder}
}

pub fn presence_flag(name string) FeatureFlag {
	return FeatureFlag{name: name, variants: [PresenceFlag.on.as_value(), PresenceFlag.off.as_value()],
		default_value: PresenceFlag.off.as_value(), on_value: PresenceFlag.on.as_value(), wire_decoder: decode_presence_wire}
}

pub fn (flag &FeatureFlag) all_variants() []FeatureFlagValue { return flag.variants.clone() }
pub fn (flag &FeatureFlag) on_variant() FeatureFlagValue { return flag.on_value.clone() }
pub fn (flag &FeatureFlag) default_variant() FeatureFlagValue { return flag.default_value.clone() }
pub fn (flag &FeatureFlag) from_wire(wire &string) !ValueResult { return flag.wire_decoder(wire)! }
pub fn enabled_for_staff(flag &FeatureFlag) bool { return flag.enabled_for_staff }
pub fn enabled_for_all(flag &FeatureFlag) bool { return flag.enabled_for_all }

pub struct OnFlagsReady {
pub:
	is_staff bool
}

pub type ValueCallback = fn (FeatureFlagValue, u64, u64, mut App) !
pub type ReadyCallback = fn (OnFlagsReady, mut App) !
pub type EnabledCallback = fn (u64, u64, mut App) !

fn missing_value_callback(value FeatureFlagValue, view u64, window u64, mut app App) ! {
	return error('missing feature-value callback')
}
fn missing_ready_callback(value OnFlagsReady, mut app App) ! { return error('missing flags-ready callback') }
fn missing_enabled_callback(view u64, window u64, mut app App) ! { return error('missing flag-enabled callback') }

// Ui2 and the already-translated store own these external operations. Observer
// registration consumes its captured state; later events call Observer.notify.
// The host drops inactive observers and delivers deferred calls on a later turn.
pub interface App {
	store_exists() bool
	store_has_flag(flag &FeatureFlag) !bool
	store_try_flag_value(flag &FeatureFlag) !ValueResult
	store_is_staff() !bool
	store_overrides_enabled() !bool
	store_server_flags_received() !bool
	store_has_flag_default(flag &FeatureFlag) bool
mut:
	store_update_flags(staff bool, flags []string) !
	store_set_staff(staff bool) !
	observe_global(observer Observer) !
	defer_in(call DeferredCall) !
	notify_view(view u64) !
}

pub struct Subscription implements Owned, Drop {
	active arc.Atomic[bool]
mut:
	detached bool
}

pub fn (subscription &Subscription) is_active() bool { return subscription.active.load() }
pub fn (mut subscription Subscription) detach() { subscription.detached = true }
pub fn (mut subscription Subscription) cancel() { subscription.active.store(false) }
pub fn (mut subscription Subscription) drop() {
	if !subscription.detached { subscription.active.store(false) }
}

pub enum ObservationKind { value ready once_enabled watch }

pub struct Observer implements Owned {
	active arc.Atomic[bool]
	flag FeatureFlag
	kind ObservationKind
	view u64
	window u64
	value_callback ValueCallback = missing_value_callback
	ready_callback ReadyCallback = missing_ready_callback
	enabled_callback EnabledCallback = missing_enabled_callback
mut:
	last_value ?FeatureFlagValue
}

pub fn (observer &Observer) is_active() bool { return observer.active.load() }

pub fn (mut observer Observer) notify(mut app App) ! {
	if !observer.active.load() { return }
	match observer.kind {
		.watch { app.notify_view(observer.view)! }
		.ready {
			if app.store_server_flags_received()! {
				observer.ready_callback(OnFlagsReady{app.store_is_staff()!}, mut app)!
			}
		}
		.once_enabled {
			if app.store_has_flag(&observer.flag)! {
				observer.enabled_callback(observer.view, observer.window, mut app)!
				// Taking the Rc<RefCell<Option<Subscription>>> cancels only after
				// the callback returns, as in the original implementation.
				observer.active.store(false)
			}
		}
		.value {
			value := flag_value(&app, &observer.flag)!
			if previous := observer.last_value {
				if previous.value_tag == value.value_tag { return }
			}
			observer.last_value = value.clone()
			observer.value_callback(value, observer.view, observer.window, mut app)!
		}
	}
}

pub struct DeferredCall {
	view u64
	window u64
	callback EnabledCallback = missing_enabled_callback
}

pub fn (call &DeferredCall) run(mut app App) ! { call.callback(call.view, call.window, mut app)! }

// Subscribes the current view to store changes and detaches immediately.
pub fn watch(mut app App, view u64) ! {
	active := arc.new_atomic(true)
	mut subscription := Subscription{active: active.clone()}
	app.observe_global(Observer{active: active, kind: .watch, view: view})!
	subscription.detach()
}

// Fires the callback whenever the resolved value transitions. View and window
// ids are weak native identities resolved by the ui2 host for each callback.
pub fn observe_flag(mut app App, flag FeatureFlag, view u64, window u64, callback ValueCallback) !Subscription {
	active := arc.new_atomic(true)
	subscription := Subscription{active: active.clone()}
	app.observe_global(Observer{active: active, flag: flag, view: view, window: window, value_callback: callback})!
	return subscription
}

pub fn when_flag_enabled(mut app App, flag FeatureFlag, view u64, window u64, callback EnabledCallback) ! {
	if app.store_exists() && app.store_has_flag(&flag)! {
		app.defer_in(DeferredCall{view, window, callback})!
		return
	}
	active := arc.new_atomic(true)
	mut subscription := Subscription{active: active.clone()}
	app.observe_global(Observer{active: active, flag: flag, kind: .once_enabled,
		view: view, window: window, enabled_callback: callback})!
	subscription.detach()
}

pub fn update_flags(mut app App, staff bool, flags []string) ! { app.store_update_flags(staff, flags)! }
pub fn set_staff(mut app App, staff bool) ! { app.store_set_staff(staff)! }

pub fn has_flag(app &App, flag &FeatureFlag) !bool {
	if app.store_exists() { return app.store_has_flag(flag)! }
	return app.store_has_flag_default(flag)
}

pub fn flag_value(app &App, flag &FeatureFlag) !FeatureFlagValue {
	if app.store_exists() {
		resolved := app.store_try_flag_value(flag)!
		if value := resolved.value { return value }
	}
	return flag.default_value.clone()
}

pub fn is_staff(app &App) !bool {
	return if app.store_exists() { app.store_is_staff()! } else { false }
}

// Whether feature flag overrides from settings are honored for the
// current user. Overrides are a staff-only affordance.
pub fn feature_flag_overrides_enabled(app &App) !bool {
	return if app.store_exists() { app.store_overrides_enabled()! } else { false }
}

pub fn on_flags_ready(mut app App, callback ReadyCallback) !Subscription {
	active := arc.new_atomic(true)
	subscription := Subscription{active: active.clone()}
	app.observe_global(Observer{active: active, kind: .ready, ready_callback: callback})!
	return subscription
}
