// SPDX-License-Identifier: GPL-3.0-or-later
module uiscrollbar

import sync.arc

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

fn no_release(_ u64) {}

@[markused]
fn (mut resource Resource) drop() {
	if !resource.released {
		resource.released = true
		if resource.id != 0 { resource.release(resource.id) }
	}
}

pub struct HandleOps {
pub:
	max_offset   fn (&Resource, HandleKind) Point  = missing_point
	set_offset   fn (&Resource, HandleKind, Point) = missing_set
	offset       fn (&Resource, HandleKind) Point  = missing_point
	viewport     fn (&Resource, HandleKind) Bounds = missing_bounds
	drag_started fn (&Resource)                    = missing_drag
	drag_ended   fn (&Resource)                    = missing_drag
}

fn missing_point(_ &Resource, _ HandleKind) Point { panic('GPUI scroll handle adapter missing') }

fn missing_set(_ &Resource, _ HandleKind, _ Point) { panic('GPUI set_offset adapter missing') }

fn missing_bounds(_ &Resource, _ HandleKind) Bounds { panic('GPUI viewport adapter missing') }

fn missing_drag(_ &Resource) { panic('GPUI ListState drag adapter missing') }

struct HandleData implements Owned {
	native Resource
	ops    HandleOps
	kind   HandleKind
}

pub struct ScrollHandle implements Owned, IClone, Drop {
mut:
	owner arc.Arc[uiscrollbar.HandleData]
}

pub fn new_handle(native Resource, ops HandleOps, kind HandleKind) ScrollHandle {
	return ScrollHandle{ owner: arc.new(HandleData{native, ops, kind}) }
}

pub fn (handle &ScrollHandle) clone() ScrollHandle {
	return ScrollHandle{ owner: handle.owner.clone() }
}

@[markused]
fn (mut handle ScrollHandle) drop() { handle.owner.drop() }

pub fn (handle &ScrollHandle) max_offset() Point {
	d := handle.owner.get()
	return d.ops.max_offset(&d.native, d.kind)
}

pub fn (handle &ScrollHandle) set_offset(point Point) {
	d := handle.owner.get()
	d.ops.set_offset(&d.native, d.kind, point)
}

pub fn (handle &ScrollHandle) offset() Point {
	d := handle.owner.get()
	return d.ops.offset(&d.native, d.kind)
}

pub fn (handle &ScrollHandle) viewport() Bounds {
	d := handle.owner.get()
	return d.ops.viewport(&d.native, d.kind)
}

pub fn (handle &ScrollHandle) drag_started() {
	d := handle.owner.get()
	if d.kind == .list { d.ops.drag_started(&d.native) }
}

pub fn (handle &ScrollHandle) drag_ended() {
	d := handle.owner.get()
	if d.kind == .list { d.ops.drag_ended(&d.native) }
}

pub fn (handle &ScrollHandle) scrollable_along(axis Axis) bool {
	return handle.max_offset().along(axis) > 0
}

pub fn (handle &ScrollHandle) content_size() Size {
	viewport := handle.viewport().size
	offset := handle.max_offset()
	return Size{viewport.width + offset.x, viewport.height + offset.y}
}

pub fn (handle &'a ScrollHandle) native['a]() &'a Resource { return &handle.owner.get().native }

pub struct Theme {
pub:
	thumb          Color
	thumb_hover    Color
	thumb_active   Color
	surface        Color
	border_variant Color
}

pub enum SettingsSource {
	application
	auto_hide
}

pub struct Host implements Owned {
pub:
	native                Resource
	create_handle         fn (&Resource) ScrollHandle                                     = missing_handle
	entity_id             fn (&Resource) u64                                              = missing_entity
	notify                fn (&Resource, u64)                                             = missing_notify
	system_auto_hide      fn (&Resource) ?bool                                            = no_system_setting
	observe_settings      fn (&Resource, SettingsCallback) Resource                       = missing_observe
	schedule_hide         fn (&Resource, u64, HideJob) Resource                           = missing_timer
	observe_global        fn (&Resource, SettingsSource, GlobalSettingsCallback) Resource = missing_global
	mark_settings_changed fn (&Resource) = missing_settings_mark
	detach                fn (Resource)  = missing_detach
	insert_hitbox         fn (&Resource, Bounds, HitboxBehavior) u64 = missing_hitbox
	request_layout        fn (&Resource, LayoutRequest) u64          = missing_layout
	request_animation     fn (&Resource)              = missing_animation
	color_min             fn (Color, Color) Color     = missing_color
	color_blend           fn (Color, Color) Color     = missing_color
	ease_in_out           fn (f32) f32                = missing_ease
	inner_corner_radius   fn (f32, f32, f32, f32) f32 = missing_radius
	log_error             fn (&Resource, &string)     = missing_log
}

fn missing_handle(_ &Resource) ScrollHandle { panic('GPUI ScrollHandle::new adapter missing') }

fn missing_entity(_ &Resource) u64 { panic('GPUI entity id adapter missing') }

fn missing_notify(_ &Resource, _ u64) { panic('GPUI notify adapter missing') }

fn no_system_setting(_ &Resource) ?bool { return none }

fn missing_observe(_ &Resource, callback SettingsCallback) Resource {
	drop_owned(callback)
	panic('GPUI settings observer adapter missing')
}

fn missing_timer(_ &Resource, _ u64, job HideJob) Resource {
	drop_owned(job)
	panic('GPUI timer adapter missing')
}

fn missing_global(_ &Resource, _ SettingsSource, callback GlobalSettingsCallback) Resource {
	drop_owned(callback)
	panic('GPUI global observer adapter missing')
}

fn missing_settings_mark(_ &Resource) { panic('GPUI scrollbar settings marker adapter missing') }

fn missing_detach(resource Resource) {
	drop_owned(resource)
	panic('GPUI detached subscription adapter missing')
}

fn missing_hitbox(_ &Resource, _ Bounds, _ HitboxBehavior) u64 {
	panic('GPUI hitbox adapter missing')
}

fn missing_layout(_ &Resource, _ LayoutRequest) u64 { panic('GPUI layout adapter missing') }

fn missing_animation(_ &Resource) { panic('GPUI animation adapter missing') }

fn missing_color(_ Color, _ Color) Color { panic('GPUI Hsla color adapter missing') }

fn missing_ease(_ f32) f32 { panic('GPUI easing adapter missing') }

fn missing_radius(_ f32, _ f32, _ f32, _ f32) f32 {
	panic('ui inner_corner_radius adapter missing')
}

fn missing_log(_ &Resource, message &string) { eprintln(*message) }

pub struct HostOwner implements Owned, IClone, Drop {
mut:
	inner arc.Arc[uiscrollbar.Host]
}

pub fn new_host(host Host) HostOwner { return HostOwner{ inner: arc.new(host) } }

pub fn (host &HostOwner) clone() HostOwner { return HostOwner{ inner: host.inner.clone() } }

@[markused]
fn (mut host HostOwner) drop() { host.inner.drop() }

pub fn (host &'a HostOwner) get['a]() &'a Host { return host.inner.get() }

pub fn observe_scrollbar_settings(host &HostOwner) {
	h := host.get()
	h.detach(h.observe_global(&h.native, .application, GlobalSettingsCallback{ host: host.clone() }))
	h.detach(h.observe_global(&h.native, .auto_hide, GlobalSettingsCallback{ host: host.clone() }))
}

pub struct GlobalSettingsCallback implements Owned {
	host HostOwner
}

pub fn (callback &GlobalSettingsCallback) invoke() {
	host := callback.host.get()
	host.mark_settings_changed(&host.native)
}
