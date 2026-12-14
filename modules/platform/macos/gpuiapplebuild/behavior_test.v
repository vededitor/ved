// vtest vflags: -ownership
module gpuiapplebuild

import os

fn test_metal_sdk_and_minimum() {
	assert metal_target('macos', '', none)! == MetalTarget{'macosx', '-mmacosx-version-min=12.0'}
	assert metal_target('macos', '', '/test SDK')!.sdk == '/test SDK'
	assert metal_target('ios', '', '/host')! == MetalTarget{'iphoneos', '-mios-version-min=15.0'}
	assert metal_target('ios', 'sim', '/host')! == MetalTarget{'iphonesimulator', '-mios-simulator-version-min=15.0'}
	for env in ['macabi', 'unknown'] {
		if _ := metal_target('ios', env.clone(), none) {
			assert false
		} else {
			assert err.msg().contains('target_env=' + env)
		}
	}
}

fn test_runtime_stitch_and_reject_invalid_utf8() {
	dir := os.join_path(os.temp_dir(), 'applebuild-${os.getpid()}')
	os.mkdir(dir)!
	defer { os.rmdir_all(dir) or {} }
	b := Build{ manifest: os.join_path(dir, 'gpui_apple'), out: dir.clone() }
	assert b.find_gpui_crate_dir() == os.join_path(dir, 'gpui_apple', '..', 'gpui')
	header := os.join_path(dir, 'scene.h')
	shader := os.join_path(dir, 'shaders.metal')
	out := os.join_path(dir, 'stitched_shaders.metal')
	os.write_file(header, 'header\n')!
	os.write_file(shader, 'shader')!
	b.stitch_header(&header, &shader)!
	assert os.read_file(out)! == 'header\n\nshader'
	os.write_file(shader, [u8(255)].bytestr())!
	if _ := b.stitch_header(&header, &shader) {
		assert false
	} else {
		assert err.msg().contains('UTF-8')
	}
	assert os.read_file(out)! == 'header\n\nshader'
}
