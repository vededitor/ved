// SPDX-License-Identifier: GPL-3.0-or-later
module clienttelemetry

import crypto.sha256

pub fn choose_environment_value(compiled ?string, runtime ?string) ?string {
	if compiled != none { return compiled.clone() }
	if runtime != none { return runtime.clone() }
	return none
}

pub fn should_install_crash_handler(channel ReleaseChannel, generate_minidumps ?string, endpoint ?string) bool {
	if generate_minidumps != none {
		if generate_minidumps in ['true', '1'] { return true }
	}
	return channel != .dev && endpoint != none
}

/// Returns the OS name, including the display server the platform connected to.
pub fn os_name(platform Platform, compositor &string) string {
	return match platform {
		.macos { 'macOS' }
		.linux { 'Linux ${*compositor}' }
		.freebsd { 'FreeBSD ${*compositor}' }
		.windows { 'Windows' }
	}
}

/// Returns the OS name, guessing the display server from the environment.
///
/// Prefer [`os_name`] once an [`App`] exists; the platform may connect to a
/// different display server than the environment suggests.
pub fn guessed_os_name(config &RuntimeConfig) string {
	return os_name(config.platform, &config.guessed_compositor)
}

/// Note: This might do blocking IO! Only call from background threads
pub fn os_version(config &RuntimeConfig, mut host Host) string {
	if config.test_support {
		// MacOS branch in particular is quite slow, hence we ought to "avoid" it in tests.
		return 'test binary'
	}
	match config.platform {
		.macos { return macos_os_version(mut host) }
		.linux, .freebsd { return unix_os_version(mut host) }
		.windows { return windows_os_version(mut host) }
	}
}

fn macos_os_version(mut host Host) string {
	// "Version 15.6.1 (Build 24G90)" -> "15.6.1 (Build 24G90)"
	version := host.macos_version_string().replace('Version ', '')
	// "15.6.1 (Build 24G90)" -> "15.6.1"
	// "26.0.0 (Build 25A5349a)" -> unchanged (Beta or Rapid Security Response; ends with letter)
	return strip_stable_macos_build(&version)
}

fn unix_os_version(mut host Host) string {
	mut content := ''
	mut loaded := false
	paths := ['/etc/os-release', '/usr/lib/os-release', '/var/run/os-release']
	for index in 0 .. paths.len {
		content = host.read_text_file(&paths[index]) or { continue }
		loaded = true
		break
	}
	if !loaded {
		message := 'Failed to load /etc/os-release, /usr/lib/os-release, or /var/run/os-release'
		host.log_error(&message)
	}
	return host.parse_os_release(&content) or { 'unknown' }
}

fn windows_os_version(mut host Host) string {
	if version := host.windows_version() {
		return '${version.major}.${version.minor}.${version.build}'
	}
	return 'unknown'
}

pub fn strip_stable_macos_build(version &string) string {
	mut output := ''
	mut cursor := 0
	for cursor < version.len {
		build_start := version.index_after('(Build ', cursor) or {
			output += (*version)[cursor..]
			break
		}
		end := version.index_after(')', build_start) or {
			output += (*version)[cursor..]
			break
		}
		last := (*version)[end - 1]
		if last >= `0` && last <= `9` {
			prefix := (*version)[cursor..build_start]
			output += prefix.trim_right('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
		} else {
			output += (*version)[cursor..end + 1]
		}
		cursor = end + 1
	}
	return output
}

pub fn calculate_json_checksum(bytes &[]u8, seed ?[]u8) ?string {
	if seed == none { return none }
	mut digest := sha256.new()
	digest.write(seed) or { panic(err) }
	digest.write(*bytes) or { panic(err) }
	digest.write(seed) or { panic(err) }
	return digest.sum([]u8{}).hex()
}
