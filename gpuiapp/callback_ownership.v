// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc

// Resource destruction is a native static-function boundary too. Keeping its
// pointer private prevents a borrowed V closure environment from being smuggled
// into an otherwise closed CallbackCapture through a Resource handle.
pub struct StaticResourceRelease {
	call fn (u64) = no_release
}

// The supplied release function must be named or noncapturing. Its native ID
// owns any external state; the function itself owns no V closure environment.
@[unsafe]
pub fn static_resource_release(call fn (u64)) StaticResourceRelease {
	return StaticResourceRelease{ call: call }
}

// Rust closure environments are represented as an owned capture record plus a
// noncapturing dispatch function. V's raw closure environment does not currently
// release captured owners reliably in imported modules. Callers must place every
// retained value here and wrap a plain function as the matching StaticDispatch.
// No callback helper captures an owning value in a V closure. Raw function
// pointer construction is explicitly unsafe because the compiler cannot prove
// that a supplied function has no borrowed or owning closure environment.
// This closed sum intentionally excludes the open Value interface: a Value
// implementation can contain a local borrowed reference whose provenance the
// current compiler loses during type erasure. Native/user state is retained by
// Resource handles; owned data can be stored directly in these closed variants.
pub type CallbackValue = IntValue
	| StringValue
	| GlobalColors
	| AsyncApp
	| Action
	| Entity
	| WeakEntity
	| Resource
	| WeakResource
	| FocusHandle
	| WindowHandle
	| ResourceValue

pub struct CallbackCapture implements Owned, Drop {
pub mut:
	values    []CallbackValue
	resources []Resource
	ids       []u64
	strings   []string
}

@[markused]
pub fn (mut capture CallbackCapture) drop() {
	capture.values.clear()
	capture.resources.clear()
	capture.ids.clear()
	capture.strings.clear()
}

struct CallbackState {
mut:
	active   bool = true
	captures []CallbackCapture
}

struct CallbackCore implements Owned, Drop {
	state shared CallbackState
}

// The callback registration and its Subscription share cancellation state, not
// copies of the environment. The capture is moved out while a callback runs.
// Cancellation during a call therefore releases it after that call returns;
// cancellation while idle releases it immediately, even while App stays alive.
pub struct CallbackOwner implements Owned, IClone, Drop {
	core []arc.Arc[CallbackCore]
}

pub fn new_callback_owner(capture CallbackCapture) CallbackOwner {
	return CallbackOwner{
		core: [arc.new(CallbackCore{ state: CallbackState{ captures: [capture] } })]
	}
}

pub fn (owner &CallbackOwner) clone() CallbackOwner {
	return clone_callback_owner(owner)
}

fn clone_callback_owner(owner &CallbackOwner) CallbackOwner {
	if owner.core.len == 0 { return CallbackOwner{} }
	return CallbackOwner{ core: [owner.core[0].clone()] }
}

pub fn (owner &CallbackOwner) is_active() bool {
	return callback_owner_is_active(owner)
}

fn callback_owner_is_active(owner &CallbackOwner) bool {
	if owner.core.len == 0 { return false }
	core := owner.core[0].get()
	rlock core.state {
		return core.state.active
	}
}

pub fn (owner &CallbackOwner) cancel() {
	cancel_callback_owner(owner)
}

pub fn cancel_callback_owner(owner &CallbackOwner) {
	if owner.core.len == 0 { return }
	core := owner.core[0].get()
	// Do not run a captured value's destructor under the registry lock: a
	// destructor may itself unregister a callback or release another owner.
	mut removed := []CallbackCapture{}
	lock core.state {
		core.state.active = false
		for core.state.captures.len > 0 { removed << core.state.captures.pop() }
	}
}

@[markused]
pub fn (mut owner CallbackOwner) drop() { owner.core.clear() }

@[markused]
fn (mut core CallbackCore) drop() { clear_callback_core(mut core) }

