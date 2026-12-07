// SPDX-License-Identifier: Apache-2.0
module helloweb

import sync.arc

// ---------------------------------------------------------------------------
// Entry point
// ---------------------------------------------------------------------------
pub enum WebBackendPreference { auto web_gpu web_gl }
pub fn requested_backend(search &string) WebBackendPreference {
 params:=search.trim_left('?').split('&')
 if 'backend=webgpu' in params {return .web_gpu}
 if 'backend=webgl' in params {return .web_gl}
 return .auto
}
pub struct WindowOptions {pub: width f32=640 height f32=560 centered bool=true}
// Web platform, font asset and application lifetime services are missing sibling
// APIs. This owning handle retains the runtime until its explicit shutdown.
pub interface WebRuntime {
 web_init()
 search() !string
 begin_application(backend WebBackendPreference) u64
 add_font(asset &string) !
 open_window(options WindowOptions) !
 activate(ignore_other_apps bool)
 log_error(message &string)
 shutdown(id u64)
}
pub struct ApplicationHandle implements Drop {
 runtime arc.Arc[WebRuntime]
pub:
 id u64
 initialized bool
}
pub fn (mut handle ApplicationHandle) drop() {handle.runtime.get().shutdown(handle.id);handle.runtime.drop()}
pub fn main_application(runtime arc.Arc[WebRuntime]) !ApplicationHandle {
 runtime.get().web_init()
 search:=runtime.get().search() or {''}
 id:=runtime.get().begin_application(requested_backend(&search))
 asset:='assets/fonts/ibm-plex-sans/IBMPlexSans-Regular.ttf'
 runtime.get().add_font(&asset) or {
  message:='failed to load application fonts: ${err.msg()}'
  runtime.get().log_error(&message)
  return ApplicationHandle{runtime:runtime,id:id}
 }
 runtime.get().open_window(WindowOptions{}) or {
  runtime.get().shutdown(id)
  return error('failed to open window: ${err.msg()}')
 }
 runtime.get().activate(true)
 return ApplicationHandle{runtime:runtime,id:id,initialized:true}
}
