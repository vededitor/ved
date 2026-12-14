module gpuiutil

import math

#include "@VMODROOT/modules/gpui/gpuiutil/ownership_checks/counters.h"
fn C.gpuiutil_reset()
fn C.gpuiutil_release(int)
fn C.gpuiutil_called(int)
fn C.gpuiutil_drop_count(int) int
fn C.gpuiutil_call_count(int) int

struct CaptureLog {
mut:
 records []LogRecord
}
fn (mut logger CaptureLog) log(record LogRecord) { logger.records << record }
fn (mut _ CaptureLog) capture_backtrace() string { return 'captured backtrace'.to_owned() }
fn location(line u32) Location { return Location{file:'/repo/crates/gpui_util/src/lib.rs',line:line} }
fn diagnostic() Diagnostic { return Diagnostic{display:'outer context: inner context: root failure'.to_owned(),debug:'outer context\nCaused by:\n    inner context\n    root failure\nBacktrace'.to_owned()} }
fn test_logging_preserves_diagnostics_callers_and_result_ownership() {
 mut logger := CaptureLog{}
 assert result_log_err(failure[int](diagnostic()),location(12),mut logger) == none
 assert log_err_with_backtrace(failure[int](diagnostic()),location(13),mut logger) == none
 assert logger.records.len == 2
 assert logger.records[0].message == 'outer context: inner context: root failure'
 assert logger.records[1].message.contains('Backtrace')
 for record in logger.records { assert record.target == 'gpui_util::lib'; assert record.module_path or { '' } == 'crates/gpui_util/src/lib.rs'; assert record.file == '/repo/crates/gpui_util/src/lib.rs'; assert record.level == .error }
 assert logger.records[0].line == 12 && logger.records[1].line == 13
 owned := success('retained value'.to_owned())
 assert result_log_err(owned,location(14),mut logger) or { '' } == 'retained value'
 assert warn_on_err(failure[int](diagnostic()),location(15),mut logger) == none
 assert logger.records.last().level == .warn
 reason := 'required operation'
 checked := debug_assert_ok(failure[int](diagnostic()),&reason,false,location(16),mut logger)
 assert !checked.is_ok()
 assert logger.records.last().message.starts_with('required operation - outer context')
 assert logger.records.last().message.ends_with('\ncaptured backtrace')
 if _ := anyhow(checked) { assert false } else { assert err.msg() == 'outer context: inner context: root failure' }
 assert anyhow(success(42)) or { 0 } == 42
 err := diagnostic()
 log_err(&err,location(17),mut logger)
 assert logger.records.last().line == 17
}
fn test_log_path_mapping_windows_prefix_matching_and_missing_crates_segment() {
 mut logger := CaptureLog{}
 text := 'message'
 log_error_with_caller(Location{file:'C:\\zed\\crates\\foo\\src\\foo\\thing.rs.rs',line:9,windows:true},&text,.info,mut logger)
 assert logger.records[0].target == 'foo::thing'
 assert logger.records[0].module_path or { '' } == 'crates/foo/src/foo/thing.rs.rs'
 assert logger.records[0].file == 'C:\\zed\\crates\\foo\\src\\foo\\thing.rs.rs'
 log_error_with_caller(Location{file:'outside.rs',line:1},&text,.debug,mut logger)
 assert logger.records[1].target == '' && logger.records[1].module_path == none
 log_error_with_caller(Location{file:'/crates/foo/unusual.rs'},&text,.trace,mut logger)
 assert logger.records[2].target == '' && logger.records[2].module_path or { '' } == 'crates/foo/unusual.rs'
}
struct OwnedFuture implements Owned, Drop {
 id int
 fail bool
mut:
 text string
 polls int
}
fn (mut future OwnedFuture) poll(mut _ PollContext) PollResult[string] {
 future.polls++
 if future.polls == 1 { return PollResult[string]{} }
 if future.fail { return PollResult[string]{ready:true,result:failure[string](diagnostic())} }
 return PollResult[string]{ready:true,result:success(future.text.clone())}
}
fn (mut future OwnedFuture) drop() { C.gpuiutil_release(future.id); unsafe { future.text.free() } }
fn future_lifetimes() {
 mut logger := CaptureLog{}
 mut cx := PollContext{}
 mut normal := future_log_err[string,OwnedFuture](OwnedFuture{id:1,fail:true,text:'capture'.to_owned()},location(30))
 assert !normal.poll(mut cx,mut logger).ready && logger.records.len == 0
 outcome := normal.poll(mut cx,mut logger)
 assert outcome.ready && outcome.value == none
 assert logger.records[0].line == 30 && logger.records[0].message == 'outer context: inner context: root failure'
 mut debug := future_log_err_with_backtrace[string,OwnedFuture](OwnedFuture{id:2,fail:true,text:'debug capture'.to_owned()},location(31))
 assert !debug.poll(mut cx,mut logger).ready
 assert debug.poll(mut cx,mut logger).ready
 assert logger.records[1].line == 31 && logger.records[1].message.contains('Backtrace')
 mut success_future := future_warn_on_err[string,OwnedFuture](OwnedFuture{id:3,text:'owned output'.to_owned()},location(32))
 assert !success_future.poll(mut cx,mut logger).ready
 assert success_future.poll(mut cx,mut logger).value or { '' } == 'owned output'
 mut unwrapped := unwrap[string,OwnedFuture](OwnedFuture{id:4,text:'unwrapped'.to_owned()})
 assert !unwrapped.poll(mut cx).ready
 assert unwrapped.poll(mut cx).value or { '' } == 'unwrapped'
 mut tracked := log_tracked_err[string,OwnedFuture](OwnedFuture{id:5,fail:true,text:'tracked'.to_owned()},location(90))
 assert !tracked.poll(mut cx,mut logger).ready
 assert tracked.poll(mut cx,mut logger).ready
 assert logger.records.last().line == 90
 mut tracked_debug := log_tracked_err_with_backtrace[string,OwnedFuture](OwnedFuture{id:6,fail:true,text:'tracked debug'.to_owned()},location(91))
 assert !tracked_debug.poll(mut cx,mut logger).ready
 assert tracked_debug.poll(mut cx,mut logger).ready
 assert logger.records.last().line == 91 && logger.records.last().message.contains('Backtrace')
}
fn test_future_pending_ready_logging_and_owned_payload_release() {
 C.gpuiutil_reset()
 future_lifetimes()
 for id in 1 .. 7 { assert C.gpuiutil_drop_count(id) == 1 }
}
struct Action implements Owned, Drop {
 id int
mut:
 text string
}
fn (mut action Action) run() { C.gpuiutil_called(action.id); assert action.text.len > 0 }
fn (mut action Action) drop() { C.gpuiutil_release(action.id); unsafe { action.text.free() } }
fn deferred_lifetimes() {
 guard := defer_call(Action{id:10,text:'run on drop'.to_owned()})
 assert guard.armed
 cancelled := defer_call(Action{id:11,text:'cancelled'.to_owned()})
 cancelled.abort()
 assert C.gpuiutil_call_count(11) == 0
 assert C.gpuiutil_drop_count(11) == 1
 mut manually := defer_call(Action{id:12,text:'explicit drop'.to_owned()})
 manually.drop()
 manually.drop()
}
fn test_deferred_run_abort_and_capture_drop_exactly_once() {
 C.gpuiutil_reset()
 deferred_lifetimes()
 assert C.gpuiutil_call_count(10) == 1 && C.gpuiutil_drop_count(10) == 1
 assert C.gpuiutil_call_count(11) == 0
 assert C.gpuiutil_drop_count(11) == 1
 assert C.gpuiutil_call_count(12) == 1 && C.gpuiutil_drop_count(12) == 1
}
fn int_compare(left &int,right &int) int { return if *left < *right { -1 } else if *left > *right { 1 } else { 0 } }
struct SortItem implements Owned {
 key int
 label string
}
fn item_compare(left &SortItem,right &SortItem) int { return int_compare(&left.key,&right.key) }
fn test_numeric_utilities_native_endian_hashing_and_sorted_bottom_n() {
 for value in 0 .. 256 { assert is_utf8_char_boundary(u8(value)) == (value < 128 || value >= 192) }
 assert canonical_float_bits(math.f32_from_bits(0x80000000)) == 0
 assert canonical_float_bits(f32(1.25)) == math.f32_bits(f32(1.25))
 assert canonical_float_bits(math.f32_from_bits(0x7fc01234)) == 0x7fc01234
 mut counter := Counter[int]{value:3}; assert post_inc(mut counter) == 3 && counter.value == 4
 mut wide := Counter[u64]{value:9}; assert post_inc(mut wide) == 9 && wide.value == 10
 builder := TypeIdHashBuilder{}
 mut hasher := builder.build_hasher()
 mut logger := CaptureLog{}
 bytes := [u8(1),2,3,4,5,6,7,8,99]
 hasher.write(&bytes,false,location(1),mut logger)
 $if little_endian { assert hasher.finish() == 0x0807060504030201 } $else { assert hasher.finish() == 0x0102030405060708 }
 before := hasher.finish()
 short := [u8(1),2]
 hasher.write(&short,false,location(2),mut logger)
 assert hasher.finish() == before && logger.records.len == 1
 for limit in 0 .. 12 {
  mut items := [8,3,6,2,3,0,9,1,5,4]
  truncate_to_bottom_n_sorted_by(mut items,limit,int_compare)
  expected := [0,1,2,3,3,4,5,6,8,9]
  length := if limit < expected.len { limit } else { expected.len }
  assert items == expected[..length]
 }
 mut stable := [SortItem{1,'first'.to_owned()},SortItem{0,'small'.to_owned()},SortItem{1,'second'.to_owned()}]
 truncate_to_bottom_n_sorted_by(mut stable,3,item_compare)
 assert stable[1].label == 'first' && stable[2].label == 'second'
 mut owned := [SortItem{3,'three'.to_owned()},SortItem{1,'one'.to_owned()},SortItem{2,'two'.to_owned()}]
 truncate_to_bottom_n_sorted_by(mut owned,2,item_compare)
 assert owned[0].label == 'one' && owned[1].label == 'two'
 assert some_or_debug_panic[int](none,false) == none
 assert some_or_debug_panic[int](8,true) or { 0 } == 8
}
struct FakeSystem {
mut:
 environment map[string]string
 directories map[string][]DirectoryEntry
 files map[string]bool
 existing map[string]bool
 on_path map[string]string
 queries []string
 infos []string
 warnings []string
}
fn (mut api FakeSystem) env(name &string) ?string { api.queries << name.clone(); return (api.environment[*name] or { return none }).clone() }
fn (mut api FakeSystem) read_directory(path &string) ![]DirectoryEntry {
 if *path !in api.directories { return error('missing directory') }
 mut result := []DirectoryEntry{}
 for key, rows in &api.directories {
  if key != *path { continue }
  for entry in rows { result << DirectoryEntry{name:entry.name.clone(),path:entry.path.clone(),is_directory:entry.is_directory} }
 }
 return result
}
fn (mut api FakeSystem) is_file(path &string) bool { return api.files[*path] or { false } }
fn (mut api FakeSystem) exists(path &string) bool { return api.existing[*path] or { false } }
fn (mut api FakeSystem) which_global(name &string) ?string { return (api.on_path[*name] or { return none }).clone() }
fn (mut api FakeSystem) info(text &string) { api.infos << text.clone() }
fn (mut api FakeSystem) warn(text &string) { api.warnings << text.clone() }
fn test_shell_versions_previews_architecture_search_precedence_and_cache() {
 base := 'C:\\Program Files\\PowerShell'
 mut api := FakeSystem{environment:{'ProgramFiles':'C:\\Program Files','ProgramFiles(x86)':'C:\\Program Files (x86)','ProgramW6432':'D:\\Programs'},on_path:{'pwsh.exe':' lower-priority '}}
 mut entries := []DirectoryEntry{}
 for name in ['7','9-preview','10','100-preview-junk','4294967296','8','not-version'] {
  path := '${base}\\${name}'
  entries << DirectoryEntry{name:name.clone(),path:path.clone(),is_directory:true}
  api.files['${path}\\pwsh.exe'] = true
 }
 api.directories[base] = entries
 cache := new_shell_cache(64)
 first := cache.get_powershell(mut api) or { '' }
 assert first == '${base}\\10\\pwsh.exe'
 api.files.clear()
 cloned := cache.clone()
 second := cloned.get_powershell(mut api) or { '' }
 assert second == first
 assert api.infos.len == 1
 assert find_pwsh_in_programfiles(true,false,32,mut api) == none
 assert api.queries.last() == 'ProgramW6432'
 api.files['${base}\\9-preview\\pwsh.exe'] = true
 preview := find_pwsh_in_programfiles(false,true,64,mut api) or { '' }
 assert preview == '${base}\\9-preview\\pwsh.exe'
 assert cache.get_windows_system_shell(mut api) == first && api.warnings.len == 0
}
fn test_shell_scoop_msix_dotnet_windows_and_fallback() {
 mut api := FakeSystem{environment:{'LOCALAPPDATA':'L','USERPROFILE':'U','SCOOP':'S','SystemRoot':'W'}}
 api.existing['L\\Microsoft\\WindowsApps\\Microsoft.PowerShell_8wekyb3d8bbwe\\pwsh.exe'] = true
 assert find_pwsh_in_msix(false,mut api) or { '' } == 'L\\Microsoft\\WindowsApps\\Microsoft.PowerShell_8wekyb3d8bbwe\\pwsh.exe'
 api.files['S\\shims\\pwsh.exe'] = true
 assert find_pwsh_in_scoop(mut api) or { '' } == 'S\\shims\\pwsh.exe'
 api.environment.delete('SCOOP')
 api.files['U\\scoop\\shims\\pwsh.exe'] = true
 assert find_pwsh_in_scoop(mut api) or { '' } == 'U\\scoop\\shims\\pwsh.exe'
 api.files['U\\.dotnet\\tools\\pwsh.exe'] = true
 assert find_pwsh_in_dotnet_tools(mut api) or { '' } == 'U\\.dotnet\\tools\\pwsh.exe'
 api.files['W\\System32\\WindowsPowerShell\\v1.0\\powershell.exe'] = true
 assert find_windows_powershell(mut api) or { '' } == 'W\\System32\\WindowsPowerShell\\v1.0\\powershell.exe'
 mut empty := FakeSystem{}
 cache := new_shell_cache(32)
 assert cache.get_windows_system_shell(mut empty) == 'C:\\Windows\\System32\\cmd.exe'
 empty.environment['SystemRoot'] = 'changed'
 assert cache.get_windows_system_shell(mut empty) == 'C:\\Windows\\System32\\cmd.exe'
 assert empty.warnings.len == 1
 mut path_only := FakeSystem{on_path:{'pwsh.exe':'\u00a0 chosen shell \u3000'}}
 assert new_shell_cache(64).get_powershell(mut path_only) or { '' } == 'chosen shell'
}
struct FakeMeasurements {
mut:
 setting string
 reads int
 ticks u64
 output []string
}
fn (mut api FakeMeasurements) env(_ &string) ?string { api.reads++; return api.setting.clone() }
fn (mut api FakeMeasurements) monotonic_nanos() u64 { api.ticks+=25; return api.ticks }
fn (mut api FakeMeasurements) stderr_duration(label &string,nanos u64) { api.output << '${*label}:${nanos}' }
struct MeasureAction implements Owned, Drop { id int }
fn (mut action MeasureAction) run() int { C.gpuiutil_called(action.id); return 73 }
fn (mut action MeasureAction) drop() { C.gpuiutil_release(action.id) }
fn test_measurement_once_cache_action_once_and_platform_command_ownership() {
 C.gpuiutil_reset()
 mut api := FakeMeasurements{setting:'true'}
 cache := new_measurements()
 label := 'operation'
 assert measure[int,MeasureAction](&cache,&label,MeasureAction{20},mut api) == 73
 api.setting = 'false'
 clone := cache.clone()
 assert measure[int,MeasureAction](&clone,&label,MeasureAction{21},mut api) == 73
 assert api.reads == 1 && api.output == ['operation:25','operation:25']
 assert C.gpuiutil_call_count(20) == 1
 assert C.gpuiutil_drop_count(20) == 1
 assert C.gpuiutil_call_count(21) == 1 && C.gpuiutil_drop_count(21) == 1
 mut disabled := FakeMeasurements{setting:'TRUE'}
 off := new_measurements()
 assert measure[int,MeasureAction](&off,&label,MeasureAction{22},mut disabled) == 73
 assert disabled.output.len == 0 && disabled.ticks == 0
 command := new_std_command('pwsh.exe'.to_owned(),true)
 assert *command.program() == 'pwsh.exe' && command.flags() == 0x08000000
 assert new_std_command('sh'.to_owned(),false).flags() == 0
}
