module nativeviews

import sync.arc

pub struct Point {
pub:
	x f64
	y f64
}

pub struct Size {
pub:
	width  f64
	height f64
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct Color {
pub:
	r f32
	g f32
	b f32
	a f32
}

pub enum BackgroundAppearance {
	opaque
	transparent
	blurred
}

pub struct Placement {
pub:
	container [4]f64
	view      [4]f64
}

pub struct OptionalPlacement {
pub:
	value ?Placement
}

pub struct NativeViewPrimitive {
pub:
	id           u64
	bounds       Bounds
	content_mask Bounds
	background   Color
}

pub struct Scene {
pub:
	native_views []NativeViewPrimitive
}

pub struct PlacementChange {
pub:
	id        u64
	placement ?Placement
}

pub struct Layout {
pub:
	placements []PlacementChange
	stacking   ?[]u64
}

pub struct FocusedNativeView {
pub:
	id       u64
	shown    bool
	declined bool
}

pub enum InputHolderKind {
	window
	gpui_view
	native_view
	other
}

pub struct InputHolder {
pub:
	kind InputHolderKind
	id   u64
}

pub enum InputTargetKind {
	gpui_view
	native_view
}

pub struct InputTarget {
pub:
	kind InputTargetKind
	id   u64
}

pub struct OptionalId {
pub:
	value ?u64
}

pub struct OptionalTarget {
pub:
	value ?InputTarget
}

pub struct Rank {
pub:
	group    u8
	position int
}

pub struct Stacking implements IClone {
pub:
	gpui_view     u64
	front_to_back []u64
	attached      []u64
pub mut:
	current []u64
}

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = missing_release
mut:
	released bool
}

fn missing_release(id u64) {
	if id != 0 { panic('missing nativeviews native retain/release dependency') }
}

@[markused]
fn (mut owner NativeResource) drop() {
	if owner.released { return }
	owner.released = true
	owner.release(owner.id)
}

pub struct NativeObject {
pub:
	resource NativeResource
}

pub fn (object &NativeObject) id() u64 { return object.resource.id }

pub struct OptionalObject {
pub:
	value ?arc.Arc[nativeviews.NativeObject]
}

fn (value &OptionalObject) id() ?u64 {
	if owner := value.value { return owner.get().id() }
	return none
}

pub enum EventType {
	other
	key_down
	key_up
	flags_changed
	mouse_moved
	left_mouse_down
	right_mouse_down
	other_mouse_down
	left_mouse_up
	right_mouse_up
	other_mouse_up
}

pub struct KeyDownEvent implements IClone {
pub:
	key       string
	modifiers u32
	is_held   bool
}

pub struct ModifiersChangedEvent {
pub:
	modifiers u32
	capslock  bool
}

pub enum PlatformInputKind {
	other
	key_down
	key_up
	modifiers_changed
	mouse_down
	mouse_up
	mouse_moved
}

pub struct PlatformInput implements IClone {
pub:
	kind      PlatformInputKind
	key_down  KeyDownEvent
	modifiers ModifiersChangedEvent
	position  Point
	button    i64
	key_code  u16
}

pub struct OptionalInput {
pub:
	value ?PlatformInput
}

pub struct OptionalKeyDown {
pub:
	value ?KeyDownEvent
}

pub struct EventResult {
pub:
	propagate bool = true
}

pub struct HitTestCallback {
pub:
	owner  arc.Arc[nativeviews.NativeResource]
	invoke fn (&NativeResource, Point) !OptionalId = missing_hit_callback
}

pub struct FocusedCallback {
pub:
	owner  arc.Arc[nativeviews.NativeResource]
	invoke fn (&NativeResource, u64) ! = missing_focused_callback
}

pub struct KeyDownBeforeCallback {
pub:
	owner  arc.Arc[nativeviews.NativeResource]
	invoke fn (&NativeResource, KeyDownEvent) !bool = missing_key_callback
}

pub struct EventCallback {
pub:
	owner  arc.Arc[nativeviews.NativeResource]
	invoke fn (&NativeResource, PlatformInput) !EventResult = missing_event_callback
}

fn missing_hit_callback(_ &NativeResource, _ Point) !OptionalId {
	return error('missing nativeviews hit-test callback')
}

fn missing_focused_callback(_ &NativeResource, _ u64) ! {
	return error('missing nativeviews focused callback')
}

fn missing_key_callback(_ &NativeResource, _ KeyDownEvent) !bool {
	return error('missing nativeviews key-down-before callback')
}

fn missing_event_callback(_ &NativeResource, _ PlatformInput) !EventResult {
	return error('missing nativeviews event callback')
}

pub struct AttachedView implements IClone {
pub:
	id        u64
	view      arc.Arc[nativeviews.NativeObject]
	container arc.Arc[nativeviews.NativeObject]
pub mut:
	placement ?Placement
}

