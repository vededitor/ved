module gpuiutil

import sync
import sync.arc

const rust_whitespace = ' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

pub struct DirectoryEntry implements Owned {
pub:
 name string
 path string
 is_directory bool
}
pub interface SystemApi {
mut:
 env(name &string) ?string
 read_directory(path &string) ![]DirectoryEntry
 is_file(path &string) bool
 exists(path &string) bool
 which_global(program &string) ?string
 info(message &string)
 warn(message &string)
}
struct ShellState implements Owned, Drop {
mut:
 gate &sync.Mutex @[required]
 powershell_initialized bool
 powershell_found bool
 powershell string
 cmd_initialized bool
 cmd string
 released bool
}
fn (state &ShellState) acquire() { mut gate := unsafe { state.gate }; gate.lock() }
fn (state &ShellState) release() { mut gate := unsafe { state.gate }; gate.unlock() }
fn (mut state ShellState) drop() {
 if state.released { return }
 state.released=true
 unsafe { state.powershell.free(); state.cmd.free() }
 state.gate.destroy()
 unsafe { free(state.gate) }
}
pub struct ShellCache implements Owned, Drop {
 pointer_width int
mut:
 state arc.Arc[ShellState]
}
pub fn new_shell_cache(pointer_width int) ShellCache {
 assert pointer_width == 32 || pointer_width == 64
 return ShellCache{pointer_width:pointer_width,state:arc.new(ShellState{gate:sync.new_mutex()})}
}
pub fn (cache &ShellCache) clone() ShellCache { return ShellCache{pointer_width:cache.pointer_width,state:cache.state.clone()} }
pub fn (mut cache ShellCache) drop() { cache.state.drop() }
pub fn (cache &ShellCache) get_powershell(mut api SystemApi) ?string {
 state := cache.state.get(); state.acquire(); defer { state.release() }
 mut current := unsafe { &state }
 if !current.powershell_initialized {
  if found := search_powershell(cache.pointer_width,mut api) {
   current.powershell = found
   current.powershell_found = true
  }
  current.powershell_initialized = true
 }
 if current.powershell_found { return current.powershell.clone() }
 return none
}
pub fn (cache &ShellCache) get_windows_system_shell(mut api SystemApi) string {
 if shell := cache.get_powershell(mut api) { return shell }
 state := cache.state.get(); state.acquire(); defer { state.release() }
 mut current := unsafe { &state }
 if !current.cmd_initialized {
  message := 'Powershell not found, falling back to `cmd`'
  api.warn(&message)
  name := 'SystemRoot'
  root := api.env(&name) or { 'C:\\Windows'.to_owned() }
  current.cmd = windows_join(&root,'System32\\cmd.exe')
  current.cmd_initialized = true
 }
 return current.cmd.clone()
}
fn search_powershell(width int,mut api SystemApi) ?string {
 for location in 0 .. 11 {
  found := match location {
   0 { find_pwsh_in_programfiles(false,false,width,mut api) }
   1 { find_pwsh_in_programfiles(true,false,width,mut api) }
   2 { find_pwsh_in_msix(false,mut api) }
   3 { find_pwsh_in_programfiles(false,true,width,mut api) }
   4 { find_pwsh_in_msix(true,mut api) }
   5 { find_pwsh_in_programfiles(true,true,width,mut api) }
   6 { find_pwsh_in_scoop(mut api) }
   7 { find_pwsh_in_dotnet_tools(mut api) }
   8 { name := 'pwsh.exe'; api.which_global(&name) }
   9 { name := 'powershell.exe'; api.which_global(&name) }
   else { find_windows_powershell(mut api) }
  }
  if path := found {
   result := path.trim(rust_whitespace)
   message := 'Found powershell in: ${result}'
   api.info(&message)
   return result
  }
 }
 return none
}
fn windows_join(root &string, child string) string {
 if root.len == 0 { return child }
 return '${root.trim_right('\\/')}\\${child}'
}
fn parse_version(name &string) ?u32 {
 mut index := 0
 if name.len > 0 && (*name)[0] == `+` { index++ }
 if index == name.len { return none }
 mut value := u64(0)
 for index < name.len {
  byte := (*name)[index]
  if byte < `0` || byte > `9` { return none }
  value = value*10+u64(byte-`0`)
  if value > 0xffffffff { return none }
  index++
 }
 return u32(value)
}
fn find_pwsh_in_programfiles(alternate bool, preview bool, width int,mut api SystemApi) ?string {
 name := if !alternate { 'ProgramFiles' } else if width == 64 { 'ProgramFiles(x86)' } else { 'ProgramW6432' }
 root := api.env(&name) or { return none }
 base := windows_join(&root,'PowerShell')
 entries := api.read_directory(&base) or { return none }
 mut best := ?string(none)
 mut best_version := u32(0)
 for entry in entries {
  if !entry.is_directory { continue }
  mut version_name := entry.name.clone()
  if preview {
   dash := entry.name.index('-') or { continue }
   if entry.name[dash+1..] != 'preview' { continue }
   version_name = entry.name[..dash]
  }
  version := parse_version(&version_name) or { continue }
  executable := windows_join(&entry.path,'pwsh.exe')
  if api.is_file(&executable) && (best == none || version >= best_version) {
   best_version=version
   best=executable
  }
 }
 return best
}
fn find_pwsh_in_msix(preview bool,mut api SystemApi) ?string {
 name := 'LOCALAPPDATA'
 root := api.env(&name) or { return none }
 family := if preview { 'Microsoft.PowerShellPreview_8wekyb3d8bbwe' } else { 'Microsoft.PowerShell_8wekyb3d8bbwe' }
 executable := windows_join(&root,'Microsoft\\WindowsApps\\${family}\\pwsh.exe')
 return if api.exists(&executable) { executable } else { none }
}
fn find_pwsh_in_scoop(mut api SystemApi) ?string {
 name := 'SCOOP'
 root := api.env(&name) or {
  user := 'USERPROFILE'
  home_path := api.env(&user) or { return none }
  windows_join(&home_path,'scoop')
 }
 executable := windows_join(&root,'shims\\pwsh.exe')
 return if api.is_file(&executable) { executable } else { none }
}
fn find_pwsh_in_dotnet_tools(mut api SystemApi) ?string {
 name := 'USERPROFILE'
 root := api.env(&name) or { return none }
 executable := windows_join(&root,'.dotnet\\tools\\pwsh.exe')
 return if api.is_file(&executable) { executable } else { none }
}
fn find_windows_powershell(mut api SystemApi) ?string {
 name := 'SystemRoot'
 root := api.env(&name) or { return none }
 executable := windows_join(&root,'System32\\WindowsPowerShell\\v1.0\\powershell.exe')
 return if api.is_file(&executable) { executable } else { none }
}

