// SPDX-License-Identifier: Apache-2.0
module macoswindow

import sync.arc

pub fn open_window(runtime Runtime, handle u64, params WindowParams, cursor_visible arc.Atomic[bool], renderer_context NativeHandle) !MacWindow {
	assert params.titlebar.len <= 1 && params.tabbing_identifier.len <= 1
	renderer := required_object(&runtime, NativeCall{
		domain:   .renderer
		name:     'new_renderer'
		objects:  [renderer_context]
		booleans: [
			false,
			params.use_display_p3,
		]
	})!
	allows_tabs := params.tabbing_identifier.len > 0
	host_call(&runtime, NativeCall{ name: 'NSWindow.setAllowsAutomaticWindowTabbing:', booleans: [allows_tabs] })!
	mut style := WindowStyle.titled | .full_size_content_view
	mut transparent := true
	mut traffic_position := ?Point(none)
	mut titles := []string{}
	if params.titlebar.len > 0 {
		style = .closable | .titled
		if params.is_resizable { style.set(.resizable) }
		if params.is_minimizable { style.set(.miniaturizable) }
		transparent = params.titlebar[0].appears_transparent
		if transparent { style.set(.full_size_content_view) }
		traffic_position = params.titlebar[0].traffic_light_position
		titles = params.titlebar[0].title.clone()
	}
	mut class_name := 'GPUIWindow'
	if params.kind != .normal { class_name = 'GPUIPanel' }
	if params.kind in [.popup, .anchored_popup] { style.set(.nonactivating_panel) }
	mut display := NativeReply{}
	if id := params.display_id {
		display = host_call(&runtime, NativeCall{ domain: .platform, name: 'MacDisplay.find_by_id', integers: [i64(id)] })!
	}
	if !display.present {
		display = host_call(&runtime, NativeCall{ domain: .platform, name: 'MacDisplay.primary' })!
	}
	let_screens := host_call(&runtime, NativeCall{ name: 'NSScreen.screens' })!
	mut target_screen := []NativeHandle{}
	for screen in let_screens.screens {
		if id := screen.display_id {
			if i64(id) == display.integer { target_screen = screen.object.clone() }
		}
	}
	if target_screen.len == 0 {
		target_screen = native_objects(&runtime, 0, 'NSScreen.mainScreen')!
	}
	mut screen_frame := Rect{}
	if target_screen.len > 0 { screen_frame = native_rect(&runtime, target_screen[0].id, 'frame')! }
	window_rect := Rect{ origin: Point{ x: screen_frame.origin.x + f64(f32(params.bounds.origin.x)), y: screen_frame.origin.y + f64(f32(display.rect.size.height) - f32(params.bounds.origin.y)) }, size: Size{ width: f64(f32(params.bounds.size.width)), height: f64(f32(params.bounds.size.height)) } }
	native := required_object(&runtime, NativeCall{
		name:     'alloc_initWithContentRect:styleMask:backing:defer:screen:'
		strings:  [
			class_name,
			'Buffered',
		]
		style:    style
		rect:     window_rect
		objects:  target_screen
		booleans: [false]
	})!
	assert native.id != 0
	host_call(&runtime, NativeCall{ target: native.id, name: 'registerForDraggedTypes:', strings: ['NSFilenamesPboardType'] })!
	host_call(&runtime, NativeCall{ target: native.id, name: 'setReleasedWhenClosed:', booleans: [false] })!
	return open_window_content_views(native_objects(&runtime, native.id, 'contentView')!, runtime, handle, params, cursor_visible, renderer, native, traffic_position, transparent, titles, window_rect)
}

