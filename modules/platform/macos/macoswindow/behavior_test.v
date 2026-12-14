// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module macoswindow

import sync.arc

struct TestFact implements IClone {
	name    string
	target  u64
	rect    Rect
	point   Point
	size    Size
	strings []string
	flags   []bool
	style   WindowStyle
}

__global (
	test_bad_debug_flags = false
	test_failures        = []string{}
	test_fail_target     = u64(0)
	test_app_windows     = false
	test_native_tree     = false
	test_creations       = map[u64]int{}
	test_reject_schedule = false
	test_calls           = []TestFact{}
	test_tasks           = []Task{}
	test_events          = []CallbackEvent{}
	test_inputs          = []InputRequest{}
	test_ivars           = []WindowRef{}
	test_prompt_senders  = []PromptSender{}
	test_releases        = map[u64]int{}
	test_next_input      = InputEvent{}
	test_frame           = Rect{ origin: Point{ x: 30, y: 40 }, size: Size{ width: 800, height: 600 } }
	test_content         = Size{ width: 800, height: 570 }
	test_style           = WindowStyle.titled
	test_visible         = true
	test_active          = false
	test_native_handled  = false
	test_command         = false
	test_handled         = false
	test_marked          = false
	test_ime             = false
	test_prefers_ime     = false
	test_press_hold      = true
	test_pressed         = u64(0)
	test_presentation    = i64(19)
	test_drag_items      = 0
	test_next_native     = u64(1000)
	test_is_macos_14     = true
)

fn fixture_release(_kind NativeKind, id u64) {
	test_releases[id] = (test_releases[id] or { 0 }) + 1
}

fn fixture_native_owner(id u64, kind NativeKind) NativeHandle {
	test_creations[id] = (test_creations[id] or { 0 }) + 1
	return new_native_handle(id, kind, fixture_release)
}

fn fixture_log(_level string, _message string) {}

fn fixture_schedule(task Task) ! {
	if test_reject_schedule { return error('injected schedule rejection') }
	test_tasks << task
}

fn fixture_callback_call(_id u64, event &CallbackEvent) !CallbackReply {
	test_events << event.clone()
	return CallbackReply{ propagate: !test_handled, boolean: true, present: true, payload: [u8(7)] }
}

fn fixture_input_call(_id u64, request &InputRequest) !InputReply {
	test_inputs << request.clone()
	return match request.operation {
		.marked_range {
			InputReply{ present: test_marked, range: TextRange{ location: 2, length: 3 } }
		}
		.selected_range { InputReply{ present: true, range: TextRange{ location: 4, length: 2 } } }
		.bounds_for_range {
			InputReply{ present: true, bounds: Rect{ origin: Point{ x: 5, y: 7 }, size: Size{ width: 20, height: 10 } } }
		}
		.text_for_range {
			InputReply{ present: true, text: 'text', adjusted_range: TextRange{ location: 3, length: 4 } }
		}
		.character_index { InputReply{ present: true, index: 8 } }
		.prefers_ime { InputReply{ boolean: test_prefers_ime } }
		.apple_press_and_hold { InputReply{ boolean: test_press_hold } }
		else { InputReply{} }
	}
}

