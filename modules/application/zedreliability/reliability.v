module zedreliability

import json2
import os
import sync.arc
import time

pub const memory_usage_poll_interval_ms = i64(30000)
pub const memory_usage_heartbeat_interval_ms = i64(600000)
pub const memory_usage_minimum_logged_delta = u64(64 * 1024 * 1024)
pub const sentry_user_id = 'sentry[user][id]'

pub struct Client {
pub:
 diagnostics_enabled bool
 installation_id ?string
}
pub struct LargestWorktree implements IClone {
pub:
 path string
 entries u64
 visible_entries u64
}
pub struct WorktreeDiagnostics implements IClone {
pub mut:
 worktree_slots u64
 live_worktrees u64
 visible_worktrees u64
 strong_handles u64
 dead_weak_handles u64
 loading_worktrees u64
 total_entries u64
 visible_entries u64
 largest_worktree ?LargestWorktree
}
pub struct WorktreeStore {
pub:
 id u64
 diagnostics WorktreeDiagnostics
}
pub struct Project {
pub:
 id u64
 remote bool
 store arc.Arc[WorktreeStore]
}
pub struct Workspace {
pub:
 project arc.Arc[Project]
}
pub struct WorkspaceStore {
pub:
 workspaces []arc.Weak[Workspace]
}
pub struct ProjectRegistry {
pub mut:
 projects []arc.Weak[Project]
}
pub struct DiagnosticsSummary {
pub:
 project_count int
 orphaned_project_count int
 store_count int
 aggregate WorktreeDiagnostics
}
pub struct ProcessSample {
pub:
 refreshed int
 present bool
 resident u64
 virtual_memory u64
}
pub struct MemoryLogger {
pub mut:
 pid ?u64
 last_logged_resident ?u64
 last_logged_at_ms i64
 next_poll_ms i64
 stopped bool
}
pub enum JobKind { previous_minidumps build_timings remote_crashes }
pub struct RemoteRequest {
pub:
 project_id u64
}
pub struct Job {
pub:
 kind JobKind
 client arc.Arc[Client]
 remote_request RemoteRequest
}
pub struct CrashReport {
pub:
 metadata string
 minidump_contents []u8
}
pub struct CrashInit implements IClone {
pub:
 session_id string @[required]
 commit_sha string @[required]
 release_channel string @[required]
 zed_version string @[required]
 binary string @[required]
}
pub struct PanicInfo implements IClone {
pub:
 message string
 span string
}
pub struct GpuInfo implements IClone {
pub:
 device_name ?string
 device_pci_id u32
 vendor_name ?string
 vendor_pci_id u32
 driver_version ?string
 driver_name ?string
}
pub struct ActiveGpu implements IClone {
pub:
 device_name string
 driver_info string
 driver_name string
 is_software_emulated bool
}
pub struct CrashInfo implements IClone {
pub:
 init CrashInit @[required]
 panic ?PanicInfo
 minidump_error ?string
 abort_message ?string
 tags map[string]string
 gpus []GpuInfo @[required]
 active_gpu ?ActiveGpu
}
pub struct BuildTiming {
pub:
 started_at string @[required]
 duration_ms f32 @[required]
 first_crate string @[required]
 target string @[required]
 blocked_ms f32 @[required]
 command string @[required]
}
pub struct FormField implements IClone {
pub:
 name string
 value string
}
pub struct FormPart {
pub:
 name string
 filename string
 mime_type string
 data []u8
}
pub struct Form {
pub mut:
 boundary string
 fields []FormField
 parts []FormPart
}
pub struct HttpRequest {
pub:
 method string
 uri string
 content_type string
 body []u8
}
pub struct HttpResponse {
pub:
 status int
 body string
}
pub struct TelemetryEvent {
pub:
 name string
 strings map[string]string
 numbers map[string]f64
}
pub interface Host {
mut:
 hang_start(arc.Arc[Client])
 current_pid() !u64
 process_memory(u64) ProcessSample
 logs_dir() string
 data_dir() string
 read_dir(&string) ![]string
 read_file(&string) ![]u8
 remove_file(&string) !
 exists(&string) bool
 available_parallelism() !int
 total_memory() u64
 multipart_boundary() string
 send(HttpRequest) !HttpResponse
 remote_crash_request(u64) !RemoteRequest
 remote_crash_response(RemoteRequest) ![]CrashReport
 log(string, string)
 event(TelemetryEvent)
}
pub struct Runtime {
pub mut:
 client arc.Arc[Client]
 workspace_store arc.Arc[WorkspaceStore]
 projects ProjectRegistry
 host Host
 minidump_endpoint ?string
 logger MemoryLogger
 jobs []Job
 diagnostics_pending int
 diagnostics_receiver_open bool = true
 flags_ready_observer bool
 project_observer bool
}
pub fn init(client arc.Arc[Client], workspace_store arc.Arc[WorkspaceStore], host Host, endpoint ?string, now_ms i64) Runtime {
 mut runtime := Runtime{client: client, workspace_store: workspace_store, host: host, minidump_endpoint: endpoint, flags_ready_observer: true, project_observer: true}
 runtime.host.hang_start(runtime.client.clone())
 runtime.start_memory_usage_logging(now_ms)
 if runtime.client.get().diagnostics_enabled { runtime.jobs << Job{kind: .previous_minidumps, client: runtime.client.clone()} }
 return runtime
}
pub fn (mut runtime Runtime) on_flags_ready(is_staff bool) {
 if is_staff { runtime.jobs << Job{kind: .build_timings, client: runtime.client.clone()} }
}
pub fn (mut runtime Runtime) observe_project(project &arc.Arc[Project]) {
 runtime.projects.projects << project.downgrade()
 if !project.get().remote || !runtime.client.get().diagnostics_enabled { return }
 request := runtime.host.remote_crash_request(project.get().id) or { runtime.host.log('error', err.msg()); return }
 runtime.jobs << Job{kind: .remote_crashes, client: runtime.client.clone(), remote_request: request}
}
pub fn (mut runtime Runtime) run_next_job() bool {
 if runtime.jobs.len == 0 { return false }
 job := runtime.jobs.pop_left()
 match job.kind {
  .previous_minidumps { runtime.upload_previous_minidumps(job.client.clone()) or { runtime.host.log('warn', err.msg()) } }
  .build_timings { runtime.upload_build_timings(job.client.clone()) or { runtime.host.log('warn', err.msg()) } }
  .remote_crashes {
   mut crashes := runtime.host.remote_crash_response(job.remote_request) or { runtime.host.log('error', err.msg()); return true }
   if runtime.minidump_endpoint == none { return true }
   endpoint := runtime.minidump_endpoint.clone()
   for crashes.len > 0 {
    crash := crashes.pop_left()
    metadata := json2.decode[CrashInfo](crash.metadata, strict: true) or { runtime.host.log('error', err.msg()); continue }
    runtime.upload_minidump(job.client.clone(), &endpoint, crash.minidump_contents, &metadata) or { runtime.host.log('error', err.msg()) }
   }
  }
 }
 return true
}
pub fn (mut runtime Runtime) start_memory_usage_logging(now_ms i64) {
 pid := runtime.host.current_pid() or {
  runtime.host.log('error', err.msg())
  runtime.logger = MemoryLogger{stopped: true}
  return
 }
 runtime.logger = MemoryLogger{pid: pid, last_logged_at_ms: now_ms, next_poll_ms: now_ms}
}
pub fn (mut runtime Runtime) poll_memory(now_ms i64) {
 if runtime.logger.stopped || now_ms < runtime.logger.next_poll_ms { return }
 pid := runtime.logger.pid or { return }
 sample := runtime.host.process_memory(pid)
 if sample.refreshed == 1 && sample.present {
  mut significant := true
  mut delta := ''.to_owned()
  if last := runtime.logger.last_logged_resident {
   difference := if sample.resident >= last { sample.resident - last } else { last - sample.resident }
   threshold := if last / 10 > memory_usage_minimum_logged_delta { last / 10 } else { memory_usage_minimum_logged_delta }
   significant = difference >= threshold
   mib_delta := (i64(sample.resident) - i64(last)) / i64(1024 * 1024)
   delta = ' (${if mib_delta >= 0 { '+' } else { '' }}${mib_delta} MiB)'
  }
  if significant || now_ms - runtime.logger.last_logged_at_ms >= memory_usage_heartbeat_interval_ms {
   runtime.host.log('info', 'memory usage: resident ${sample.resident / u64(1024 * 1024)} MiB${delta}, virtual ${sample.virtual_memory / u64(1024 * 1024)} MiB')
   if !runtime.diagnostics_receiver_open { runtime.logger.stopped = true; return }
   runtime.diagnostics_pending++
   runtime.logger.last_logged_resident = sample.resident
   runtime.logger.last_logged_at_ms = now_ms
  }
 }
 runtime.logger.next_poll_ms = now_ms + memory_usage_poll_interval_ms
}
pub fn (mut runtime Runtime) drain_diagnostics() {
 for runtime.diagnostics_pending > 0 { runtime.diagnostics_pending--; _ := runtime.log_worktree_diagnostics() }
}
pub fn (mut runtime Runtime) log_worktree_diagnostics() DiagnosticsSummary {
 mut workspace_projects := map[u64]bool{}
 for weak in runtime.workspace_store.get().workspaces {
  workspace := weak.upgrade() or { continue }
  workspace_projects[workspace.get().project.get().id] = true
 }
 mut retained := []arc.Weak[Project]{}
 mut live := []arc.Arc[Project]{}
 for weak in runtime.projects.projects {
  project := weak.upgrade() or { continue }
  retained << weak.clone()
  live << project
 }
 runtime.projects.projects = retained
 project_count := live.len
 mut orphaned := 0
 mut stores := map[u64]bool{}
 mut aggregate := WorktreeDiagnostics{}
 for project in live {
  if project.get().id !in workspace_projects { orphaned++ }
  store := project.get().store.get()
  if store.id in stores { continue }
  stores[store.id] = true
  d := &store.diagnostics
  aggregate.worktree_slots += d.worktree_slots
  aggregate.live_worktrees += d.live_worktrees
  aggregate.visible_worktrees += d.visible_worktrees
  aggregate.strong_handles += d.strong_handles
  aggregate.dead_weak_handles += d.dead_weak_handles
  aggregate.loading_worktrees += d.loading_worktrees
  aggregate.total_entries += d.total_entries
  aggregate.visible_entries += d.visible_entries
  if d.largest_worktree != none {
   mut replace_largest := true
   if aggregate.largest_worktree != none { replace_largest = d.largest_worktree.entries > aggregate.largest_worktree.entries }
   if replace_largest { aggregate.largest_worktree = d.largest_worktree.clone() }
  }
 }
 largest := if aggregate.largest_worktree != none { '${aggregate.largest_worktree.path} (${aggregate.largest_worktree.entries} entries, ${aggregate.largest_worktree.visible_entries} visible)' } else { 'none' }
 runtime.host.log('info', 'worktree diagnostics: projects ${project_count}, orphaned projects ${orphaned}, stores ${stores.len}, slots ${aggregate.worktree_slots}, live ${aggregate.live_worktrees}, visible ${aggregate.visible_worktrees}, strong ${aggregate.strong_handles}, dead weak ${aggregate.dead_weak_handles}, loading ${aggregate.loading_worktrees}, entries ${aggregate.total_entries}, visible entries ${aggregate.visible_entries}, largest ${largest}')
 return DiagnosticsSummary{project_count, orphaned, stores.len, aggregate}
}
pub fn (mut runtime Runtime) upload_previous_minidumps(client arc.Arc[Client]) ! {
 if runtime.minidump_endpoint == none { runtime.host.log('warn', 'Minidump endpoint not set'); return }
 endpoint := runtime.minidump_endpoint.clone()
 directory := runtime.host.logs_dir()
 children := runtime.host.read_dir(&directory)!
 for path in children {
  if os.file_ext(path) != '.dmp' { continue }
  json_path := path[..path.len - 4] + '.json'
  metadata_bytes := runtime.host.read_file(&json_path) or { continue }
  metadata := json2.decode[CrashInfo](metadata_bytes.bytestr(), strict: true) or { continue }
  minidump := runtime.host.read_file(&path) or { return error('Failed to read minidump: ${err.msg()}') }
  runtime.upload_minidump(client.clone(), &endpoint, minidump, &metadata) or { runtime.host.log('error', err.msg()); continue }
  runtime.host.remove_file(&path) or {}
  runtime.host.remove_file(&json_path) or {}
 }
}
pub fn (mut form Form) text(label string, value string) { form.fields << FormField{label, value} }
pub fn (form Form) text_if_some(label string, value ?string) Form {
 mut result := form
 if text := value { result.text(label, text) }
 return result
}
fn optional_copy(value ?string) ?string { if value == none { return none }; return value.clone() }
fn escape_header(value &string) string { return value.replace('\\', '\\\\').replace('"', '\\"').replace('\r', '%0D').replace('\n', '%0A') }
pub fn (form &Form) serialize() []u8 {
 mut body := []u8{}
 for part in form.parts {
  header := '--${form.boundary}\r\nContent-Disposition: form-data; name="${escape_header(&part.name)}"; filename="${escape_header(&part.filename)}"\r\nContent-Type: ${part.mime_type}\r\n\r\n'
  body << header.bytes()
  body << part.data
  body << '\r\n'.bytes()
 }
 for field in form.fields {
  header := '--${form.boundary}\r\nContent-Disposition: form-data; name="${escape_header(&field.name)}"\r\n\r\n'
  body << header.bytes()
  body << field.value.bytes()
  body << '\r\n'.bytes()
 }
 body << '--${form.boundary}--\r\n'.bytes()
 return body
}
pub fn (mut runtime Runtime) upload_minidump(client arc.Arc[Client], endpoint &string, minidump []u8, metadata &CrashInfo) ! {
 if metadata.init.commit_sha == 'no sha' { runtime.host.log('warn', 'No commit sha set, skipping minidump upload'); return }
 mut form := Form{boundary: runtime.host.multipart_boundary(), parts: [FormPart{name: 'upload_file_minidump'.to_owned(), filename: 'minidump.dmp'.to_owned(), mime_type: 'application/octet-stream'.to_owned(), data: minidump}]}
 form.text('sentry[tags][channel]'.to_owned(), metadata.init.release_channel.clone())
 form.text('sentry[tags][version]'.to_owned(), metadata.init.zed_version.clone())
 form.text('sentry[tags][binary]'.to_owned(), metadata.init.binary.clone())
 form.text('sentry[release]'.to_owned(), metadata.init.commit_sha.clone())
 form.text('platform'.to_owned(), 'rust'.to_owned())
 mut panic_message := ''.to_owned()
 if metadata.panic != none {
  panic_message = metadata.panic.message.clone()
  form.text('sentry[logentry][formatted]'.to_owned(), metadata.panic.message.clone())
  form.text('span'.to_owned(), metadata.panic.span.clone())
 }
 if metadata.minidump_error != none { form.text('minidump_error'.to_owned(), metadata.minidump_error.clone()) }
 if metadata.abort_message != none {
  mut first_line := metadata.abort_message.all_before('\n')
  if metadata.abort_message.contains('\n') && first_line.ends_with('\r') { first_line = first_line[..first_line.len - 1] }
  characters := first_line.runes()
  tag := characters[..if characters.len < 200 { characters.len } else { 200 }].string()
  form.text('sentry[tags][abort_message]'.to_owned(), tag)
  form.text('sentry[contexts][abort][message]'.to_owned(), metadata.abort_message.clone())
 }
 for key, value in metadata.tags { form.text(key.clone(), value.clone()) }
 client_info := client.get()
 if sentry_user_id !in metadata.tags {
  if client_info.installation_id != none {
   installation := client_info.installation_id.clone()
   form.text(sentry_user_id.to_owned(), 'installation-${installation}')
  }
 }
 runtime.host.event(TelemetryEvent{name: 'Minidump Uploaded'.to_owned(), strings: {'panic_message': panic_message, 'crashed_version': metadata.init.zed_version.clone(), 'commit_sha': metadata.init.commit_sha.clone()}})
 for index, gpu in metadata.gpus {
  number := if metadata.gpus.len == 1 && metadata.active_gpu == none { '' } else { index.str() }
  name := 'gpu${number}'
  root := 'sentry[contexts][${name}]'
  form.text('${root}[Description]', 'A GPU found on the users system. May or may not be the GPU Zed is running on'.to_owned())
  form.text('${root}[type]', 'gpu'.to_owned())
  form.text('${root}[name]', if gpu.device_name != none { gpu.device_name.clone() } else { name.clone() })
  form.text('${root}[id]', '0x${gpu.device_pci_id:04x}')
  form.text('${root}[vendor_id]', '0x${gpu.vendor_pci_id:04x}')
  form = form.text_if_some('${root}[vendor_name]', optional_copy(gpu.vendor_name))
  form = form.text_if_some('${root}[driver_version]', optional_copy(gpu.driver_version))
  form = form.text_if_some('${root}[driver_name]', optional_copy(gpu.driver_name))
 }
 if metadata.active_gpu != none {
  form.text('sentry[contexts][Active_GPU][Description]'.to_owned(), 'The GPU Zed is running on'.to_owned())
  form.text('sentry[contexts][Active_GPU][type]'.to_owned(), 'gpu'.to_owned())
  form.text('sentry[contexts][Active_GPU][name]'.to_owned(), metadata.active_gpu.device_name.clone())
  form.text('sentry[contexts][Active_GPU][driver_version]'.to_owned(), metadata.active_gpu.driver_info.clone())
  form.text('sentry[contexts][Active_GPU][driver_name]'.to_owned(), metadata.active_gpu.driver_name.clone())
  form.text('sentry[contexts][Active_GPU][is_software_emulated]'.to_owned(), metadata.active_gpu.is_software_emulated.str())
 }
 request := HttpRequest{method: 'POST'.to_owned(), uri: endpoint.clone(), content_type: 'multipart/form-data; boundary=${form.boundary}', body: form.serialize()}
 response := runtime.host.send(request)!
 if response.status < 200 || response.status >= 300 { return error('failed to upload minidump: ${response.body}') }
 runtime.host.log('info', 'Uploaded minidump. event id: ${response.body}')
}
pub fn (mut runtime Runtime) upload_build_timings(_client arc.Arc[Client]) ! {
 directory := os.join_path(runtime.host.data_dir(), 'build_timings')
 if !runtime.host.exists(&directory) { return }
 cpu_count := runtime.host.available_parallelism() or { 1 }
 ram_size_gb := f64(runtime.host.total_memory()) / (1024.0 * 1024.0 * 1024.0)
 entries := runtime.host.read_dir(&directory)!
 for path in entries {
  if os.file_ext(path) != '.json' { continue }
  contents := runtime.host.read_file(&path) or { runtime.host.log('warn', 'Failed to read build timing file ${path}: ${err.msg()}'); continue }
  timing := json2.decode[BuildTiming](contents.bytestr(), strict: true) or { runtime.host.log('warn', 'Failed to parse build timing file ${path}: ${err.msg()}'); continue }
  started := time.parse_rfc3339(timing.started_at.clone()) or { runtime.host.log('warn', 'Failed to parse build timing file ${path}: ${err.msg()}'); continue }
  runtime.host.event(TelemetryEvent{name: 'Build Timing: Cargo Build'.to_owned(), strings: {'started_at': utc_rfc3339(started), 'first_crate': timing.first_crate.clone(), 'target': timing.target.clone(), 'command': timing.command.clone()}, numbers: {'duration_ms': f64(timing.duration_ms), 'blocked_ms': f64(timing.blocked_ms), 'cpu_count': f64(cpu_count), 'ram_size_gb': ram_size_gb}})
  runtime.host.remove_file(&path) or { runtime.host.log('warn', 'Failed to delete build timing file ${path}: ${err.msg()}') }
 }
}
fn utc_rfc3339(value time.Time) string {
 text := value.format_rfc3339_nano()
 stamp := text[..19]
 if value.nanosecond == 0 { return stamp + '+00:00' }
 digits := if value.nanosecond % 1000000 == 0 { 3 } else if value.nanosecond % 1000 == 0 { 6 } else { 9 }
 return stamp + '.' + text[20..20 + digits] + '+00:00'
}
