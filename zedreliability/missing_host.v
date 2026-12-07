module zedreliability
import sync.arc

pub struct MissingHost {}
pub fn (mut _ MissingHost) hang_start(_ arc.Arc[Client]) { panic('hang-detection executor adapter unavailable') }
pub fn (mut _ MissingHost) current_pid() !u64 { return error('process adapter unavailable') }
pub fn (mut _ MissingHost) process_memory(_ u64) ProcessSample { panic('process memory adapter unavailable') }
pub fn (mut _ MissingHost) logs_dir() string { panic('log path adapter unavailable') }
pub fn (mut _ MissingHost) data_dir() string { panic('data path adapter unavailable') }
pub fn (mut _ MissingHost) read_dir(_ &string) ![]string { return error('filesystem adapter unavailable') }
pub fn (mut _ MissingHost) read_file(_ &string) ![]u8 { return error('filesystem adapter unavailable') }
pub fn (mut _ MissingHost) remove_file(_ &string) ! { return error('filesystem adapter unavailable') }
pub fn (mut _ MissingHost) exists(_ &string) bool { panic('filesystem adapter unavailable') }
pub fn (mut _ MissingHost) available_parallelism() !int { return error('CPU adapter unavailable') }
pub fn (mut _ MissingHost) total_memory() u64 { panic('system memory adapter unavailable') }
pub fn (mut _ MissingHost) multipart_boundary() string { panic('multipart boundary adapter unavailable') }
pub fn (mut _ MissingHost) send(_ HttpRequest) !HttpResponse { return error('HTTP adapter unavailable') }
pub fn (mut _ MissingHost) remote_crash_request(_ u64) !RemoteRequest { return error('remote protocol adapter unavailable') }
pub fn (mut _ MissingHost) remote_crash_response(_ RemoteRequest) ![]CrashReport { return error('remote protocol adapter unavailable') }
pub fn (mut _ MissingHost) log(_ string, _ string) { panic('logging adapter unavailable') }
pub fn (mut _ MissingHost) event(_ TelemetryEvent) { panic('telemetry adapter unavailable') }
