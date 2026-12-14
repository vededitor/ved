// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/settings_ui/src/pages/audio_test_window.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module audiotestwindow

import sync.arc
import time

pub const sample_rate = 48000
pub const channel_count = 2
pub struct DeviceId implements IClone {
pub:
 present bool
 value string
}
pub struct AudioInput implements Drop {
pub:
 handle u64
 release fn (u64) = noop_release
mut:
 released bool
}
fn noop_release(_ u64) {}
fn (mut stream AudioInput) drop() { if !stream.released { stream.released=true; stream.release(stream.handle) } }
pub struct Microphone implements Drop {
pub:
 stream AudioInput
 sample_rate int
 channels int
 mono_conversion bool
 stoppable bool
 check_interval_ms int
 stop_signal arc.Atomic[bool]
mut:
 released bool
}
pub fn (mut microphone Microphone) release() { if microphone.released { return }; microphone.released=true; microphone.stream.drop(); microphone.stop_signal.drop() }
fn (mut microphone Microphone) drop() { microphone.release() }
pub struct Output implements Drop { pub: handle u64 release fn (u64) = noop_release }
fn (mut output Output) drop() { output.release(output.handle) }
// CPAL/Rodio and UI2's audio devices are external services. A host must retain
// the output/microphone until close_output and honor the periodic stop signal.
pub interface AudioBackend {
mut:
 open_input(device &DeviceId) !AudioInput
 open_output(device &DeviceId) !Output
 mix(output &Output, microphone Microphone)
 log_error(message string)
}
pub struct MissingAudioBackend {}
pub fn (mut _ MissingAudioBackend) open_input(_ &DeviceId) !AudioInput { return error('UI2 microphone backend is not attached') }
pub fn (mut _ MissingAudioBackend) open_output(_ &DeviceId) !Output { return error('UI2 audio output backend is not attached') }
pub fn (mut _ MissingAudioBackend) mix(_ &Output, microphone Microphone) { mut owner := microphone; owner.release() }
pub fn (mut _ MissingAudioBackend) log_error(_ string) {}

pub struct PlaybackJob {
 input DeviceId
 output DeviceId
 signal arc.Atomic[bool]
mut:
 backend AudioBackend
}
pub interface PlaybackSpawner {
mut:
 spawn_playback(job PlaybackJob) !
}
pub struct ThreadSpawner {}
pub fn (mut _ ThreadSpawner) spawn_playback(job PlaybackJob) ! { spawn playback_worker(job) }
// The returned guard owns one atomic reference. Dropping the guard requests
// shutdown; the worker's independent reference keeps the signal allocation live.
pub struct PlaybackGuard implements Drop {
mut:
 signal arc.Atomic[bool]
 stopped bool
}
pub fn (guard &PlaybackGuard) signal() arc.Atomic[bool] { return guard.signal.clone() }
pub fn (mut guard PlaybackGuard) stop() {
 if guard.stopped { return }
 guard.stopped = true
 guard.signal.store(true)
}
fn (mut guard PlaybackGuard) drop() { guard.stop(); guard.signal.drop() }
pub fn start_test_playback(input DeviceId, output DeviceId, backend AudioBackend, mut spawner PlaybackSpawner) !PlaybackGuard {
 signal := arc.new_atomic(false)
 job := PlaybackJob{input:input,output:output,signal:signal.clone(),backend:backend}
 spawner.spawn_playback(job)!
 return PlaybackGuard{signal:signal}
}
pub fn open_test_microphone(input &DeviceId, stop_signal arc.Atomic[bool], mut backend AudioBackend) !Microphone {
 stream := backend.open_input(input)!
 return Microphone{stream:stream,mono_conversion:true,sample_rate:sample_rate,channels:channel_count,stoppable:true,check_interval_ms:50,stop_signal:stop_signal}
}
pub fn (microphone &Microphone) should_stop() bool { return microphone.stop_signal.load() }
pub fn playback_worker(payload PlaybackJob) {
 mut job := payload
 microphone := open_test_microphone(&job.input,job.signal.clone(),mut job.backend) or {
  job.backend.log_error('Could not open microphone for audio test: ${err}')
  return
 }
 output := job.backend.open_output(&job.output) or {
  job.backend.log_error('Could not open output device for audio test')
  return
 }
 // let microphone = rx.recv().unwrap();
 job.backend.mix(&output,microphone)
 // Keep thread (and output device) alive until stop signal
 for !job.signal.load() { time.sleep(100 * time.millisecond) }
}

