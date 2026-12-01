// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import sync.arc

// Each Task is an explicit scheduler/oneshot boundary. Ready values are available
// immediately; a pending native task owns its cancellation/continuation leases.
// An empty values array is an optional None, independently of completion/error.
pub struct Task[T] {
pub:
	ready         bool
	values        []T
	error_message string
	native_owners []NativeLease
}

pub fn ready_task[T](value T) Task[T] { return Task[T]{ ready: true, values: [value] } }

pub fn failed_task[T](message string) Task[T] {
	return Task[T]{ ready: true, error_message: message }
}

pub struct ClipboardReadResult {
pub:
	items    []ClipboardItem
	failures []ClipboardReadError
}

pub struct Credentials {
pub:
	username string
	password []u8
}

pub struct AppIdentity {
pub:
	identifier string
	name       string
}

pub struct PlatformInfo {
pub:
	operating_system string
	target           string
}

pub struct BackgroundExecutor {
pub:
	owner NativeLease
}

pub struct ForegroundExecutor {
pub:
	owner NativeLease
}

pub struct RunnableVariant implements Owned {
pub:
	meta RunnableMeta
	call OnceCallback
}

pub struct RunnableMeta {
pub:
	label string
}

pub enum Priority {
	high
	normal
	low
}

pub struct Action {
pub:
	name       string
	parameters string
}

pub struct Keymap {
pub:
	owner NativeLease
}

pub struct Menu {
pub:
	label string
	items []MenuItem
}

pub struct MenuItem {
pub:
	label    string
	action   []Action
	children []MenuItem
}

pub struct OwnedMenu {
pub:
	label string
	items []MenuItem
}

pub struct Modifiers {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub struct Capslock {
pub:
	on bool
}

pub struct PlatformInput {
pub:
	kind    string
	payload []u8
}

pub struct DispatchEventResult {
pub:
	propagate         bool
	default_prevented bool
}

pub struct Scene {
pub:
	owner NativeLease
}

pub struct GpuSpecs {
pub:
	device_name string
	driver_name string
	driver_info string
	is_software bool
}

pub struct SystemWindowTab {
pub:
	window WindowHandle
	title  string
}

pub struct ExternalDragPayload {
pub:
	paths []string
	text  ?string
}

pub struct KeyDownEvent {
pub:
	keystroke string
	repeat    bool
}

pub struct WindowControlArea {
pub:
	kind string
}

pub struct ScreenCaptureFrame {
pub:
	owner NativeLease
}

pub struct TreeUpdate {
pub:
	serialized string
}

pub struct ActionRequest {
pub:
	serialized string
}

pub struct A11yCallbacks {
pub:
	activation   OwnedCallback[Unit, AccessibilityActivation]
	action       OwnedCallback[ActionRequest, Unit]
	deactivation OwnedCallback[Unit, Unit]
}

pub fn drop_a11y_callbacks(callbacks A11yCallbacks) {
	cancel_callback(callbacks.activation)
	cancel_callback(callbacks.action)
	cancel_callback(callbacks.deactivation)
}

pub struct ResizeRequest {
pub:
	size         Size
	scale_factor f32
}

pub struct NativeViewPointer {
pub:
	address u64
}

pub struct RawWindowHandle {
pub:
	address u64
}

pub struct RawDisplayHandle {
pub:
	address u64
}

pub struct TestWindow {
pub:
	owner NativeLease
}

pub struct TestDispatcher {
pub:
	owner NativeLease
}

pub struct ThreadedDispatcher {
pub:
	owner NativeLease
}

// Sibling keyboard and gesture modules own their behavior; these contracts retain
// opaque resources, rather than fabricating keyboard/gesture results.
pub interface PlatformKeyboardLayout {
	id() string
	name() string
}

pub interface PlatformKeyboardMapper {
	map_key(key &string) ?string
}

pub struct PlatformGestures {
pub:
	owner NativeLease
}

pub struct MissingGlyphSink {
pub:
	owner NativeLease
}

pub struct SharedService[T] implements Drop {
	inner arc.Arc[T]
}

pub fn share_service[T](value T) SharedService[T] {
	return SharedService[T]{ inner: arc.new(value) }
}

pub fn read_service[T, R](value &SharedService[T], mut reader R) { reader.read(value.inner.get()) }

pub fn clone_service[T](value &SharedService[T]) SharedService[T] {
	return SharedService[T]{ inner: value.inner.clone() }
}

pub fn (value &SharedService[T]) clone() SharedService[T] { return clone_service(value) }

@[markused]
pub fn (mut value SharedService[T]) drop() { value.inner.drop() }

// Optional callback results use explicit wrappers because the pinned V compiler
// does not allow Option type expressions as concrete generic call arguments.
pub struct WindowControlHit {
pub:
	value ?WindowControlArea
}

pub struct NativeViewHit {
pub:
	value ?NativeViewId
}

pub struct AccessibilityActivation {
pub:
	tree_update ?TreeUpdate
}
