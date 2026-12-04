// SPDX-License-Identifier: Apache-2.0
module benchmetrics

pub const bench_measurement_env_var = 'BENCH_MEASUREMENT'
pub const primary_metric_name = 'primary'

pub enum MetricScope {
	process
	calling_thread
}

pub fn (scope MetricScope) label() string {
	return match scope {
		.process { 'the benchmark process' }
		.calling_thread { 'the calling thread' }
	}
}

pub enum ThroughputKind {
	bits
	bytes
	bytes_decimal
	elements
	elements_and_bytes
}

pub struct Throughput implements Copy {
pub:
	kind  ThroughputKind
	units u64
	bytes u64
}

pub enum FormatterKind {
	count
	wall_time
	external
}

pub struct CountFormatter implements Owned, IClone, Drop {
pub:
	unit               string
	kind               FormatterKind
	native             []NativeHandle
	custom_values      fn (&NativeResource, f64, mut []f64) string             = unavailable_format_values
	custom_throughputs fn (&NativeResource, f64, Throughput, mut []f64) string = unavailable_format_throughputs
	custom_machines    fn (&NativeResource, mut []f64) string                  = unavailable_format_machines
}

pub fn count_formatter(unit string) CountFormatter { return CountFormatter{ unit: unit } }

@[markused]
pub fn (mut formatter CountFormatter) drop() {
	formatter.native.clear()
	unsafe {
		formatter.native.free()
		formatter.unit.free()
	}
}

pub fn (formatter &'a CountFormatter) unit_name['a]() &'a string { return &formatter.unit }

fn unavailable_format_values(_ &NativeResource, _ f64, mut _ []f64) string {
	panic('Criterion formatter scale_values adapter unavailable')
}

fn unavailable_format_throughputs(_ &NativeResource, _ f64, _ Throughput, mut _ []f64) string {
	panic('Criterion formatter scale_throughputs adapter unavailable')
}

fn unavailable_format_machines(_ &NativeResource, mut _ []f64) string {
	panic('Criterion formatter scale_for_machines adapter unavailable')
}

pub fn (formatter &CountFormatter) scale_values(typical f64, mut values []f64) string {
	if formatter.kind == .external {
		return formatter.custom_values(formatter.native[0].resource(), typical, mut values)
	}
	scale := if typical < 1000 {
		f64(1)
	} else if typical < 1000000 {
		f64(1000)
	} else if typical < 1000000000 {
		f64(1000000)
	} else {
		f64(1000000000)
	}
	prefix := if typical < 1000 {
		''
	} else if typical < 1000000 {
		'K '
	} else if typical < 1000000000 {
		'M '
	} else {
		'G '
	}
	for i in 0 .. values.len { values[i] /= scale }
	if formatter.kind == .wall_time {
		return if scale == 1 {
			'ns'
		} else if scale == 1000 {
			'µs'
		} else if scale == 1000000 {
			'ms'
		} else {
			's'
		}
	}
	return intern(&prefix, &formatter.unit)
}

pub fn (formatter &CountFormatter) scale_throughputs(typical f64, throughput Throughput, mut values []f64) string {
	if formatter.kind == .external {
		return formatter.custom_throughputs(formatter.native[0].resource(), typical, throughput, mut values)
	}
	if formatter.kind == .wall_time {
		panic('Criterion WallTime throughput formatter requires its external formatter adapter')
	}
	suffix := match throughput.kind {
		.bits { '/bit' }
		.bytes, .bytes_decimal { '/byte' }
		.elements, .elements_and_bytes { '/element' }
	}
	for i in 0 .. values.len { values[i] /= f64(throughput.units) }
	return intern(&formatter.unit, &suffix)
}

pub fn (formatter &CountFormatter) scale_for_machines(mut values []f64) string {
	if formatter.kind == .external {
		return formatter.custom_machines(formatter.native[0].resource(), mut values)
	}
	if formatter.kind == .wall_time { return 'ns' }
	return formatter.unit.clone()
}

// The native pool only stores strings. Concatenation, deduplication, and locking
// policy are the source's intern algorithm; V callers receive an owned copy.
pub fn intern(first &string, second &string) string {
	combined := '${*first}${*second}'
	C.bm_lock()
	defer { C.bm_unlock() }
	for i in uint(0) .. C.bm_text_len(0) {
		existing := unsafe { C.bm_text_get(0, i).vstring() }
		if existing == combined { return existing.clone() }
	}
	C.bm_text_push(0, combined.str, uint(combined.len))
	return combined.clone()
}

pub fn note_unavailable(name &string, failure &string, platform &Host) {
	C.bm_lock()
	for i in uint(0) .. C.bm_text_len(1) {
		existing := unsafe { C.bm_text_get(1, i).vstring() }
		if existing == *name {
			C.bm_unlock()
			return
		}
	}
	C.bm_text_push(1, name.str, uint(name.len))
	C.bm_unlock()
	message := 'benchmark metric ${debug_string(name)} unavailable on this machine: ${*failure}'
	platform.emit(platform.resource.resource(), &message)
}

fn debug_string(value &string) string {
	mut result := '"'.to_owned()
	for ch in value.runes() {
		result += match ch {
			`"` { '\\"' }
			`\\` { '\\\\' }
			`\n` { '\\n' }
			`\r` { '\\r' }
			`\t` { '\\t' }
			rune(0) { '\\0' }
			else {
				if ch < 32 || ch == 127 { '\\u{${u32(ch):x}}' } else { ch.str() }
			}
		}
	}
	return result + '"'
}

fn sat_sub(end u64, start u64) u64 { return if end >= start { end - start } else { 0 } }

pub fn measurement_add(first f64, second f64) f64 { return first + second }

pub fn measurement_zero() f64 { return 0 }

pub fn measurement_to_f64(value f64) f64 { return value }

fn min_int(a int, b int) int { return if a < b { a } else { b } }

fn rust_trim(text &string) string {
	return text.trim(' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
}

fn format_report_number(value f64) string {
	bits := C.bm_float_bits(value)
	if bits & u64(0x7ff0000000000000) == u64(0x7ff0000000000000) {
		if bits & u64(0x000fffffffffffff) != 0 { return 'NaN' }
		return if bits & (u64(1) << 63) != 0 { '-inf' } else { 'inf' }
	}
	return '${value:.3f}'
}