pub struct AudioSettings { pub: input DeviceId output DeviceId }
pub struct AudioTestWindow {
pub:
 title_bar bool
 focus_id u64
mut:
 input DeviceId
 output DeviceId
 playback []PlaybackGuard
}
pub fn new(settings &AudioSettings, macos bool, focus_id u64) AudioTestWindow {
 return AudioTestWindow{title_bar:!macos,focus_id:focus_id,input:settings.input.clone(),output:settings.output.clone()}
}
pub interface Ui2AudioWindowHost {
mut:
 notify()
 write_device_setting(path &string, device &DeviceId) !
 log_error(message string)
}
pub fn (window &AudioTestWindow) is_testing() bool { return window.playback.len != 0 }
pub fn (mut window AudioTestWindow) stop_testing() {
 if window.playback.len == 0 { return }
 mut guard := window.playback.pop()
 guard.stop()
}
pub fn (mut window AudioTestWindow) toggle_testing(backend AudioBackend, mut spawner PlaybackSpawner, mut host Ui2AudioWindowHost) {
 if window.playback.len != 0 {
  // Rust keeps the taken guard alive through cx.notify().
  mut guard := window.playback.pop()
  host.notify()
  guard.stop()
  return
 }
 if guard := start_test_playback(window.input.clone(),window.output.clone(),backend,mut spawner) {
  window.playback << guard
 }
 host.notify()
}
pub fn (window &AudioTestWindow) focus_handle() u64 { return window.focus_id }
// Aggregate ownership drops the guard array and both device strings at scope
// exit. close exposes the source Drop cancellation action without suppressing
// automatic field cleanup in V.
pub fn (mut window AudioTestWindow) close() { window.stop_testing() }
pub fn (mut window AudioTestWindow) select_input(device DeviceId, mut host Ui2AudioWindowHost) {
 window.input = device
 host.notify()
 path := 'audio.experimental.input_audio_device'
 host.write_device_setting(&path,&window.input) or { host.log_error(err.msg()) }
}
pub fn (mut window AudioTestWindow) select_output(device DeviceId, mut host Ui2AudioWindowHost) {
 window.output = device
 host.notify()
 path := 'audio.experimental.output_audio_device'
 host.write_device_setting(&path,&window.output) or { host.log_error(err.msg()) }
}
pub struct Ui2Node {
pub:
 kind string = 'container'
 id string
 text string
 styles []string
 children []Ui2Node
 selected DeviceId
 action string
 focus_id u64
}
pub fn (window &AudioTestWindow) render(macos bool) Ui2Node {
 testing := window.is_testing()
 mut children := []Ui2Node{}
 if window.title_bar { children << Ui2Node{kind:'platform_titlebar',id:'audio-test-title-bar'} }
 mut content_styles := ['column','full_size','p_4','gap_4','editor_background']
 if macos { content_styles << 'pt_10' }
 children << Ui2Node{id:'audio-test-window',focus_id:window.focus_id,styles:content_styles,children:[
  Ui2Node{styles:['column','gap_1'],children:[Ui2Node{kind:'label',text:'Output Device'},Ui2Node{kind:'audio_output_dropdown',id:'audio-test-output-dropdown',selected:window.output.clone(),action:'select_output'}]},
  Ui2Node{styles:['column','gap_1'],children:[Ui2Node{kind:'label',text:'Input Device'},Ui2Node{kind:'audio_input_dropdown',id:'audio-test-input-dropdown',selected:window.input.clone(),action:'select_input'}]},
  Ui2Node{styles:['row','full_width','justify_center','pt_4'],children:[Ui2Node{kind:'button',id:'test-audio-toggle',text:if testing {'Stop Testing'}else{'Start Testing'},styles:[if testing {'error_tinted'}else{'filled'}],action:'toggle_testing'}]},
 ]}
 return Ui2Node{kind:'client_side_decorations',styles:['column','full_size','theme_text_color'],children:children}
}
pub struct WindowOptions {
pub:
 title string = 'Audio Test'
 background string = 'theme_window_background'
 width int = 640
 height int = 300
 min_width int = 400
 min_height int = 240
 app_id string
 display_id ?u64
 centered bool = true
 focus bool = true
 show bool = true
 movable bool = true
 normal bool = true
 transparent_titlebar bool = true
 traffic_light_x int = 12
 traffic_light_y int = 12
 client_decorations bool = true
}
pub interface Ui2AppHost {
mut:
 existing_audio_window() ?u64
 activate_window(id u64) !
 app_id() string
 active_display() ?u64
 open_audio_window(options WindowOptions) !
 log_error(message string)
}
pub fn open_audio_test_window(mut host Ui2AppHost) {
 if existing := host.existing_audio_window() {
  host.activate_window(existing) or { host.log_error(err.msg()) }
  return
 }
 app_id := host.app_id()
 display := host.active_display()
 host.open_audio_window(WindowOptions{app_id:app_id,display_id:display}) or { host.log_error(err.msg()) }
}
