// SPDX-License-Identifier: Apache-2.0
module visualtestcontext

pub enum ServiceKind {
	dispatcher
	background_executor
	foreground_executor
	platform_text_system
}

pub enum BuiltinKind {
	noop_assets
	http_404
}

// Concrete GPUI entity/window/global operations are sibling-service boundaries.
// A host uses retained Resources for real AppCell values, never state snapshots.
pub struct AppApi {
	set_mode           fn (&Resource, GpuiMode) = missing_mode
	open_window        fn (mut App, WindowOptions, WindowBuilder) !WindowHandle = missing_open_window
	begin_window       fn (mut App, WindowHandle) !Window                       = missing_begin_window
	end_window         fn (mut App, Window)                            = missing_end_window
	find_window        fn (&App, u64) ?WindowHandle                    = missing_find_window
	read_window        fn (&App, WindowHandle, &string) !Entity        = missing_read_window
	new_entity         fn (mut App, string, EntityBuilder) Entity      = missing_new_entity
	reserve_entity     fn (mut App, string) Reservation                = missing_reservation
	insert_entity      fn (mut App, Reservation, EntityBuilder) Entity = missing_insert_entity
	entity_value       fn (&App, &Entity) Value                        = missing_entity_value
	lease_entity       fn (mut App, &Entity) EntityLease               = missing_entity_lease
	end_entity_lease   fn (mut App, EntityLease)                       = missing_end_entity_lease
	has_global         fn (&App, &string) bool                         = missing_has_global
	global_value       fn (&App, &string) Value                        = missing_global
	set_global         fn (mut App, string, Value)                     = missing_set_global
	lease_global       fn (mut App, &string) GlobalLease               = missing_global_lease
	end_global_lease   fn (mut App, GlobalLease)                       = missing_end_global_lease
	platform_os        fn (&App) string                     = missing_os
	parse_keystroke    fn (&string, &string) !Keystroke     = missing_keystroke
	dispatch_keystroke fn (mut Window, Keystroke, mut App)  = missing_dispatch_key
	dispatch_event     fn (mut Window, MouseEvent, mut App) = missing_dispatch_event
	dispatch_action    fn (mut Window, Action, mut App)     = missing_dispatch_action
	render_to_image    fn (mut Window) !Image               = missing_image
}

pub struct AppApiDefinition {
pub:
	set_mode           fn (&Resource, GpuiMode) = missing_mode
	open_window        fn (mut App, WindowOptions, WindowBuilder) !WindowHandle = missing_open_window
	begin_window       fn (mut App, WindowHandle) !Window                       = missing_begin_window
	end_window         fn (mut App, Window)                            = missing_end_window
	find_window        fn (&App, u64) ?WindowHandle                    = missing_find_window
	read_window        fn (&App, WindowHandle, &string) !Entity        = missing_read_window
	new_entity         fn (mut App, string, EntityBuilder) Entity      = missing_new_entity
	reserve_entity     fn (mut App, string) Reservation                = missing_reservation
	insert_entity      fn (mut App, Reservation, EntityBuilder) Entity = missing_insert_entity
	entity_value       fn (&App, &Entity) Value                        = missing_entity_value
	lease_entity       fn (mut App, &Entity) EntityLease               = missing_entity_lease
	end_entity_lease   fn (mut App, EntityLease)                       = missing_end_entity_lease
	has_global         fn (&App, &string) bool                         = missing_has_global
	global_value       fn (&App, &string) Value                        = missing_global
	set_global         fn (mut App, string, Value)                     = missing_set_global
	lease_global       fn (mut App, &string) GlobalLease               = missing_global_lease
	end_global_lease   fn (mut App, GlobalLease)                       = missing_end_global_lease
	platform_os        fn (&App) string                     = missing_os
	parse_keystroke    fn (&string, &string) !Keystroke     = missing_keystroke
	dispatch_keystroke fn (mut Window, Keystroke, mut App)  = missing_dispatch_key
	dispatch_event     fn (mut Window, MouseEvent, mut App) = missing_dispatch_event
	dispatch_action    fn (mut Window, Action, mut App)     = missing_dispatch_action
	render_to_image    fn (mut Window) !Image               = missing_image
}

