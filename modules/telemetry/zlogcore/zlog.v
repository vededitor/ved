// SPDX-License-Identifier: Apache-2.0
//! # logger
module zlogcore

import os
import time as vtime
import sync.arc
import modules.telemetry.zlogfilter
import modules.telemetry.zlogsink

pub const scope_depth_max = 4
pub const scope_string_sep_str = '.'
pub const scope_string_sep_char = `.`

pub struct Runtime {
	state arc.Arc[RuntimeState]
}
struct RuntimeState {
	filter zlogfilter.Filter
	sink zlogsink.Sink
	hooks Hooks
}
pub struct Hooks {
pub:
	set_logger fn () ! = missing_set_logger
	set_max_level fn (level zlogsink.Level) = missing_set_max_level
	get_env fn (name &string) ?string = get_env
	parse_filter fn (text &string) !zlogfilter.EnvFilter = missing_parse_filter
	log_error fn (message &string) = print_error
	stderr fn (message &string) = print_error
	monotonic_now fn () i64 = monotonic_now
}
fn missing_set_logger() ! { return error('log::set_logger adapter is not installed') }
fn missing_set_max_level(level zlogsink.Level) { panic('log::set_max_level adapter is not installed') }
fn missing_parse_filter(text &string) !zlogfilter.EnvFilter { return error('env_config::parse adapter is not installed') }
fn monotonic_now() i64 { return i64(vtime.sys_mono_now()) }
fn get_env(name &string) ?string { return os.getenv_opt(*name) }
fn print_error(message &string) { eprintln(*message) }

pub fn new_runtime(filter zlogfilter.Filter,sink zlogsink.Sink,hooks Hooks) Runtime {
	return Runtime{state:arc.new(RuntimeState{filter:filter,sink:sink,hooks:hooks})}
}
pub fn (runtime &Runtime) clone() Runtime { return Runtime{state:runtime.state.clone()} }

pub fn (runtime &Runtime) init() {
	runtime.try_init(none) or {
		message := err.msg()
		runtime.state.get().hooks.log_error(&message)
		runtime.state.get().hooks.stderr(&message)
	}
}

pub fn (runtime &Runtime) try_init(filter ?string) ! {
	state := runtime.state.get()
	state.hooks.set_logger()!
	state.hooks.set_max_level(.trace)
	runtime.process_env(filter)
	settings := map[string]string{}
	state.filter.refresh_from_settings(&settings)
}

pub fn (runtime &Runtime) init_test() {
	if runtime.get_env_config() == none { return }
	runtime.try_init(none) or { return }
	runtime.state.get().sink.init_output_stdout()
}

pub fn (runtime &Runtime) get_env_config() ?string {
	zed := 'ZED_LOG'
	if value := runtime.state.get().hooks.get_env(&zed) { return value }
	rust := 'RUST_LOG'
	if value := runtime.state.get().hooks.get_env(&rust) { return value }
	ci := 'CI'
	if _ := runtime.state.get().hooks.get_env(&ci) { return 'info'.to_owned() }
	return none
}

pub fn (runtime &Runtime) process_env(fallback ?string) {
	configuration := if value := runtime.get_env_config() { value } else if value := fallback { value.clone() } else { return }
	filter := runtime.state.get().hooks.parse_filter(&configuration) or {
		message := 'Failed to parse log filter: ${err.msg()}'
		runtime.state.get().hooks.stderr(&message)
		return
	}
	runtime.state.get().filter.init_env_filter(filter)
}

pub struct Zlog {}
pub struct LogRecord['a] {
pub:
	level zlogsink.Level
	message &'a string
	target &'a string
	module_path ?&'a string
	file ?&'a string
	line ?u32
}

pub fn (logger &Zlog) enabled(level zlogsink.Level,runtime &Runtime) bool {
	return runtime.state.get().filter.is_possibly_enabled_level(filter_level(level))
}

pub fn (logger &Zlog) log['a](record LogRecord['a],runtime &Runtime) {
	if !logger.enabled(record.level,runtime) { return }
	module_path := if path := record.module_path { ?&string(path) } else { record.file }
	mut crate_scope := [4]string{}
	mut module_scope := [4]string{}
	if path := module_path {
		crate_name := extract_crate_name_from_module_path(path)
		crate_scope[0] = crate_name.clone()
		module_scope[0] = path.clone()
	} else {
		// TODO: when do we hit this
		module_scope[0] = '*unknown*'.to_owned()
	}
	if !runtime.state.get().filter.is_scope_enabled(&crate_scope,record.target.clone(),filter_level(record.level)) { return }
	// PERF(batching): store non-static paths in a cache + leak them and pass static str here
	module_names := module_scope.clone()
	runtime.state.get().sink.submit(zlogsink.Record{scope:&module_names,level:record.level,message:record.message,module_path:module_path,line:record.line})
}