pub interface MeasurementApi {
mut:
 env(name &string) ?string
 monotonic_nanos() u64
 stderr_duration(label &string,nanos u64)
}
struct MeasurementState implements Owned, Drop {
mut:
 gate &sync.Mutex @[required]
 initialized bool
 enabled bool
}
fn (state &MeasurementState) acquire() { mut gate := unsafe { state.gate }; gate.lock() }
fn (state &MeasurementState) release() { mut gate := unsafe { state.gate }; gate.unlock() }
fn (mut state MeasurementState) drop() { state.gate.destroy(); unsafe { free(state.gate) } }
pub struct Measurements implements Owned, Drop {
mut:
 state arc.Arc[MeasurementState]
}
pub fn new_measurements() Measurements { return Measurements{state:arc.new(MeasurementState{gate:sync.new_mutex()})} }
pub fn (cache &Measurements) clone() Measurements { return Measurements{state:cache.state.clone()} }
pub fn (mut cache Measurements) drop() { cache.state.drop() }
fn (cache &Measurements) enabled(mut api MeasurementApi) bool {
 state:=cache.state.get(); state.acquire(); defer { state.release() }
 mut current:=unsafe { &state }
 if !current.initialized {
  name:='ZED_MEASUREMENTS'
  value:=api.env(&name) or { ''.to_owned() }
  current.enabled=value=='1'||value=='true'
  current.initialized=true
 }
 return current.enabled
}
pub fn measure[R,F](cache &Measurements,label &string,action F,mut api MeasurementApi) R {
 mut owned:=action
 if cache.enabled(mut api) {
  start:=api.monotonic_nanos()
  result:=owned.run()
  elapsed:=api.monotonic_nanos()-start
  api.stderr_duration(label,elapsed)
  drop_owned(owned)
  return result
 }
 result:=owned.run()
 drop_owned(owned)
 return result
}
