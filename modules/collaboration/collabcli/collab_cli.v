// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/collab/src/main.rs.
module collabcli

pub enum ServiceMode {
	collab
	api
	all
}

pub fn (mode ServiceMode) is_collab() bool { return mode in [.collab, .all] }
pub fn (mode ServiceMode) is_api() bool { return mode in [.api, .all] }

pub struct BuildMetadata implements IClone {
pub:
	version string
	revision ?string
}

pub struct Config implements IClone {
pub:
	http_port u16
	database_url string
	zed_environment string
	rust_log ?string
	log_json ?bool
	// The native Config's remaining fields stay owned in this opaque host snapshot.
	native_config_id u64
}

pub enum Platform {
	unix
	windows
}

pub enum ServerEvent {
	interrupt
	server_finished
}

// Native handles are owned by Host. Host must retain them until run returns,
// and release them on failure, just as the corresponding Rust futures/Arcs drop.
pub struct RouterPlan implements IClone {
pub:
	mode ServiceMode
pub mut:
	routes []string = ['/', '/healthz']
	state ?u64
	rpc_server ?u64
	trace_http bool
	connect_info_socket_addr bool = true
}

pub struct TraceConfig {
pub:
	filter string
	json bool
	json_fields bool
	flatten_event bool
	with_span_list bool
	pretty bool
}

pub struct RequestSnapshot implements IClone {
pub:
	method string
	matched_path ?string
	geoip_country_code ?string
}

pub struct HttpRequestSpan {
pub:
	name string = 'http_request'
	method string
	matched_path ?string
	geoip_country_code ?string
	empty_fields []string = ['user_id', 'login', 'authn.jti', 'is_staff']
}

pub struct HttpResponseTrace {
pub:
	duration_ms f64
	status u16
	message string = 'finished processing request'
}

pub enum PanicPayloadKind {
	static_string
	owned_string
	other
}

pub struct PanicSnapshot implements IClone {
pub:
	kind PanicPayloadKind
	message string
	file ?string
	line u32
	backtrace string
}

pub struct PanicTrace {
pub:
	panic_flag bool = true
	location ?string
	panic_message string
	backtrace string
	message string = 'Server Panic'
}

pub interface Host {
	platform() Platform
mut:
	load_dotenv() !
	print_stdout(&string)
	print_stderr(&string)
	load_config() !Config
	begin_scope() !u64
	end_scope(u64)
	parse_log_filter(&string) !string
	install_tracing(TraceConfig) !
	log_filter_error(&string)
	install_panic_hook(fn (&PanicSnapshot) PanicTrace) !
	bind_tcp(&string) !u64
	connect_database(&string) !u64
	initialize_notification_kinds(u64) !
	release_database(u64)
	create_app_state(Config) !u64
	create_server_epoch(u64, &string) !u64
	create_rpc_server(u64, u64) !u64
	start_rpc_server(u64) !
	start_extension_refresh(u64) !
	install_signal_handlers(Platform) !
	start_http_server(u64, RouterPlan) !
	wait_for_signal_or_server_exit(u64) !ServerEvent
	log_interrupt()
	teardown_rpc_server(u64)
	begin_graceful_shutdown(u64) !
	await_http_server(u64) !
	project_count_excluding_admins(u64) !u64
}

