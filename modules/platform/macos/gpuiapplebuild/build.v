// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/gpui_apple/build.rs.
module gpuiapplebuild

import os
import encoding.utf8

pub struct Build implements Owned {
pub:
	manifest string
	out      string
}

pub fn (b &Build) run(runtime_shaders bool) ! {
	if b.manifest == '' || b.out == '' { return error('expected CARGO_MANIFEST_DIR and OUT_DIR') }
	header := b.generate_shader_bindings()!
	if runtime_shaders {
		b.emit_stitched_shaders(&header)!
	} else {
		b.compile_metal_shaders(&header)!
	}
}

fn (b &Build) tool(program string, args []string, failure string) ! {
	mut child := os.new_process(os.find_abs_path_of_executable(program)!)
	child.set_work_folder(b.out.clone())
	child.set_args(args)
	child.set_redirect_stdio_merged()
	child.run()
	defer { child.close() }
	output := child.stdout_slurp()
	child.wait()
	if child.code != 0 { return error('${failure}:\n${output}') }
}

fn (b &Build) generate_shader_bindings() !string {
	gpui := b.find_gpui_crate_dir()
	// Source files from gpui that define types used in shaders
	mut sources := []string{}
	for file in ['scene', 'geometry', 'color', 'window', 'platform'] {
		sources << os.join_path(gpui, 'src', file + '.rs')
	}
	// Source files from this crate
	sources << os.join_path(b.manifest, 'src', 'metal_renderer.rs')

	// The cbindgen CLI accepts one root. Reference the six inputs in builder order.
	mut modules := ''
	for i, source in sources {
		println('cargo:rerun-if-changed=${source}')
		path := source.replace('\\', '\\\\').replace('"', '\\"')
		modules += '#[path = "${path}"] mod input_${i};\n'
	}
	root := os.join_path(b.out, 'scene_bindings.rs')
	config := os.join_path(b.out, 'scene_bindings.toml')
	header := os.join_path(b.out, 'scene.h')
	os.write_file(root, modules)!
	defer { os.rm(root) or {} }
	os.write_file(config, $embed_file('scene.toml').to_string())!
	defer { os.rm(config) or {} }
	b.tool('cbindgen', ['--config', config.clone(), '--output', header.clone(), root.clone()],
		'Unable to generate bindings')!
	return header
}

/// Locate the gpui crate directory relative to this crate. Resolved at
/// build-script runtime against this crate's manifest dir, so no checkout
/// path is baked into a compiled artifact (which corgi rejects).
fn (b &Build) find_gpui_crate_dir() string {
	return os.join_path(b.manifest, '..', 'gpui')
}

/// To enable runtime compilation, we need to "stitch" the shaders file with the generated header
/// so that it is self-contained.
fn (b &Build) emit_stitched_shaders(header &string) ! {
	shader := os.join_path(b.manifest, 'src', 'shaders.metal')
	b.stitch_header(header, &shader)!
	println('cargo:rerun-if-changed=./src/shaders.metal')
}

fn (b &Build) stitch_header(header &string, shader &string) ! {
	h := os.read_file(*header)!
	s := os.read_file(*shader)!
	if !utf8.validate_str(h) || !utf8.validate_str(s) { return error('invalid UTF-8 shader input') }
	os.write_file(os.join_path(b.out, 'stitched_shaders.metal'), h + '\n' + s)!
}

struct MetalTarget {
	sdk string
	minimum string
}

// Build scripts run on the host, so the target platform must come from
// Cargo's environment rather than `cfg!`. The target environment, not the
// target name, identifies simulators: `x86_64-apple-ios` has no `-sim` suffix.
fn metal_target(system string, env string, sdkroot ?string) !MetalTarget {
	if system == 'macos' {
		return MetalTarget{sdkroot or { 'macosx' }, '-mmacosx-version-min=12.0'}
	}
	if system == 'ios' {
		if env == 'sim' { return MetalTarget{'iphonesimulator', '-mios-simulator-version-min=15.0'} }
		if env == '' { return MetalTarget{'iphoneos', '-mios-version-min=15.0'} }
	}
	return error('unsupported Metal shader target: target_os=${system}, target_env=${env}')
}

fn (b &Build) compile_metal_shaders(header &string) ! {
	println('cargo:rerun-if-env-changed=SDKROOT')
	println('cargo:rerun-if-env-changed=DEVELOPER_DIR')
	system := os.getenv_opt('CARGO_CFG_TARGET_OS') or { return error('missing CARGO_CFG_TARGET_OS') }
	env := os.getenv_opt('CARGO_CFG_TARGET_ENV') or { return error('missing CARGO_CFG_TARGET_ENV') }
	target := metal_target(system, env, os.getenv_opt('SDKROOT'))!
	air := os.join_path(b.out, 'shaders.air')
	lib := os.join_path(b.out, 'shaders.metallib')
	println('cargo:rerun-if-changed=./src/shaders.metal')

	// The metal compiler records the resolved absolute path of its input
	// unconditionally. Compile a copy staged in OUT_DIR so the recorded
	// location is the build's canonical output directory, never the
	// checkout (corgi rejects artifacts that embed the build path).
	staged := os.join_path(b.out, 'shaders.metal')
	os.cp(os.join_path(b.manifest, 'src', 'shaders.metal'), staged)!

	// When targeting macOS 12+, both `metal` and `metallib` also record
	// their working directory in the metallib. Run them from OUT_DIR so
	// that path isn't the checkout either.
	b.tool('xcrun', ['-sdk', target.sdk.clone(), 'metal', '-gline-tables-only', target.minimum.clone(),
		'-MO', '-c', staged, '-include', header.clone(), '-o', air.clone()], 'metal shader compilation failed')!
	b.tool('xcrun', ['-sdk', target.sdk.clone(), 'metallib', air.clone(), '-o', lib], 'metallib compilation failed')!
	// Nothing reads the .air intermediate after this point.
	os.rm(air)!
}
