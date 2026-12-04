// SPDX-License-Identifier: Apache-2.0
module macosplatform

import sync.arc

pub const mac_platform_ivar_name = 'platform'

pub fn build_classes(host Host) arc.Arc[macosplatform.Classes] {
	app_class := host.object(NativeCall{ op: .register_class, texts: ['GPUIApplication', 'NSApplication'] })
	host.perform(NativeCall{ op: .add_ivar, objects: [app_class.clone()], texts: [
		mac_platform_ivar_name,
		'^v',
	] })
	host.perform(NativeCall{ op: .register_class_finish, objects: [app_class.clone()] })
	delegate := host.object(NativeCall{ op: .register_class, texts: [
		'GPUIApplicationDelegate',
		'NSResponder',
	] })
	host.perform(NativeCall{ op: .add_ivar, objects: [delegate.clone()], texts: [
		mac_platform_ivar_name,
		'^v',
	] })
	add_method(&host, &delegate, 'applicationWillFinishLaunching:', .will_finish_launching, .notification)
	add_method(&host, &delegate, 'applicationDidFinishLaunching:', .did_finish_launching, .notification)
	add_method(&host, &delegate, 'applicationShouldHandleReopen:hasVisibleWindows:', .reopen, .reopen)
	add_method(&host, &delegate, 'applicationWillTerminate:', .terminate, .notification)
	add_method(&host, &delegate, 'handleGPUIMenuItem:', .menu_item, .item_void)
	// Add menu item handlers so that OS save panels have the correct key commands
	for selector in ['cut:', 'copy:', 'paste:', 'selectAll:', 'undo:', 'redo:'] {
		add_method(&host, &delegate, selector, .menu_item, .item_void)
	}
	add_method(&host, &delegate, 'validateMenuItem:', .validate_menu_item, .item_bool)
	add_method(&host, &delegate, 'menuWillOpen:', .menu_open, .notification)
	add_method(&host, &delegate, 'applicationDockMenu:', .dock_menu, .object)
	add_method(&host, &delegate, 'application:openURLs:', .open_urls, .urls)
	add_method(&host, &delegate, 'onKeyboardLayoutChange:', .keyboard_layout, .notification)
	add_method(&host, &delegate, 'onScreenParametersChange:', .screen_parameters, .notification)
	add_method(&host, &delegate, 'onSystemSleep:', .sleep, .notification)
	add_method(&host, &delegate, 'onSystemWake:', .wake, .notification)
	host.perform(NativeCall{ op: .register_class_finish, objects: [delegate.clone()] })
	return arc.new(Classes{ application: app_class, delegate: delegate })
}

fn add_method(host &Host, class &arc.Arc[macosplatform.Resource], selector string, handler HandlerKind, signature NativeSignature) {
	host.perform(NativeCall{ op: .add_method, objects: [class.clone()], texts: [selector], handler: handler, signature: signature })
}

/// The activation policy that stands for a windowing mode: an app is headless while it has no
/// Dock icon or menu bar.
pub fn activation_policy_for(request WindowingRequest) ActivationPolicy {
	return match request {
		.headless { .accessory }
		.windowed { .regular }
	}
}

pub fn native_activation_policy(policy ActivationPolicy) i64 {
	return match policy {
		.regular { i64(0) }
		.accessory { i64(1) }
	}
}

pub fn new_platform(headless bool, classes arc.Arc[macosplatform.Classes], host Host) Platform {
	if !host.flag(NativeCall{ op: .main_thread_marker }) {
		panic('Mac platform not created on main thread')
	}
	dispatcher := host.object(NativeCall{ op: .new_dispatcher })
	defer { drop_owned(dispatcher) }
	mut systems := []arc.Arc[macosplatform.Resource]{}
	if host.font_kit {
		systems << host.object(NativeCall{ op: .new_text_system })
	} else {
		if !headless {
			host.log_message('gpui_macos was compiled without the `font-kit` feature, so no text will be rendered.')
		}
		systems << host.object(NativeCall{ op: .new_noop_text_system })
	}
	layout := host.object(NativeCall{ op: .new_keyboard_layout })
	id := host.text(NativeCall{ op: .keyboard_layout_id, objects: [layout.clone()] })
	mapper := host.object(NativeCall{ op: .new_keyboard_mapper, texts: [id] })
	drop_owned(layout)
	owner := arc.new(PlatformCell{
		host:    host
		classes: classes
		data:    PlatformData{
			headless:           headless
			policy:             .regular
			text_system:        systems.pop()
			background:         host.object(NativeCall{ op: .new_background_executor, objects: [dispatcher.clone()] })
			foreground:         host.object(NativeCall{ op: .new_foreground_executor, objects: [dispatcher.clone()] })
			renderer:           host.object(NativeCall{ op: .new_renderer_context })
			general_pasteboard: host.optional_object(NativeCall{ op: .general_pasteboard })
			find_pasteboard:    host.optional_object(NativeCall{ op: .find_pasteboard })
			keyboard_mapper:    mapper
			cursor_visible:     arc.new_atomic(true)
			notifications:      host.object(NativeCall{ op: .new_notifications })
		}
	})
	mut inner := unsafe { owner.get() }
	inner.mutex.value.init()
	inner.mutex.initialized = true
	return Platform{ inner: owner }
}

fn application(owner &Platform) arc.Arc[macosplatform.Resource] {
	return owner.get().host.object(NativeCall{ op: .shared_application, objects: [owner.get().classes.get().application.clone()] })
}