// All function pointers must be named or noncapturing; retained state belongs
// in Resource handles. This is the native FFI/adapter construction boundary.
@[unsafe]
pub fn app_api(definition AppApiDefinition) AppApi {
	return AppApi{ set_mode: definition.set_mode, open_window: definition.open_window, begin_window: definition.begin_window, end_window: definition.end_window, find_window: definition.find_window, read_window: definition.read_window, new_entity: definition.new_entity, reserve_entity: definition.reserve_entity, insert_entity: definition.insert_entity, entity_value: definition.entity_value, lease_entity: definition.lease_entity, end_entity_lease: definition.end_entity_lease, has_global: definition.has_global, global_value: definition.global_value, set_global: definition.set_global, lease_global: definition.lease_global, end_global_lease: definition.end_global_lease, platform_os: definition.platform_os, parse_keystroke: definition.parse_keystroke, dispatch_keystroke: definition.dispatch_keystroke, dispatch_event: definition.dispatch_event, dispatch_action: definition.dispatch_action, render_to_image: definition.render_to_image }
}

pub struct NativeApi {
	app                    AppApi
	create_visual_platform fn (Resource, u64) Resource                = missing_platform
	service                fn (&Resource, ServiceKind) Resource       = missing_service
	builtin                fn (BuiltinKind) Resource                  = missing_builtin
	create_text_system     fn (Resource) Resource                     = missing_text
	create_app             fn (Resource, Resource, Resource) Resource = missing_app
	capture_supported      fn (&Resource) bool                        = missing_bool
	run_until_parked       fn (&Resource)                  = missing_park
	advance_clock          fn (&Resource, i64)             = missing_advance
	spawn                  fn (&Resource, Future) Resource = missing_spawn
	timer                  fn (&Resource, i64) Resource    = missing_timer
	timer_ready            fn (&Resource) bool             = missing_bool
	now                    fn (&Resource) i64              = missing_now
	write_clipboard        fn (&Resource, ClipboardItem)   = missing_write_clipboard
	read_clipboard         fn (&Resource) ?ClipboardItem   = missing_read_clipboard
}

pub struct NativeApiDefinition {
pub:
	app                    AppApi
	create_visual_platform fn (Resource, u64) Resource                = missing_platform
	service                fn (&Resource, ServiceKind) Resource       = missing_service
	builtin                fn (BuiltinKind) Resource                  = missing_builtin
	create_text_system     fn (Resource) Resource                     = missing_text
	create_app             fn (Resource, Resource, Resource) Resource = missing_app
	capture_supported      fn (&Resource) bool                        = missing_bool
	run_until_parked       fn (&Resource)                  = missing_park
	advance_clock          fn (&Resource, i64)             = missing_advance
	spawn                  fn (&Resource, Future) Resource = missing_spawn
	timer                  fn (&Resource, i64) Resource    = missing_timer
	timer_ready            fn (&Resource) bool             = missing_bool
	now                    fn (&Resource) i64              = missing_now
	write_clipboard        fn (&Resource, ClipboardItem)   = missing_write_clipboard
	read_clipboard         fn (&Resource) ?ClipboardItem   = missing_read_clipboard
}

// All function pointers must be named or noncapturing; retained state belongs
// in Resource handles. This is the native FFI/adapter construction boundary.
@[unsafe]
pub fn native_api(definition NativeApiDefinition) NativeApi {
	return NativeApi{ app: definition.app, create_visual_platform: definition.create_visual_platform, service: definition.service, builtin: definition.builtin, create_text_system: definition.create_text_system, create_app: definition.create_app, capture_supported: definition.capture_supported, run_until_parked: definition.run_until_parked, advance_clock: definition.advance_clock, spawn: definition.spawn, timer: definition.timer, timer_ready: definition.timer_ready, now: definition.now, write_clipboard: definition.write_clipboard, read_clipboard: definition.read_clipboard }
}

