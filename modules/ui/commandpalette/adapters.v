// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

import sync.arc

pub struct ModalStatus {
pub:
	palette_active bool
	any_active     bool
}

pub struct Host implements Owned {
pub:
	native              Resource
	register_settings   fn (&Resource) = missing_unit
	init_hooks          fn (&Resource) = missing_unit
	observe_new         fn (&Resource, RegistrationObserver) Resource = missing_observe
	detach_subscription fn (Resource)                                = missing_detach_resource
	register_toggle     fn (&Resource, &Entity, ToggleAction)        = missing_register
	modal_status        fn (&Resource, &Entity) ModalStatus          = missing_modal
	hide_modal          fn (&Resource, &Entity) bool                 = missing_hide
	focused             fn (&Resource) []Entity                      = missing_focused
	show_modal          fn (&Resource, &Entity, PaletteFactory)      = missing_show
	available_actions   fn (&Resource) []Action                      = missing_actions
	is_hidden           fn (&Resource, &Action) bool                 = no_filter
	create_palette      fn (&Resource) Resource                      = missing_native
	create_picker       fn (&Resource, PickerConfig) Resource        = missing_picker
	bind_picker         fn (&Resource, WeakPicker)                   = missing_bind
	set_query           fn (&Resource, &Resource, &string)           = missing_query
	focus_handle        fn (&Resource, &Resource) Entity             = missing_focus_handle
	refresh             fn (&Resource, &Resource)                    = missing_native_update
	emit_dismiss        fn (&Resource, &Resource)                    = missing_native_update
	focus               fn (&Resource, &Entity)                      = missing_focus
	dispatch            fn (&Resource, Action)                       = missing_dispatch
	make_action         fn (&Resource, UiActionRequest) Action       = missing_make_action
	key_binding         fn (&Resource, &Action, &Entity) KeyBinding  = missing_binding
	control_binding     fn (&Resource, UiAction, &Entity) KeyBinding = missing_control_binding
	command_alias       fn (&Resource, &string) ?string              = no_alias
	use_history         fn (&Resource) bool                                      = default_history
	command_usage       fn (&Resource) ![]UsageEntry                             = missing_usage
	recent_queries      fn (&Resource) ![]string                                 = missing_recent
	is_zed_link         fn (&Resource, &string) bool                             = missing_link
	intercept           fn (&Resource, &string, WeakEntity) []Resource           = no_intercept
	await_intercept     fn (&Resource, &Resource) InterceptResult                = missing_intercept
	fuzzy_match         fn (&Resource, &[]Candidate, &string, int) []StringMatch = missing_fuzzy
	spawn_background    fn (&Resource, BackgroundJob) Resource                   = missing_background
	spawn_receiver      fn (&Resource, ReceiverJob) Resource                     = missing_receiver
	spawn_history       fn (&Resource, HistoryJob) Resource                      = missing_history
	spawn_invocation    fn (&Resource, InvocationJob) Resource                   = missing_invocation
	detach              fn (Task) = missing_detach_task
	block_timeout       fn (&Resource, &Receiver, u64) Delivery   = missing_block
	delete_history      fn (&Resource, &string) !                 = missing_delete
	write_invocation    fn (&Resource, &string, &string) !        = missing_write
	telemetry           fn (&Resource, &string, &string, &string) = missing_telemetry
	prevent_default     fn (&Resource)          = missing_unit
	stop_propagation    fn (&Resource)          = missing_unit
	log                 fn (&Resource, &string) = default_log
}

fn missing_unit(_ &Resource) { panic('GPUI application service adapter missing') }

fn missing_observe(_ &Resource, observer RegistrationObserver) Resource {
	drop_owned(observer)
	panic('GPUI observe_new adapter missing')
}

fn missing_detach_resource(resource Resource) {
	drop_owned(resource)
	panic('GPUI detached subscription adapter missing')
}

fn missing_register(_ &Resource, _ &Entity, action ToggleAction) {
	drop_owned(action)
	panic('Workspace register_action adapter missing')
}

fn missing_modal(_ &Resource, _ &Entity) ModalStatus {
	panic('Workspace modal state adapter missing')
}

fn missing_hide(_ &Resource, _ &Entity) bool { panic('Workspace hide_modal adapter missing') }

fn missing_focused(_ &Resource) []Entity { panic('Window focused adapter missing') }

fn missing_show(_ &Resource, _ &Entity, factory PaletteFactory) {
	drop_owned(factory)
	panic('Workspace toggle_modal adapter missing')
}

