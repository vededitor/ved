// Zed crates/gpui_apple/src/process_info.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module appleprocessinfo

pub enum ThermalState {
	nominal
	fair
	serious
	critical
}
pub enum PowerMode {
	unknown
	low_power
}
pub enum Notification {
	thermal
	power
}
pub struct NotificationHandles {
pub:
	center u64
	observer u64
	task u64
}
// The native Foundation/V UI host owns the retained Objective-C objects,
// unbounded channel and deferred foreground callback task.
pub interface ProcessHost {
	thermal_state_raw() int
	low_power_enabled() bool
mut:
	observe(name Notification,callback u64) NotificationHandles
}
pub type Release = fn (NotificationHandles)
fn noop(_ NotificationHandles) {}
pub struct ProcessInfoObserver implements Drop {
mut:
	handles NotificationHandles
	active bool
	release Release = noop
}
pub fn thermal_state(host &ProcessHost) ThermalState {
	return match host.thermal_state_raw() {
		1 { ThermalState.fair }
		2 { ThermalState.serious }
		3 { ThermalState.critical }
		else { ThermalState.nominal }
	}
}
pub fn power_mode(host &ProcessHost) PowerMode {
	if host.low_power_enabled() { return .low_power }
	// This API does not distinguish Automatic from High Power Mode on macOS.
	return .unknown
}
pub fn observe_thermal_state(callback u64,mut host ProcessHost,release Release) ProcessInfoObserver {
	// Foundation requires reading thermalState before registering for changes.
	// https://developer.apple.com/documentation/foundation/processinfo/thermalstatedidchangenotification
	_ = host.thermal_state_raw()
	return new_observer(.thermal,callback,mut host,release)
}
pub fn observe_power_mode(callback u64,mut host ProcessHost,release Release) ProcessInfoObserver {
	return new_observer(.power,callback,mut host,release)
}
fn new_observer(name Notification,callback u64,mut host ProcessHost,release Release) ProcessInfoObserver {
	// Notifications can arrive synchronously or off-thread. Defer application
	// callbacks so they cannot reenter GPUI while it is already borrowed.
	// The V UI host implements that same deferred delivery and logs dropped sends.
	return ProcessInfoObserver{handles:host.observe(name,callback),active:true,release:release}
}
pub fn (mut observer ProcessInfoObserver) drop() {
	if observer.active {
		observer.release(observer.handles)
		observer.active=false
	}
}