pub fn (logger &Zlog) flush(runtime &Runtime) { runtime.state.get().sink.flush() }

// Macro translation: the message closure is evaluated only after filtering;
// caller supplies V's @MOD/@LINE equivalents once at its call site.
pub fn log(logger &Logger,runtime &Runtime,level zlogsink.Level,module_path &string,line u32,message fn () string) {
	if runtime.state.get().filter.is_scope_enabled(&logger.scope,module_path.clone(),filter_level(level)) {
		text := message()
		scope_names := logger.scope.clone()
	runtime.state.get().sink.submit(zlogsink.Record{scope:&scope_names,level:level,message:&text,module_path:module_path,line:line})
	}
}
pub fn trace(logger &Logger,runtime &Runtime,module_path &string,line u32,message fn () string) { log(logger,runtime,.trace,module_path,line,message) }
pub fn debug(logger &Logger,runtime &Runtime,module_path &string,line u32,message fn () string) { log(logger,runtime,.debug,module_path,line,message) }
pub fn info(logger &Logger,runtime &Runtime,module_path &string,line u32,message fn () string) { log(logger,runtime,.info,module_path,line,message) }
pub fn warn(logger &Logger,runtime &Runtime,module_path &string,line u32,message fn () string) { log(logger,runtime,.warn,module_path,line,message) }
pub fn error_log(logger &Logger,runtime &Runtime,module_path &string,line u32,message fn () string) { log(logger,runtime,.error,module_path,line,message) }
pub fn log_default(runtime &Runtime,level zlogsink.Level,module_path &string,line u32,message fn () string) {
	logger := default_logger(module_path)
	log(&logger,runtime,level,module_path,line,message)
}

/// Creates a timer that logs the duration it was active for either when
/// it is dropped, or when explicitly stopped using the `end` method.
/// Logs at the `trace` level.
/// Note that it will include time spent across await points
/// (i.e. should not be used to measure the performance of async code)
/// However, this is a feature not a bug, as it allows for a more accurate
/// understanding of how long the action actually took to complete, including
/// interruptions, which can help explain why something may have timed out,
/// why it took longer to complete than it would have had the await points resolved
/// immediately, etc.
pub fn time_logger(runtime &Runtime,logger &Logger,name &string) Timer { return new_timer(runtime,logger,name) }
pub fn time_default(runtime &Runtime,module_path &string,name &string) Timer {
	logger := default_logger(module_path)
	return new_timer(runtime,&logger,name)
}
pub fn scoped(parent &Logger,name &string) Logger { return scoped_logger(parent,name) }
pub fn scoped_default(module_path &string,name &string) Logger {
	parent := default_logger(module_path)
	return scoped_logger(&parent,name)
}

pub fn scoped_logger(parent &Logger,name &string) Logger {
	mut scope := clone_scope(&parent.scope)
	mut index := 1 // always have crate/module name
	for index < scope.len && scope[index].len != 0 { index++ }
	if index >= scope.len { panic('Scope overflow trying to add scope... ignoring scope') }
	scope[index] = name.clone()
	return Logger{scope:scope}
}

pub fn default_logger(module_path &string) Logger {
	crate_name := extract_crate_name_from_module_path(module_path)
	return Logger{scope:[crate_name.clone(),''.to_owned(),''.to_owned(),''.to_owned()]!}
}
pub fn crate_name(module_path &string) string { return extract_crate_name_from_module_path(module_path).clone() }

/// functions that are used in macros, and therefore must be public,
/// but should not be used directly
pub fn extract_crate_name_from_module_path['a](module_path &'a string) &'a string {
	mut index := 0
	for index+1 < module_path.len {
		if (*module_path)[index] == `:` && (*module_path)[index+1] == `:` { return &module_path[..index] }
		index++
	}
	return module_path
}

pub fn scope_new(scopes &[]string) [4]string {
	assert scopes.len <= scope_depth_max
	mut result := [4]string{}
	for index,scope in scopes { result[index] = scope.clone() }
	return result
}
pub type Scope = [4]string
pub type ScopeAlloc = [4]string

// V's current nested generic borrow checks do not retain the constructor's
// input loan. A four-slot owned snapshot gives the same immutable scope values
// while exposing checked borrows of this view, including its empty padding.
pub struct ScopeRef implements Drop {
	values [4]string
mut:
	dropped bool
}
fn (mut scope ScopeRef) drop() {
	if scope.dropped { return }
	scope.dropped = true
	for value in scope.values { unsafe { value.free() } }
}
pub fn (scope &ScopeRef) len() int { return scope_depth_max }
pub fn (scope &'a ScopeRef) at['a](index int) &'a string { return &scope.values[index] }
pub fn scope_ref_new(scopes &[]string) ScopeRef { return ScopeRef{values:scope_new(scopes)} }

