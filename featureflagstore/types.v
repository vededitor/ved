module featureflagstore

import sync.arc

// The missing FeatureFlag/FeatureFlagValue traits are typed function tables.
// value_tag preserves enum/value equality independently of display labels.
pub struct FeatureFlagValue implements IClone {
pub:
	value_tag int
	override_key string
	label string
}
pub struct FeatureFlagVariant implements IClone {
pub:
	override_key string
	label string
}
pub struct FeatureFlagDescriptor implements IClone {
pub:
	name string
	value_variants fn () []FeatureFlagValue = unsafe { nil }
	on_variant fn () FeatureFlagValue = unsafe { nil }
	default_variant fn () FeatureFlagValue = unsafe { nil }
	enabled_for_all fn () bool = unsafe { nil }
	enabled_for_staff fn () bool = unsafe { nil }
	type_id fn () u64 = unsafe { nil }
	from_wire fn (&string) ?FeatureFlagValue = unsafe { nil }
}
pub fn (descriptor &FeatureFlagDescriptor) variants() []FeatureFlagVariant {
	values := descriptor.value_variants()
	mut variants := []FeatureFlagVariant{cap: values.len}
	for index in 0 .. values.len {
		variants << FeatureFlagVariant{override_key: values[index].override_key.clone(), label: values[index].label.clone()}
	}
	return variants
}
pub fn (descriptor &FeatureFlagDescriptor) on_variant_key() string {
	value := descriptor.on_variant()
	return value.override_key.clone()
}
pub fn (descriptor &FeatureFlagDescriptor) default_variant_key() string {
	value := descriptor.default_variant()
	return value.override_key.clone()
}

// Native inventory is supplied explicitly so callers can register translated
// flag types before exposing the UI. Duplicates remain until known_flags filters.
pub struct Inventory {
mut:
	entries []FeatureFlagDescriptor
}
pub struct RuntimePolicy implements Copy {
pub:
	debug_assertions bool
	disable_staff bool
}
pub struct SettingsSnapshot {
pub:
	overrides map[string]string
}
pub struct SettingsContent {
pub mut:
	// The discriminator preserves None versus Some(empty HashMap).
	has_feature_flags bool
	feature_flags map[string]string
}

// Arc-backed native boundary adapters retain actual async captures and invoke
// supplied filesystem/GPUI callbacks. There are no default success operations.
pub struct NativeResource implements Owned, Drop {
pub:
	payload voidptr
	destroy fn (voidptr) = unsafe { nil }
}
fn (mut resource NativeResource) drop() { resource.destroy(resource.payload) }
pub struct NativeHandle implements Owned, Drop {
pub:
	owner arc.Arc[NativeResource]
}
pub fn native_handle(payload voidptr, destroy fn (voidptr)) NativeHandle {
	return NativeHandle{owner: arc.new(NativeResource{payload:payload,destroy:destroy})}
}
pub fn (handle &NativeHandle) clone() NativeHandle { return NativeHandle{owner:handle.owner.clone()} }
pub fn (handle &NativeHandle) payload() voidptr { return handle.owner.get().payload }
fn (mut handle NativeHandle) drop() { handle.owner.drop() }

pub struct SettingsObserver implements Owned, Drop {
pub:
	app NativeHandle
	touch fn (&NativeHandle) = unsafe { nil }
}
pub fn (observer &SettingsObserver) notify() { observer.touch(&observer.app) }
fn (mut observer SettingsObserver) drop() { observer.app.drop() }

pub struct Subscription implements Owned, Drop {
pub:
	token NativeHandle
	observer SettingsObserver
}
pub fn (subscription &Subscription) notify() { subscription.observer.notify() }
fn (mut subscription Subscription) drop() { subscription.token.drop(); subscription.observer.drop() }

pub enum EditKind { set clear }
pub struct SettingsEdit implements Owned, Drop {
pub:
	kind EditKind
	flag_name string
	override_key string
	fs NativeHandle
}
pub fn (edit &SettingsEdit) apply(mut content SettingsContent) {
	match edit.kind {
		.set {
			content.has_feature_flags = true
			content.feature_flags[edit.flag_name.clone()] = edit.override_key.clone()
		}
		.clear { if content.has_feature_flags { content.feature_flags.delete(edit.flag_name) } }
	}
}
fn (mut edit SettingsEdit) drop() {
	edit.fs.drop()
	unsafe { edit.flag_name.free(); edit.override_key.free() }
}

pub struct AppBackend implements Owned, Drop {
pub:
	owner NativeHandle
	observe_settings fn (&NativeHandle, SettingsObserver) Subscription = unsafe { nil }
	update_settings_file fn (&NativeHandle, SettingsEdit) = unsafe { nil }
	touch_store fn (&NativeHandle) = unsafe { nil }
}
fn (mut backend AppBackend) drop() { backend.owner.drop() }

pub struct App implements Owned, Drop {
pub:
	backend AppBackend
pub mut:
	settings arc.Arc[SettingsSnapshot]
	store FeatureFlagStore
}
pub fn new_app(settings SettingsSnapshot, policy RuntimePolicy, backend AppBackend) App {
	return App{settings:arc.new(settings),store:FeatureFlagStore{policy:policy},backend:backend}
}
pub fn (mut app App) replace_settings(settings SettingsSnapshot) {
	app.settings = arc.new(settings)
	for index in 0 .. app.store.subscriptions.len { app.store.subscriptions[index].notify() }
}
fn (mut app App) drop() { app.backend.drop(); app.settings.drop(); app.store.drop() }

// A lookup retains the exact immutable settings snapshot through an Arc clone.
// This strengthens Rust's borrowed Option<&str> boundary to an owned snapshot:
// current V does not reject an Option-wrapped projected lifetime escaping App.
// No raw reference escapes; None is represented by the explicit discriminator.
pub struct OverrideLookup implements Owned, Drop {
	snapshot arc.Arc[SettingsSnapshot]
	key string
	present bool
}
pub fn (lookup &OverrideLookup) is_some() bool { return lookup.present }
pub fn (lookup &OverrideLookup) value() ?string {
	if !lookup.present { return none }
	return lookup.snapshot.get().overrides[lookup.key].clone()
}
fn (mut lookup OverrideLookup) drop() {
	lookup.snapshot.drop()
	unsafe { lookup.key.free() }
}
