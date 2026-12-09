// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui_linux/src/linux/power.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 987).
module linuxpower

pub enum PowerMode {
	unknown
	low_power
	balanced
	high_power
}

pub struct Service {
pub:
	name string
	path string
}

// The UPower namespace replaced net.hadess in v0.20; prefer it while retaining
// compatibility with older daemons.
// https://upower.pages.freedesktop.org/power-profiles-daemon/gdbus-org.freedesktop.UPower.PowerProfiles.html
// https://gitlab.freedesktop.org/upower/power-profiles-daemon/-/releases/0.20
pub fn power_profiles_services() []Service {
	return [Service{'org.freedesktop.UPower.PowerProfiles', '/org/freedesktop/UPower/PowerProfiles'},
		Service{'net.hadess.PowerProfiles', '/net/hadess/PowerProfiles'}]
}

pub fn power_mode(profile &string) PowerMode {
	return match *profile {
		'power-saver' { .low_power }
		'balanced' { .balanced }
		'performance' { .high_power }
		else { .unknown }
	}
}

// Native zbus is external to this source. Each successful constructor returns
// a unique resource id. release() consumes that native resource exactly once.
// next_change merges the subscribed property and owner streams and waits for
// any event; false means all streams ended. A host must suspend here or block
// on actual D-Bus input, never report a fabricated event.
pub interface Connection {
mut:
	proxy(service &Service, cache_properties bool) !u64
	properties_proxy(service &Service) !u64
	properties_changed(properties_proxy u64) !u64
	owner_changed(proxy u64) !u64
	active_profile(proxy u64) !string
	next_change(streams &[]u64) !bool
	release(resource u64)
	debug_query_error(proxy u64, message &string)
}

pub interface Observer {
mut:
	on_change(mode PowerMode) !
}

pub fn monitor_power_mode(mut connection Connection, mut observer Observer) ! {
	mut resources := []u64{}
	// These scoped resources correspond to Rust's owned proxies and streams.
	// The borrowed connection stays live until every subscription is released.
	defer {
		for i := resources.len - 1; i >= 0; i-- {
			connection.release(resources[i])
		}
	}
	mut proxies := []u64{}
	mut changes := []u64{}
	services := power_profiles_services()
	for service in services {
		proxy := connection.proxy(&service, false)!
		resources << proxy
		properties := connection.properties_proxy(&service)!
		resources << properties
		property_stream := connection.properties_changed(properties)!
		resources << property_stream
		changes << property_stream
		owner_stream := connection.owner_changed(proxy)!
		resources << owner_stream
		changes << owner_stream
		proxies << proxy
	}
	mut previous_mode := ?PowerMode(none)
	for {
		// Subscribe before reading, and bypass property caches so service loss
		// cannot leave us reporting the previous owner's profile.
		mut mode := PowerMode.unknown
		for proxy in proxies {
			profile := connection.active_profile(proxy) or {
				message := err.msg()
				connection.debug_query_error(proxy, &message)
				continue
			}
			mode = power_mode(&profile)
			break
		}
		changed := if previous := previous_mode { previous != mode } else { true }
		if changed {
			observer.on_change(mode)!
			previous_mode = mode
		}
		if !connection.next_change(&changes)! {
			observer.on_change(.unknown)!
			return error('power profile notification streams closed')
		}
	}
}

// A compilable placeholder for the not-yet-connected native D-Bus module.
// It fails before acquiring anything, so missing integration is observable.
pub struct MissingConnection {}

pub fn (mut connection MissingConnection) proxy(service &Service, cache_properties bool) !u64 {
	return error('missing D-Bus proxy adapter for ${service.name}')
}

pub fn (mut connection MissingConnection) properties_proxy(service &Service) !u64 {
	return error('missing D-Bus properties adapter for ${service.name}')
}

pub fn (mut connection MissingConnection) properties_changed(properties_proxy u64) !u64 {
	return error('missing D-Bus property-change stream adapter')
}

pub fn (mut connection MissingConnection) owner_changed(proxy u64) !u64 {
	return error('missing D-Bus owner-change stream adapter')
}

pub fn (mut connection MissingConnection) active_profile(proxy u64) !string {
	return error('missing D-Bus ActiveProfile adapter')
}

pub fn (mut connection MissingConnection) next_change(streams &[]u64) !bool {
	return error('missing D-Bus merged-stream adapter')
}

pub fn (mut connection MissingConnection) release(resource u64) {}

pub fn (mut connection MissingConnection) debug_query_error(proxy u64, message &string) {}
