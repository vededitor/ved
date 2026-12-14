// SPDX-License-Identifier: Apache-2.0
module benchmetrics

import os
import sync.arc
import time

#flag -I @VMODROOT/modules/telemetry/benchmetrics
#include "native.h"

fn C.bm_lock()
fn C.bm_unlock()
fn C.bm_text_len(int) uint
fn C.bm_text_get(int, uint) &char
fn C.bm_text_push(int, &char, uint)
fn C.bm_shard_index() int
fn C.bm_set_shard_index(int)
fn C.bm_next_shard_index() u64
fn C.bm_shard_read(int, int) u64
fn C.bm_shard_add(int, int, u64)
fn C.bm_installed() int
fn C.bm_set_installed()
fn C.bm_thread_read(int) u64
fn C.bm_thread_add(int, u64)
fn C.bm_active_get() voidptr
fn C.bm_active_set(voidptr, fn (voidptr))
fn C.bm_box_alloc(uint) voidptr
fn C.bm_box_free(voidptr)
fn C.bm_float_bits(f64) u64
fn C.bm_black_box(u64)
fn C.bm_system_alloc(uint, uint, int) voidptr
fn C.bm_system_free(voidptr, uint)
fn C.bm_system_realloc(voidptr, uint, uint, uint) voidptr
fn C.bm_errno() int
fn C.bm_error_text(int) &char
fn C.bm_perf_open(u32, u64, int, int) int
fn C.bm_perf_enable(int) int
fn C.bm_perf_read(int, &C.bm_counter_data) int
fn C.bm_perf_close(int)
fn C.bm_rusage(int, &i64, &i64) int
fn C.bm_proc_pid_rusage(&u64) int
fn C.bm_thread_selfcounts(&u64) int

struct C.bm_counter_data {
mut:
	count        u64
	time_enabled u64
	time_running u64
}

pub enum Platform {
	linux
	macos
	other_unix
	unsupported
}

pub fn native_platform() Platform {
	$if linux {
		return .linux
	} $else $if macos {
		return .macos
	} $else $if windows {
		return .unsupported
	} $else {
		return .other_unix
	}
}

pub struct NativeResource implements Owned, Drop {
pub:
	id      i64
	name    string
	pointer voidptr              = unsafe { nil }
	release fn (&NativeResource) = no_release
}

fn no_release(_ &NativeResource) {}

@[markused]
pub fn (mut resource NativeResource) drop() {
	resource.release(&resource)
	unsafe { resource.name.free() }
}

pub struct NativeHandle implements Owned, IClone, Drop {
	owner arc.Arc[NativeResource]
}

pub fn native_handle(resource NativeResource) NativeHandle {
	return NativeHandle{ owner: arc.new(resource) }
}

pub fn (handle &NativeHandle) clone() NativeHandle {
	return NativeHandle{ owner: handle.owner.clone() }
}

@[markused]
pub fn (mut handle NativeHandle) drop() { handle.owner.drop() }

pub fn (handle &'a NativeHandle) resource['a]() &'a NativeResource { return handle.owner.get() }

pub fn (handle &NativeHandle) strong_count() u64 { return handle.owner.strong_count() }

pub struct PerfAttributes implements Copy {
pub mut:
	type_id            u32
	config             u64
	pid                int
	inherit            bool
	total_time_enabled bool = true
	total_time_running bool = true
}

pub struct ResourceUsage implements Copy {
pub:
	voluntary_switches i64
	minor_faults       i64
}

pub struct DirectoryEntry implements Owned, IClone {
pub:
	name    string
	failure string
}

pub struct Host implements Owned, Drop {
pub:
	resource       NativeHandle                                       = native_handle(NativeResource{ name: 'native benchmark platform' })
	platform       Platform                                           = native_platform()
	exists         fn (&NativeResource, &string) bool                 = native_exists
	read_text      fn (&NativeResource, &string) !string              = native_read_text
	read_dir       fn (&NativeResource, &string) ![]DirectoryEntry    = native_read_dir
	perf_open      fn (&NativeResource, PerfAttributes) !NativeHandle = native_perf_open
	perf_enable    fn (&NativeResource, &NativeHandle) !              = native_perf_enable
	perf_read      fn (&NativeResource, &NativeHandle) !CounterState  = native_perf_read
	darwin_process fn (&NativeResource) ![2]u64                       = proc_pid_rusage
	darwin_thread  fn (&NativeResource) ![2]u64                       = thread_selfcounts
	rusage         fn (&NativeResource, MetricScope) !ResourceUsage   = native_rusage
	now_ns         fn (&NativeResource) u64                = native_now_ns
	verify_work    fn (&NativeResource)                    = native_verify_work
	emit           fn (&NativeResource, &string)           = native_emit
	env            fn (&NativeResource, &string) ![]string = native_env
}

