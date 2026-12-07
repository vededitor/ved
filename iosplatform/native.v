// SPDX-License-Identifier: Apache-2.0
module iosplatform

import sync.arc

// Native objects and captured callback environments keep one shared allocation.
// A concrete Payload may implement Drop; the final Resource release runs it.
pub interface Payload {
	identity() u64
}

pub struct NativeToken implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (token &NativeToken) identity() u64 { return token.id }

pub fn (mut token NativeToken) drop() {
	if !token.released {
		token.released = true
		token.release(token.id)
	}
}

pub struct Resource implements Owned, Drop {
mut:
	inner arc.Arc[Payload] @[required]
}

pub fn resource(payload Payload) Resource { return Resource{ inner: arc.new(payload) } }

pub fn native_resource(id u64, release fn (u64)) Resource {
	return resource(NativeToken{ id: id, release: release })
}

pub fn (resource &Resource) clone() Resource { return Resource{ inner: resource.inner.clone() } }

pub fn (resource &Resource) id() u64 { return resource.inner.get().identity() }

pub fn (resource &'a Resource) payload['a]() &'a Payload { return resource.inner.get() }

pub fn (resource &Resource) downgrade() arc.Weak[Payload] { return resource.inner.downgrade() }

pub fn (mut resource Resource) drop() { resource.inner.drop() }

pub enum ResourceKind {
	dispatcher
	background_executor
	foreground_executor
	text_system
}

pub enum DisplayNotification {
	connected
	disconnected
	mode_changed
}

pub enum ControllerStyle {
	unspecified
	light
	dark
}

pub enum WindowAppearance {
	light
	dark
}

pub enum ThermalState {
	nominal
	fair
	serious
	critical
}

pub enum PowerMode {
	unknown
	low_power
	balanced
	high_power
}

pub enum AppLifecyclePhase {
	foreground
	active
	inactive
	background
}

pub enum CallbackKind {
	displays
	open_urls
	quit
	lifecycle
	memory_warning
}

pub enum LogLevel {
	debug
	warn
	error
}

pub enum OperatingSystem {
	ios
}

pub enum PlatformTarget {
	native
}

pub struct PlatformInfo implements Copy {
pub:
	os     OperatingSystem
	target PlatformTarget
}

pub struct WindowParams implements Owned, IClone {
pub:
	title  string
	width  f32
	height f32
}

pub struct ClipboardItem implements Owned, IClone {
pub:
	text  ?string
	bytes []u8
}

pub struct Credentials implements Owned, IClone {
pub:
	username string
	password []u8
}

pub struct PathPromptOptions implements Copy {
pub:
	files       bool
	directories bool
	multiple    bool
}

pub struct Menu implements Owned, IClone {
pub:
	name  string
	items []string
}

pub struct MenuItem implements Owned, IClone {
pub:
	label string
}

pub struct Keymap implements Owned {
pub:
	bindings []string
}

pub struct Action implements Owned, IClone {
pub:
	name string
}

pub enum CursorStyle {
	arrow
	ibeam
	pointing_hand
	crosshair
	hidden
}

pub struct CallbackEvent implements Owned, IClone {
pub:
	urls   []string
	phase  AppLifecyclePhase
	action string
}

pub struct Callback implements Owned, Drop {
pub mut:
	capture Resource @[required]
	invoke  fn (&Resource, &IosPlatform, CallbackEvent) bool @[required]
}

pub fn (mut callback Callback) drop() { callback.capture.drop() }

pub fn (callback Callback) call_once(platform &IosPlatform, event CallbackEvent) bool {
	mut owned := callback
	defer { owned.drop() }
	return owned.invoke(&owned.capture, platform, event)
}

pub struct NativeObjects implements Owned, Drop {
pub mut:
	values []Resource
}

pub fn (mut objects NativeObjects) drop() {
	for objects.values.len > 0 {
		mut value := objects.values.pop()
		value.drop()
	}
	objects.values = []Resource{}
}

pub fn (objects &NativeObjects) clone() NativeObjects {
	mut values := []Resource{}
	for index in 0 .. objects.values.len { values << objects.values[index].clone() }
	return NativeObjects{ values: values }
}

pub struct SceneWindows implements Owned, Drop {
pub:
	has_scene bool
pub mut:
	windows NativeObjects
}

pub fn (mut scene SceneWindows) drop() { scene.windows.drop() }