fn fixture_native_call(call &NativeCall) !NativeReply {
	test_calls << TestFact{ name: call.name.clone(), target: call.target, rect: call.rect, point: call.point, size: call.size, strings: call.strings.clone(), flags: call.booleans.clone(), style: call.style }
	if call.name in test_failures && (test_fail_target == 0 || call.target == test_fail_target) {
		return error('injected ${call.name}')
	}
	if call.name.starts_with('NSCursor.') {
		return NativeReply{ objects: [fixture_native_owner(850, .other)] }
	}
	if call.domain == .clock { return NativeReply{ signal_at: i64(17) } }
	if call.domain == .native_views {
		return NativeReply{ boolean: call.name == 'gpui_view_is_focused', bytes: [u8(1)] }
	}
	if call.domain == .renderer {
		if call.name == 'new_renderer' {
			return NativeReply{ objects: [fixture_native_owner(102, .renderer)] }
		}
		if call.name == 'layer' {
			if test_native_tree {
				return NativeReply{ objects: [fixture_native_owner(910, .layer)] }
			}
			return NativeReply{}
		}
		if call.name == 'sprite_atlas' {
			return NativeReply{ objects: [fixture_native_owner(500, .atlas)] }
		}
		return NativeReply{}
	}
	if call.domain == .display_link {
		if call.name == 'debug_state' && test_bad_debug_flags {
			return NativeReply{ flags: [true] }
		}
		if call.name in ['DisplayLinkFrames.new', 'WindowFrameSource.new'] {
			return NativeReply{ objects: [fixture_native_owner(103, .display_link)] }
		}
		return NativeReply{ boolean: true, flags: [true, true, false, true] }
	}
	match call.name {
		'isOperatingSystemAtLeastVersion' {
			return NativeReply{ boolean: call.integers.len > 0 && (call.integers[0] < 14 || test_is_macos_14) }
		}
		'MacDisplay.find_by_id' { return NativeReply{} }
		'MacDisplay.primary' {
			return NativeReply{ present: true, integer: 7, rect: Rect{ size: Size{ width: 1200, height: 900 } } }
		}
		'NSScreen.screens' {
			return NativeReply{ screens: [Screen{ object: [fixture_native_owner(200, .screen)], display_id: u32(7), is_primary: true }] }
		}
		'NSScreen.mainScreen', 'screen' {
			return NativeReply{ objects: [fixture_native_owner(200, .screen)] }
		}
		'deviceDescription' { return NativeReply{ objects: [fixture_native_owner(202, .other)] } }
		'objectForKey:' { return NativeReply{ objects: [fixture_native_owner(203, .other)] } }
		'unsignedIntegerValue' { return NativeReply{ integer: 7 } }
		'backingScaleFactor' { return NativeReply{ number: 2 } }
		'alloc_initWithContentRect:styleMask:backing:defer:screen:' {
			test_style = call.style
			test_frame = call.rect
			test_content = call.rect.size
			return NativeReply{ objects: [fixture_native_owner(100, .window)] }
		}
		'GPUIView.alloc_initWithFrame:' {
			return NativeReply{ objects: [fixture_native_owner(101, .view)] }
		}
		'contentView' { return NativeReply{ objects: [fixture_native_owner(201, .view)] } }
		'install_windowState_ivar' {
			test_ivars << call.state[0].clone()
			return NativeReply{}
		}
		'frame', 'bounds', 'visibleFrame' {
			rect := match call.target {
				100 { test_frame }
				200 {
					Rect{ origin: Point{ x: 100, y: 20 }, size: Size{ width: 1200, height: 900 } }
				}
				300 { Rect{ origin: Point{ x: 10, y: 8 }, size: Size{ width: 14, height: 14 } } }
				301 { Rect{ origin: Point{ x: 30, y: 8 }, size: Size{ width: 14, height: 14 } } }
				302 { Rect{ origin: Point{ x: 50, y: 8 }, size: Size{ width: 14, height: 14 } } }
				310 { Rect{ origin: Point{ y: 575 }, size: Size{ width: 800, height: 25 } } }
				else { Rect{ size: test_content } }
			}
			return NativeReply{ rect: rect }
		}
		'contentLayoutRect' { return NativeReply{ rect: Rect{ size: test_content } } }
		'styleMask' { return NativeReply{ style: test_style } }
		'setStyleMask:' {
			test_style = call.style
			return NativeReply{}
		}
		'setFrame:display:' {
			test_frame = call.rect
			return NativeReply{}
		}
		'setContentSize:', 'super.NSView.setFrameSize:' {
			test_content = call.size
			return NativeReply{}
		}
		'setFrameTopLeftPoint:' {
			test_frame.origin = Point{ x: call.point.x, y: call.point.y - test_frame.size.height }
			return NativeReply{}
		}
		'isKeyWindow' { return NativeReply{ boolean: test_active } }
		'isVisible', 'occlusionState.Visible' { return NativeReply{ boolean: test_visible } }
		'isMainWindow', 'isOnActiveSpace' { return NativeReply{ boolean: true } }
		'isMiniaturized' { return NativeReply{ boolean: false } }
		'windowNumber' { return NativeReply{ integer: 22 } }
		'NSApplication.mainWindow', 'NSApplication.keyWindow' {
			if test_app_windows {
				return NativeReply{
					objects: [fixture_native_owner(if call.name == 'NSApplication.keyWindow' {
						u64(100)
					} else {
						u64(104)
					}, .window)]
				}
			}
			return NativeReply{}
		}
		'NSApplication.orderedWindows' { return NativeReply{} }
		'get_window_state' { return NativeReply{ states: test_ivars.clone() } }
		'NSApplication.presentationOptions' { return NativeReply{ integer: test_presentation } }
		'NSApplication.setPresentationOptions:' {
			test_presentation = call.integers[0]
			return NativeReply{}
		}
		'NSUserDefaults.persistentDomainForName:objectForKey:' {
			return NativeReply{ text: 'always' }
		}
		'standardWindowButton:' {
			id := match call.strings[0] {
				'CloseButton' { u64(300) }
				'MiniaturizeButton' { u64(301) }
				else { u64(302) }
			}
			return NativeReply{ objects: [fixture_native_owner(id, .button)] }
		}
		'superview' {
			return NativeReply{
				objects: [fixture_native_owner(if call.target == 300 {
					u64(309)
				} else {
					u64(310)
				}, .view)]
			}
		}
		'close' {
			if call.state.len > 0 { close_window(&call.state[0])! }
			return NativeReply{}
		}
		'autorelease' {
			if call.target == 100 { test_ivars.clear() }
			return NativeReply{}
		}
		'platform_input_from_native' { return NativeReply{ input: [test_next_input.clone()] } }
		'type' {
			return NativeReply{
				text: match test_next_input.kind {
					.mouse_down { 'LeftMouseDown' }
					.mouse_up { 'LeftMouseUp' }
					else { 'Other' }
				}
			}
		}
		'inputContext', 'NSTextInputContext.currentInputContext' {
			return NativeReply{ objects: [fixture_native_owner(401, .other)] }
		}
		'handleEvent:' {
			if test_command && call.state.len > 0 { do_command_by_selector(&call.state[0])! }
			return NativeReply{ boolean: test_native_handled }
		}
		'TISCopyCurrentKeyboardInputSource' {
			return NativeReply{ objects: [fixture_native_owner(402, .other)] }
		}
		'TISGetInputSourceProperty' {
			return NativeReply{
				objects: [fixture_native_owner(if call.strings[0] == 'kTISPropertyInputSourceType' {
					u64(403)
				} else {
					u64(404)
				}, .other)]
			}
		}
		'CFEqual' { return NativeReply{ boolean: test_ime } }
		'CFBooleanGetValue' { return NativeReply{ boolean: !test_ime } }
		'NSEvent.pressedMouseButtons' { return NativeReply{ integer: i64(test_pressed) } }
		'NSEvent.modifierFlags' { return NativeReply{ integer: (i64(1) << 18) | (i64(1) << 16) } }
		'isKindOfClass:' {
			return NativeReply{
				boolean: test_app_windows && call.strings[0] == 'GPUIWindow' && call.target in [
					u64(100),
					104,
				]
			}
		}
		'UTF8String', 'string.UTF8String', 'title' { return NativeReply{ text: 'text' } }
		'NSAlert.new', 'addButtonWithTitle:', 'NSAttributedString.alloc_initWithString:',
		'NSArray.array' {
			test_next_native++
			return NativeReply{ objects: [fixture_native_owner(test_next_native, .other)] }
		}
		'window' { return NativeReply{ objects: [fixture_native_owner(405, .window)] } }
		'beginSheetModalForWindow:completionHandler:' {
			test_prompt_senders.clear()
			for sender in call.prompt_senders { test_prompt_senders << sender.clone() }
			return NativeReply{}
		}
		'NSMutableArray.array' {
			test_drag_items = 0
			return NativeReply{ objects: [fixture_native_owner(700, .other)] }
		}
		'locationInWindow', 'draggingLocation' {
			return NativeReply{ point: Point{ x: 50, y: 60 } }
		}
		'NSURL.fileURLWithFileSystemRepresentation:isDirectory:relativeToURL:',
		'NSDraggingItem.alloc_initWithPasteboardWriter:' {
			test_next_native++
			return NativeReply{ objects: [fixture_native_owner(test_next_native, .drag_item)] }
		}
		'addObject:' {
			test_drag_items++
			return NativeReply{}
		}
		'count' { return NativeReply{ integer: test_drag_items } }
		'beginDraggingSessionWithItems:event:source:' {
			return NativeReply{ objects: [fixture_native_owner(701, .drag_session)] }
		}
		'draggingSource' { return NativeReply{} }
		'draggingPasteboard' { return NativeReply{ objects: [fixture_native_owner(702, .other)] } }
		'propertyListForType:' { return NativeReply{ present: true, strings: ['/tmp/file'] } }
		'NSKeyedArchiver.alloc_initRequiringSecureCoding:', 'GPUIWindowStateArchiverDelegate.new',
		'NSData.dataWithBytes:length:',
		'GPUIWindowStateKeyedUnarchiver.alloc_initForReadingFromData:error:' {
			test_next_native++
			return NativeReply{ present: true, objects: [fixture_native_owner(test_next_native, .other)] }
		}
		'encodedData.bytes' { return NativeReply{ present: true, bytes: [u8(1), 2, 3] } }
		'error' { return NativeReply{} }
		'layer' {
			if test_native_tree {
				return NativeReply{ objects: [fixture_native_owner(910, .layer)] }
			}
			return NativeReply{}
		}
		'filters' {
			if test_native_tree && call.target == 910 {
				return NativeReply{
					objects: [fixture_native_owner(920, .other), fixture_native_owner(921, .other)]
				}
			}
			return NativeReply{}
		}
		'sublayers' {
			if test_native_tree && call.target == 910 {
				return NativeReply{ objects: [fixture_native_owner(911, .layer)] }
			}
			return NativeReply{}
		}
		'description' {
			return NativeReply{ text: if call.target == 920 { 'Saturation' } else { 'Blur' } }
		}
		'view' { return NativeReply{ objects: [fixture_native_owner(931, .view)] } }
		'className' {
			return NativeReply{
				text: if call.target == 911 {
					'CAChameleonLayer'
				} else {
					'CALayer'
				}
			}
		}
		'respondsToSelector:' { return NativeReply{ boolean: true } }
		else { return NativeReply{} }
	}
}