fn clear_callback_core(mut core CallbackCore) {
	mut removed := []CallbackCapture{}
	lock core.state {
		core.state.active = false
		for core.state.captures.len > 0 { removed << core.state.captures.pop() }
	}
}

fn take_callback_capture(owner &CallbackOwner, once bool) []CallbackCapture {
	if owner.core.len == 0 { return []CallbackCapture{} }
	core := owner.core[0].get()
	lock core.state {
		if !core.state.active || core.state.captures.len == 0 { return []CallbackCapture{} }
		if once { core.state.active = false }
		return [core.state.captures.pop()]
	}
}

fn restore_callback_capture(owner &CallbackOwner, capture CallbackCapture) {
	core := owner.core[0].get()
	// Keep the conditional move in an explicit slot. The compiler currently
	// omits parameter cleanup when only one branch transfers its ownership.
	mut pending := [capture]
	lock core.state {
		if core.state.active {
			assert core.state.captures.len == 0
			core.state.captures << pending.pop()
		}
	}
	pending.clear()
}

// Every invocation that owns a temporary environment lives in an ordinary
// function. This also avoids the compiler's imported-method local-drop gap.
// `invoke_*_callback_once` consumes the callback and never restores its captures.

// StaticObserverDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticObserverDispatch {
	call fn (mut CallbackCapture, &ObserverEvent, &[]Value, mut App) bool = empty_owned_observer_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_observer_dispatch(call fn (mut CallbackCapture, &ObserverEvent, &[]Value, mut App) bool) StaticObserverDispatch {
	return StaticObserverDispatch{ call: call }
}

pub struct OwnedObserverCallback implements Owned, Drop {
	call fn (mut CallbackCapture, &ObserverEvent, &[]Value, mut App) bool = empty_owned_observer_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_observer_callback(capture CallbackCapture, dispatch StaticObserverDispatch) OwnedObserverCallback {
	return OwnedObserverCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedObserverCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedObserverCallback) invoke(event &ObserverEvent, values &[]Value, mut app App) bool {
	return invoke_observer_callback(callback, event, values, mut app)
}

pub fn invoke_observer_callback(callback &OwnedObserverCallback, event &ObserverEvent, values &[]Value, mut app App) bool {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return callback.owner.is_active() }
	mut capture := captures.pop()
	result := callback.call(mut capture, event, values, mut app)
	if !result { callback.owner.cancel() }
	restore_callback_capture(&callback.owner, capture)
	return result && callback.owner.is_active()
}

pub fn invoke_observer_callback_once(callback OwnedObserverCallback, event &ObserverEvent, values &[]Value, mut app App) bool {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return false }
	mut capture := captures.pop()
	return callback.call(mut capture, event, values, mut app)
}

fn empty_owned_observer_callback(mut capture CallbackCapture, event &ObserverEvent, values &[]Value, mut app App) bool {
	_ = capture
	_ = event
	_ = values
	_ = app
	return false
}

// StaticAppDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticAppDispatch {
	call fn (mut CallbackCapture, mut App) = empty_owned_app_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_app_dispatch(call fn (mut CallbackCapture, mut App)) StaticAppDispatch {
	return StaticAppDispatch{ call: call }
}

pub struct OwnedAppCallback implements Owned, Drop {
	call fn (mut CallbackCapture, mut App) = empty_owned_app_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_app_callback(capture CallbackCapture, dispatch StaticAppDispatch) OwnedAppCallback {
	return OwnedAppCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedAppCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedAppCallback) invoke(mut app App) {
	invoke_app_callback(callback, mut app)
}

pub fn invoke_app_callback(callback &OwnedAppCallback, mut app App) {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, mut app)
	restore_callback_capture(&callback.owner, capture)
}

pub fn invoke_app_callback_once(callback OwnedAppCallback, mut app App) {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, mut app)
}