// Every native primitive is explicit. Missing entry points fail at the boundary;
// source-local branching, callback slots, event queuing and cleanup stay in V.
pub struct NativeApi {
pub:
	create_resource         fn (&Resource, ResourceKind, &NativeObjects) Resource         = missing_create
	add_display_observer    fn (&Resource, DisplayNotification, DisplayNotifier) Resource = missing_observer
	remove_display_observer fn (&Resource, &Resource)                       = missing_remove
	spawn_display_task      fn (&Resource, &Resource, DisplayTask) Resource = missing_display_task
	run_application         fn (&Resource, &IosPlatform, Callback)          = missing_run
	is_main_thread          fn (&Resource) bool                                       = missing_flag
	scene_windows           fn (&Resource) SceneWindows                               = missing_scene
	legacy_key_window       fn (&Resource) NativeObjects                              = missing_objects
	is_key_window           fn (&Resource, &Resource) bool                            = missing_object_flag
	root_controller         fn (&Resource, &Resource) NativeObjects                   = missing_related
	presented_controller    fn (&Resource, &Resource) NativeObjects                   = missing_related
	is_safari_controller    fn (&Resource, &Resource) bool                            = missing_object_flag
	controller_style        fn (&Resource, &Resource) ControllerStyle                 = missing_style
	dismiss_controller      fn (&Resource, &Resource, bool)                           = missing_dismiss
	parse_url               fn (&Resource, &string) NativeObjects                     = missing_url
	safari_init_with_url    fn (&Resource, &Resource) Resource                        = missing_safari
	present_controller      fn (&Resource, &Resource, &Resource, bool)                = missing_present
	open_url_system         fn (&Resource, &Resource)                                 = missing_remove
	all_displays            fn (&Resource) NativeObjects                              = missing_objects
	main_display            fn (&Resource) Resource                                   = missing_resource
	create_window           fn (&Resource, u64, WindowParams, &IosPlatform) !Resource = missing_window
	register_window         fn (&Resource, &Resource)                     = missing_remove
	bundle_path             fn (&Resource) string                         = missing_string
	set_pasteboard_string   fn (&Resource, &string)                       = missing_set_string
	pasteboard_string       fn (&Resource) ?string                        = missing_optional_string
	spawn_background        fn (&Resource, &Resource, CredentialJob) Task = missing_background
	keychain_write          fn (&Resource, &string, &string, &[]u8) !     = missing_write
	keychain_read           fn (&Resource, &string) !CredentialResult     = missing_read
	keychain_delete         fn (&Resource, &string) !                     = missing_delete
	thermal_state           fn (&Resource) ThermalState                   = missing_thermal
	power_mode              fn (&Resource) PowerMode                      = missing_power
	observe_thermal         fn (&Resource, &Resource, Callback) Resource  = missing_process_observer
	observe_power           fn (&Resource, &Resource, Callback) Resource  = missing_process_observer
	log                     fn (&Resource, LogLevel, &string)             = missing_log
}

fn missing_create(_ &Resource, _ ResourceKind, _ &NativeObjects) Resource {
	panic('iOS resource factory unavailable')
}

fn missing_observer(_ &Resource, _ DisplayNotification, _ DisplayNotifier) Resource {
	panic('UIKit notification service unavailable')
}

fn missing_remove(_ &Resource, _ &Resource) { panic('iOS native operation unavailable') }

fn missing_display_task(_ &Resource, _ &Resource, _ DisplayTask) Resource {
	panic('foreground event scheduler unavailable')
}

fn missing_run(_ &Resource, _ &IosPlatform, _ Callback) {
	panic('UIKit application runner unavailable')
}

fn missing_flag(_ &Resource) bool { panic('UIKit main-thread service unavailable') }

fn missing_scene(_ &Resource) SceneWindows { panic('UIKit scene service unavailable') }

fn missing_objects(_ &Resource) NativeObjects { panic('UIKit object enumeration unavailable') }

fn missing_related(_ &Resource, _ &Resource) NativeObjects {
	panic('UIKit controller service unavailable')
}

fn missing_object_flag(_ &Resource, _ &Resource) bool { panic('UIKit object query unavailable') }

fn missing_style(_ &Resource, _ &Resource) ControllerStyle {
	panic('UIKit trait collection unavailable')
}

fn missing_dismiss(_ &Resource, _ &Resource, _ bool) { panic('UIKit dismissal unavailable') }

fn missing_url(_ &Resource, _ &string) NativeObjects { panic('NSURL parser unavailable') }

fn missing_safari(_ &Resource, _ &Resource) Resource {
	panic('SafariServices initializer unavailable')
}

fn missing_present(_ &Resource, _ &Resource, _ &Resource, _ bool) {
	panic('UIKit presentation unavailable')
}

fn missing_resource(_ &Resource) Resource { panic('UIKit display service unavailable') }

fn missing_window(_ &Resource, _ u64, _ WindowParams, _ &IosPlatform) !Resource {
	return error('IosWindow factory unavailable')
}

fn missing_string(_ &Resource) string { panic('NSBundle path unavailable') }

fn missing_set_string(_ &Resource, _ &string) { panic('UIPasteboard unavailable') }

fn missing_optional_string(_ &Resource) ?string { panic('UIPasteboard unavailable') }

fn missing_background(_ &Resource, _ &Resource, _ CredentialJob) Task {
	panic('background scheduler unavailable')
}

fn missing_write(_ &Resource, _ &string, _ &string, _ &[]u8) ! {
	return error('Apple keychain unavailable')
}

fn missing_read(_ &Resource, _ &string) !CredentialResult {
	return error('Apple keychain unavailable')
}

fn missing_delete(_ &Resource, _ &string) ! { return error('Apple keychain unavailable') }

fn missing_thermal(_ &Resource) ThermalState { panic('process thermal service unavailable') }

fn missing_power(_ &Resource) PowerMode { panic('process power service unavailable') }

fn missing_process_observer(_ &Resource, _ &Resource, _ Callback) Resource {
	panic('process notification service unavailable')
}

fn missing_log(_ &Resource, _ LogLevel, _ &string) { panic('native logger unavailable') }
