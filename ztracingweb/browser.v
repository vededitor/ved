// SPDX-License-Identifier: Apache-2.0
module ztracingweb

// Typed boundary for web_sys::Performance and its worker-global JS object.
// The embedder supplies the actual JS lookup, clock and Reflect/measure calls.
pub struct Performance {
pub:
	native_id u64
}

// Embedder-owned thread-local state. A worker keeps one context, including a
// cached absence, exactly as the source's OnceCell<Option<Performance>> does.
pub struct ThreadContext {
mut:
	initialized bool
	cached ?Performance
}

pub struct MeasureDetail {
pub mut:
	source_thread_id u32
}

pub struct MeasureOptions {
pub mut:
	start f64
	duration f64
	detail MeasureDetail
}

pub fn performance[H](mut context ThreadContext, mut host H) ?Performance {
	if !context.initialized {
		context.cached = host.global_performance()
		context.initialized = true
	}
	return context.cached
}

pub fn with_performance[T, H](mut context ThreadContext, mut host H, callback fn (Performance, mut H) T) ?T {
	perf := performance(mut context, mut host) or { return none }
	return callback(perf, mut host)
}

fn absolute_timestamp[H](perf Performance, mut host H) f64 {
	return host.time_origin(perf) + host.now(perf)
}

pub fn absolute_now[H](mut context ThreadContext, mut host H) ?f64 {
	return with_performance[f64, H](mut context, mut host, absolute_timestamp[H])
}

pub fn source_thread_id() u32 {
	return C.zed_trace_source_thread_id()
}

pub fn measure_with_options[H](performance Performance, name &string, options &MeasureOptions, mut host H) ! {
	host.measure(performance, name, options)!
}

pub fn report_measure[H](performance Performance, reporter_origin f64, measure CompletedMeasure, mut host H) {
	start := measure.start - reporter_origin
	if start < 0 {
		host.warn('browser performance tracing dropped ${measure.name} because it predates the reporter worker')
		return
	}
	mut options := MeasureOptions{}
	host.set_start(mut options, start) or {
		log_performance_error('set measure start', err.msg(), mut host)
		return
	}
	host.set_duration(mut options, measure.duration) or {
		log_performance_error('set measure duration', err.msg(), mut host)
		return
	}
	mut detail := MeasureDetail{}
	host.set_source_thread(mut detail, measure.source_thread_id) or {
		log_performance_error('set measure source thread', err.msg(), mut host)
		return
	}
	host.set_detail(mut options, detail) or {
		log_performance_error('set measure detail', err.msg(), mut host)
		return
	}
	measure_with_options(performance, &measure.name, &options, mut host) or {
		log_performance_error('measure', err.msg(), mut host)
	}
}

pub fn log_performance_error[H](operation string, detail string, mut host H) {
	host.error_pair('performance.${operation} failed', detail)
}