fn empty_owned_app_callback(mut capture CallbackCapture, mut app App) {
	_ = capture
	_ = app
}

// StaticQuitDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticQuitDispatch {
	call fn (mut CallbackCapture, mut App) Task = empty_owned_quit_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_quit_dispatch(call fn (mut CallbackCapture, mut App) Task) StaticQuitDispatch {
	return StaticQuitDispatch{ call: call }
}

pub struct OwnedQuitCallback implements Owned, Drop {
	call fn (mut CallbackCapture, mut App) Task = empty_owned_quit_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_quit_callback(capture CallbackCapture, dispatch StaticQuitDispatch) OwnedQuitCallback {
	return OwnedQuitCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedQuitCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedQuitCallback) invoke(mut app App) Task {
	return invoke_quit_callback(callback, mut app)
}

pub fn invoke_quit_callback(callback &OwnedQuitCallback, mut app App) Task {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return Task{ ready: true } }
	mut capture := captures.pop()
	result := callback.call(mut capture, mut app)
	restore_callback_capture(&callback.owner, capture)
	return result
}

pub fn invoke_quit_callback_once(callback OwnedQuitCallback, mut app App) Task {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return Task{ ready: true } }
	mut capture := captures.pop()
	return callback.call(mut capture, mut app)
}

fn empty_owned_quit_callback(mut capture CallbackCapture, mut app App) Task {
	_ = capture
	_ = app
	return Task{ ready: true }
}

// StaticGlyphDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticGlyphDispatch {
	call fn (mut CallbackCapture, &[]MissingGlyph, mut App) = empty_owned_glyph_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_glyph_dispatch(call fn (mut CallbackCapture, &[]MissingGlyph, mut App)) StaticGlyphDispatch {
	return StaticGlyphDispatch{ call: call }
}

pub struct OwnedGlyphCallback implements Owned, Drop {
	call fn (mut CallbackCapture, &[]MissingGlyph, mut App) = empty_owned_glyph_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_glyph_callback(capture CallbackCapture, dispatch StaticGlyphDispatch) OwnedGlyphCallback {
	return OwnedGlyphCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedGlyphCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedGlyphCallback) invoke(glyphs &[]MissingGlyph, mut app App) {
	invoke_glyph_callback(callback, glyphs, mut app)
}

pub fn invoke_glyph_callback(callback &OwnedGlyphCallback, glyphs &[]MissingGlyph, mut app App) {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, glyphs, mut app)
	restore_callback_capture(&callback.owner, capture)
}

pub fn invoke_glyph_callback_once(callback OwnedGlyphCallback, glyphs &[]MissingGlyph, mut app App) {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, glyphs, mut app)
}

fn empty_owned_glyph_callback(mut capture CallbackCapture, glyphs &[]MissingGlyph, mut app App) {
	_ = capture
	_ = glyphs
	_ = app
}

// StaticActionDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticActionDispatch {
	call fn (mut CallbackCapture, &Action, DispatchPhase, mut App) = empty_owned_action_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_action_dispatch(call fn (mut CallbackCapture, &Action, DispatchPhase, mut App)) StaticActionDispatch {
	return StaticActionDispatch{ call: call }
}

pub struct OwnedActionCallback implements Owned, Drop {
	call fn (mut CallbackCapture, &Action, DispatchPhase, mut App) = empty_owned_action_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_action_callback(capture CallbackCapture, dispatch StaticActionDispatch) OwnedActionCallback {
	return OwnedActionCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedActionCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedActionCallback) invoke(action &Action, phase DispatchPhase, mut app App) {
	invoke_action_callback(callback, action, phase, mut app)
}

pub fn invoke_action_callback(callback &OwnedActionCallback, action &Action, phase DispatchPhase, mut app App) {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, action, phase, mut app)
	restore_callback_capture(&callback.owner, capture)
}