fn reset_fixture() {
	drain_tasks()
	test_failures.clear()
	test_fail_target = 0
	test_app_windows = false
	test_native_tree = false
	test_bad_debug_flags = false
	test_creations.clear()
	test_reject_schedule = false
	test_calls.clear()
	test_tasks.clear()
	test_events.clear()
	test_inputs.clear()
	test_ivars.clear()
	test_prompt_senders.clear()
	test_releases.clear()
	test_next_input = InputEvent{}
	test_frame = Rect{ origin: Point{ x: 30, y: 40 }, size: Size{ width: 800, height: 600 } }
	test_content = Size{ width: 800, height: 570 }
	test_style = .titled
	test_visible = true
	test_active = false
	test_native_handled = false
	test_command = false
	test_handled = false
	test_marked = false
	test_ime = false
	test_prefers_ime = false
	test_press_hold = true
	test_pressed = 0
	test_presentation = 19
	test_drag_items = 0
	test_next_native = 1000
	test_is_macos_14 = true
}

fn drain_tasks() {
	mut iterations := 0
	for test_tasks.len > 0 {
		tasks := test_tasks.clone()
		test_tasks.clear()
		for task in tasks { run_task(task.clone()) or { panic(err) } }
		iterations++
		assert iterations < 30
	}
}