pub struct Logger {
pub:
	scope [4]string
}
pub fn (logger &Logger) clone() Logger { return Logger{scope:clone_scope(&logger.scope)} }

pub fn (logger &Logger) enabled(level zlogsink.Level,runtime &Runtime) bool {
	return runtime.state.get().filter.is_possibly_enabled_level(filter_level(level))
}
pub fn (logger &Logger) log['a](record LogRecord['a],runtime &Runtime) {
	if !logger.enabled(record.level,runtime) { return }
	if !runtime.state.get().filter.is_scope_enabled(&logger.scope,record.target.clone(),filter_level(record.level)) { return }
	scope_names := logger.scope.clone()
	runtime.state.get().sink.submit(zlogsink.Record{scope:&scope_names,level:record.level,message:record.message,module_path:record.module_path,line:record.line})
}
pub fn (logger &Logger) flush(runtime &Runtime) { runtime.state.get().sink.flush() }

pub struct Timer implements Owned, Drop {
	runtime Runtime
	logger Logger
	start_time i64
	name string
mut:
	warn_if_longer_than ?u64
	done bool
	dropped bool
}

pub fn (mut timer Timer) drop() {
	if timer.dropped { return }
	timer.finish()
	timer.dropped = true
	timer.runtime.state.drop()
	for scope in timer.logger.scope { unsafe { scope.free() } }
	unsafe { timer.name.free() }
}

pub fn new_timer(runtime &Runtime,logger &Logger,name &string) Timer {
	return Timer{runtime:runtime.clone(),logger:logger.clone(),name:name.clone(),start_time:runtime.state.get().hooks.monotonic_now()}
}

pub fn (timer Timer) warn_if_gt(limit u64) Timer {
	mut result := timer
	result.warn_if_longer_than = limit
	return result
}
pub fn (timer Timer) end() { mut value := timer; value.finish() }

pub fn (mut timer Timer) finish() {
	if timer.done { return }
	elapsed_raw := timer.runtime.state.get().hooks.monotonic_now()-timer.start_time
	elapsed := if elapsed_raw > 0 { u64(elapsed_raw) } else { u64(0) }
	if limit := timer.warn_if_longer_than {
		if elapsed > limit {
			message := "Timer '${timer.name}' took ${format_duration(elapsed)}. Which was longer than the expected limit of ${format_duration(limit)}"
			timer.emit(.warn,&message)
			timer.done = true
			return
		}
	}
	message := "Timer '${timer.name}' finished in ${format_duration(elapsed)}"
	timer.emit(.trace,&message)
	timer.done = true
}
fn (timer &Timer) emit(level zlogsink.Level,message &string) {
	module_path := 'zlog'
	if timer.runtime.state.get().filter.is_scope_enabled(&timer.logger.scope,module_path.clone(),filter_level(level)) {
		scope_names := timer.logger.scope.clone()
		timer.runtime.state.get().sink.submit(zlogsink.Record{scope:&scope_names,level:level,message:message,module_path:&module_path})
	}
}
fn format_duration(nanos u64) string {
	divisor := if nanos >= 1_000_000_000 {u64(1_000_000_000)} else if nanos >= 1_000_000 {u64(1_000_000)} else if nanos >= 1_000 {u64(1_000)} else {u64(1)}
	unit := if divisor == 1_000_000_000 {'s'} else if divisor == 1_000_000 {'ms'} else if divisor == 1_000 {'µs'} else {'ns'}
	whole := nanos/divisor
	if nanos%divisor == 0 { return '${whole}${unit}' }
	precision := if divisor == 1_000_000_000 {9} else if divisor == 1_000_000 {6} else {3}
	digits := '${nanos%divisor}'
	fraction := ('0'.repeat(precision-digits.len)+digits).trim_right('0')
	return '${whole}.${fraction}${unit}'
}

fn filter_level(level zlogsink.Level) zlogfilter.LevelFilter {
	return match level {
		.off { .off }
		.error { .error }
		.warn { .warn }
		.info { .info }
		.debug { .debug }
		.trace { .trace }
	}
}

// Context-bearing equivalents of the source sink re-exports.
pub fn (runtime &Runtime) init_output_stdout() { runtime.state.get().sink.init_output_stdout() }
pub fn (runtime &Runtime) init_output_stderr() { runtime.state.get().sink.init_output_stderr() }
pub fn (runtime &Runtime) init_output_file(path &string, rotated ?&string) ! { runtime.state.get().sink.init_output_file(path,rotated)! }
pub fn (runtime &Runtime) flush() { runtime.state.get().sink.flush() }

fn clone_scope(scope &[4]string) [4]string {
	return [(*scope)[0].clone(),(*scope)[1].clone(),(*scope)[2].clone(),(*scope)[3].clone()]!
}