pub fn invoke_action_callback_once(callback OwnedActionCallback, action &Action, phase DispatchPhase, mut app App) {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, action, phase, mut app)
}

fn empty_owned_action_callback(mut capture CallbackCapture, action &Action, phase DispatchPhase, mut app App) {
	_ = capture
	_ = action
	_ = phase
	_ = app
}

// The explicit owner keeps callback results owned even when the compiler's
// return-provenance inference treats a sum or array returned beside a borrowed
// AsyncApp argument as a view. Task completion takes values out of this slot.
pub struct CallbackOutput implements Owned, Drop {
pub mut:
	values []Value
}

pub fn new_callback_output(value Value) CallbackOutput {
	return CallbackOutput{ values: [value] }
}

@[markused]
pub fn (mut output CallbackOutput) drop() {
	output.values.clear()
}

// StaticAsyncDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticAsyncDispatch {
	call fn (mut CallbackCapture, mut AsyncApp) Value = empty_owned_async_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_async_dispatch(call fn (mut CallbackCapture, mut AsyncApp) Value) StaticAsyncDispatch {
	return StaticAsyncDispatch{ call: call }
}

pub struct OwnedAsyncCallback implements Owned, Drop {
	call fn (mut CallbackCapture, mut AsyncApp) Value = empty_owned_async_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_async_callback(capture CallbackCapture, dispatch StaticAsyncDispatch) OwnedAsyncCallback {
	return OwnedAsyncCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedAsyncCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedAsyncCallback) invoke(mut app AsyncApp) CallbackOutput {
	return invoke_async_callback(callback, mut app)
}

// The output is an explicit owner. Both scalar sum returns and plain array
// returns can lose automatic cleanup through this callback boundary in the
// pinned compiler; the Drop-bearing wrapper does not rely on that inference.
pub fn invoke_async_callback(callback &OwnedAsyncCallback, mut app AsyncApp) CallbackOutput {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return CallbackOutput{} }
	mut capture := captures.pop()
	result := new_callback_output(callback.call(mut capture, mut app))
	restore_callback_capture(&callback.owner, capture)
	return result
}

pub fn invoke_async_callback_once(callback OwnedAsyncCallback, mut app AsyncApp) CallbackOutput {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return CallbackOutput{} }
	mut capture := captures.pop()
	return new_callback_output(callback.call(mut capture, mut app))
}

fn empty_owned_async_callback(mut capture CallbackCapture, mut app AsyncApp) Value {
	_ = capture
	_ = app
	return EmptyValue{}
}

// StaticUrlsDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticUrlsDispatch {
	call fn (mut CallbackCapture, &[]string) = empty_owned_urls_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_urls_dispatch(call fn (mut CallbackCapture, &[]string)) StaticUrlsDispatch {
	return StaticUrlsDispatch{ call: call }
}

pub struct OwnedUrlsCallback implements Owned, Drop {
	call fn (mut CallbackCapture, &[]string) = empty_owned_urls_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_urls_callback(capture CallbackCapture, dispatch StaticUrlsDispatch) OwnedUrlsCallback {
	return OwnedUrlsCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedUrlsCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedUrlsCallback) invoke(urls &[]string) {
	invoke_urls_callback(callback, urls)
}

pub fn invoke_urls_callback(callback &OwnedUrlsCallback, urls &[]string) {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, urls)
	restore_callback_capture(&callback.owner, capture)
}

pub fn invoke_urls_callback_once(callback OwnedUrlsCallback, urls &[]string) {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, urls)
}

fn empty_owned_urls_callback(mut capture CallbackCapture, urls &[]string) {
	_ = capture
	_ = urls
}

// StaticNotificationDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticNotificationDispatch {
	call fn (mut CallbackCapture, &SystemNotificationResponse, mut App) = empty_owned_notification_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_notification_dispatch(call fn (mut CallbackCapture, &SystemNotificationResponse, mut App)) StaticNotificationDispatch {
	return StaticNotificationDispatch{ call: call }
}