fn open_window_content_views(content_views []NativeHandle, runtime Runtime, handle u64, params WindowParams, cursor_visible arc.Atomic[bool], renderer NativeHandle, native NativeHandle, traffic_position ?Point, transparent bool, titles []string, window_rect Rect) !MacWindow {
	defer { drop_owned(content_views) }

	if content_views.len == 0 { return error('NSWindow initialization returned no content view') }
	content_frame := native_rect(&runtime, content_views[0].id, 'bounds')!
	view := required_object(&runtime, NativeCall{ name: 'GPUIView.alloc_initWithFrame:', rect: content_frame })!
	assert view.id != 0
	uses_view_link := is_macos_version_at_least(&runtime, Version{ major: 14 })!
	window := MacWindow{
		state: WindowRef{
			core: arc.new(WindowCore{
				runtime: runtime
				closed:  arc.new_atomic(false)
				state:   WindowState{
					handle:                 handle
					native_window_id:       native.id
					native_view_id:         view.id
					native_window:          [native]
					native_view:            [view]
					renderer:               [renderer]
					cursor_visible:         [cursor_visible]
					frame_kind:             if uses_view_link {
						.view
					} else {
						.display_link
					}
					callbacks:              []CallbackSlot{len: 20}
					traffic_light_position: traffic_position
					transparent_titlebar:   transparent
					app_owns_titlebar_drag: params.app_owns_titlebar_drag
				}
			})
		}
	}
	state := clone_window_state(&window.state)
	core := state.core.get()
	if uses_view_link {
		link := required_object(&core.runtime, NativeCall{ domain: .display_link, name: 'DisplayLinkFrames.new', objects: native_view_owners(state), weak_states: [downgrade_window_state(state)] })!
		lock core.state {
			core.state.frame_source = [link]
		}
	}
	invoke(state, NativeCall{ domain: .platform, name: 'install_windowState_ivar', target: window_id(state) })!
	invoke(state, NativeCall{ target: window_id(state), name: 'setDelegate:', objects: native_window_owners(state) })!
	invoke(state, NativeCall{ domain: .platform, name: 'install_windowState_ivar', target: view_id(state) })!
	if titles.len > 0 {
		title := titles[0].clone()
		set_title(state, &title)!
	}
	invoke(state, NativeCall{ target: window_id(state), name: 'setMovable:', booleans: [params.is_movable] })!
	if minimum := params.window_min_size {
		invoke(state, NativeCall{ target: window_id(state), name: 'setContentMinSize:', size: minimum })!
	}
	if transparent {
		invoke(state, NativeCall{ target: window_id(state), name: 'setTitlebarAppearsTransparent:', booleans: [true] })!
		invoke(state, NativeCall{ target: window_id(state), name: 'setTitleVisibility:', strings: ['Hidden'] })!
	}
	invoke(state, NativeCall{
		target:  view_id(state)
		name:    'setAutoresizingMask:'
		strings: [
			'ViewWidthSizable',
			'ViewHeightSizable',
		]
	})!
	invoke(state, NativeCall{ target: view_id(state), name: 'setWantsBestResolutionOpenGLSurface:', booleans: [true] })!
	invoke(state, NativeCall{ target: view_id(state), name: 'setWantsLayer:', booleans: [true] })!
	invoke(state, NativeCall{ target: view_id(state), name: 'setLayerContentsRedrawPolicy:', strings: ['DuringViewResize'] })!
	// Raw Cocoa allocations and the bridge's independent retained lease are distinct.
	invoke(state, NativeCall{ target: view_id(state), name: 'autorelease' })!
	invoke(state, NativeCall{ target: content_views[0].id, name: 'addSubview:', objects: native_view_owners(state) })!
	invoke(state, NativeCall{ target: window_id(state), name: 'makeFirstResponder:', objects: native_view_owners(state) })!
	return open_window_main_windows(native_objects(&core.runtime, 0, 'NSApplication.mainWindow')!, window, params, window_rect)
}