fn missing_actions(_ &Resource) []Action { panic('Window available_actions adapter missing') }

fn no_filter(_ &Resource, _ &Action) bool { return false }

fn missing_native(_ &Resource) Resource { panic('GPUI palette entity adapter missing') }

fn missing_picker(_ &Resource, _ PickerConfig) Resource {
	panic('GPUI uniform-list picker adapter missing')
}

fn missing_bind(_ &Resource, weak WeakPicker) {
	drop_owned(weak)
	panic('GPUI picker binding adapter missing')
}

fn missing_query(_ &Resource, _ &Resource, _ &string) { panic('Picker set_query adapter missing') }

fn missing_focus_handle(_ &Resource, _ &Resource) Entity {
	panic('Picker focus_handle adapter missing')
}

fn missing_native_update(_ &Resource, _ &Resource) {
	panic('GPUI picker refresh/dismiss adapter missing')
}

fn missing_focus(_ &Resource, _ &Entity) { panic('Window focus adapter missing') }

fn missing_dispatch(_ &Resource, action Action) {
	drop_owned(action)
	panic('Window dispatch_action adapter missing')
}

fn missing_make_action(_ &Resource, request UiActionRequest) Action {
	drop_owned(request)
	panic('zed_actions constructor adapter missing')
}

fn missing_binding(_ &Resource, _ &Action, _ &Entity) KeyBinding {
	panic('KeyBinding::for_action_in adapter missing')
}

fn missing_control_binding(_ &Resource, _ UiAction, _ &Entity) KeyBinding {
	panic('menu key binding adapter missing')
}

fn no_alias(_ &Resource, _ &string) ?string { return none }

fn default_history(_ &Resource) bool { return true }

fn missing_usage(_ &Resource) ![]UsageEntry {
	return error('CommandPaletteDB list_commands_used adapter missing')
}

fn missing_recent(_ &Resource) ![]string {
	return error('CommandPaletteDB list_recent_queries adapter missing')
}

fn missing_link(_ &Resource, _ &string) bool { panic('parse_zed_link adapter missing') }

fn no_intercept(_ &Resource, _ &string, workspace WeakEntity) []Resource {
	drop_owned(workspace)
	return []Resource{}
}

fn missing_intercept(_ &Resource, _ &Resource) InterceptResult {
	panic('command interceptor task adapter missing')
}

fn missing_fuzzy(_ &Resource, _ &[]Candidate, _ &string, _ int) []StringMatch {
	panic('fuzzy_nucleo match_strings_async adapter missing')
}

fn missing_background(_ &Resource, job BackgroundJob) Resource {
	drop_owned(job)
	panic('background executor adapter missing')
}

fn missing_receiver(_ &Resource, job ReceiverJob) Resource {
	drop_owned(job)
	panic('foreground receiver task adapter missing')
}

fn missing_history(_ &Resource, job HistoryJob) Resource {
	drop_owned(job)
	panic('command-history task adapter missing')
}

fn missing_invocation(_ &Resource, job InvocationJob) Resource {
	drop_owned(job)
	panic('command-invocation task adapter missing')
}

fn missing_detach_task(task Task) {
	drop_owned(task)
	panic('task detach adapter missing')
}

fn missing_block(_ &Resource, _ &Receiver, _ u64) Delivery {
	panic('foreground block_with_timeout adapter missing')
}

fn missing_delete(_ &Resource, _ &string) ! {
	return error('CommandPaletteDB delete_command_history adapter missing')
}

fn missing_write(_ &Resource, _ &string, _ &string) ! {
	return error('CommandPaletteDB write_command_invocation adapter missing')
}

fn missing_telemetry(_ &Resource, _ &string, _ &string, _ &string) {
	panic('telemetry event adapter missing')
}

fn default_log(_ &Resource, message &string) { eprintln(*message) }

pub struct HostOwner implements Owned, IClone, Drop {
mut:
	owner arc.Arc[commandpalette.Host]
}

pub fn new_host(host Host) HostOwner { return HostOwner{ owner: arc.new(host) } }

pub fn (host &HostOwner) clone() HostOwner { return HostOwner{ owner: host.owner.clone() } }

@[markused]
fn (mut host HostOwner) drop() { host.owner.drop() }

pub fn (host &'a HostOwner) get['a]() &'a Host { return host.owner.get() }

fn (host &HostOwner) log(message string) {
	h := host.get()
	h.log(&h.native, &message)
}
