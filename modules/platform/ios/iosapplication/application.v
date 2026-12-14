module iosapplication

import sync.arc

pub enum Phase { foreground active inactive background disconnected }
pub enum WindowEventKind { visible hidden active inactive request_frame attach_scene }
pub struct WindowEvent {
pub:
 kind WindowEventKind
 scene_id u64
}
pub struct WindowState {
pub:
 id u64
}
pub struct WindowNotification {
pub:
 window_id u64
 event WindowEvent
}
pub struct Scene {
pub:
 id u64
 is_window_scene bool = true
}
pub struct PlatformIdentity implements Owned {
pub:
 id u64
}
pub struct DisplayLink {
pub:
 paused arc.Atomic[bool]
 invalidated arc.Atomic[bool]
 common_run_loop bool = true
}
pub struct Activity implements IClone {
pub:
 browsing_web bool
 webpage_url ?string
}
pub struct ConnectionOptions implements IClone {
pub:
 urls ?[]string
 activities ?[]Activity
}
pub struct SceneConfiguration implements IClone {
pub:
 name string
 role string
 delegate_class string
}
pub interface SimpleCallback {
mut:
 call(mut ApplicationState)
}
pub interface LifecycleCallback {
mut:
 call(mut ApplicationState, Phase)
}
pub interface UrlCallback {
mut:
 call(mut ApplicationState, []string)
}
pub type WindowCallback = fn (mut ApplicationState, &WindowState, WindowEvent)
pub struct ApplicationState implements Drop {
pub mut:
 running bool
 scene ?arc.Arc[Scene]
 display_link ?arc.Arc[DisplayLink]
 windows []arc.Weak[WindowState]
 finish_callback []SimpleCallback
 quit_callback []SimpleCallback
 memory_callback []SimpleCallback
 lifecycle_callback []LifecycleCallback
 url_callback []UrlCallback
 window_callback ?WindowCallback
 memory_generation u64
 lifecycle_generation u64
 url_generation u64
 notifications []WindowNotification
 delivered_urls [][]string
 phases []Phase
 launch_count int
 memory_count int
 quit_count int
 errors []string
}
pub struct Platform {
pub:
 identity arc.Arc[PlatformIdentity]
pub mut:
 application ApplicationState
}
pub struct MainThreadRuntime {
pub mut:
 main_thread bool = true
 current ?arc.Weak[PlatformIdentity]
 scene_delegate_registered bool
 native_main_requested bool
}
pub struct AppDelegate {
 platform ?arc.Weak[PlatformIdentity]
}
pub struct SceneDelegate {
 platform ?arc.Weak[PlatformIdentity]
}
pub fn new_platform(id u64) Platform { return Platform{identity: arc.new(PlatformIdentity{id})} }
pub fn current_platform(runtime &MainThreadRuntime) ?arc.Arc[PlatformIdentity] {
 if runtime.current != none { return runtime.current.upgrade() }
 return none
}
pub fn run(mut runtime MainThreadRuntime, mut platform Platform, callback SimpleCallback) ! {
 if !runtime.main_thread { return error('UIKit requires the main thread') }
 if _ := current_platform(&runtime) { return error('the iOS application is already running') }
 if platform.application.running { return error('the iOS application is already running') }
 runtime.current = platform.identity.downgrade()
 platform.application.running = true
 platform.application.finish_callback << callback
 runtime.scene_delegate_registered = true
 runtime.native_main_requested = true
}
pub fn (mut state ApplicationState) set_display_link_paused(paused bool) {
 if state.display_link != none { state.display_link.get().paused.store(paused) }
}
pub fn (mut state ApplicationState) stop_display_link() {
 if state.display_link != none { state.display_link.get().invalidated.store(true); state.display_link.drop() }
 state.display_link = none
}
pub fn (state &ApplicationState) window_scene() ?arc.Arc[Scene] {
 if state.scene != none { return state.scene.clone() }
 return none
}
pub fn (mut state ApplicationState) register_window(window &arc.Arc[WindowState]) { state.windows << window.downgrade() }
pub fn (mut state ApplicationState) unregister_window(window &arc.Arc[WindowState]) {
 mut kept := []arc.Weak[WindowState]{}
 for entry in state.windows {
  if strong := entry.upgrade() { if arc.ptr_eq(&strong, window) { continue } }
  kept << entry.clone()
 }
 state.windows = kept
}
fn (state &ApplicationState) contains_window(window &arc.Arc[WindowState]) bool {
 for entry in state.windows { if strong := entry.upgrade() { if arc.ptr_eq(&strong, window) { return true } } }
 return false
}
pub fn (mut state ApplicationState) unregister_window_id(id u64) {
 mut kept := []arc.Weak[WindowState]{}
 for entry in state.windows {
  if strong := entry.upgrade() { if strong.get().id == id { continue } }
  kept << entry.clone()
 }
 state.windows = kept
}
pub fn (mut state ApplicationState) with_windows(event WindowEvent) {
 mut snapshot := []arc.Weak[WindowState]{cap: state.windows.len}
 for entry in state.windows { snapshot << entry.clone() }
 for weak in snapshot {
  if strong := weak.upgrade() {
   if !state.contains_window(&strong) { continue }
   state.notifications << WindowNotification{strong.get().id, event}
   if callback := state.window_callback { callback(mut state, strong.get(), event) }
  }
 }
}
pub fn (mut state ApplicationState) finish_launching() {
 if state.finish_callback.len == 0 { return }
 mut callback := state.finish_callback.pop()
 state.launch_count++
 callback.call(mut state)
}
pub fn (mut state ApplicationState) set_memory_callback(callback SimpleCallback) {
 state.memory_generation++
 if state.memory_callback.len > 0 { old := state.memory_callback.pop(); _ = old }
 state.memory_callback << callback
}
pub fn (mut state ApplicationState) take_memory_callback() ?SimpleCallback {
 state.memory_generation++
 if state.memory_callback.len == 0 { return none }
 return state.memory_callback.pop()
}
pub fn (mut state ApplicationState) notify_memory_warning() {
 if state.memory_callback.len == 0 { return }
 mut callback := state.memory_callback.pop()
 generation := state.memory_generation
 state.memory_count++
 callback.call(mut state)
 if generation == state.memory_generation { state.memory_callback << callback }
}
pub fn (mut state ApplicationState) set_lifecycle_callback(callback LifecycleCallback) {
 state.lifecycle_generation++
 if state.lifecycle_callback.len > 0 { old := state.lifecycle_callback.pop(); _ = old }
 state.lifecycle_callback << callback
}
pub fn (mut state ApplicationState) take_lifecycle_callback() ?LifecycleCallback {
 state.lifecycle_generation++
 if state.lifecycle_callback.len == 0 { return none }
 return state.lifecycle_callback.pop()
}
pub fn (mut state ApplicationState) notify_app_lifecycle(phase Phase) {
 match phase {
  .foreground { state.with_windows(WindowEvent{kind: .visible}) }
  .active { state.with_windows(WindowEvent{kind: .active}) }
  .inactive { state.with_windows(WindowEvent{kind: .inactive}) }
  .background, .disconnected {
   state.with_windows(WindowEvent{kind: .inactive})
   state.with_windows(WindowEvent{kind: .hidden})
  }
 }
 if state.lifecycle_callback.len == 0 { return }
 mut callback := state.lifecycle_callback.pop()
 generation := state.lifecycle_generation
 callback.call(mut state, phase)
 if generation == state.lifecycle_generation { state.lifecycle_callback << callback }
}
pub fn (mut state ApplicationState) set_url_callback(callback UrlCallback) {
 state.url_generation++
 if state.url_callback.len > 0 { old := state.url_callback.pop(); _ = old }
 state.url_callback << callback
}
pub fn (mut state ApplicationState) open_urls(contexts &[]string) {
 if contexts.len == 0 || state.url_callback.len == 0 { return }
 mut callback := state.url_callback.pop()
 generation := state.url_generation
 callback.call(mut state, contexts.clone())
 if generation == state.url_generation { state.url_callback << callback }
}
pub fn (mut state ApplicationState) continue_user_activity(activity &Activity) {
 if !activity.browsing_web { return }
 url := activity.webpage_url or { return }
 urls := [url.clone()]
 state.open_urls(&urls)
}
pub fn (mut state ApplicationState) drop() {
 state.stop_display_link()
 state.clear_scene()
 unsafe {
  state.windows.free()
  state.delivered_urls.free()
  state.errors.free()
  state.notifications.free()
  state.phases.free()
 }
 unsafe {
  state.finish_callback.free()
  state.quit_callback.free()
  state.memory_callback.free()
  state.lifecycle_callback.free()
  state.url_callback.free()
 }
 state.window_callback = none
}
fn (mut state ApplicationState) clear_scene() {
 if state.scene != none { state.scene.drop() }
 state.scene = none
}
pub fn (options &ConnectionOptions) url_contexts() ?[]string {
 values := options.urls or { return none }
 return values.clone()
}
pub fn (options &ConnectionOptions) user_activities() ?[]Activity {
 values := options.activities or { return none }
 return values.clone()
}
pub fn new_app_delegate(runtime &MainThreadRuntime) AppDelegate {
 platform := current_platform(runtime) or { return AppDelegate{} }
 weak := platform.downgrade()
 return AppDelegate{platform: weak}
}
pub fn (delegate &AppDelegate) did_finish_launching() bool { return true }
pub fn (delegate &AppDelegate) configuration_for_scene(role &string) SceneConfiguration {
 return SceneConfiguration{name: 'Default Configuration'.to_owned(), role: role.clone(), delegate_class: 'GPUIIosSceneDelegate'.to_owned()}
}
fn (delegate &AppDelegate) platform_guard(platform &Platform) ?arc.Arc[PlatformIdentity] {
 weak := delegate.platform or { return none }
 guard := weak.upgrade() or { return none }
 if !arc.ptr_eq(&guard, &platform.identity) { return none }
 return guard
}
pub fn (delegate &AppDelegate) did_receive_memory_warning(mut platform Platform) {
 _ := delegate.platform_guard(&platform) or { return }
 platform.application.notify_memory_warning()
}
pub fn (delegate &AppDelegate) will_terminate(mut platform Platform) {
 _ := delegate.platform_guard(&platform) or { return }
 if platform.application.quit_callback.len == 0 { return }
 mut callback := platform.application.quit_callback.pop()
 platform.application.quit_count++
 callback.call(mut platform.application)
}
pub fn new_scene_delegate(runtime &MainThreadRuntime) SceneDelegate {
 platform := current_platform(runtime) or { return SceneDelegate{} }
 weak := platform.downgrade()
 return SceneDelegate{platform: weak}
}
fn (delegate &SceneDelegate) platform_guard(platform &Platform) ?arc.Arc[PlatformIdentity] {
 weak := delegate.platform or { return none }
 guard := weak.upgrade() or { return none }
 if !arc.ptr_eq(&guard, &platform.identity) { return none }
 return guard
}
pub fn (delegate &SceneDelegate) render_frame(mut platform Platform) {
 _ := delegate.platform_guard(&platform) or { return }
 platform.application.with_windows(WindowEvent{kind: .request_frame})
}
pub fn (delegate &SceneDelegate) will_connect(mut platform Platform, scene &arc.Arc[Scene], options &ConnectionOptions) {
 if !scene.get().is_window_scene { return }
 _ := delegate.platform_guard(&platform) or { return }
 if platform.application.scene != none {
  platform.application.errors << 'GPUI iOS currently supports one connected window scene'.to_owned()
  return
 }
 platform.application.scene = scene.clone()
 platform.application.finish_launching()
 platform.application.with_windows(WindowEvent{kind: .attach_scene, scene_id: scene.get().id})
 if contexts := options.url_contexts() { platform.application.open_urls(&contexts) }
 if activities := options.user_activities() { for activity in activities { platform.application.continue_user_activity(&activity) } }
 platform.application.stop_display_link()
 platform.application.display_link = arc.new(DisplayLink{paused: arc.new_atomic(true), invalidated: arc.new_atomic(false)})
}
pub fn (delegate &SceneDelegate) platform_for_scene(platform &Platform, scene &arc.Arc[Scene]) ?arc.Arc[PlatformIdentity] {
 guard := delegate.platform_guard(platform) or { return none }
 current := platform.application.window_scene() or { return none }
 if !arc.ptr_eq(&current, scene) { return none }
 return guard
}
pub fn (delegate &SceneDelegate) did_disconnect(mut platform Platform, scene &arc.Arc[Scene]) {
 _ := delegate.platform_for_scene(&platform, scene) or { return }
 platform.application.stop_display_link()
 platform.application.clear_scene()
 platform.application.notify_app_lifecycle(.disconnected)
}
pub fn (delegate &SceneDelegate) will_enter_foreground(mut platform Platform, scene &arc.Arc[Scene]) {
 _ := delegate.platform_for_scene(&platform, scene) or { return }
 platform.application.set_display_link_paused(false)
 platform.application.notify_app_lifecycle(.foreground)
}
pub fn (delegate &SceneDelegate) did_become_active(mut platform Platform, scene &arc.Arc[Scene]) {
 _ := delegate.platform_for_scene(&platform, scene) or { return }
 platform.application.notify_app_lifecycle(.active)
}
pub fn (delegate &SceneDelegate) will_resign_active(mut platform Platform, scene &arc.Arc[Scene]) {
 _ := delegate.platform_for_scene(&platform, scene) or { return }
 platform.application.notify_app_lifecycle(.inactive)
}
pub fn (delegate &SceneDelegate) did_enter_background(mut platform Platform, scene &arc.Arc[Scene]) {
 _ := delegate.platform_for_scene(&platform, scene) or { return }
 platform.application.set_display_link_paused(true)
 platform.application.notify_app_lifecycle(.background)
}
pub fn (delegate &SceneDelegate) open_url_contexts(mut platform Platform, scene &arc.Arc[Scene], contexts &[]string) {
 _ := delegate.platform_for_scene(&platform, scene) or { return }
 platform.application.open_urls(contexts)
}
pub fn (delegate &SceneDelegate) continue_user_activity(mut platform Platform, scene &arc.Arc[Scene], activity &Activity) {
 _ := delegate.platform_for_scene(&platform, scene) or { return }
 platform.application.continue_user_activity(activity)
}

pub fn (state &ApplicationState) display_link_handle() ?arc.Arc[DisplayLink] {
 if state.display_link != none { return state.display_link.clone() }
 return none
}

pub fn (mut state ApplicationState) set_quit_callback(callback SimpleCallback) {
 if state.quit_callback.len > 0 { old := state.quit_callback.pop(); _ = old }
 state.quit_callback << callback
}