fn fixture_host() Host {
	return Host{ call: fixture_native_call, schedule: fixture_schedule, log: fixture_log }
}

fn fixture_window() MacWindow {
	return MacWindow{
		state: WindowRef{
			core: arc.new(WindowCore{
				runtime: new_runtime(fixture_host())
				closed:  arc.new_atomic(false)
				state:   WindowState{
					handle:           1
					native_window_id: 100
					native_view_id:   101
					native_window:    [fixture_native_owner(100, .window)]
					native_view:      [fixture_native_owner(101, .view)]
					renderer:         [fixture_native_owner(102, .renderer)]
					frame_kind:       .view
					frame_source:     [fixture_native_owner(103, .display_link)]
					callbacks:        []CallbackSlot{len: 20}
					cursor_visible:   [arc.new_atomic(true)]
				}
			})
		}
	}
}

fn fixture_callback() Callback {
	return Callback{ owner: fixture_native_owner(600, .callback), call: fixture_callback_call }
}

fn fixture_input() InputHandler {
	return InputHandler{ owner: fixture_native_owner(601, .input_handler), call: fixture_input_call }
}

fn count_call(name string) int {
	mut count := 0
	for call in test_calls { if call.name == name { count++ } }
	return count
}

fn count_event(kind CallbackKind) int {
	mut count := 0
	for event in test_events { if event.kind == kind { count++ } }
	return count
}

fn test_registration_geometry_and_posix_extension_boundaries() {
	reset_fixture()
	classes := class_registrations()
	assert classes.len == 6
	mut methods := 0
	for class in classes { methods += class.methods.len }
	assert methods == 101
	assert classes[2].protocols == ['CALayerDelegate', 'NSTextInputClient']
	assert convert_mouse_position(Point{ x: 12, y: 25 }, 100) == Point{ x: 12, y: 75 }
	for path in ['file.rs', 'file.rs/', 'file.rs/.', 'file.rs//./'] {
		assert extension_for_path(&ExternalPath{ bytes: path.bytes() }) == ['rs']
	}
	for path in ['..', '.', '/', '/tmp/.hidden', 'file.rs/..'] {
		assert extension_for_path(&ExternalPath{ bytes: path.bytes() }).len == 0
	}
	assert extension_for_path(&ExternalPath{ bytes: [u8(97), 46, 255] }).len == 0
	assert synthetic_drag_button_is_pressed(MouseButton.navigate_back, 8)
	assert !synthetic_drag_button_is_pressed(none, 31)
}

fn test_open_preserves_style_position_and_native_ivar_lifetime() {
	reset_fixture()
	window := open_window(new_runtime(fixture_host()), 1, WindowParams{ bounds: Rect{ origin: Point{ x: 15, y: 25 }, size: Size{ width: 700, height: 500 } }, titlebar: [Titlebar{ appears_transparent: true, title: ['Hello'] }], kind: .floating, show: true }, arc.new_atomic(true), fixture_native_owner(900, .other)) or { panic(err) }
	assert test_style.has(.closable) && test_style.has(.resizable) && test_style.has(.miniaturizable) && test_style.has(.full_size_content_view)
	assert test_frame.origin == Point{ x: 115, y: 395 }
	assert test_ivars.len == 2
	assert count_call('setTitle:') == 1
	weak := downgrade_window_state(&window.state)
	consume_window(window)
	assert fixture_window_alive(&weak)
	drain_tasks()
	assert !fixture_window_alive(&weak)
	assert test_releases[100] == 1
	assert test_releases[101] == 1
	assert test_releases[102] == 1
	fixture_assert_all_native_leases_released()
}

fn test_simple_fullscreen_uses_saved_frame_and_app_reference_count() {
	reset_fixture()
	window := fixture_window()
	original := bounds(&window.state) or { panic(err) }
	toggle_simple_fullscreen(&window.state) or { panic(err) }
	drain_tasks()
	assert is_simple_fullscreen(&window.state)
	assert test_presentation == 5
	assert (window_bounds(&window.state) or { panic(err) }).bounds == original
	toggle_simple_fullscreen(&window.state) or { panic(err) }
	drain_tasks()
	assert !is_simple_fullscreen(&window.state)
	assert test_presentation == 19
	runtime := new_runtime(fixture_host())
	push_simple_fullscreen_presentation_options(&runtime) or { panic(err) }
	push_simple_fullscreen_presentation_options(&runtime) or { panic(err) }
	pop_simple_fullscreen_presentation_options(&runtime) or { panic(err) }
	assert test_presentation == 5
	pop_simple_fullscreen_presentation_options(&runtime) or { panic(err) }
	assert test_presentation == 19
	consume_window(window)
	drain_tasks()
}

