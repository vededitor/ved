// Zed crates/ztracing/src/lib.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module ztracingcore

pub const max_callstack_depth = u16(16)
pub enum Level { trace debug info warn error }
pub struct Field {
pub:
	name string
	value string
}
pub type Release = fn (u64)
pub type Enter = fn (u64)
pub type Record = fn (u64, &Field)
fn no_release(_ u64) {}
fn no_enter(_ u64) {}
fn no_record(_ u64, _ &Field) {}
pub struct Span implements Drop {
pub:
	handle u64
pub mut:
	release Release = no_release
	enter_callback Enter = no_enter
	record_callback Record = no_record
mut:
	active bool
}
pub fn new_span(handle u64, release Release, enter Enter, record Record) Span {
	return Span{handle: handle, active: true, release: release, enter_callback: enter, record_callback: record}
}
pub fn (span &Span) enter() {
	if span.active { span.enter_callback(span.handle) }
}
pub fn (span &Span) record(field &Field) {
	if span.active { span.record_callback(span.handle, field) }
}
pub fn (mut span Span) drop() {
	if span.active { span.release(span.handle); span.active = false }
}
pub struct TracyLayerConfig {}
pub fn (config TracyLayerConfig) stack_depth() u16 { return max_callstack_depth }
pub fn (config TracyLayerConfig) format_fields_in_zone_name() bool { return true }
// Native Tracy and browser performance adapter. Allocator instrumentation
// must be installed by the native host before allocations begin.
pub interface TracingHost {
mut:
	current_span() Span
	span(level Level, name &string, fields &[]Field) Span
	event(level Level, name &string, fields &[]Field)
	color_message(message &string, color u32, depth int)
	info(message &string)
	log_error(message &string)
	install_tracy_layer(config TracyLayerConfig) !
	install_profiled_allocator(max_depth u16) !
	performance_layer() u64
	install_browser_subscriber(layer u64) !
	start_reporter(reporter u64)
}
pub fn (config TracyLayerConfig) on_error(message &string, mut host TracingHost) {
	host.color_message(message, 0xff000000, 0)
}
pub fn enabled() bool {
	$if ztracing ? { return true }
	$if wasm32 { $if web ? { return true } }
	return false
}
pub fn current(mut host TracingHost) Span {
	if enabled() { return host.current_span() }
	return Span{}
}
pub fn span(level Level, name &string, fields &[]Field, mut host TracingHost) Span {
	if enabled() { return host.span(level, name, fields) }
	return Span{}
}
pub fn trace_span(name &string, fields &[]Field, mut host TracingHost) Span { return span(.trace, name, fields, mut host) }
pub fn debug_span(name &string, fields &[]Field, mut host TracingHost) Span { return span(.debug, name, fields, mut host) }
pub fn info_span(name &string, fields &[]Field, mut host TracingHost) Span { return span(.info, name, fields, mut host) }
pub fn warn_span(name &string, fields &[]Field, mut host TracingHost) Span { return span(.warn, name, fields, mut host) }
pub fn error_span(name &string, fields &[]Field, mut host TracingHost) Span { return span(.error, name, fields, mut host) }
pub fn event(level Level, name &string, fields &[]Field, mut host TracingHost) {
	if enabled() { host.event(level, name, fields) }
}
// V has no equivalent of the Rust tracing attribute macro. Instrumented
// callers use explicit span guards and a compile-time flag to avoid
// evaluating fields in disabled builds.
pub fn init_native(mut host TracingHost) ! {
	$if ztracing ? {
		$if ztracing_with_memory ? { host.install_profiled_allocator(max_callstack_depth)! }
		message := 'Starting tracy subscriber, you can now connect the profiler'
		host.info(&message)
		host.install_tracy_layer(TracyLayerConfig{})!
	}
}
pub fn init_web(mut host TracingHost) {
	layer := host.performance_layer()
	host.install_browser_subscriber(layer) or {
		message := 'failed to set browser performance tracing subscriber'
		host.log_error(&message)
		return
	}
	host.start_reporter(layer)
}
pub fn init(mut host TracingHost) ! {
	$if wasm32 {
		$if web ? { init_web(mut host) }
	} $else {
		init_native(mut host)!
	}
}
