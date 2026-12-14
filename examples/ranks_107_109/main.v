// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.sandbox.sandbox
import modules.language.languages.rustlang
import modules.gpui.gpuigestures

fn main() {
	$if !ownership ? {
		$compile_error('Compile these translations with V -ownership')
	}
	check_sandbox_owners()
	check_retained_package_name()
	check_scroll_filter()
	println('Ranks 107–109: all three modules linked and exercised with V ownership')
}

fn retained_location() sandbox.HostFilesystemLocation {
	owner := sandbox.captured_location(sandbox.CapturedLocation{
		platform:       .unsupported
		raw_path:       '/captured/project'.to_owned()
		canonical_path: '/captured/project'.to_owned()
	})
	// The clone retains the captured location after the original owner drops.
	return owner.clone()
}

fn check_sandbox_owners() {
	name := sandbox.new_protected_file_name('.env'.to_owned()) or { panic(err) }
	assert *name.as_str() == '.env'
	location := retained_location()
	assert *location.canonical_path() == '/captured/project'
	assert *location.untrusted_raw_path() == '/captured/project'
}

fn retained_package_name() string {
	pkgid := 'path+file:///workspace/package#custom-package@0.1.0'.to_owned()
	// The selected name owns its storage independently of this temporary input.
	return rustlang.package_name_from_pkgid(&pkgid) or { panic('missing package name') }
}

fn check_retained_package_name() {
	name := retained_package_name()
	assert name == 'custom-package'
}

fn check_scroll_filter() {
	mut scroll := gpuigestures.OngoingScroll{}
	mut delta := gpuigestures.point(2, 20)
	scroll.filter_at(mut delta, .started, 1_000_000)
	assert delta.x == 0 && delta.y == 20
	mut next := gpuigestures.point(3, 10)
	scroll.filter_at(mut next, .moved, 2_000_000)
	assert next.x == 0 && next.y == 10
}
