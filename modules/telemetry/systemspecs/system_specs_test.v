// vtest vflags: -ownership
module systemspecs

struct TestSystemHost {
	MissingSystemHost
}

fn (host &TestSystemHost) platform() Platform { return .linux }
fn (host &TestSystemHost) architecture() !string { return 'x86_64' }
fn (host &TestSystemHost) compiletime_bundle_type() ?string { return 'flatpak' }
fn (host &TestSystemHost) runtime_bundle_type() ?string { return 'snap' }
fn (mut host TestSystemHost) total_memory() !u64 { return 1024 }
fn (mut host TestSystemHost) human_bytes(_ f64) !string { return '1 KiB' }
fn (mut host TestSystemHost) run_vulkaninfo() !string { return 'GPU0' }
fn (mut host TestSystemHost) read_dir(_ &string) ![]string { return ['card0', 'renderD128', 'bad', 'card1'] }
fn (mut host TestSystemHost) read_link(path &string) !string {
	if path.contains('/bad/') { return error('missing entry') }
	if path.ends_with('/driver') { return '/sys/module/amdgpu' }
	return if path.contains('card1') { '/devices/0000:02:00.0' } else { '/devices/0000:01:00.0' }
}
fn (mut host TestSystemHost) read_file(path &string) !string {
	if path.ends_with('/version') { return '\u00a0\u20001.0\u3000\n' }
	if path.ends_with('/vendor') { return '0x1002\n' }
	return '0x7340\n'
}
fn (mut host TestSystemHost) pci_database() !PciDatabase {
	return PciDatabase{vendors: {u16(0x1002): PciVendor{name: 'AMD', devices: {u16(0x7340): 'GPU'}}}}
}

fn test_pci_parser_and_bundle_precedence() {
	valid := ' 0x7340\n'
	assert parse_pci_id(&valid) or { panic(err) } == 0x7340
	unicode_whitespace := '\u00a0\u0085\u20000x7340\u3000'
	assert parse_pci_id(&unicode_whitespace) or { panic(err) } == 0x7340
	for invalid in ['7340', '0X7340', '0x123', '0x12345', '0xzzzz'] {
		if _ := parse_pci_id(&invalid) { assert false }
	}
	assert bundle_type('', 'snap') == ?string('')
	assert bundle_type(none, 'snap') == ?string('snap')
}

fn test_constructor_report_and_gpu_deduplication() {
	mut host := TestSystemHost{}
	app := AppSnapshot{app_version: '1.2.3', release_channel: 'Nightly', development_or_nightly: true, commit_sha: 'abcdef'}
	specs := new_stateless(&app, 'Linux', '6', mut host) or { panic(err) }
	assert specs.commit_sha == ?string('abcdef')
	assert specs.bundle_type == ?string('flatpak')
	report := specs.display(mut host) or { panic(err) }
	assert report == 'Zed: v1.2.3 (Nightly abcdef) (flatpak)\nOS: Linux 6\nMemory: 1 KiB\nArchitecture: x86_64\nGPU: <details><summary>`vulkaninfo --summary` output</summary>\n\n```\nGPU0\n```\n</details>'
	gpus := read_gpu_info_from_sys_class_drm(mut host) or { panic(err) }
	assert gpus.len == 2
	assert gpus[0].vendor_name == ?string('AMD')
	assert gpus[0].driver_version == ?string('1.0')
	stable := AppSnapshot{app_version: '1.2.3', release_channel: 'Stable', commit_sha: 'abcdef'}
	stable_specs := new_specs(&stable, 'Linux', '6', mut host) or { panic(err) }
	assert stable_specs.commit_sha == none
	assert stable_specs.gpu_specs == none
}
