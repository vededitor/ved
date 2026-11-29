// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub struct Modifiers {
pub mut:
	shift    bool
	control  bool
	alt      bool
	platform bool
	function bool
}

pub fn (m Modifiers) number_of_modifiers() int {
	return int(m.shift) + int(m.control) + int(m.alt) + int(m.platform) + int(m.function)
}

pub struct Keystroke implements IClone {
pub mut:
	key       string
	key_char  ?string
	modifiers Modifiers
}

pub fn (key &Keystroke) is_modifier_key() bool {
	return key.key in ['shift', 'control', 'alt', 'platform', 'function']
}

pub struct KeyContext implements IClone {
pub mut:
	// The external KeyContext adapter preserves its identifiers and values.
	identifiers []string
	values      map[string]string
}

pub struct Action implements IClone {
pub mut:
	// Native type identity encoded in the same total ordering as TypeId.
	type_id string
	name    string
	payload string
}

pub struct KeyBinding implements IClone {
pub mut:
	action     Action
	keystrokes []Keystroke
	predicate  string
}

pub struct Replay implements IClone {
pub mut:
	keystroke Keystroke
	bindings  []KeyBinding
}

pub enum InputPreference {
	key_bindings
	character_input
}

pub enum CursorHideMode {
	never
	on_typing
	on_typing_and_action
}

pub enum MouseButton {
	left
	right
	middle
	back
	forward
}

pub enum TouchPhase {
	started
	moved
	ended
	cancelled
}

pub enum FileDropKind {
	entered
	pending
	submit
	exited
	ended
}

pub enum PlatformInputKind {
	key_down
	key_up
	modifiers_changed
	mouse_move
	mouse_down
	mouse_up
	mouse_pressure
	mouse_exited
	scroll
	pinch
	file_drop
	touch
	long_press
	touch_drag
	back_gesture
}

pub struct PlatformInput implements IClone {
pub mut:
	kind                   PlatformInputKind
	position               Point
	start_position         Point
	predicted_position     ?Point
	modifiers              Modifiers
	capslock               bool
	keystroke              Keystroke
	is_held                bool
	prefer_character_input bool
	button                 MouseButton
	pressed_button         ?MouseButton
	click_count            int
	first_mouse            bool
	pressure               f32
	delta                  Point
	delta_is_lines         bool
	pinch_delta            f32
	phase                  TouchPhase
	touch_id               u64
	file_drop              FileDropKind
	paths                  []string
	// Fields specific to a native backend remain available without reinterpretation.
	native_payload string
}

pub fn (event &PlatformInput) is_mouse_event() bool {
	return event.kind in [.mouse_move, .mouse_down, .mouse_up, .mouse_pressure, .mouse_exited,
		.scroll, .pinch, .long_press, .touch_drag, .back_gesture]
}

pub fn (event &PlatformInput) is_key_event() bool {
	return event.kind in [.key_down, .key_up, .modifiers_changed]
}

pub struct DispatchEventResult {
pub mut:
	propagate         bool
	default_prevented bool
}

pub struct ModifierState {
pub mut:
	modifiers       Modifiers
	saw_other_input bool
}

pub struct TextInputConfiguration implements IClone {
pub mut:
	// Canonical native value; exact equality suppresses redundant IME resets.
	payload string
}

pub struct PlatformInputHandler {
pub mut:
	id    u64
	focus ?u64
}

pub type HandlerAcceptsText = fn (handler_id u64, mut window Window, mut cx App) !bool
pub type HandlerConfiguration = fn (handler_id u64, mut window Window, mut cx App) !TextInputConfiguration
pub type HandlerDispatchText = fn (handler_id u64, text string, mut window Window, mut cx App) !
pub type HandlerSelectedBounds = fn (handler_id u64, mut window Window, mut cx App) !NativeInputBounds

pub struct InputHandlerCallbacks implements IClone {
pub mut:
	accepts_text    ?HandlerAcceptsText
	configuration   ?HandlerConfiguration
	dispatch_text   ?HandlerDispatchText
	selected_bounds ?HandlerSelectedBounds
}

pub struct KeystrokeEvent implements IClone {
pub mut:
	keystroke        Keystroke
	input_preference InputPreference
	action           ?Action
	context_stack    []KeyContext
}

pub enum GestureKind {
	scroll
	tap
	touch_drag
	long_press
}

pub struct RecognizedTouchGesture implements IClone {
pub mut:
	kind  GestureKind
	event PlatformInput
	down  PlatformInput
	up    PlatformInput
}

