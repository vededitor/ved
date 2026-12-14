module zedreliability
import json2
import sync.arc

struct MemoryHost {
mut:
 files map[string][]u8
 directories map[string][]string
 logs []string
 events []TelemetryEvent
 requests []HttpRequest
 removed []string
 responses []HttpResponse
 sample ProcessSample
 hang_started bool
 fail_delete bool
 cpu_error bool
 remote_requested []u64
 crashes []CrashReport
}
fn (mut host MemoryHost) hang_start(_ arc.Arc[Client]) { host.hang_started = true }
fn (mut _ MemoryHost) current_pid() !u64 { return 123 }
fn (mut host MemoryHost) process_memory(_ u64) ProcessSample { return host.sample }
fn (mut _ MemoryHost) logs_dir() string { return '/logs'.to_owned() }
fn (mut _ MemoryHost) data_dir() string { return '/data'.to_owned() }
fn (mut host MemoryHost) read_dir(path &string) ![]string { if *path !in host.directories { return error('no directory') }; return host.directories[*path].clone() }
fn (mut host MemoryHost) read_file(path &string) ![]u8 { if *path !in host.files { return error('no file') }; return host.files[*path].clone() }
fn (mut host MemoryHost) remove_file(path &string) ! { if host.fail_delete { return error('denied') }; host.files.delete(*path); host.removed << path.clone() }
fn (mut host MemoryHost) exists(path &string) bool { return *path in host.directories }
fn (mut host MemoryHost) available_parallelism() !int { if host.cpu_error { return error('unavailable') }; return 4 }
fn (mut _ MemoryHost) total_memory() u64 { return u64(8) * 1024 * 1024 * 1024 }
fn (mut _ MemoryHost) multipart_boundary() string { return 'BOUNDARY'.to_owned() }
fn (mut host MemoryHost) send(request HttpRequest) !HttpResponse { host.requests << request; if host.responses.len > 0 { return host.responses.pop_left() }; return HttpResponse{200, 'event-id'.to_owned()} }
fn (mut host MemoryHost) remote_crash_request(id u64) !RemoteRequest { host.remote_requested << id; return RemoteRequest{id} }
fn (mut host MemoryHost) remote_crash_response(_ RemoteRequest) ![]CrashReport { mut result := []CrashReport{}; for host.crashes.len > 0 { result << host.crashes.pop_left() }; return result }
fn (mut host MemoryHost) log(level string, message string) { host.logs << '${level}:${message}' }
fn (mut host MemoryHost) event(event TelemetryEvent) { host.events << event }
fn sample_metadata() CrashInfo {
 return CrashInfo{init: CrashInit{session_id: 'session'.to_owned(), commit_sha: 'abcdef'.to_owned(), release_channel: 'stable'.to_owned(), zed_version: '1.0'.to_owned(), binary: 'zed'.to_owned()}, gpus: [GpuInfo{device_pci_id: 0x42, vendor_pci_id: 0x10de}]}
}
fn runtime_with(host MemoryHost) Runtime {
 return init(arc.new(Client{installation_id: 'install'.to_owned()}), arc.new(WorkspaceStore{}), host, 'https://crashes.invalid'.to_owned(), 0)
}
fn test_minidump_fields_gpu_and_http_failure() {
 mut runtime := runtime_with(MemoryHost{})
 base := sample_metadata()
 metadata := CrashInfo{init: base.init.clone(), gpus: base.gpus.clone(), abort_message: '界'.repeat(205) + '\nnext line', tags: {sentry_user_id: 'metrics-1'.to_owned()}, panic: PanicInfo{message: 'panic'.to_owned(), span: 'source:1'.to_owned()}}
 endpoint := 'https://crashes.invalid'
 runtime.upload_minidump(runtime.client.clone(), &endpoint, [u8(0),1,255], &metadata)!
 if runtime.host is MemoryHost {
  assert runtime.host.requests.len == 1
  request := &runtime.host.requests[0]
  body := request.body.clone().bytestr()
  assert request.method == 'POST' && request.content_type == 'multipart/form-data; boundary=BOUNDARY'
  assert body.contains('name="sentry[user][id]"\r\n\r\nmetrics-1')
  assert !body.contains('installation-install')
  assert body.contains('name="sentry[contexts][gpu][id]"\r\n\r\n0x0042')
  assert body.contains('name="sentry[tags][abort_message]"\r\n\r\n' + '界'.repeat(200) + '\r\n')
  assert runtime.host.events[0].strings['panic_message'] == 'panic'
  runtime.host.responses << HttpResponse{500, 'unavailable'.to_owned()}
 }
 mut failed := false
 runtime.upload_minidump(runtime.client.clone(), &endpoint, [], &base) or { failed = true; assert err.msg() == 'failed to upload minidump: unavailable' }
 assert failed
}
fn test_previous_dump_cleanup_and_missing_metadata() {
 metadata := sample_metadata()
 encoded := json2.encode(metadata)
 mut runtime := runtime_with(MemoryHost{directories: {'/logs': ['/logs/a.dmp','/logs/missing.dmp','/logs/keep.txt']}, files: {'/logs/a.dmp': [u8(7)], '/logs/a.json': encoded.bytes(), '/logs/missing.dmp': [u8(8)]}})
 runtime.upload_previous_minidumps(runtime.client.clone())!
 assert runtime.minidump_endpoint != none
 if runtime.host is MemoryHost {
  assert runtime.host.removed == ['/logs/a.dmp','/logs/a.json']
  assert runtime.host.requests.len == 1
  assert runtime.host.requests[0].body.clone().bytestr().contains('installation-install')
 }
}
fn test_build_timing_filter_parse_telemetry_and_deletion() {
 good := '{"started_at":"2026-01-02T03:04:05.123456789+02:00","duration_ms":120.5,"first_crate":"zed","target":"x86","blocked_ms":2.5,"command":"build"}'
 mut runtime := runtime_with(MemoryHost{cpu_error: true, directories: {'/data/build_timings': ['/data/build_timings/a.json','/data/build_timings/bad.json','/data/build_timings/a.txt']}, files: {'/data/build_timings/a.json': good.bytes(), '/data/build_timings/bad.json': '{}'.bytes()}})
 runtime.on_flags_ready(false)
 assert runtime.jobs.len == 0
 runtime.on_flags_ready(true)
 assert runtime.run_next_job()
 assert !runtime.run_next_job()
 if runtime.host is MemoryHost {
  assert runtime.host.hang_started
  assert runtime.host.removed == ['/data/build_timings/a.json']
  assert runtime.host.events.len == 1
  event := &runtime.host.events[0]
  assert event.name == 'Build Timing: Cargo Build'
  assert event.numbers['cpu_count'] == 1 && event.numbers['ram_size_gb'] == 8
  assert event.strings['started_at'] == '2026-01-02T01:04:05.123456789+00:00'
  assert runtime.host.logs.any(it.contains('Failed to parse build timing'))
 }
}
fn test_memory_thresholds_and_foreground_diagnostics() {
 mut runtime := runtime_with(MemoryHost{sample: ProcessSample{refreshed: 1, present: true, resident: u64(128)*1024*1024, virtual_memory: u64(512)*1024*1024}})
 runtime.poll_memory(0)
 assert runtime.diagnostics_pending == 1
 runtime.drain_diagnostics()
 assert runtime.diagnostics_pending == 0
 runtime.poll_memory(30000)
 assert runtime.diagnostics_pending == 0
 if mut runtime.host is MemoryHost { runtime.host.sample = ProcessSample{refreshed: 1, present: true, resident: u64(192)*1024*1024} }
 runtime.poll_memory(60000)
 assert runtime.diagnostics_pending == 1
 runtime.drain_diagnostics()
 runtime.poll_memory(660000)
 assert runtime.diagnostics_pending == 1
 runtime.diagnostics_receiver_open = false
 runtime.poll_memory(1260000)
 assert runtime.logger.stopped
}
fn expired_project(store &arc.Arc[WorktreeStore]) arc.Weak[Project] {
 project := arc.new(Project{id: 99, store: store.clone()})
 return project.downgrade()
}
fn test_weak_registry_orphans_and_shared_stores() {
 store := arc.new(WorktreeStore{id: 7, diagnostics: WorktreeDiagnostics{worktree_slots: 2, live_worktrees: 1, total_entries: 100, largest_worktree: LargestWorktree{path: '/work'.to_owned(), entries: 100, visible_entries: 90}}})
 first := arc.new(Project{id: 1, store: store.clone()})
 second := arc.new(Project{id: 2, store: store.clone()})
 workspace := arc.new(Workspace{project: first.clone()})
 workspaces := arc.new(WorkspaceStore{workspaces: [workspace.downgrade()]})
 mut runtime := init(arc.new(Client{}), workspaces, MemoryHost{}, none, 0)
 runtime.observe_project(&first)
 runtime.observe_project(&second)
 runtime.projects.projects << expired_project(&store)
 summary := runtime.log_worktree_diagnostics()
 assert summary.project_count == 2 && summary.orphaned_project_count == 1 && summary.store_count == 1
 assert summary.aggregate.total_entries == 100 && runtime.projects.projects.len == 2
}

fn test_remote_crash_callback_and_endpoint_survives_jobs() {
 metadata := sample_metadata()
 encoded := json2.encode(metadata)
 store := arc.new(WorktreeStore{id: 7})
 project := arc.new(Project{id: 8, remote: true, store: store})
 mut runtime := init(arc.new(Client{diagnostics_enabled: true}), arc.new(WorkspaceStore{}), MemoryHost{directories: {'/logs': []string{}}, crashes: [CrashReport{'not JSON'.to_owned(), [u8(1)]}, CrashReport{encoded, [u8(2)]}]}, 'https://crashes.invalid'.to_owned(), 0)
 runtime.observe_project(&project)
 assert runtime.jobs.len == 2
 assert runtime.run_next_job()
 assert runtime.run_next_job()
 assert !runtime.run_next_job()
 assert runtime.minidump_endpoint != none
 if runtime.host is MemoryHost {
  assert runtime.host.remote_requested == [u64(8)]
  assert runtime.host.requests.len == 1
 }
}