fn open_window_main_windows(main_windows []NativeHandle, window MacWindow, params WindowParams, window_rect Rect) !MacWindow {
	defer { drop_owned(main_windows) }
	state := clone_window_state(&window.state)
	core := state.core.get()
	allows_tabs := params.tabbing_identifier.len > 0

	mut sheet_parent := []NativeHandle{}
	match params.kind {
		.normal, .floating {
			if params.kind == .floating {
				invoke(state, NativeCall{ target: window_id(state), name: 'setLevel:', integers: [i64(3)] })!
				invoke(state, NativeCall{ target: window_id(state), name: 'setAcceptsMouseMovedEvents:', booleans: [true] })!
			} else {
				invoke(state, NativeCall{ target: window_id(state), name: 'setLevel:', integers: [i64(0)] })!
				invoke(state, NativeCall{ target: window_id(state), name: 'setAcceptsMouseMovedEvents:', booleans: [false] })!
				add_mouse_tracking_area(state)!
			}
			invoke(state, NativeCall{ target: window_id(state), name: 'setTabbingIdentifier:', strings: params.tabbing_identifier.clone() })!
		}
		.popup, .anchored_popup {
			add_mouse_tracking_area(state)!
			invoke(state, NativeCall{ target: window_id(state), name: 'setLevel:', integers: [i64(101)] })!
			invoke(state, NativeCall{ target: window_id(state), name: 'setAnimationBehavior:', strings: ['UtilityWindow'] })!
			invoke(state, NativeCall{
				target:  window_id(state)
				name:    'setCollectionBehavior:'
				strings: [
					'CanJoinAllSpaces',
					'FullScreenAuxiliary',
				]
			})!
		}
		.dialog {
			if main_windows.len > 0 {
				sheet_parent = dialog_sheet_parent(native_objects(&core.runtime, main_windows[0].id, 'attachedSheet')!, &main_windows)

				invoke(state, NativeCall{ target: sheet_parent[0].id, name: 'beginSheet:completionHandler:', objects: native_window_owners(state) })!
			}
		}
	}
	if allows_tabs && main_windows.len > 0 && main_windows[0].id != window_id(state) {
		main_style := native_style(&core.runtime, main_windows[0].id)!
		main_fullscreen := main_style.has(.full_screen)
		preference := get_user_tabbing_preference(&core.runtime)!
		should_add := preference == .always || (preference == .in_full_screen && main_fullscreen)
		if should_add {
			can_tab := host_call(&core.runtime, NativeCall{ target: main_windows[0].id, name: 'respondsToSelector:', strings: ['addTabbedWindow:ordered:'] })!
			visible := native_boolean(&core.runtime, main_windows[0].id, 'isVisible')!
			if can_tab.boolean && visible {
				invoke(state, NativeCall{ target: main_windows[0].id, name: 'addTabbedWindow:ordered:', objects: native_window_owners(state), strings: ['Above'] })!
				if !main_fullscreen { send_native(state, 'orderFront:')! }
			}
		}
	}
	if params.focus && params.show {
		send_native(state, 'makeKeyAndOrderFront:')!
	} else if params.show {
		send_native(state, 'orderFront:')!
	}
	invoke(state, NativeCall{ target: window_id(state), name: 'setFrameTopLeftPoint:', point: window_rect.origin })!
	lock core.state {
		move_traffic_light(mut core.state, &core.runtime)!
		core.state.sheet_parent = sheet_parent
	}
	return window
}

fn dialog_sheet_parent(active_sheets []NativeHandle, main_windows &[]NativeHandle) []NativeHandle {
	defer { drop_owned(active_sheets) }
	return if active_sheets.len == 0 { main_windows.clone() } else { active_sheets.clone() }
}

pub fn active_window(runtime &Runtime) ![]u64 {
	main := host_call(runtime, NativeCall{ name: 'NSApplication.mainWindow' })!
	if main.windows.len > 0 && main.windows[0].gpui_window { return [main.windows[0].handle] }
	return []u64{}
}