pub struct PendingLongPress {
pub mut:
	touch_id    u64
	duration_ns i64
}

pub struct GestureState implements IClone {
pub mut:
	id                 u64
	pending_long_press ?PendingLongPress
	has_momentum       bool
	payload            string
}

pub struct NativeGestureResult implements IClone {
pub mut:
	state    GestureState
	gestures []RecognizedTouchGesture
	offered  ?RecognizedTouchGesture
}

pub struct ActiveDrag implements IClone {
pub mut:
	value_id                u64
	view_id                 u64
	paths                   []string
	cursor_offset           Point
	cursor_style            ?string
	external_payload_source ?u64
}

pub struct NativeDragResult implements IClone {
pub mut:
	succeeded bool
	drag      ?ActiveDrag
}

pub struct NativeDispatchKeyResult implements IClone {
pub mut:
	to_replay           []Replay
	pending             []Keystroke
	pending_has_binding bool
	bindings            []KeyBinding
	context_stack       []KeyContext
}

pub struct NativeBindingResult implements IClone {
pub mut:
	bindings []KeyBinding
}

// V separates native-call failure from a successful query with no binding.
pub struct OptionalKeyBinding implements IClone {
pub mut:
	value ?KeyBinding
}

pub struct OptionalAction implements IClone {
pub mut:
	value ?Action
}

pub struct NativeActionResult implements IClone {
pub mut:
	actions []Action
}

pub struct NativeReplayResult implements IClone {
pub mut:
	replays []Replay
}

pub struct NativeInputBool {
pub mut:
	value bool
}

pub struct NativeInputString implements IClone {
pub mut:
	value string
}

pub struct NativeOptionalInputString implements IClone {
pub mut:
	value ?string
}

pub struct NativeInputBounds {
pub mut:
	value ?Bounds
}

pub struct NativeInputConfiguration implements IClone {
pub mut:
	configuration TextInputConfiguration
}

pub struct PromptButton implements IClone {
pub mut:
	label   string
	payload string
}

pub enum PromptLevel {
	info
	warning
	critical
}

pub struct PromptBuilder {
pub mut:
	custom      bool
	callback_id u64
}

pub struct RenderablePromptHandle {
pub mut:
	view_id     u64
	receiver_id u64
}

pub struct PromptResult implements IClone {
pub mut:
	index   ?int
	failure ?string
}

pub struct InspectorElementId implements IClone {
pub mut:
	path        string
	instance_id u64
}

pub struct InspectorState implements IClone {
pub mut:
	entity_id         u64
	picking           bool
	pick_depth        ?f32
	active_element_id ?InspectorElementId
	active_state      map[string]string
}

pub struct A11yActionListener implements IClone {
pub mut:
	action      string
	callback_id u64
}

pub struct A11yActionRequest implements IClone {
pub mut:
	target_node u64
	action      string
	data        ?string
}

pub struct A11yState implements IClone {
pub mut:
	enabled          bool
	active           bool
	window_title     ?string
	debug_tree       ?string
	action_listeners map[u64][]A11yActionListener
	node_bounds      map[u64]Bounds
	focus_ids        map[u64]u64
}

pub struct SystemWindowTab implements IClone {
pub mut:
	id    u64
	title string
}

pub struct GpuSpecs implements IClone {
pub mut:
	payload string
}

pub struct InputState implements IClone {
pub mut:
	default_prevented             bool
	mouse_position                Point
	mouse_hit_test                HitTest
	modifiers                     Modifiers
	capslock                      bool
	last_input_modality           InputModality
	captured_hitbox               ?u64
	long_press_capture            ?u64
	touch_prediction_enabled      bool = true
	touch_gestures                GestureState
	long_press_timer              ?u64
	pending_input                 ?PendingInput
	pending_modifier              ModifierState
	last_text_input_configuration ?TextInputConfiguration
	focused_text_input            ?u64
	prompt                        ?RenderablePromptHandle
	inspector                     ?InspectorState
	a11y                          A11yState
	pending_input_observers       []u64
	should_close_callback         ?u64
	operations                    map[u64]InputOperation
}

pub struct InputOperation implements IClone {
pub mut:
	id           u64
	kind         string
	waiting      u64
	touch_id     u64
	owner_id     u64
	callback_id  u64
	receiver_id  u64
	prompt_input PromptInput
}

pub struct PromptInput implements IClone {
pub mut:
	level       PromptLevel
	message     string
	detail      ?string
	answers     []PromptButton
	receiver_id u64
}

