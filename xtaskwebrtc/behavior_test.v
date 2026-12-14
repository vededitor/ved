// SPDX-License-Identifier: GPL-3.0-or-later
module xtaskwebrtc

fn test_host_mapping() {
	for system, prefix in {'macos': 'mac', 'linux': 'linux', 'windows': 'win'} {
		assert host_webrtc_triple(system.clone(), 'aarch64')! == prefix + '-arm64-release'
		assert host_webrtc_triple(system.clone(), 'x86_64')! == prefix + '-x64-release'
	}
	if _ := host_webrtc_triple('bsd', 'x86_64') { assert false }
	if _ := host_webrtc_triple('linux', 'i686') { assert false }
}

fn test_tag_declaration() {
	body := 'pub const OTHER: &str = "wrong";\npub\n const WEBRTC_TAG:&str= "webrtc-0001d84-4";'
	assert parse_tag(&body)? == 'webrtc-0001d84-4'
	for invalid in ['const WEBRTC_TAG: &str = "bad"', 'pub const WEBRTC_TAG: &str = "";',
		'pub const WEBRTC_TAG: u32 = 0;'] {
		assert parse_tag(&invalid) == none
	}
}

fn test_paths_and_arguments() {
	path := r'\\?\C:\My Projects\lib'
	assert clean_webrtc_path(&path)! == 'C:/My Projects/lib'
	bad := [u8(0xff)].bytestr()
	if _ := clean_webrtc_path(&bad) { assert false }
	input := ['--force', '--triple', 'mac-arm64-release', '--no-cargo-config']
	args := parse_args(&input)!
	assert args.force && args.no_cargo_config
	assert args.triple? == 'mac-arm64-release'
	for invalid in ['--unknown', '--triple', '--triple=', '--triple=..', '--triple=../x',
		'--triple=/tmp', '--triple=C:\\files'] {
		if _ := parse_args(&[invalid.clone()]) { assert false }
	}
}