@[markused]
pub fn (mut host Host) drop() { host.resource.drop() }

pub fn host(value Host) arc.Arc[Host] { return arc.new(value) }

fn native_exists(_ &NativeResource, path &string) bool { return os.exists(*path) }

fn native_read_text(_ &NativeResource, path &string) !string {
	text := os.read_file(*path)!
	if !valid_utf8(&text) { return error('stream did not contain valid UTF-8') }
	return text
}

fn native_read_dir(_ &NativeResource, path &string) ![]DirectoryEntry {
	names := os.ls(*path)!
	mut entries := []DirectoryEntry{}
	for name in names { entries << DirectoryEntry{ name: name.clone() } }
	return entries
}

fn native_error() IError {
	code := C.bm_errno()
	text := unsafe { C.bm_error_text(code).vstring().clone() }
	return error_with_code(text, code)
}

fn close_perf(resource &NativeResource) { C.bm_perf_close(int(resource.id)) }

fn native_perf_open(_ &NativeResource, attributes PerfAttributes) !NativeHandle {
	fd := C.bm_perf_open(attributes.type_id, attributes.config, attributes.pid, int(attributes.inherit))
	if fd < 0 { return native_error() }
	return native_handle(NativeResource{ id: fd, name: 'perf_event_open', release: close_perf })
}

fn native_perf_enable(_ &NativeResource, device &NativeHandle) ! {
	if C.bm_perf_enable(int(device.resource().id)) != 0 { return native_error() }
}

fn native_perf_read(_ &NativeResource, device &NativeHandle) !CounterState {
	mut data := C.bm_counter_data{}
	if C.bm_perf_read(int(device.resource().id), &data) != 0 { return native_error() }
	return CounterState{ count: data.count, time_enabled: data.time_enabled, time_running: data.time_running }
}

pub fn proc_pid_rusage(_ &NativeResource) ![2]u64 {
	mut counts := [u64(0), 0]!
	if C.bm_proc_pid_rusage(&counts[0]) != 0 {
		return error('proc_pid_rusage failed: ${native_error().msg()}')
	}
	return counts
}

pub fn thread_selfcounts(_ &NativeResource) ![2]u64 {
	mut counts := [u64(0), 0]!
	if C.bm_thread_selfcounts(&counts[0]) != 0 {
		return error('thread_selfcounts failed: ${native_error().msg()}')
	}
	return counts
}

fn native_rusage(_ &NativeResource, scope MetricScope) !ResourceUsage {
	mut switches := i64(0)
	mut faults := i64(0)
	if C.bm_rusage(int(scope == .calling_thread), &switches, &faults) != 0 {
		return error('getrusage failed: ${native_error().msg()}')
	}
	return ResourceUsage{ voluntary_switches: switches, minor_faults: faults }
}

fn native_now_ns(_ &NativeResource) u64 { return u64(time.sys_mono_now()) }

fn native_verify_work(_ &NativeResource) {
	mut total := u64(0)
	for value in u64(0) .. u64(10000) { total += value }
	C.bm_black_box(total)
}

fn native_emit(_ &NativeResource, message &string) { eprintln(*message) }

fn native_env(_ &NativeResource, name &string) ![]string {
	if value := os.getenv_opt(*name) {
		if !valid_utf8(&value) { return error('environment value is not valid Unicode') }
		return [value.clone()]
	}
	return []string{}
}

fn valid_utf8(value &string) bool {
	mut index := 0
	for index < value.len {
		first := (*value)[index]
		if first < 128 {
			index++
			continue
		}
		count := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			return false
		}
		if index + count > value.len { return false }
		for offset in 1 .. count { if (*value)[index + offset] & 0xc0 != 0x80 { return false } }
		second := (*value)[index + 1]
		if (first == 0xe0 && second < 0xa0) || (first == 0xed && second >= 0xa0) || (first == 0xf0 && second < 0x90) || (first == 0xf4 && second >= 0x90) {
			return false
		}
		index += count
	}
	return true
}