fn test_traffic_light_layout_and_fullscreen_failure_restore() {
	reset_fixture()
	window := fixture_window()
	set_traffic_light_position(&window.state, Point{ x: 20, y: 10 }) or { panic(err) }
	assert count_call('setFrameOrigin:') == 3
	mut positions := []Point{}
	for call in test_calls { if call.name == 'setFrameOrigin:' { positions << call.point } }
	assert positions == [Point{ x: 20, y: 10 }, Point{ x: 40, y: 10 }, Point{ x: 60, y: 10 }]
	window_will_enter_fullscreen(&window.state) or { panic(err) }
	window_did_fail_to_enter_fullscreen(&window.state) or { panic(err) }
	assert count_call('setTitlebarAppearsTransparent:') == 1
	set_native_titlebar_visibility(&window.state, false) or { panic(err) }
	assert count_call('setHidden:') > 0
	consume_window(window)
	drain_tasks()
	fixture_assert_all_native_leases_released()
}

fn test_visibility_coalesces_and_closed_guard_suppresses_deferred_resize() {
	reset_fixture()
	window := fixture_window()
	on_visibility_change(&window.state, fixture_callback()) or { panic(err) }
	test_visible = false
	report_visibility(&window.state) or { panic(err) }
	report_visibility(&window.state) or { panic(err) }
	drain_tasks()
	assert count_event(.visibility) == 1
	assert test_events[0].visibility == .hidden
	resize(&window.state, Size{ width: 123, height: 234 }) or { panic(err) }
	close_window(&window.state) or { panic(err) }
	drain_tasks()
	assert count_call('setContentSize:') == 0
	consume_window(window)
	drain_tasks()
}

fn test_activation_frames_wait_until_second_activation_and_restore_callback() {
	reset_fixture()
	window := fixture_window()
	on_request_frame(&window.state, fixture_callback())
	test_active = true
	window_did_change_key_status(&window.state, true) or { panic(err) }
	assert count_event(.request_frame) == 0
	window_did_change_key_status(&window.state, true) or { panic(err) }
	assert count_event(.request_frame) == 1
	assert count_call('set_presents_with_transaction') == 2
	test_active = false
	window_did_change_key_status(&window.state, true) or { panic(err) }
	assert count_call('resignKeyWindow') == 1
	consume_window(window)
	drain_tasks()
}

fn test_key_equivalent_deduplication_ime_routing_and_held_text() {
	reset_fixture()
	window := fixture_window()
	on_input(&window.state, fixture_callback())
	set_input_handler(&window.state, fixture_input())
	event := fixture_native_owner(800, .other)
	test_next_input = InputEvent{ kind: .key_down, keystroke: KeyStroke{ key: 'j', key_char: ['j'] } }
	assert !handle_key_event(&window.state, &event, true) or { panic(err) }
	assert !handle_key_event(&window.state, &event, false) or { panic(err) }
	assert count_event(.input) == 1
	test_ime = true
	test_prefers_ime = true
	test_native_handled = true
	assert handle_key_event(&window.state, &event, false) or { panic(err) }
	assert count_event(.input) == 1
	test_command = true
	test_handled = true
	assert handle_key_event(&window.state, &event, false) or { panic(err) }
	assert count_event(.input) == 2
	test_ime = false
	test_prefers_ime = false
	test_command = false
	test_handled = false
	test_press_hold = false
	test_next_input = InputEvent{ kind: .key_down, keystroke: KeyStroke{ key: 'j', key_char: ['j'] }, is_held: true }
	assert handle_key_event(&window.state, &event, false) or { panic(err) }
	assert test_inputs[test_inputs.len - 1].operation == .replace_text
	consume_window(window)
	drain_tasks()
}

fn test_mouse_conversion_modifier_deduplication_and_drag_cancellation() {
	reset_fixture()
	window := fixture_window()
	on_input(&window.state, fixture_callback())
	event := fixture_native_owner(800, .other)
	assert accepts_first_mouse(&window.state)
	test_next_input = InputEvent{ kind: .mouse_down, button: MouseButton.left, modifiers: Modifiers{ control: true }, click_count: 2 }
	handle_view_event(&window.state, &event) or { panic(err) }
	assert test_events[test_events.len - 1].input.button or { panic('button absent') } == .right
	assert !test_events[test_events.len - 1].input.modifiers.control
	test_next_input = InputEvent{ kind: .mouse_down, button: MouseButton.left }
	handle_view_event(&window.state, &event) or { panic(err) }
	assert test_events[test_events.len - 1].input.first_mouse
	test_next_input = InputEvent{ kind: .modifiers_changed, modifiers: Modifiers{ shift: true } }
	handle_view_event(&window.state, &event) or { panic(err) }
	handle_view_event(&window.state, &event) or { panic(err) }
	assert count_event(.input) == 3
	test_next_input = InputEvent{ kind: .mouse_move, pressed_button: MouseButton.left }
	handle_view_event(&window.state, &event) or { panic(err) }
	assert test_tasks.len == 1 && test_tasks[0].delay_ms == 16
	test_pressed = 0
	drain_tasks()
	assert count_event(.input) == 4
	consume_window(window)
	drain_tasks()
}

