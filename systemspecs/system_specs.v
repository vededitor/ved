// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/system_specs/src/system_specs.rs.
module systemspecs

import os
import strconv

// Rust str::trim uses Unicode White_Space; V trim_space only covers ASCII.
const rust_whitespace = '\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

// Copies system specifications to the clipboard for bug reports.
pub struct CopySystemSpecsIntoClipboard {}

pub enum Platform {
	linux
	freebsd
	other
}

pub struct AppSnapshot implements IClone {
pub:
	app_version string
	release_channel string
	development_or_nightly bool
	commit_sha ?string
	gpu_specs ?GpuSpecs
}

pub struct GpuSpecs implements IClone {
pub:
	device_name string
	driver_name string
	driver_info string
}

pub struct SystemSpecs implements IClone {
pub:
	app_version string
	release_channel string
	os_name string
	os_version string
	memory u64
	architecture string
	commit_sha ?string
	bundle_type ?string
	gpu_specs ?string
}

pub struct PciVendor implements IClone {
pub:
	name string
	devices map[u16]string
}

pub struct PciDatabase implements IClone {
pub:
	vendors map[u16]PciVendor
}

// Native queries and the two upstream libraries are explicit host boundaries.
// run_vulkaninfo returns stdout decoded using Rust-compatible UTF-8 loss replacement,
// including stdout when the child has a nonzero exit status.
pub interface SystemHost {
	platform() Platform
	architecture() !string
	compiletime_bundle_type() ?string
	runtime_bundle_type() ?string
	debug_assertions() bool
mut:
	total_memory() !u64
	human_bytes(f64) !string
	run_vulkaninfo() !string
	read_dir(&string) ![]string
	read_link(&string) !string
	read_file(&string) !string
	pci_database() !PciDatabase
}

pub struct MissingSystemHost {}

pub fn (host &MissingSystemHost) platform() Platform {
	$if linux { return .linux }
	$if freebsd { return .freebsd }
	return .other
}

pub fn (host &MissingSystemHost) architecture() !string { return error('missing system architecture adapter') }
pub fn (host &MissingSystemHost) compiletime_bundle_type() ?string { return none }
pub fn (host &MissingSystemHost) runtime_bundle_type() ?string { return os.getenv_opt('ZED_BUNDLE_TYPE') }
pub fn (host &MissingSystemHost) debug_assertions() bool { return false }
pub fn (mut host MissingSystemHost) total_memory() !u64 { return error('missing sysinfo total-memory adapter') }
pub fn (mut host MissingSystemHost) human_bytes(_ f64) !string { return error('missing human_bytes formatter adapter') }
pub fn (mut host MissingSystemHost) run_vulkaninfo() !string { return error('missing vulkaninfo process adapter') }
pub fn (mut host MissingSystemHost) read_dir(_ &string) ![]string { return error('missing system directory adapter') }
pub fn (mut host MissingSystemHost) read_link(_ &string) !string { return error('missing system readlink adapter') }
pub fn (mut host MissingSystemHost) read_file(_ &string) !string { return error('missing system file adapter') }
pub fn (mut host MissingSystemHost) pci_database() !PciDatabase { return error('missing pciid_parser database adapter') }

pub fn new_specs(app &AppSnapshot, os_name string, os_version string, mut host SystemHost) !SystemSpecs {
	memory := host.total_memory()!
	architecture := host.architecture()!
	mut commit_sha := ?string(none)
	if app.development_or_nightly {
		if sha := app.commit_sha { commit_sha = sha.clone() }
	}
	bundle := collect_bundle_type(&host)
	mut gpu_specs := ?string(none)
	if gpu := app.gpu_specs {
		gpu_specs = '${gpu.device_name} || ${gpu.driver_name} || ${gpu.driver_info}'
	}
	// The Rust background task only moves these already-collected values into its result.
	return SystemSpecs{
		app_version: app.app_version.clone()
		release_channel: app.release_channel.clone()
		os_name: os_name
		os_version: os_version
		memory: memory
		architecture: architecture
		commit_sha: commit_sha
		bundle_type: bundle
		gpu_specs: gpu_specs
	}
}

pub fn new_stateless(app &AppSnapshot, os_name string, os_version string, mut host SystemHost) !SystemSpecs {
	memory := host.total_memory()!
	architecture := host.architecture()!
	mut commit_sha := ?string(none)
	if app.development_or_nightly {
		if sha := app.commit_sha { commit_sha = sha.clone() }
	}
	bundle := collect_bundle_type(&host)
	gpu_specs := try_determine_available_gpus(mut host)
	return SystemSpecs{
		app_version: app.app_version.clone()
		release_channel: app.release_channel.clone()
		os_name: os_name
		os_version: os_version
		memory: memory
		architecture: architecture
		commit_sha: commit_sha
		bundle_type: bundle
		gpu_specs: gpu_specs
	}
}

