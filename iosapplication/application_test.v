module iosapplication
import sync.arc

fn launched(mut state ApplicationState) { state.set_memory_callback(warned) }
fn warned(mut state ApplicationState) { state.quit_callback = quit }
fn quit(mut state ApplicationState) {}
fn received(mut state ApplicationState, urls []string) { state.delivered_urls << urls }
fn replaced(mut state ApplicationState, phase Phase) { state.phases << phase; state.set_lifecycle_callback(second) }
fn second(mut state ApplicationState, phase Phase) { state.phases << phase }
fn removal(mut state ApplicationState, phase Phase) { state.phases << phase; _ := state.take_lifecycle_callback(); state.notify_app_lifecycle(.inactive) }
fn close_second(mut state ApplicationState, window &WindowState, event WindowEvent) {
 if window.id == 1 && event.kind == .inactive { state.unregister_window_id(2) }
}
fn test_scene_lifecycle_and_reentrant_windows() {
 mut runtime := MainThreadRuntime{}
 mut platform := new_platform(1)
 run(mut runtime, mut platform, launched) or { panic(err) }
 app := new_app_delegate(&runtime)
 delegate := new_scene_delegate(&runtime)
 a := arc.new(WindowState{1})
 b := arc.new(WindowState{2})
 platform.application.register_window(&a)
 platform.application.register_window(&b)
 platform.application.window_callback = close_second
 scene := arc.new(Scene{id: 99})
 options := ConnectionOptions{}
 delegate.will_connect(mut platform, &scene, &options)
 delegate.will_connect(mut platform, &scene, &options)
 assert platform.application.launch_count == 1 && platform.application.errors.len == 1
 app.did_receive_memory_warning(mut platform)
 app.did_receive_memory_warning(mut platform)
 assert platform.application.memory_count == 2
 link := platform.application.display_link_handle() or { panic('missing link') }
 delegate.will_enter_foreground(mut platform, &scene)
 assert !link.get().paused.load()
 before := platform.application.notifications.len
 delegate.did_enter_background(mut platform, &scene)
 assert link.get().paused.load()
 assert platform.application.notifications.len == before + 2
 assert platform.application.notifications.last().window_id == 1
 delegate.did_disconnect(mut platform, &scene)
 assert link.get().invalidated.load()
 assert platform.application.window_scene() == none
 app.will_terminate(mut platform)
 app.will_terminate(mut platform)
 assert platform.application.quit_count == 1
}
fn test_callback_slots_and_urls() {
 mut state := ApplicationState{}
 state.set_lifecycle_callback(replaced)
 state.notify_app_lifecycle(.foreground)
 state.notify_app_lifecycle(.active)
 assert state.phases == [.foreground, .active]
 state.set_lifecycle_callback(removal)
 state.notify_app_lifecycle(.disconnected)
 state.notify_app_lifecycle(.foreground)
 assert state.phases == [.foreground, .active, .disconnected]
 state.set_url_callback(received)
 activity := Activity{browsing_web: true, webpage_url: 'https://example.com/thread/123?source=link#selection'.to_owned()}
 state.continue_user_activity(&activity)
 assert state.delivered_urls == [['https://example.com/thread/123?source=link#selection']]
 unrelated := Activity{browsing_web: false, webpage_url: 'https://ignored.invalid'}
 state.continue_user_activity(&unrelated)
 assert state.delivered_urls.len == 1
}
fn make_weak_platform() arc.Weak[PlatformIdentity] {
 platform := new_platform(2)
 return platform.identity.downgrade()
}
fn test_weak_platform_expires() {
 weak := make_weak_platform()
 assert weak.upgrade() == none
}

fn released_scene_weak() arc.Weak[Scene] {
 scene := arc.new(Scene{id: 70})
 state := ApplicationState{scene: scene.clone()}
 assert !state.running
 return scene.downgrade()
}
fn test_application_drop_releases_scene_owner() {
 weak := released_scene_weak()
 assert weak.upgrade() == none
}
