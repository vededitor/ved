// SPDX-License-Identifier: Apache-2.0
module asynccontext
pub struct UnavailableNativeApp {}
pub fn (host &UnavailableNativeApp) try_borrow(exclusive bool) ! { return error('native App adapter unavailable') }
pub fn (host &UnavailableNativeApp) release_borrow(exclusive bool) {}
pub fn (host &UnavailableNativeApp) quitting() bool { return false }
pub fn (host &UnavailableNativeApp) window(handle AnyWindowHandle) !WindowSnapshot { return error('native window adapter unavailable') }
pub fn (host &UnavailableNativeApp) find_window(entity_id u64) ?AnyWindowHandle { return none }
pub fn (host &UnavailableNativeApp) execute(request NativeRequest, callback Callback) NativeResult { panic('native App adapter unavailable') }
pub fn (host &UnavailableNativeApp) has_global(key &string) bool { return false }
pub fn (host &UnavailableNativeApp) subscribe(entity &Entity, callback EventCallback) NativeLease { panic('native subscription adapter unavailable') }
pub fn (host &UnavailableNativeApp) allocate_window(options WindowOptions) !AnyWindowHandle { return error('native window adapter unavailable') }
pub fn (host &UnavailableNativeApp) on_next_frame(window AnyWindowHandle, callback Callback) { panic('native frame callback adapter unavailable') }
pub fn (host &UnavailableNativeApp) prompt(request PromptRequest) PromptReceiver { return PromptReceiver{disconnected: true} }