pub fn (specs &SystemSpecs) display(mut host SystemHost) !string {
	memory := host.human_bytes(f64(specs.memory))!
	return specs.format(&memory, host.debug_assertions())
}

pub fn (specs &SystemSpecs) format(memory &string, debug_assertions bool) string {
	channel := if sha := specs.commit_sha { '${specs.release_channel} ${sha}' } else { specs.release_channel.clone() }
	bundle := if bundle_type := specs.bundle_type { '(${bundle_type})' } else { '' }
	debug_suffix := if debug_assertions { "(Taylor's Version)" } else { '' }
	mut lines := [
		'Zed: v${specs.app_version} (${channel}) ${bundle}${debug_suffix}',
		'OS: ${specs.os_name} ${specs.os_version}',
		'Memory: ${*memory}',
		'Architecture: ${specs.architecture}',
	]
	if gpu := specs.gpu_specs { lines << 'GPU: ${gpu}' }
	return lines.join('\n')
}

pub fn try_determine_available_gpus(mut host SystemHost) ?string {
	if host.platform() !in [.linux, .freebsd] { return none }
	// we are not running in an executor
	stdout := host.run_vulkaninfo() or { return 'Failed to run `vulkaninfo --summary`' }
	return ['<details><summary>`vulkaninfo --summary` output</summary>', '', '```', stdout, '```', '</details>'].join('\n')
}

pub struct GpuInfo implements IClone {
pub:
	device_name ?string
	device_pci_id u16
	vendor_name ?string
	vendor_pci_id u16
	driver_version ?string
	driver_name ?string
}

pub fn read_gpu_info_from_sys_class_drm(mut host SystemHost) ![]GpuInfo {
	drm_path := '/sys/class/drm'
	entries := host.read_dir(&drm_path) or { return error('Failed to read /sys/class/drm: ${err}') }
	mut addresses := []string{}
	mut gpus := []GpuInfo{}
	pci_db := host.pci_database() or { PciDatabase{} }
	for entry in entries {
		device_path := os.join_path(drm_path, entry, 'device')
		device_link := host.read_link(&device_path) or { continue }
		pci_address := os.file_name(device_link).trim(rust_whitespace)
		device_id_path := os.join_path(device_path, 'device')
		device_pci_id := read_pci_id_from_path(&device_id_path, mut host) or { continue }
		vendor_id_path := os.join_path(device_path, 'vendor')
		vendor_pci_id := read_pci_id_from_path(&vendor_id_path, mut host) or { continue }
		driver_path := os.join_path(device_path, 'driver')
		mut driver_name := ?string(none)
		mut driver_version := ?string(none)
		if driver_link := host.read_link(&driver_path) {
			name := os.file_name(driver_link).trim(rust_whitespace)
			version_path := '/sys/module/${name}/version'
			if version := host.read_file(&version_path) { driver_version = version.trim(rust_whitespace) }
			driver_name = name
		}
		mut already_found := false
		for index in 0 .. gpus.len {
			if addresses[index] == pci_address && gpus[index].driver_version == driver_version && gpus[index].driver_name == driver_name {
				already_found = true
				break
			}
		}
		if already_found { continue }
		mut vendor_name := ?string(none)
		mut device_name := ?string(none)
		if vendor := pci_db.vendors[vendor_pci_id] {
			vendor_name = vendor.name.clone()
			if device := vendor.devices[device_pci_id] { device_name = device.clone() }
		}
		gpus << GpuInfo{
			device_name: device_name
			device_pci_id: device_pci_id
			vendor_name: vendor_name
			vendor_pci_id: vendor_pci_id
			driver_version: driver_version
			driver_name: driver_name
		}
		addresses << pci_address.clone()
	}
	return gpus
}

pub fn read_pci_id_from_path(path &string, mut host SystemHost) !u16 {
	id := host.read_file(path)!
	return parse_pci_id(&id)
}

pub fn parse_pci_id(id &string) !u16 {
	trimmed := id.trim(rust_whitespace)
	if !trimmed.starts_with('0x') { return error('${*id}: Not a device ID') }
	digits := trimmed[2..]
	if digits.len != 4 { return error('Not a device id, expected 4 digits, found ${digits.len}') }
	value := strconv.parse_uint(digits, 16, 16) or { return error('Failed to parse device ID') }
	return u16(value)
}

// Returns value of `ZED_BUNDLE_TYPE` set at compiletime or else at runtime.
//
// The compiletime value is used by flatpak since it doesn't seem to have a way to provide a
// runtime environment variable.
//
// The runtime value is used by snap since the Zed snaps use release binaries directly, and so
// cannot have this baked in.
pub fn bundle_type(compiletime ?string, runtime ?string) ?string {
	if value := compiletime { return value }
	return runtime
}

fn collect_bundle_type(host &SystemHost) ?string {
	if value := host.compiletime_bundle_type() { return value }
	return host.runtime_bundle_type()
}
