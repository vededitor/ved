module featureflagstore

pub struct FeatureFlagStore implements Owned, Drop {
mut:
	staff bool
	server_flags map[string]string
	received bool
	subscriptions []Subscription
	policy RuntimePolicy
}
pub fn new_store(policy RuntimePolicy) FeatureFlagStore { return FeatureFlagStore{policy:policy} }
fn (mut store FeatureFlagStore) drop() {
	for mut subscription in store.subscriptions { subscription.drop() }
	unsafe { store.subscriptions.free() }
	drop_owned(store.server_flags.move())
	unsafe { store.server_flags.free() }
}

// Submits a FeatureFlagDescriptor for the flag to configuration inventory.
// The descriptor methods perform the macro's value-to-key/label projection.
pub fn register_feature_flag(mut inventory Inventory, descriptor FeatureFlagDescriptor) {
	inventory.entries << descriptor
}

pub fn init(mut cx App) {
	observer := SettingsObserver{app:cx.backend.owner.clone(),touch:cx.backend.touch_store}
	subscription := cx.backend.observe_settings(&cx.backend.owner,observer)
	// Touch the global so anything observing `FeatureFlagStore` re-runs
	for mut old in cx.store.subscriptions { old.drop() }
	cx.store.subscriptions.clear()
	cx.store.subscriptions << subscription
}

pub fn known_flags(inventory &Inventory) []FeatureFlagDescriptor {
	mut seen := map[u64]bool{}
	mut result := []FeatureFlagDescriptor{}
	for index in 0 .. inventory.entries.len {
		id := inventory.entries[index].type_id()
		if id in seen { continue }
		seen[id] = true
		result << inventory.entries[index].clone()
	}
	return result
}
pub fn (store &FeatureFlagStore) is_staff() bool { return store.staff }
pub fn (store &FeatureFlagStore) overrides_enabled() bool {
	return (store.policy.debug_assertions || store.staff) && !store.policy.disable_staff
}
pub fn (store &FeatureFlagStore) server_flags_received() bool { return store.received }
pub fn (mut store FeatureFlagStore) set_staff(staff bool) { store.staff = staff }
pub fn (mut store FeatureFlagStore) update_server_flags(staff bool, flags []string) {
	store.staff = staff
	store.received = true
	store.server_flags.clear()
	for index in 0 .. flags.len { store.server_flags[flags[index].clone()] = flags[index].clone() }
}

pub fn override_for(flag_name &string, cx &App) OverrideLookup {
	present := *flag_name in cx.settings.get().overrides
	return OverrideLookup{snapshot:cx.settings.clone(),key:flag_name.clone(),present:present}
}
pub fn set_override(flag_name &string, override_key string, fs NativeHandle, cx &App) {
	edit := SettingsEdit{kind:.set,flag_name:flag_name.clone(),override_key:override_key,fs:fs}
	cx.backend.update_settings_file(&cx.backend.owner,edit)
}
pub fn clear_override(flag_name &string, fs NativeHandle, cx &App) {
	edit := SettingsEdit{kind:.clear,flag_name:flag_name.clone(),fs:fs}
	cx.backend.update_settings_file(&cx.backend.owner,edit)
}

pub fn (store &FeatureFlagStore) try_flag_value(flag &FeatureFlagDescriptor, cx &App) ?FeatureFlagValue {
	// `enabled_for_all` always wins, including over user overrides.
	if flag.enabled_for_all() { return flag.on_variant() }
	// Only apply overrides when they are specifically enabled.
	if store.overrides_enabled() {
		lookup := override_for(&flag.name,cx)
		if key := lookup.value() {
			return variant_from_key(flag,&key)
		}
	}
	// Staff default: resolve to the enabled variant.
	if (store.policy.debug_assertions || store.staff) && !store.policy.disable_staff && flag.enabled_for_staff() { return flag.on_variant() }
	// Server-delivered flag.
	if wire := store.server_flags[flag.name] { return flag.from_wire(&wire) }
	return none
}
pub fn (store &FeatureFlagStore) has_flag(flag &FeatureFlagDescriptor, cx &App) bool {
	if value := store.try_flag_value(flag,cx) { return value.value_tag == flag.on_variant().value_tag }
	return false
}
pub fn (store &FeatureFlagStore) resolved_key(descriptor &FeatureFlagDescriptor, cx &App) string {
	on_variant_key := descriptor.on_variant_key()
	if descriptor.enabled_for_all() { return on_variant_key.clone() }
	// Only apply overrides when they are specifically enabled.
	if store.overrides_enabled() {
		lookup := override_for(&descriptor.name,cx)
		if requested := lookup.value() {
			variants := descriptor.variants()
			for index in 0 .. variants.len {
				if variants[index].override_key == requested { return variants[index].override_key.clone() }
			}
		}
	}
	if (store.policy.debug_assertions || store.staff) && !store.policy.disable_staff && descriptor.enabled_for_staff() { return on_variant_key.clone() }
	if descriptor.name in store.server_flags { return on_variant_key.clone() }
	return descriptor.default_variant_key()
}
pub fn is_forced_on(descriptor &FeatureFlagDescriptor) bool { return descriptor.enabled_for_all() }
pub fn has_flag_default(flag &FeatureFlagDescriptor, policy RuntimePolicy) bool {
	if flag.enabled_for_all() { return true }
	return policy.debug_assertions && flag.enabled_for_staff() && !policy.disable_staff
}
fn variant_from_key(flag &FeatureFlagDescriptor, key &string) ?FeatureFlagValue {
	values := flag.value_variants()
	for index in 0 .. values.len {
		if values[index].override_key == *key { return values[index].clone() }
	}
	return none
}
