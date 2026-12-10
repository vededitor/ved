// vtest vflags: -ownership
module audiotestwindow

import sync.arc

struct QueueSpawner { mut: jobs []PlaybackJob }
fn (mut spawner QueueSpawner) spawn_playback(job PlaybackJob) ! { spawner.jobs << job }
struct RejectSpawner {}
fn (mut _ RejectSpawner) spawn_playback(_ PlaybackJob) ! { return error('thread limit') }
struct AudioFixture { counts arc.Atomic[int] fail_input bool fail_output bool }
fn (mut backend AudioFixture) open_input(_ &DeviceId) !AudioInput {
 if backend.fail_input { return error('missing microphone') }
 counter := backend.counts.clone()
 return AudioInput{handle:1,release:fn [counter] (_ u64) { counter.add(1) }}
}
fn (mut backend AudioFixture) open_output(_ &DeviceId) !Output {
 if backend.fail_output { return error('missing output') }
 counter := backend.counts.clone()
 return Output{handle:2,release:fn [counter] (_ u64) { counter.add(10) }}
}
fn (mut backend AudioFixture) mix(_ &Output,mic Microphone) {
 assert mic.sample_rate == 48000 && mic.channels == 2
 assert mic.check_interval_ms == 50 && mic.stoppable && mic.mono_conversion
 assert mic.should_stop()
 backend.counts.add(100)
 mut owner := mic
 owner.release()
}
fn (mut backend AudioFixture) log_error(_ string) { backend.counts.add(1000) }
struct WindowHost { mut: notifications int settings []string }
fn (mut host WindowHost) notify() { host.notifications++ }
fn (mut host WindowHost) write_device_setting(path &string, device &DeviceId) ! { host.settings << '${*path}=${device.value}' }
fn (mut _ WindowHost) log_error(_ string) {}
fn test_worker_stops_and_releases_devices() {
 counts := arc.new_atomic(0)
 playback_worker(PlaybackJob{input:DeviceId{},output:DeviceId{},signal:arc.new_atomic(true),backend:AudioFixture{counts:counts.clone()}})
 assert counts.load() == 111
}
fn test_worker_output_failure_releases_microphone() {
 counts := arc.new_atomic(0)
 playback_worker(PlaybackJob{input:DeviceId{},output:DeviceId{},signal:arc.new_atomic(true),backend:AudioFixture{counts:counts.clone(),fail_output:true}})
 assert counts.load() == 1001
}
fn test_toggle_settings_and_render() {
 settings := AudioSettings{input:DeviceId{present:true,value:'mic'},output:DeviceId{}}
 mut window := new(&settings,false,42)
 mut host := WindowHost{}
 mut spawner := QueueSpawner{}
 counts := arc.new_atomic(0)
 window.toggle_testing(AudioFixture{counts:counts.clone()},mut spawner,mut host)
 assert window.is_testing() && spawner.jobs.len == 1
 assert !spawner.jobs[0].signal.load()
 view := window.render(false)
 assert view.children.len == 2
 assert view.children[1].children[2].children[0].text == 'Stop Testing'
 window.toggle_testing(AudioFixture{counts:counts.clone()},mut spawner,mut host)
 assert !window.is_testing() && spawner.jobs[0].signal.load()
 window.select_input(DeviceId{present:true,value:'replacement'},mut host)
 window.select_output(DeviceId{},mut host)
 assert host.settings == ['audio.experimental.input_audio_device=replacement','audio.experimental.output_audio_device=']
 assert host.notifications == 4
 assert window.focus_handle() == 42
}
fn test_guard_drop_and_spawn_failure() {
 mut queue := QueueSpawner{}
 {
  guard := start_test_playback(DeviceId{},DeviceId{},MissingAudioBackend{},mut queue)!
  assert !guard.signal().load()
 }
 assert queue.jobs[0].signal.load()
 mut rejected := RejectSpawner{}
 start_test_playback(DeviceId{},DeviceId{},MissingAudioBackend{},mut rejected) or {
  assert err.msg() == 'thread limit'
  return
 }
 assert false
}
struct AppHost { existing ?u64 mut: activated u64 options []WindowOptions }
fn (mut host AppHost) existing_audio_window() ?u64 { return host.existing }
fn (mut host AppHost) activate_window(id u64) ! { host.activated = id }
fn (mut _ AppHost) app_id() string { return 'dev.zed.Zed' }
fn (mut _ AppHost) active_display() ?u64 { return u64(8) }
fn (mut host AppHost) open_audio_window(options WindowOptions) ! { host.options << options }
fn (mut _ AppHost) log_error(_ string) {}
fn test_window_reuse_and_options() {
 mut existing := AppHost{existing:u64(7)}
 open_audio_test_window(mut existing)
 assert existing.activated == 7 && existing.options.len == 0
 mut host := AppHost{}
 open_audio_test_window(mut host)
 assert host.options[0].width == 640 && host.options[0].min_width == 400
 assert host.options[0].display_id? == 8
 assert host.options[0].traffic_light_x == 12 && host.options[0].client_decorations
 assert host.options[0].background == 'theme_window_background'
}

fn test_window_scope_exit_stops_playback() {
 mut spawner := QueueSpawner{}
 mut host := WindowHost{}
 settings := AudioSettings{}
 {
  mut window := new(&settings,false,1)
  window.toggle_testing(MissingAudioBackend{},mut spawner,mut host)
  assert !spawner.jobs[0].signal.load()
 }
 assert spawner.jobs[0].signal.load()
}