pub struct NativeViews {
pub mut:
	views                    []AttachedView
	focused                  ?u64
	clicked                  ?u64
	declined                 ?u64
	reconciling              bool
	buttons_pressed_in_view  []i64
	keys_taken_before_view   []u16
	pointer_over_view        bool
	drew_since_pointer_check bool
	routing_key_equivalent   bool
	delivering_key_down      bool
	passed_up_key_equivalent ?arc.Arc[nativeviews.NativeObject]
	stacking                 []u64
	background               ?Color
	hit_test_callback        ?HitTestCallback
	focused_callback         ?FocusedCallback
	key_down_before_callback ?KeyDownBeforeCallback
}

pub struct WindowState {
pub:
	native_window arc.Arc[nativeviews.NativeObject]
	native_view   arc.Arc[nativeviews.NativeObject]
pub mut:
	native_views                     NativeViews
	background_appearance            BackgroundAppearance
	scale_factor                     f64 = 1
	content_size                     Size
	previous_modifiers_changed_event ?PlatformInput
	event_callback                   ?EventCallback
	accesskit_adapter                ?arc.Arc[nativeviews.NativeObject]
}

pub enum NativeOp {
	retain_object
	create_container_class
	find_class
	base_view_class
	add_method
	register_class
	new_container
	set_clips_to_bounds
	set_hidden
	add_subview
	superview
	add_subview_below
	frame
	set_frame
	remove_from_superview
	first_responder
	is_view
	is_descendant
	make_first_responder
	super_make_first_responder
	is_panel
	set_background_color
	subviews
	sort_subviews
	convert_point_to_window
	super_hit_test
	content_view
	hit_test
	super_send_event
	event_type
	key_code
	button_number
	event_location
	platform_input_from_native
	invalidate_cursor_rects
	mouse_location
	voice_over_enabled
	perform_key_equivalent
	super_perform_key_equivalent
	super_key_down
	is_key_window
	accessibility_update_focus
	accessibility_raise
	super_become_first_responder
	super_resign_first_responder
	unmark_text
	input_context
	discard_marked_text
	current_modifiers
	current_capslock
}

pub enum NativeMethod {
	none
	container_perform_key_equivalent
	make_first_responder
	send_event
	window_perform_key_equivalent
	window_key_down
	hit_test
	become_first_responder
	resign_first_responder
}

pub enum WindowSuperclass {
	window
	panel
}

pub struct NativeCall implements IClone {
pub:
	op         NativeOp
	target     u64
	other      u64
	name       string
	method     NativeMethod
	superclass WindowSuperclass
	boolean    bool
	point      Point
	frame      [4]f64
	color      Color
	height     ?f64
	ordered    []u64
}

pub struct NativeReply {
pub:
	boolean    bool
	raw_object u64
	object     ?arc.Arc[nativeviews.NativeObject]
	objects    []u64
	point      Point
	frame      [4]f64
	event_type EventType
	key_code   u16
	button     i64
	input      ?PlatformInput
	modifiers  u32
}

fn (reply &NativeReply) object_owner() ?arc.Arc[nativeviews.NativeObject] {
	if owner := reply.object { return owner.clone() }
	return none
}

pub struct Backend {
pub:
	owner         NativeResource
	call          fn (&NativeResource, &NativeCall) !NativeReply = missing_native_call
	lookup_window fn (&NativeResource, u64) !OptionalWindow      = missing_window_lookup
	schedule      fn (&NativeResource, DeferredModifiers) !      = missing_schedule
}

fn missing_native_call(_ &NativeResource, call &NativeCall) !NativeReply {
	return error('missing nativeviews native dependency: ${call.op}')
}

fn missing_window_lookup(_ &NativeResource, _ u64) !OptionalWindow {
	return error('missing nativeviews window_state_if_set dependency')
}

fn missing_schedule(_ &NativeResource, _ DeferredModifiers) ! {
	return error('missing nativeviews foreground executor dependency')
}

pub struct Runtime implements IClone, Drop {
mut:
	backend arc.Arc[nativeviews.Backend]
	classes arc.Arc[nativeviews.ClassCell]
}

pub struct WindowRef implements IClone {
	state   arc.Arc[nativeviews.WindowCell]
	runtime Runtime
}

pub struct WeakWindow implements Drop {
mut:
	state   arc.Weak[nativeviews.WindowCell]
	runtime Runtime
}

pub struct OptionalWindow {
pub:
	value ?WindowRef
}

fn (value &OptionalWindow) window_owner() ?WindowRef {
	if window := value.value { return window.clone() }
	return none
}

fn (state &WindowState) accessibility_adapter_id() ?u64 {
	if adapter := state.accesskit_adapter { return adapter.get().id() }
	return none
}

pub struct DeferredModifiers {
	window WindowRef
}

pub struct Attachment implements Owned, Drop {
	window WeakWindow
	id     u64
mut:
	released bool
}

pub struct OptionalAttachment {
pub:
	value ?Attachment
}