fn test_text_ranges_native_coordinates_and_adjusted_substring() {
	reset_fixture()
	window := fixture_window()
	set_input_handler(&window.state, fixture_input())
	assert selected_range(&window.state) or { panic(err) } == TextRange{ location: 4, length: 2 }
	rect := first_rect_for_character_range(&window.state, TextRange{ location: 0, length: 3 }) or { panic(err) }
	assert rect.origin == Point{ x: 35, y: 593 }
	assert character_index_for_point(&window.state, Point{ x: 40, y: 50 }) or { panic(err) } == 8
	substring := attributed_substring_for_proposed_range(&window.state, TextRange{ location: 4, length: 2 }) or { panic(err) }
	assert substring.len == 1
	assert substring[0].actual_range or { panic('missing adjustment') } == TextRange{ location: 3, length: 4 }
	consume_window(window)
	drain_tasks()
}

fn test_file_drag_validates_paths_and_keeps_provider_lazy() {
	reset_fixture()
	window := fixture_window()
	on_input(&window.state, fixture_callback())
	event := fixture_native_owner(800, .other)
	test_next_input = InputEvent{ kind: .mouse_down, button: MouseButton.left }
	handle_view_event(&window.state, &event) or { panic(err) }
	paths := [ExternalPath{ bytes: '/tmp/file.rs/.'.bytes() }, ExternalPath{ bytes: [u8(0)] }]
	assert start_external_drag(&window.state, &paths) or { panic(err) }
	assert test_drag_items == 1
	assert count_call('setImageComponentsProvider:') == 1
	assert count_call('NSWorkspace.iconForContentType:') == 0
	info := fixture_native_owner(810, .other)
	assert dragging_entered(&window.state, &info) or { panic(err) } == DragOperation.copy
	assert perform_drag_operation(&window.state, &info) or { panic(err) }
	dragging_session_ended(&window.state, DragOperation.copy) or { panic(err) }
	assert test_events[test_events.len - 1].input.file_drop == .ended
	consume_window(window)
	drain_tasks()
}

fn test_prompt_completes_once_and_abandoned_sender_cancels() {
	reset_fixture()
	window := fixture_window()
	text := 'Save changes?'
	answers := [PromptButton{ label: 'Save' }, PromptButton{ label: 'Discard' },
		PromptButton{ label: 'Cancel', cancel: true }]
	receiver := prompt(&window.state, .warning, &text, []string{}, &answers) or { panic(err) }
	assert prompt_result(&receiver) == -2
	drain_tasks()
	assert test_prompt_senders.len == 1
	sender := test_prompt_senders[0].clone()
	complete_prompt(&sender, 1)
	complete_prompt(&sender, 2)
	assert prompt_result(&receiver) == 1
	test_prompt_senders.clear()
	cancelled := prompt(&window.state, .warning, &text, []string{}, &answers) or { panic(err) }
	test_tasks.clear()
	assert prompt_result(&cancelled) == -1
	assert count_call('setInitialFirstResponder:') == 2
	consume_window(window)
	drain_tasks()
}

fn test_window_scope_exit_and_native_owner_release_exactly_once() {
	reset_fixture()
	weak := abandoned_window()
	assert fixture_window_alive(&weak)
	drain_tasks()
	assert !fixture_window_alive(&weak)
	assert test_releases[100] == 1 && test_releases[101] == 1 && test_releases[102] == 1 && test_releases[103] == 1
	owner_weak := released_native_owner()
	assert upgrade_native(&owner_weak).len == 0
	assert test_releases[999] == 1
	fixture_assert_all_native_leases_released()
}

fn abandoned_window() WeakWindow {
	window := fixture_window()
	return downgrade_window_state(&window.state)
}

fn released_native_owner() WeakNativeHandle {
	owner := fixture_native_owner(999, .other)
	second := owner.clone()
	assert native_strong_count(&owner) == 2
	return downgrade_native(&second)
}

fn fixture_window_alive(weak &WeakWindow) bool {
	return fixture_states_alive(upgrade_window_state(weak))
}

fn fixture_states_alive(states []WindowRef) bool {
	alive := states.len == 1
	drop_owned(states)
	return alive
}

fn test_teardown_continues_cleanup_after_native_and_executor_errors() {
	reset_fixture()
	window := fixture_window()
	weak := downgrade_window_state(&window.state)
	test_failures << ['destroy', 'invalidate', 'setDelegate:', 'close']
	mut first_error := ''
	destroy_window(&window.state) or { first_error = err.msg() }
	assert first_error == 'injected destroy'
	assert count_call('invalidate') == 1 && count_call('setDelegate:') == 1
	consume_window(window)
	failures := fixture_drain_failures()
	assert failures == ['injected close']
	assert count_call('autorelease') == 1
	assert !fixture_window_alive(&weak)
	assert test_releases[100] == 1 && test_releases[101] == 1 && test_releases[102] == 1
	reset_fixture()
	rejected := fixture_window()
	rejected_weak := downgrade_window_state(&rejected.state)
	test_reject_schedule = true
	consume_window(rejected)
	assert count_call('close') == 1 && count_call('autorelease') == 1
	assert !fixture_window_alive(&rejected_weak)
	assert test_releases[100] == 1 && test_releases[101] == 1 && test_releases[102] == 1
	test_reject_schedule = false
}