pub struct OwnedNotificationCallback implements Owned, Drop {
	call fn (mut CallbackCapture, &SystemNotificationResponse, mut App) = empty_owned_notification_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_notification_callback(capture CallbackCapture, dispatch StaticNotificationDispatch) OwnedNotificationCallback {
	return OwnedNotificationCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedNotificationCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedNotificationCallback) invoke(response &SystemNotificationResponse, mut app App) {
	invoke_notification_callback(callback, response, mut app)
}

pub fn invoke_notification_callback(callback &OwnedNotificationCallback, response &SystemNotificationResponse, mut app App) {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, response, mut app)
	restore_callback_capture(&callback.owner, capture)
}

pub fn invoke_notification_callback_once(callback OwnedNotificationCallback, response &SystemNotificationResponse, mut app App) {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, response, mut app)
}

fn empty_owned_notification_callback(mut capture CallbackCapture, response &SystemNotificationResponse, mut app App) {
	_ = capture
	_ = response
	_ = app
}

// StaticReleaseDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticReleaseDispatch {
	call fn (mut CallbackCapture, mut Value, mut App) = empty_owned_release_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_release_dispatch(call fn (mut CallbackCapture, mut Value, mut App)) StaticReleaseDispatch {
	return StaticReleaseDispatch{ call: call }
}

pub struct OwnedReleaseCallback implements Owned, Drop {
	call fn (mut CallbackCapture, mut Value, mut App) = empty_owned_release_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_release_callback(capture CallbackCapture, dispatch StaticReleaseDispatch) OwnedReleaseCallback {
	return OwnedReleaseCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedReleaseCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedReleaseCallback) invoke(mut value Value, mut app App) {
	invoke_release_callback(callback, mut value, mut app)
}

pub fn invoke_release_callback(callback &OwnedReleaseCallback, mut value Value, mut app App) {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, mut value, mut app)
	restore_callback_capture(&callback.owner, capture)
}

pub fn invoke_release_callback_once(callback OwnedReleaseCallback, mut value Value, mut app App) {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, mut value, mut app)
}

fn empty_owned_release_callback(mut capture CallbackCapture, mut value Value, mut app App) {
	_ = capture
	_ = value
	_ = app
}

// StaticReleaseInDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticReleaseInDispatch {
	call fn (mut CallbackCapture, mut Value, mut Window, mut App) = empty_owned_release_in_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_release_in_dispatch(call fn (mut CallbackCapture, mut Value, mut Window, mut App)) StaticReleaseInDispatch {
	return StaticReleaseInDispatch{ call: call }
}

pub struct OwnedReleaseInCallback implements Owned, Drop {
	call fn (mut CallbackCapture, mut Value, mut Window, mut App) = empty_owned_release_in_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_release_in_callback(capture CallbackCapture, dispatch StaticReleaseInDispatch) OwnedReleaseInCallback {
	return OwnedReleaseInCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedReleaseInCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedReleaseInCallback) invoke(mut value Value, mut window Window, mut app App) {
	invoke_release_in_callback(callback, mut value, mut window, mut app)
}

pub fn invoke_release_in_callback(callback &OwnedReleaseInCallback, mut value Value, mut window Window, mut app App) {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, mut value, mut window, mut app)
	restore_callback_capture(&callback.owner, capture)
}

pub fn invoke_release_in_callback_once(callback OwnedReleaseInCallback, mut value Value, mut window Window, mut app App) {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return }
	mut capture := captures.pop()
	callback.call(mut capture, mut value, mut window, mut app)
}

fn empty_owned_release_in_callback(mut capture CallbackCapture, mut value Value, mut window Window, mut app App) {
	_ = capture
	_ = value
	_ = window
	_ = app
}

// StaticPromptDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticPromptDispatch {
	call fn (mut CallbackCapture, string, string, string, []string, u64, mut Window, mut App) u64 = empty_owned_prompt_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_prompt_dispatch(call fn (mut CallbackCapture, string, string, string, []string, u64, mut Window, mut App) u64) StaticPromptDispatch {
	return StaticPromptDispatch{ call: call }
}

pub struct OwnedPromptCallback implements Owned, Drop {
	call fn (mut CallbackCapture, string, string, string, []string, u64, mut Window, mut App) u64 = empty_owned_prompt_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_prompt_callback(capture CallbackCapture, dispatch StaticPromptDispatch) OwnedPromptCallback {
	return OwnedPromptCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedPromptCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedPromptCallback) invoke(level string, title string, detail string, answers []string, sender u64, mut window Window, mut app App) u64 {
	return invoke_prompt_callback(callback, level, title, detail, answers, sender, mut window, mut app)
}

pub fn invoke_prompt_callback(callback &OwnedPromptCallback, level string, title string, detail string, answers []string, sender u64, mut window Window, mut app App) u64 {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return u64(0) }
	mut capture := captures.pop()
	result := callback.call(mut capture, level, title, detail, answers, sender, mut window, mut app)
	restore_callback_capture(&callback.owner, capture)
	return result
}

pub fn invoke_prompt_callback_once(callback OwnedPromptCallback, level string, title string, detail string, answers []string, sender u64, mut window Window, mut app App) u64 {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return u64(0) }
	mut capture := captures.pop()
	return callback.call(mut capture, level, title, detail, answers, sender, mut window, mut app)
}

fn empty_owned_prompt_callback(mut capture CallbackCapture, level string, title string, detail string, answers []string, sender u64, mut window Window, mut app App) u64 {
	_ = capture
	_ = level
	_ = title
	_ = detail
	_ = answers.len
	_ = sender
	_ = window
	_ = app
	return u64(0)
}

// StaticInspectorDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticInspectorDispatch {
	call fn (mut CallbackCapture, u64, &Value, mut Window, mut App) u64 = empty_owned_inspector_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_inspector_dispatch(call fn (mut CallbackCapture, u64, &Value, mut Window, mut App) u64) StaticInspectorDispatch {
	return StaticInspectorDispatch{ call: call }
}

pub struct OwnedInspectorCallback implements Owned, Drop {
	call fn (mut CallbackCapture, u64, &Value, mut Window, mut App) u64 = empty_owned_inspector_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_inspector_callback(capture CallbackCapture, dispatch StaticInspectorDispatch) OwnedInspectorCallback {
	return OwnedInspectorCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedInspectorCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedInspectorCallback) invoke(entity_id u64, value &Value, mut window Window, mut app App) u64 {
	return invoke_inspector_callback(callback, entity_id, value, mut window, mut app)
}

pub fn invoke_inspector_callback(callback &OwnedInspectorCallback, entity_id u64, value &Value, mut window Window, mut app App) u64 {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return u64(0) }
	mut capture := captures.pop()
	result := callback.call(mut capture, entity_id, value, mut window, mut app)
	restore_callback_capture(&callback.owner, capture)
	return result
}

pub fn invoke_inspector_callback_once(callback OwnedInspectorCallback, entity_id u64, value &Value, mut window Window, mut app App) u64 {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return u64(0) }
	mut capture := captures.pop()
	return callback.call(mut capture, entity_id, value, mut window, mut app)
}

fn empty_owned_inspector_callback(mut capture CallbackCapture, entity_id u64, value &Value, mut window Window, mut app App) u64 {
	_ = capture
	_ = entity_id
	_ = value
	_ = window
	_ = app
	return u64(0)
}

// StaticTooltipDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticTooltipDispatch {
	call fn (mut CallbackCapture, Bounds, mut Window, mut App) bool = empty_owned_tooltip_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_tooltip_dispatch(call fn (mut CallbackCapture, Bounds, mut Window, mut App) bool) StaticTooltipDispatch {
	return StaticTooltipDispatch{ call: call }
}