pub fn ordered_windows(runtime &Runtime) ![]u64 {
	reply := host_call(runtime, NativeCall{ name: 'NSApplication.orderedWindows' })!
	mut result := []u64{}
	for window in reply.windows { if window.gpui_window { result << window.handle } }
	return result
}

pub fn get_user_tabbing_preference(runtime &Runtime) !UserTabbingPreference {
	reply := host_call(runtime, NativeCall{
		name:    'NSUserDefaults.persistentDomainForName:objectForKey:'
		strings: [
			'NSGlobalDomain',
			'AppleWindowTabbingMode',
		]
	})!
	return match reply.text {
		'manual' { .never }
		'always' { .always }
		else { .in_full_screen }
	}
}

pub fn destroy_window(window &WindowRef) ! {
	core := window.core.get()
	mut targets := []NativeHandle{}
	mut errors := []string{}
	lock core.state {
		if core.state.destroyed { return }
		core.state.destroyed = true
		// Break the adapter -> content view -> GPUIView -> state retention cycle first.
		core.state.accesskit_adapter.clear()
		if core.state.renderer.len > 0 {
			cleanup_host_call(&core.runtime, NativeCall{ domain: .renderer, target: core.state.renderer[0].id, name: 'destroy' }, mut errors)
		}
		targets = core.state.native_window.clone()
		targets << core.state.sheet_parent.clone()
		core.state.sheet_parent.clear()
		if core.state.frame_kind == .view {
			if core.state.frame_source.len > 0 {
				cleanup_host_call(&core.runtime, NativeCall{ domain: .display_link, target: core.state.frame_source[0].id, name: 'invalidate' }, mut errors)
			}
		} else {
			core.state.frame_source.clear()
		}
		cleanup_host_call(&core.runtime, NativeCall{ target: state_window_id(&core.state), name: 'setDelegate:' }, mut errors)
		core.state.input_handler.clear()
		core.state.callbacks[int(CallbackKind.visibility)].values.clear()
	}
	task := Task{ kind: .teardown, runtime: clone_runtime(&core.runtime), state: [clone_window_state(window)], targets: targets }
	core.runtime.core.get().host.schedule(task.clone()) or {
		errors << err.msg()
		// Host APIs run on the UI thread. Rejection means no task was accepted;
		// destruction can safely finish on the same thread in this error path.
		run_task_borrowed(&task) or { errors << err.msg() }
	}
	report_cleanup_errors(&errors)!
}

pub fn if_window_not_closed(closed &arc.Atomic[bool]) bool { return !closed.load() }

pub fn add_mouse_tracking_area(window &WindowRef) ! {
	invoke(window, NativeCall{
		target:  view_id(window)
		name:    'addTrackingArea:rect:options:owner:userInfo:'
		strings: [
			'MouseEnteredAndExited',
			'MouseMoved',
			'ActiveAlways',
			'InVisibleRect',
		]
		objects: native_view_owners(window)
		rect:    Rect{}
	})!
}

pub fn dealloc_window(runtime &Runtime, native &NativeHandle, mut ivar StateIvar) ! {
	drop_window_state(mut ivar)
	host_call(runtime, NativeCall{ target: native.id, name: 'super.NSWindow.dealloc' })!
}

pub fn dealloc_view(runtime &Runtime, native &NativeHandle, mut ivar StateIvar) ! {
	drop_window_state(mut ivar)
	host_call(runtime, NativeCall{ target: native.id, name: 'super.NSView.dealloc' })!
}

pub fn yes() bool { return true }

pub fn is_gpui_window(runtime &Runtime, native &NativeHandle) !bool {
	window := host_call(runtime, NativeCall{ target: native.id, name: 'isKindOfClass:', strings: ['GPUIWindow'] })!
	if window.boolean { return true }
	panel := host_call(runtime, NativeCall{ target: native.id, name: 'isKindOfClass:', strings: ['GPUIPanel'] })!
	return panel.boolean
}