// Runtime adapters must block only where the Rust source awaits. start_* methods
// retain native tasks and return their identities without reporting completion.
pub fn run(args &[]string, build &BuildMetadata, mut host Host) ! {
	host.load_dotenv() or {
		message := 'error loading .env.toml (this is expected in production): ${err}'
		host.print_stderr(&message)
	}
	command := if args.len > 0 { args[0].clone() } else { '' }
	match command {
		'version' {
			revision := build.revision or { 'unknown' }
			message := 'collab v${build.version} (${revision})'
			host.print_stdout(&message)
		}
		'serve' {
			mode := if args.len > 1 {
				match args[1] {
					'collab' { ServiceMode.collab }
					'api' { ServiceMode.api }
					'all' { ServiceMode.all }
					else { return error('usage: collab <version | serve <api|collab|all>>') }
				}
			} else {
				return error('usage: collab <version | serve <api|collab|all>>')
			}
			config := host.load_config() or { return error('error loading config: ${err}') }
			init_tracing(&config, mut host)!
			init_panic_hook(mut host)!
			scope := host.begin_scope()!
			defer { host.end_scope(scope) }
			mut app := RouterPlan{mode: mode}
			address := '0.0.0.0:${config.http_port}'
			listener := host.bind_tcp(&address) or { return error('failed to bind TCP listener: ${err}') }
			mut on_shutdown := ?u64(none)
			if mode.is_collab() || mode.is_api() {
				setup_app_database(&config, mut host)!
				state := host.create_app_state(config.clone())!
				if mode.is_collab() {
					epoch := host.create_server_epoch(state, &config.zed_environment)!
					rpc := host.create_rpc_server(epoch, state)!
					host.start_rpc_server(rpc)!
					app.rpc_server = rpc
					app.routes << 'collab::rpc::routes'
					on_shutdown = rpc
				}
				if mode.is_api() {
					host.start_extension_refresh(state)!
					app.routes << 'collab::api::events::router'
					app.routes << 'collab::api::extensions::router'
				}
				app.state = state
			}
			app.trace_http = true
			// todo(windows):
			// `ctrl_close` does not work well, because tokio's signal handler always returns soon,
			// but system terminates the application soon after returning CTRL+CLOSE handler.
			// So we should implement blocking handler to treat CTRL+CLOSE signal.
			host.install_signal_handlers(host.platform()) or {
				return error('failed to listen for interrupt signal: ${err}')
			}
			host.start_http_server(listener, app)!
			event := host.wait_for_signal_or_server_exit(listener)!
			if event == .interrupt {
				host.log_interrupt()
				if rpc := on_shutdown { host.teardown_rpc_server(rpc) }
				host.begin_graceful_shutdown(listener)!
			}
			host.await_http_server(listener)!
		}
		else {
			return error('usage: collab <version | migrate | seed | serve <api|collab|llm|all>>')
		}
	}
}

pub fn setup_app_database(config &Config, mut host Host) ! {
	database := host.connect_database(&config.database_url)!
	defer { host.release_database(database) }
	host.initialize_notification_kinds(database)!
}

pub fn handle_root(mode ServiceMode, build &BuildMetadata) string {
	revision := build.revision or { 'unknown' }
	return 'zed:${mode} v${build.version} (${revision})'
}

pub fn handle_liveness_probe(app_state ?u64, mut host Host) !string {
	if state := app_state { host.project_count_excluding_admins(state)! }
	return 'ok'
}

pub fn init_tracing(config &Config, mut host Host) ! {
	if rust_log := config.rust_log {
		filter := host.parse_log_filter(&rust_log) or {
			message := err.msg()
			host.log_filter_error(&message)
			return
		}
		json_log := config.log_json or { false }
		host.install_tracing(TraceConfig{
			filter: filter
			json: json_log
			json_fields: json_log
			flatten_event: json_log
			with_span_list: !json_log
			pretty: !json_log
		})!
	}
}

pub fn init_panic_hook(mut host Host) ! {
	host.install_panic_hook(panic_trace)!
}

pub fn panic_trace(panic &PanicSnapshot) PanicTrace {
	message := if panic.kind in [.static_string, .owned_string] { panic.message.clone() } else { 'Box<Any>' }
	mut location := ?string(none)
	if file := panic.file { location = '${file}:${panic.line}' }
	return PanicTrace{location: location, panic_message: message, backtrace: panic.backtrace.clone()}
}

pub fn make_http_span(request &RequestSnapshot) HttpRequestSpan {
	return HttpRequestSpan{
		method: request.method.clone()
		matched_path: request.matched_path
		geoip_country_code: request.geoip_country_code
	}
}

pub fn trace_http_response(status u16, latency_microseconds u64) HttpResponseTrace {
	return HttpResponseTrace{duration_ms: f64(latency_microseconds) / 1000.0, status: status}
}