fn fixture_drain_failures() []string {
	mut errors := []string{}
	for test_tasks.len > 0 {
		mut tasks := test_tasks.clone()
		test_tasks.clear()
		for tasks.len > 0 {
			task := tasks.pop()
			run_task(task) or { errors << err.msg() }
		}
	}
	return errors
}

fn test_window_handle_lease_retains_view_after_window_teardown() {
	reset_fixture()
	weak := fixture_window_handle_scope()
	expired := upgrade_native(&weak)
	assert expired.len == 0
	assert test_releases[100] == 1 && test_releases[101] == 1
}

fn fixture_window_handle_scope() WeakNativeHandle {
	window := fixture_window()
	lease := window_handle(&window.state) or { panic(err) }
	weak := downgrade_native(&lease.owner)
	consume_window(window)
	drain_tasks()
	assert test_releases[100] == 1
	assert (test_releases[101] or { 0 }) == 0
	assert native_strong_count(&lease.owner) == 1
	return weak
}

fn test_frame_waker_releases_upgraded_owner_on_success_and_native_error() {
	reset_fixture()
	window := fixture_window()
	fixture_frame_waker_checks(frame_waker(&window.state), &window.state)
	consume_window(window)
	drain_tasks()
	assert test_releases[103] == 1
}

fn fixture_frame_waker_checks(wakers []FrameWaker, window &WindowRef) {
	defer { drop_owned(wakers) }
	assert wakers.len == 1
	count := fixture_frame_owner_count(window)
	assert count == 1
	wake_frame(&wakers[0]) or { panic(err) }
	assert fixture_frame_owner_count(window) == count
	test_failures << 'wake'
	mut failure := ''
	wake_frame(&wakers[0]) or { failure = err.msg() }
	assert failure == 'injected wake'
	test_failures.clear()
	assert fixture_frame_owner_count(window) == count
}

fn fixture_frame_owner_count(window &WindowRef) u64 {
	core := window.core.get()
	rlock core.state {
		return native_strong_count(&core.state.frame_source[0])
	}
}

fn test_native_dispatcher_releases_state_snapshot_on_success_and_error() {
	reset_fixture()
	window := fixture_window()
	weak := downgrade_window_state(&window.state)
	runtime := clone_runtime(&window.state.core.get().runtime)
	mut ivar := attach_window_state(&window.state)
	assert window_state_strong_count(&window.state) == 2
	reply := dispatch_native_callback(&runtime, 100, mut ivar, .selected_range, &NativeCallbackArguments{}) or { panic(err) }
	assert !reply.range.valid
	assert window_state_strong_count(&window.state) == 2
	mut failure := ''
	dispatch_native_callback(&runtime, 100, mut ivar, .handle_key_down, &NativeCallbackArguments{}) or {
		failure = err.msg()
		NativeReply{}
	}
	assert failure == 'native callback requires a retained object argument'
	assert window_state_strong_count(&window.state) == 2
	drop_window_state(mut ivar)
	consume_window(window)
	drain_tasks()
	assert !fixture_window_alive(&weak)
	assert test_releases[100] == 1 && test_releases[101] == 1
}

fn fixture_assert_all_native_leases_released() {
	for id, created in test_creations {
		released := test_releases[id] or { 0 }
		assert released == created, 'native ${id}: ${created} leases created, ${released} released'
	}
}

fn test_native_snapshots_release_every_retained_lease_on_success_and_error() {
	reset_fixture()
	fixture_native_snapshot_scope()
	fixture_assert_all_native_leases_released()
}

fn fixture_native_snapshot_scope() {
	window := fixture_window()
	bounds(&window.state) or { panic(err) }
	content_size(&window.state) or { panic(err) }
	scale_factor(&window.state) or { panic(err) }
	is_maximized(&window.state) or { panic(err) }
	display(&window.state) or { panic(err) }
	set_traffic_light_position(&window.state, Point{ x: 20, y: 10 }) or { panic(err) }
	set_native_titlebar_visibility(&window.state, false) or { panic(err) }
	toggle_simple_fullscreen(&window.state) or { panic(err) }
	drain_tasks()
	toggle_simple_fullscreen(&window.state) or { panic(err) }
	drain_tasks()
	test_failures << 'backingScaleFactor'
	mut failure := ''
	scale_factor(&window.state) or {
		failure = err.msg()
		f32(0)
	}
	assert failure == 'injected backingScaleFactor'
	test_failures.clear()
	test_failures << 'frame'
	test_fail_target = 200
	failure = ''
	bounds(&window.state) or {
		failure = err.msg()
		Rect{}
	}
	assert failure == 'injected frame'
	test_fail_target = 201
	failure = ''
	content_size(&window.state) or {
		failure = err.msg()
		Size{}
	}
	assert failure == 'injected frame'
	test_failures.clear()
	test_fail_target = 202
	test_failures << 'objectForKey:'
	failure = ''
	display(&window.state) or {
		failure = err.msg()
		[]u32{}
	}
	assert failure == 'injected objectForKey:'
	test_failures.clear()
	test_fail_target = 310
	test_failures << 'frame'
	failure = ''
	core := window.state.core.get()
	lock core.state {
		core.state.traffic_light_frames = none
	}
	set_traffic_light_position(&window.state, Point{ x: 30, y: 12 }) or { failure = err.msg() }
	assert failure == 'injected frame'
	test_failures.clear()
	test_fail_target = 0
	consume_window(window)
	drain_tasks()
}