fn missing_platform(_ Resource, _ u64) Resource {
	panic('VisualTestPlatform constructor unavailable')
}

fn missing_service(_ &Resource, _ ServiceKind) Resource {
	panic('GPUI platform service unavailable')
}

fn missing_builtin(_ BuiltinKind) Resource { panic('GPUI asset/HTTP service unavailable') }

fn missing_text(_ Resource) Resource { panic('TextSystem constructor unavailable') }

fn missing_app(_ Resource, _ Resource, _ Resource) Resource { panic('App constructor unavailable') }

fn missing_bool(_ &Resource) bool { panic('native capability/timer query unavailable') }

fn missing_park(_ &Resource) { panic('TestDispatcher unavailable') }

fn missing_advance(_ &Resource, _ i64) { panic('TestDispatcher clock unavailable') }

fn missing_spawn(_ &Resource, _ Future) Resource { panic('executor spawn unavailable') }

fn missing_timer(_ &Resource, _ i64) Resource { panic('executor timer unavailable') }

fn missing_now(_ &Resource) i64 { panic('monotonic clock unavailable') }

fn missing_write_clipboard(_ &Resource, _ ClipboardItem) { panic('platform clipboard unavailable') }

fn missing_read_clipboard(_ &Resource) ?ClipboardItem { panic('platform clipboard unavailable') }

fn missing_mode(_ &Resource, _ GpuiMode) { panic('App mode adapter unavailable') }

fn missing_open_window(mut _ App, _ WindowOptions, _ WindowBuilder) !WindowHandle {
	return error('App window creation unavailable')
}

fn missing_begin_window(mut _ App, _ WindowHandle) !Window {
	return error('App window update unavailable')
}

fn missing_end_window(mut _ App, _ Window) { panic('App window update completion unavailable') }

fn missing_find_window(_ &App, _ u64) ?WindowHandle { panic('App window lookup unavailable') }

fn missing_read_window(_ &App, _ WindowHandle, _ &string) !Entity {
	return error('App window read unavailable')
}

fn missing_new_entity(mut _ App, _ string, _ EntityBuilder) Entity {
	panic('App entity creation unavailable')
}

fn missing_reservation(mut _ App, _ string) Reservation {
	panic('App entity reservation unavailable')
}

fn missing_insert_entity(mut _ App, _ Reservation, _ EntityBuilder) Entity {
	panic('App entity insertion unavailable')
}

fn missing_entity_value(_ &App, _ &Entity) Value { panic('App entity read unavailable') }

fn missing_entity_lease(mut _ App, _ &Entity) EntityLease { panic('App entity update unavailable') }

fn missing_end_entity_lease(mut _ App, _ EntityLease) {
	panic('App entity update completion unavailable')
}

fn missing_has_global(_ &App, _ &string) bool { panic('App global lookup unavailable') }

fn missing_global(_ &App, _ &string) Value { panic('App global read unavailable') }

fn missing_set_global(mut _ App, _ string, _ Value) { panic('App global insertion unavailable') }

fn missing_global_lease(mut _ App, _ &string) GlobalLease { panic('App global update unavailable') }

fn missing_end_global_lease(mut _ App, _ GlobalLease) {
	panic('App global lease completion unavailable')
}

fn missing_os(_ &App) string { panic('App platform information unavailable') }

fn missing_keystroke(_ &string, _ &string) !Keystroke {
	return error('GPUI keystroke parser unavailable')
}

fn missing_dispatch_key(mut _ Window, _ Keystroke, mut _ App) {
	panic('Window keystroke dispatch unavailable')
}

fn missing_dispatch_event(mut _ Window, _ MouseEvent, mut _ App) {
	panic('Window event dispatch unavailable')
}

fn missing_dispatch_action(mut _ Window, _ Action, mut _ App) {
	panic('Window action dispatch unavailable')
}

fn missing_image(mut _ Window) !Image { return error('Window texture capture unavailable') }
