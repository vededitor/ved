// SPDX-License-Identifier: GPL-3.0-or-later
module collabcli

// Compileable, deliberately disconnected external runtime. Native work fails
// explicitly; stdout/stderr operations still implement the CLI's local output.
pub struct MissingHost {}

pub fn (host &MissingHost) platform() Platform {
	$if windows { return .windows }
	return .unix
}

pub fn (mut host MissingHost) load_dotenv() ! { return error('missing dotenv adapter') }
pub fn (mut host MissingHost) print_stdout(text &string) { println(*text) }
pub fn (mut host MissingHost) print_stderr(text &string) { eprintln(*text) }
pub fn (mut host MissingHost) load_config() !Config { return error('missing configuration adapter') }
pub fn (mut host MissingHost) begin_scope() !u64 { return error('missing runtime scope adapter') }
pub fn (mut host MissingHost) end_scope(_ u64) { panic('missing runtime scope release adapter') }
pub fn (mut host MissingHost) parse_log_filter(_ &string) !string { return error('missing tracing filter parser adapter') }
pub fn (mut host MissingHost) install_tracing(_ TraceConfig) ! { return error('missing tracing subscriber adapter') }
pub fn (mut host MissingHost) log_filter_error(text &string) { eprintln(*text) }
pub fn (mut host MissingHost) install_panic_hook(_ fn (&PanicSnapshot) PanicTrace) ! { return error('missing panic hook adapter') }
pub fn (mut host MissingHost) bind_tcp(_ &string) !u64 { return error('missing TCP listener adapter') }
pub fn (mut host MissingHost) connect_database(_ &string) !u64 { return error('missing database connection adapter') }
pub fn (mut host MissingHost) initialize_notification_kinds(_ u64) ! { return error('missing notification kind initializer adapter') }
pub fn (mut host MissingHost) release_database(_ u64) { panic('missing database release adapter') }
pub fn (mut host MissingHost) create_app_state(_ Config) !u64 { return error('missing collab AppState adapter') }
pub fn (mut host MissingHost) create_server_epoch(_ u64, _ &string) !u64 { return error('missing server epoch database adapter') }
pub fn (mut host MissingHost) create_rpc_server(_ u64, _ u64) !u64 { return error('missing collab RPC adapter') }
pub fn (mut host MissingHost) start_rpc_server(_ u64) ! { return error('missing collab RPC startup adapter') }
pub fn (mut host MissingHost) start_extension_refresh(_ u64) ! { return error('missing periodic extension refresh adapter') }
pub fn (mut host MissingHost) install_signal_handlers(_ Platform) ! { return error('missing native signal adapter') }
pub fn (mut host MissingHost) start_http_server(_ u64, _ RouterPlan) ! { return error('missing HTTP server adapter') }
pub fn (mut host MissingHost) wait_for_signal_or_server_exit(_ u64) !ServerEvent { return error('missing HTTP/signal selection adapter') }
pub fn (mut host MissingHost) log_interrupt() { println('Received interrupt signal') }
pub fn (mut host MissingHost) teardown_rpc_server(_ u64) { panic('missing RPC teardown adapter') }
pub fn (mut host MissingHost) begin_graceful_shutdown(_ u64) ! { return error('missing HTTP graceful shutdown adapter') }
pub fn (mut host MissingHost) await_http_server(_ u64) ! { return error('missing HTTP completion adapter') }
pub fn (mut host MissingHost) project_count_excluding_admins(_ u64) !u64 { return error('missing health probe database adapter') }