pub fn platform_info() PlatformInfo { return PlatformInfo{} }

pub fn background_executor(owner &Platform) arc.Arc[macosplatform.Resource] {
	guard := owner.get().borrow_mut()
	value := guard.data.background.clone()
	drop_owned(guard)
	return value
}

pub fn foreground_executor(owner &Platform) arc.Arc[macosplatform.Resource] {
	guard := owner.get().borrow_mut()
	value := guard.data.foreground.clone()
	drop_owned(guard)
	return value
}

pub fn text_system(owner &Platform) arc.Arc[macosplatform.Resource] {
	guard := owner.get().borrow_mut()
	value := guard.data.text_system.clone()
	drop_owned(guard)
	return value
}

pub fn keyboard_mapper(owner &Platform) arc.Arc[macosplatform.Resource] {
	guard := owner.get().borrow_mut()
	value := guard.data.keyboard_mapper.clone()
	drop_owned(guard)
	return value
}

pub fn keyboard_layout(owner &Platform) arc.Arc[macosplatform.Resource] {
	return owner.get().host.object(NativeCall{ op: .new_keyboard_layout })
}

pub fn os_version(host &Host) Version {
	reply := host.native(NativeCall{ op: .os_version })
	version := Version{ major: reply.get().version.major, minor: reply.get().version.minor, patch: reply.get().version.patch }
	drop_owned(reply)
	return version
}

pub fn run(owner &Platform, callback Callback) {
	guard := owner.get().borrow_mut()
	headless := guard.data.headless
	drop_owned(guard)
	if headless {
		args := CallbackArgs{}
		callback.invoke(&callback.native, owner, &args)
		drop_owned(callback)
		owner.get().host.perform(NativeCall{ op: .run_loop })
	} else {
		install_callback(owner, .finish_launching, callback)
	}
	app := application(owner)
	defer { drop_owned(app) }
	mut state := owner.get().borrow_mut()
	state.data.application_created = true
	policy := state.data.policy
	drop_owned(state)
	// An accessory app must not register in the Dock during launch. Regular is
	// applied in did_finish_launching so unbundled menu bars remain clickable.
	if policy == .accessory {
		owner.get().host.perform(NativeCall{ op: .set_activation_policy, objects: [app.clone()], number: native_activation_policy(policy) })
	}
	delegate := owner.get().host.object(NativeCall{ op: .new_delegate, objects: [owner.get().classes.get().delegate.clone()] })
	owner.get().host.perform(NativeCall{ op: .set_delegate, objects: [app.clone(), delegate.clone()] })
	owner.get().host.perform(NativeCall{ op: .set_platform_ivar, objects: [app.clone()], platforms: [platform_object(owner)] })
	owner.get().host.perform(NativeCall{ op: .set_platform_ivar, objects: [delegate.clone()], platforms: [platform_object(owner)] })
	drop_owned(delegate)
	owner.get().host.perform(NativeCall{ op: .run_application, objects: [app.clone()] })
	owner.get().host.perform(NativeCall{ op: .clear_platform_ivar, objects: [app.clone()] })
	current_delegate := owner.get().host.object(NativeCall{ op: .delegate, objects: [app.clone()] })
	owner.get().host.perform(NativeCall{ op: .clear_platform_ivar, objects: [current_delegate] })
	mut finished := owner.get().borrow_mut()
	finished.data.application_created = false
	drop_owned(finished)
}

pub fn set_activation_policy(owner &Platform, policy ActivationPolicy) {
	mut guard := owner.get().borrow_mut()
	guard.data.policy = policy
	apply := guard.data.application_created && !guard.data.headless
	drop_owned(guard)
	if apply {
		owner.get().host.perform(NativeCall{ op: .set_activation_policy, objects: [application(owner)], number: native_activation_policy(policy) })
	}
}

pub fn set_initial_windowing(owner &Platform, request WindowingRequest) {
	set_activation_policy(owner, activation_policy_for(request))
}

pub fn request_windowing(owner &Platform, request WindowingRequest) Task {
	guard := owner.get().borrow_mut()
	headless := guard.data.headless
	current := guard.data.policy
	drop_owned(guard)
	if headless {
		return failed_task('a platform created headless has no application to switch windowing modes')
	}
	policy := activation_policy_for(request)
	if current == policy {
		return failed_task(if request == .headless {
			'already headless'
		} else {
			'already windowed'
		})
	}
	set_activation_policy(owner, policy)
	return ready_task(TaskResult{ done: true })
}

pub fn graphical_environment(owner &Platform) ?string {
	guard := owner.get().borrow_mut()
	visible := !guard.data.headless && guard.data.policy == .regular
	drop_owned(guard)
	if !visible { return none }
	return owner.get().host.text(NativeCall{ op: .detect_graphical_environment })
}

pub fn activate(owner &Platform, ignoring_other_apps bool) {
	owner.get().host.perform(NativeCall{ op: .activate, objects: [application(owner)], flag: ignoring_other_apps })
}

pub fn hide(owner &Platform) {
	owner.get().host.perform(NativeCall{ op: .hide, objects: [application(owner)] })
}

pub fn hide_other_apps(owner &Platform) {
	owner.get().host.perform(NativeCall{ op: .hide_other_apps, objects: [application(owner)] })
}

pub fn unhide_other_apps(owner &Platform) {
	owner.get().host.perform(NativeCall{ op: .unhide_other_apps, objects: [application(owner)] })
}
