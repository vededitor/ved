// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

import os
import math
import strconv
import encoding.utf8
import sync.arc

$if linux {
	#include <sys/vfs.h>
	struct C.statfs {
		f_type i64
	}
	fn C.statfs(&char, &C.statfs) int
}
$if macos {
	#include <unistd.h>
	fn C.pathconf(&char, int) i64
}

struct SettingsCell {
mut:
	gate          MutexResource
	poll_ms       ?u64
	cooldown_secs ?u64
}

pub struct SystemProbe implements IClone {
	cache ?arc.Arc[SettingsCell]
pub:
	platform         Platform             = current_platform()
	environment      fn (&string) ?string = read_environment
	read_text        fn (&string) !string = read_text_file
	statfs_type      fn (&string) !u64    = native_statfs_type
	case_sensitivity fn (&string) !int    = native_case_sensitivity
}

// Share clones across the application's watchers. Each setting initializes once,
// preserving Rust LazyLock behavior within that application runtime.
pub fn new_system_probe() SystemProbe {
	return SystemProbe{ cache: arc.new(SettingsCell{ gate: new_mutex_resource() }) }
}

pub fn cached_probe(probe SystemProbe) SystemProbe {
	return SystemProbe{ cache: arc.new(SettingsCell{ gate: new_mutex_resource() }), platform: probe.platform, environment: probe.environment, read_text: probe.read_text, statfs_type: probe.statfs_type, case_sensitivity: probe.case_sensitivity }
}

fn (probe &SystemProbe) cache_clone() ?arc.Arc[SettingsCell] {
	if cache := probe.cache { return cache.clone() }
	return none
}

fn read_environment(name &string) ?string { return os.getenv_opt(*name) }

fn read_text_file(path &string) !string {
	text := os.read_file(*path)!
	if !utf8.validate_str(text) { return error('file is not UTF-8') }
	return text
}

fn native_statfs_type(path &string) !u64 {
	$if linux {
		mut stat := C.statfs{}
		if C.statfs(path.str, &stat) != 0 { return error('statfs failed') }
		return u64(stat.f_type)
	}
	return error('statfs is unavailable on this platform')
}

fn native_case_sensitivity(path &string) !int {
	$if macos {
		return int(C.pathconf(path.str, C._PC_CASE_SENSITIVE))
	}
	return error('pathconf case sensitivity is unavailable on this platform')
}

pub fn requires_poll_watcher(path &string, probe &SystemProbe) bool {
	key := 'ZED_FILE_WATCHER_MODE'
	mode := probe.environment(&key) or { 'auto'.clone() }
	if mode == 'native' { return false }
	if mode == 'poll' { return true }
	if probe.platform == .linux { return detect_requires_poll_watcher_linux(path, probe) }
	return false
}

pub fn detect_requires_poll_watcher_linux(path &string, probe &SystemProbe) bool {
	if path.contains('\x00') { return false }
	value := probe.statfs_type(path) or { return false }
	fs_type := value & u64(0xffffffff)
	if fs_type == u64(0x65735546) && is_virtiofs(path, probe) { return false }
	if fs_type in [u64(0x01021997), 0x6969, 0xff534d42, 0x517b, 0xfe534d42, 0x65735546] {
		return true
	}
	return is_wsl_drvfs_path(path, probe)
}

pub fn is_virtiofs(path &string, probe &SystemProbe) bool {
	filename := '/proc/self/mountinfo'
	mountinfo := probe.read_text(&filename) or { return false }
	mut longest := -1
	mut found := false
	rules := PathRules{ platform: .linux }
	for line in mountinfo.split_into_lines() {
		fields := line.split(' ')
		separator := fields.index('-')
		if separator < 0 || fields.len <= 4 || separator + 1 >= fields.len { continue }
		mount := fields[4].replace(r'\040', ' ').replace(r'\011', '\t').replace(r'\012', '\n').replace(r'\134', '\\')
		if rules.under(path, &mount) && mount.len > longest {
			longest = mount.len
			found = fields[separator + 1] in ['virtiofs', 'fuse.virtiofs']
		}
	}
	return found
}

pub fn is_wsl_drvfs_path(path &string, probe &SystemProbe) bool {
	key := 'WSL_DISTRO_NAME'
	if probe.environment(&key) == none {
		filename := '/proc/version'
		text := probe.read_text(&filename) or { return false }
		version := text.to_lower()
		if !version.contains('microsoft') && !version.contains('wsl') { return false }
	}
	if !utf8.validate_str(*path) || !path.starts_with('/mnt/') || path.len < 6 { return false }
	ch := (*path)[5]
	return ((ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`)) && (path.len == 6 || (*path)[6] == `/`)
}

pub fn case_insensitive_path(path &string, probe &SystemProbe) bool {
	return match probe.platform {
		.macos { case_insensitive_path_macos(path, probe) }
		.linux { case_insensitive_path_linux(path) }
		.windows { case_insensitive_path_windows(path) }
		.other { case_insensitive_path_other(path) }
	}
}

pub fn case_insensitive_path_macos(path &string, probe &SystemProbe) bool {
	if path.contains('\x00') { return true }
	value := probe.case_sensitivity(path) or { return false }
	return value == 0
}

pub fn case_insensitive_path_linux(_ &string) bool { return false }

pub fn case_insensitive_path_windows(_ &string) bool { return true }

pub fn case_insensitive_path_other(_ &string) bool { return false }

fn parse_unsigned(text &string) ?u64 {
	if text.len == 0 { return none }
	start := if (*text)[0] == `+` { 1 } else { 0 }
	if start == text.len { return none }
	for ch in text[start..].bytes() { if ch < `0` || ch > `9` { return none } }
	digits := text[start..]
	return strconv.parse_uint(digits, 10, 64) or { return none }
}

pub fn poll_interval(probe &SystemProbe) u64 {
	if cache := probe.cache_clone() {
		mut cell := unsafe { cache.get() }
		cell.gate.mutex.lock()
		defer { cell.gate.mutex.unlock() }
		if value := cell.poll_ms { return value }
		value := read_poll_interval(probe)
		cell.poll_ms = value
		return value
	}
	return read_poll_interval(probe)
}

fn read_poll_interval(probe &SystemProbe) u64 {
	key := 'ZED_FILE_WATCHER_POLL_MS'
	value := probe.environment(&key) or { return 2000 }
	parsed := parse_unsigned(&value) or { return 2000 }
	return math.min(u64(30000), math.max(u64(500), parsed))
}

pub fn native_watch_limit_cooldown(probe &SystemProbe) u64 {
	if cache := probe.cache_clone() {
		mut cell := unsafe { cache.get() }
		cell.gate.mutex.lock()
		defer { cell.gate.mutex.unlock() }
		if value := cell.cooldown_secs { return value }
		value := read_watch_limit_cooldown(probe)
		cell.cooldown_secs = value
		return value
	}
	return read_watch_limit_cooldown(probe)
}

fn read_watch_limit_cooldown(probe &SystemProbe) u64 {
	key := 'ZED_NATIVE_WATCH_LIMIT_COOLDOWN_SECONDS'
	value := probe.environment(&key) or { return 5 }
	parsed := parse_unsigned(&value) or { return 5 }
	return math.min(u64(300), parsed)
}