pub struct OwnedTooltipCallback implements Owned, Drop {
	call fn (mut CallbackCapture, Bounds, mut Window, mut App) bool = empty_owned_tooltip_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_tooltip_callback(capture CallbackCapture, dispatch StaticTooltipDispatch) OwnedTooltipCallback {
	return OwnedTooltipCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedTooltipCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedTooltipCallback) invoke(bounds Bounds, mut window Window, mut app App) bool {
	return invoke_tooltip_callback(callback, bounds, mut window, mut app)
}

pub fn invoke_tooltip_callback(callback &OwnedTooltipCallback, bounds Bounds, mut window Window, mut app App) bool {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return false }
	mut capture := captures.pop()
	result := callback.call(mut capture, bounds, mut window, mut app)
	restore_callback_capture(&callback.owner, capture)
	return result
}

pub fn invoke_tooltip_callback_once(callback OwnedTooltipCallback, bounds Bounds, mut window Window, mut app App) bool {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return false }
	mut capture := captures.pop()
	return callback.call(mut capture, bounds, mut window, mut app)
}

fn empty_owned_tooltip_callback(mut capture CallbackCapture, bounds Bounds, mut window Window, mut app App) bool {
	_ = capture
	_ = bounds
	_ = window
	_ = app
	return false
}

// StaticDragPayloadDispatch is a plain function pointer with no hidden environment.
// Its field is private so safe callers cannot insert a raw capturing closure.
pub struct StaticDragPayloadDispatch {
	call fn (mut CallbackCapture, mut Window, mut App) ?string = empty_owned_drag_payload_callback
}

// The caller must supply a named or noncapturing function. Any captured state
// belongs in CallbackCapture and is transferred by the safe constructor below.
// Keep this unsafe block limited to the function pointer, never the capture.
@[unsafe]
pub fn static_drag_payload_dispatch(call fn (mut CallbackCapture, mut Window, mut App) ?string) StaticDragPayloadDispatch {
	return StaticDragPayloadDispatch{ call: call }
}

pub struct OwnedDragPayloadCallback implements Owned, Drop {
	call fn (mut CallbackCapture, mut Window, mut App) ?string = empty_owned_drag_payload_callback
pub:
	owner CallbackOwner
}

pub fn new_owned_drag_payload_callback(capture CallbackCapture, dispatch StaticDragPayloadDispatch) OwnedDragPayloadCallback {
	return OwnedDragPayloadCallback{ owner: new_callback_owner(capture), call: dispatch.call }
}

@[markused]
pub fn (mut callback OwnedDragPayloadCallback) drop() {
	callback.owner.cancel()
	callback.owner.drop()
}

pub fn (callback &OwnedDragPayloadCallback) invoke(mut window Window, mut app App) ?string {
	return invoke_drag_payload_callback(callback, mut window, mut app)
}

pub fn invoke_drag_payload_callback(callback &OwnedDragPayloadCallback, mut window Window, mut app App) ?string {
	mut captures := take_callback_capture(&callback.owner, false)
	if captures.len == 0 { return none }
	mut capture := captures.pop()
	mut values := []string{}
	if value := callback.call(mut capture, mut window, mut app) { values << value }
	restore_callback_capture(&callback.owner, capture)
	if values.len == 0 { return none }
	return values.pop()
}

pub fn invoke_drag_payload_callback_once(callback OwnedDragPayloadCallback, mut window Window, mut app App) ?string {
	mut captures := take_callback_capture(&callback.owner, true)
	if captures.len == 0 { return none }
	mut capture := captures.pop()
	return callback.call(mut capture, mut window, mut app)
}

fn empty_owned_drag_payload_callback(mut capture CallbackCapture, mut window Window, mut app App) ?string {
	_ = capture
	_ = window
	_ = app
	return none
}