pub struct CallbackInput implements IClone {
pub mut:
	event       ?PlatformInput
	phase       DispatchPhase
	action      ?Action
	keystroke   ?KeystrokeEvent
	focus_event ?WindowFocusEvent
	blurred     ?WeakFocusHandle
	data        ?string
	entity_id   u64
	message     string
	prompt      ?PromptInput
}

pub struct CallbackReply implements IClone {
pub mut:
	retain bool = true
	allow  bool = true
	data   ?string
	prompt ?RenderablePromptHandle
}

pub type WindowCallback = fn (input &CallbackInput, capture string, mut window Window, mut cx App) !CallbackReply

pub enum InternalInputCallback {
	none
	activate_observer
	focus_in
	focus_out
	resume_pending_timeout
	pending_input_changed
	momentum_tick
	invalidate_character_coordinates
}

pub struct RegisteredCallback implements IClone {
pub mut:
	callback    ?WindowCallback
	capture     string
	delegate    ?u64
	weak_entity ?u64
	event_kind  ?PlatformInputKind
	internal    InternalInputCallback
	focus_id    u64
	owner_id    u64
}

pub struct InputHost implements IClone {
pub mut:
	inspector_handler                ?InspectorHandler
	propagate_event                  bool = true
	callbacks                        map[u64]RegisteredCallback
	callback_refcounts               map[u64]u64
	global_action_listeners          map[string][]u64
	keystroke_observers              []u64
	keystroke_interceptors           []u64
	cursor_hide_mode                 CursorHideMode
	platform_input_handlers          map[u64]PlatformInputHandler
	input_handler_callbacks          map[u64]InputHandlerCallbacks
	default_text_input_configuration TextInputConfiguration
	active_drag                      ?ActiveDrag
	prompt_builder                   ?PromptBuilder = PromptBuilder{}
	prompt_results                   map[u64]PromptResult
	prompt_channels                  map[u64]bool
	prompt_owners                    map[u64]u64
	entity_liveness                  map[u64]bool
}

pub fn (mut cx App) stop_propagation() { cx.input.propagate_event = false }

pub fn (mut cx App) propagate() { cx.input.propagate_event = true }

pub fn (host &InputHost) callback(id u64) ?RegisteredCallback {
	if callback := host.callbacks[id] { return callback.clone() }
	return none
}

pub fn (host &InputHost) handler_callbacks(id u64) ?InputHandlerCallbacks {
	if callbacks := host.input_handler_callbacks[id] { return callbacks.clone() }
	return none
}

pub fn (host &InputHost) input_handler(window_id u64) ?PlatformInputHandler {
	if handler := host.platform_input_handlers[window_id] { return handler }
	return none
}

pub fn (mut cx App) take_input_handler(window_id u64) ?PlatformInputHandler {
	handler := (&cx.input).input_handler(window_id)
	cx.input.platform_input_handlers.delete(window_id)
	return handler
}

pub fn (mut cx App) set_input_handler(window_id u64, handler ?PlatformInputHandler) {
	if value := handler {
		cx.input.platform_input_handlers[window_id] = value
	} else {
		cx.input.platform_input_handlers.delete(window_id)
	}
}

pub fn (mut cx App) release_input_handler(id u64) {
	cx.emit(HostEffect{ kind: 'input_handler.release', handler_id: id })
	cx.forget_input_handler_callbacks_if_uninstalled(id)
}

fn (mut cx App) forget_input_handler_callbacks_if_uninstalled(id u64) {
	for _, handler in (&cx.input).platform_input_handlers {
		if handler.id == id { return }
	}
	cx.input.input_handler_callbacks.delete(id)
}

pub fn (host &InputHost) global_listeners(action_type string) ?[]u64 {
	if listeners := host.global_action_listeners[action_type] { return listeners.clone() }
	return none
}

pub fn (host &InputHost) active_drag_snapshot() ?ActiveDrag {
	if drag := host.active_drag { return drag.clone() }
	return none
}

pub fn (mut cx App) take_active_drag() ?ActiveDrag {
	drag := (&cx.input).active_drag_snapshot()
	cx.input.active_drag = none
	return drag
}

pub fn (mut cx App) set_active_drag(drag ?ActiveDrag) {
	cx.input.active_drag = drag
}

pub fn (state &InputState) pending() ?PendingInput {
	if pending := state.pending_input { return pending.clone() }
	return none
}

pub fn (state &InputState) operation(id u64) ?InputOperation {
	if operation := state.operations[id] { return operation.clone() }
	return none
}

pub fn (state &InputState) inspector_snapshot() ?InspectorState {
	if inspector := state.inspector { return inspector.clone() }
	return none
}