fn test_auxiliary_native_snapshots_release_on_success_and_error() {
	reset_fixture()
	fixture_auxiliary_snapshot_scope()
	fixture_assert_all_native_leases_released()
}

fn fixture_auxiliary_snapshot_scope() {
	window := fixture_window()
	runtime := clone_runtime(&window.state.core.get().runtime)
	on_request_frame(&window.state, fixture_callback())
	for _ in 0 .. 3 {
		step(&window.state) or { panic(err) }
		display_link_frame(&window.state) or { panic(err) }
		draw_after_input(&window.state) or { panic(err) }
		assert fixture_frame_owner_count(&window.state) == 1
	}
	core := window.state.core.get()
	lock core.state {
		core.state.frame_kind = .display_link
	}
	start_display_link(&window.state) or { panic(err) }
	step(&window.state) or { panic(err) }
	assert fixture_frame_owner_count(&window.state) == 1
	test_app_windows = true
	test_ivars << clone_window_state(&window.state)
	set_active_window_cursor_style(&runtime, .crosshair) or { panic(err) }
	assert window_state_strong_count(&window.state) == 2
	test_failures << 'NSApplication.mainWindow'
	mut failure := ''
	set_active_window_cursor_style(&runtime, .arrow) or { failure = err.msg() }
	assert failure == 'injected NSApplication.mainWindow'
	test_failures.clear()
	test_failures << 'isKindOfClass:'
	failure = ''
	set_active_window_cursor_style(&runtime, .arrow) or { failure = err.msg() }
	assert failure == 'injected isKindOfClass:'
	test_failures.clear()
	test_app_windows = false
	reset_cursor_rects(&window.state) or { panic(err) }
	test_failures << 'bounds'
	test_fail_target = 101
	failure = ''
	reset_cursor_rects(&window.state) or { failure = err.msg() }
	assert failure == 'injected bounds'
	test_failures.clear()
	test_fail_target = 0
	event := fixture_native_owner(800, .other)
	native_input_context_event(&window.state, &event) or { panic(err) }
	is_ime_input_source_active(&runtime) or { panic(err) }
	test_failures << 'handleEvent:'
	failure = ''
	native_input_context_event(&window.state, &event) or {
		failure = err.msg()
		false
	}
	assert failure == 'injected handleEvent:'
	test_failures.clear()
	test_failures << 'TISGetInputSourceProperty'
	failure = ''
	is_ime_input_source_active(&runtime) or {
		failure = err.msg()
		false
	}
	assert failure == 'injected TISGetInputSourceProperty'
	test_failures.clear()
	test_native_tree = true
	view := fixture_native_owner(900, .view)
	blurred_view_update_layer(&runtime, view.id) or { panic(err) }
	test_failures << 'description'
	failure = ''
	blurred_view_update_layer(&runtime, view.id) or { failure = err.msg() }
	assert failure == 'injected description'
	test_failures.clear()
	test_failures << 'setHidden:'
	test_fail_target = 911
	failure = ''
	blurred_view_update_layer(&runtime, view.id) or { failure = err.msg() }
	assert failure == 'injected setHidden:'
	test_failures.clear()
	test_fail_target = 0
	controller := fixture_native_owner(930, .other)
	add_titlebar_accessory_view_controller(&window.state, &controller) or { panic(err) }
	test_failures << 'frame'
	test_fail_target = 931
	failure = ''
	add_titlebar_accessory_view_controller(&window.state, &controller) or { failure = err.msg() }
	assert failure == 'injected frame'
	test_failures.clear()
	test_fail_target = 0
	test_native_tree = false
	test_ivars.clear()
	consume_window(window)
	drain_tasks()
}

fn test_debug_native_snapshots_release_on_success_and_malformed_reply() {
	reset_fixture()
	fixture_debug_snapshot_scope()
	fixture_assert_all_native_leases_released()
}

fn fixture_debug_snapshot_scope() {
	window := fixture_window()
	test_native_tree = true
	for _ in 0 .. 3 {
		snapshot := debug_state(&window.state) or { panic(err) }
		assert snapshot.contains('"window_number":22')
		assert fixture_frame_owner_count(&window.state) == 1
	}
	test_bad_debug_flags = true
	mut failure := ''
	debug_state(&window.state) or {
		failure = err.msg()
		''
	}
	assert failure == 'view display-link debug adapter must provide attached/active/paused/woken'
	assert fixture_frame_owner_count(&window.state) == 1
	test_bad_debug_flags = false
	test_native_tree = false
	consume_window(window)
	drain_tasks()
}
