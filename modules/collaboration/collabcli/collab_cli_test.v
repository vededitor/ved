// vtest vflags: -ownership
module collabcli

struct TestHost {
	MissingHost
mut:
	effects []string
}

fn (mut host TestHost) load_dotenv() ! {}
fn (mut host TestHost) load_config() !Config { return Config{http_port: 8080, database_url: 'db', zed_environment: 'test'} }
fn (mut host TestHost) begin_scope() !u64 { return 1 }
fn (mut host TestHost) end_scope(_ u64) { host.effects << 'scope-released' }
fn (mut host TestHost) install_panic_hook(_ fn (&PanicSnapshot) PanicTrace) ! { host.effects << 'panic-hook' }
fn (mut host TestHost) bind_tcp(address &string) !u64 { assert *address == '0.0.0.0:8080'; return 2 }
fn (mut host TestHost) connect_database(_ &string) !u64 { host.effects << 'db-connect'; return 3 }
fn (mut host TestHost) initialize_notification_kinds(_ u64) ! { host.effects << 'notifications' }
fn (mut host TestHost) release_database(_ u64) { host.effects << 'db-release' }
fn (mut host TestHost) create_app_state(_ Config) !u64 { host.effects << 'app-state'; return 4 }
fn (mut host TestHost) create_server_epoch(_ u64, _ &string) !u64 { host.effects << 'epoch'; return 5 }
fn (mut host TestHost) create_rpc_server(_ u64, _ u64) !u64 { return 6 }
fn (mut host TestHost) start_rpc_server(_ u64) ! { host.effects << 'rpc-start' }
fn (mut host TestHost) start_extension_refresh(_ u64) ! { host.effects << 'extensions' }
fn (mut host TestHost) install_signal_handlers(_ Platform) ! { host.effects << 'signals' }
fn (mut host TestHost) start_http_server(_ u64, plan RouterPlan) ! {
	assert plan.routes == ['/', '/healthz', 'collab::rpc::routes', 'collab::api::events::router', 'collab::api::extensions::router']
	assert plan.trace_http
	assert plan.state == ?u64(4)
	host.effects << 'http-start'
}
fn (mut host TestHost) wait_for_signal_or_server_exit(_ u64) !ServerEvent { return .interrupt }
fn (mut host TestHost) log_interrupt() { host.effects << 'interrupt' }
fn (mut host TestHost) teardown_rpc_server(_ u64) { host.effects << 'rpc-teardown' }
fn (mut host TestHost) begin_graceful_shutdown(_ u64) ! { host.effects << 'graceful' }
fn (mut host TestHost) await_http_server(_ u64) ! { host.effects << 'http-finish' }

fn test_combined_service_lifecycle_and_cleanup_order() {
	mut host := TestHost{}
	args := ['serve', 'all']
	build := BuildMetadata{version: '0.44.0'}
	run(&args, &build, mut host) or { panic(err) }
	assert host.effects == ['panic-hook', 'db-connect', 'notifications', 'db-release', 'app-state', 'epoch', 'rpc-start', 'extensions', 'signals', 'http-start', 'interrupt', 'rpc-teardown', 'graceful', 'http-finish', 'scope-released']
}

fn test_root_panic_and_http_trace_values() {
	build := BuildMetadata{version: '0.44.0'}
	assert handle_root(.all, &build) == 'zed:all v0.44.0 (unknown)'
	trace := panic_trace(&PanicSnapshot{kind: .other, file: 'main.rs', line: 7, backtrace: 'trace'})
	assert trace.panic_message == 'Box<Any>'
	assert trace.location == ?string('main.rs:7')
	response := trace_http_response(204, 1234)
	assert response.duration_ms == 1.234
	assert response.status == 204
	mut missing := MissingHost{}
	assert handle_liveness_probe(none, mut missing) or { panic(err) } == 'ok'
}
