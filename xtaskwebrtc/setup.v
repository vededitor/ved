// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of tooling/xtask/src/tasks/setup_webrtc.rs.
module xtaskwebrtc

import encoding.utf8
import os

const local_dir_name = '.webrtc-sys'
const gitignore_entry = '.webrtc-sys/'
const env_var = 'LK_CUSTOM_WEBRTC'

pub struct SetupWebrtcArgs implements Owned {
pub:
	/// Re-download even if the target directory already exists.
	force bool
	/// Override the host triple component used for the release artifact
	/// (e.g. `mac-arm64-release`). Defaults to the current host.
	triple ?string
	/// Skip writing to `~/.cargo/config.toml`. Useful when you only want the
	/// archive on disk and intend to set `LK_CUSTOM_WEBRTC` yourself.
	no_cargo_config bool
}

fn cargo_toml(args []string) !string {
	python := $if windows { 'python' } $else { 'python3' }
	mut command := ['-I', '-c', $embed_file('cargo_toml.py').to_string().clone()]
	command << args
	return run_command(python, command, true)
}

fn read_webrtc_sys_rev(root string) !string {
	path := os.join_path(root, 'Cargo.toml')
	output := cargo_toml([path.clone()]) or { return error('parsing ${path}: ${err.msg()}') }
	return output.trim_space()
}

pub fn host_webrtc_triple(system string, arch string) !string {
	prefix := match system {
		'macos' { 'mac' }
		'linux' { 'linux' }
		'windows' { 'win' }
		else { return error('unsupported host OS: ${system}') }
	}
	suffix := match arch {
		'aarch64' { 'arm64' }
		'x86_64' { 'x64' }
		else { return error('unsupported host arch: ${arch}') }
	}
	return '${prefix}-${suffix}-release'
}

fn current_triple() !string {
	arch := $if arm64 { 'aarch64' } $else $if amd64 { 'x86_64' } $else { 'unknown' }
	return host_webrtc_triple(os.user_os(), arch)
}

fn run_command(program string, args []string, capture bool) !string {
	mut child := os.new_process(os.find_abs_path_of_executable(program.clone())!)
	child.set_args(args)
	if capture { child.set_redirect_stdio_merged() }
	child.run()
	defer { child.close() }
	output := if capture { child.stdout_slurp() } else { '' }
	child.wait()
	if child.code != 0 { return error('${program} exited with ${child.code}: ${output.trim_space()}') }
	return output
}

fn curl_text(url string) !string {
	body := run_command('curl', ['-fsSL', url], true)!
	if !utf8.validate_str(body) { return error('curl returned non-UTF-8 body') }
	return body
}

fn parse_tag(body &string) ?string {
	// Match the declaration even when whitespace spans several lines.
	parts := body.replace_each([':', ' : ', '=', ' = ', '"', ' " ']).fields()
	for i, word in parts {
		if word == 'pub' && i + 8 < parts.len && parts[i + 1] == 'const'
			&& parts[i + 2] == 'WEBRTC_TAG' && parts[i + 3] == ':' && parts[i + 4] == '&str'
			&& parts[i + 5] == '=' && parts[i + 6] == '"' && parts[i + 8] == '"' {
			return parts[i + 7].clone()
		}
	}
	return none
}

fn fetch_webrtc_tag(rev string) !string {
	url := 'https://raw.githubusercontent.com/zed-industries/livekit-rust-sdks/${rev}/webrtc-sys/build/src/lib.rs'
	body := curl_text(url.clone()) or { return error('fetching ${url}: ${err.msg()}') }
	return parse_tag(&body) or { return error('could not find WEBRTC_TAG in ${url}') }
}

fn ensure_gitignore_entry(root string) ! {
	path := os.join_path(root, '.gitignore')
	existing := os.read_file(path)!
	for line in existing.split_into_lines() {
		if line.trim_space() in [gitignore_entry, local_dir_name] { return }
	}
	separator := if existing.ends_with('\n') { '' } else { '\n' }
	os.write_file(path, existing + separator + gitignore_entry + '\n')!
	eprintln('Added ${gitignore_entry} to .gitignore')
}

pub fn clean_webrtc_path(path &string) !string {
	if !utf8.validate_str(*path) { return error('webrtc path is not valid UTF-8') }
	cleaned := if path.starts_with(r'\\?\') { path[4..] } else { path.clone() }
	return cleaned.replace('\\', '/')
}

fn update_cargo_config(home string, absolute &string) ! {
	if home.len == 0 { return error('could not determine home directory') }
	dir := os.join_path(home, '.cargo')
	os.mkdir_all(dir)!
	path := os.join_path(dir, 'config.toml')
	cleaned := clean_webrtc_path(absolute)!
	cargo_toml([path.clone(), env_var, cleaned.clone()]) or {
		return error('updating ${path}: ${err.msg()}')
	}
	eprintln('Updated ${path} with ${env_var}=${cleaned}')
}

fn validate_component(value &string) ! {
	if value.len == 0 || *value in ['.', '..'] { return error('invalid artifact name') }
	for c in *value {
		if !c.is_alnum() && c !in [`-`, `_`, `.`, `+`] {
			return error('invalid artifact name: ${*value}')
		}
	}
}

fn download_and_extract(tag &string, triple &string, into &string) ! {
	url := 'https://github.com/zed-industries/livekit-rust-sdks/releases/download/${*tag}/webrtc-${*triple}.zip'
	zip := os.join_path(*into, 'webrtc-${*triple}.zip')
	eprintln('Downloading ${url}')
	run_command('curl', ['-fL', '--retry', '3', '--progress-bar', '-o', zip.clone(), url.clone()], false) or {
		return error('downloading ${url}: ${err.msg()}')
	}
	eprintln('Extracting into ${*into}')
	run_command('unzip', ['-q', '-o', zip.clone(), '-d', into.clone()], false) or {
		return error('extracting ${zip}: ${err.msg()}')
	}
	os.rm(zip) or {}
}

// Extract first so a failed refresh cannot destroy a working installation.
fn install(tag &string, triple &string, dir &string, target &string) ! {
	os.mkdir_all(*dir)!
	stage := os.join_path(*dir, '.setup-${os.getpid()}')
	os.mkdir(stage)!
	defer { os.rmdir_all(stage) or {} }
	download_and_extract(tag, triple, &stage)!
	unpacked := os.join_path(stage, *triple)
	if !os.is_dir(unpacked) || os.is_link(unpacked) {
		return error('archive did not contain ${*triple}')
	}
	previous := stage + '.previous'
	replacing := os.is_dir(*target)
	if replacing {
		if os.exists(previous) { return error('backup already exists: ${previous}') }
		os.rename_dir(*target, previous)!
	}
	os.rename_dir(unpacked, *target) or {
		if replacing { os.rename_dir(previous, *target)! }
		return err
	}
	if replacing { os.rmdir_all(previous)! }
}

pub fn run_setup_webrtc(args SetupWebrtcArgs) !string {
	manifest := run_command('cargo', ['locate-project', '--workspace', '--message-format', 'plain'], true)!
	root := os.dir(manifest.trim_space())
	rev := read_webrtc_sys_rev(root.clone())!
	eprintln('Pinned livekit-rust-sdks rev: ${rev}')
	tag := fetch_webrtc_tag(rev)!
	validate_component(&tag)!
	eprintln('WEBRTC_TAG for that rev: ${tag}')
	triple := args.triple or { current_triple()! }
	validate_component(&triple)!
	eprintln('Target triple: ${triple}')
	local := os.join_path(root, local_dir_name)
	dir := os.join_path(local, tag)
	target := os.join_path(dir, triple)
	if os.is_link(local) || os.is_link(dir) || os.is_link(target) {
		return error('expected a local WebRTC directory, found a symbolic link')
	}
	if os.is_dir(target) && !args.force {
		eprintln('Already present at ${target}, skipping download.')
	} else {
		install(&tag, &triple, &dir, &target)!
	}
	absolute := os.real_path(target)
	ensure_gitignore_entry(root)!
	if args.no_cargo_config {
		eprintln('Skipping ~/.cargo/config.toml update. Set ${env_var}=${absolute} yourself.')
	} else {
		home := os.getenv_opt('HOME') or { os.getenv('USERPROFILE') }
		update_cargo_config(home, &absolute)!
	}
	eprintln('\nDone. ${env_var} -> ${absolute}')
	return absolute
}

pub fn parse_args(args &[]string) !SetupWebrtcArgs {
	mut force := false
	mut skip := false
	mut triple := ?string(none)
	mut i := 0
	for i < args.len {
		arg := (*args)[i].clone()
		match arg {
			'--force' { force = true }
			'--no-cargo-config' { skip = true }
			'--triple' {
				i++
				if i >= args.len { return error('--triple requires a value') }
				triple = (*args)[i].clone()
			}
			else {
				if !arg.starts_with('--triple=') { return error('unknown argument: ${arg}') }
				triple = arg.all_after('=')
			}
		}
		i++
	}
	if triple != none {
		if triple.starts_with('-') { return error('--triple requires a value') }
		validate_component(&triple)!
	}
	return SetupWebrtcArgs{ force: force, no_cargo_config: skip, triple: triple }
}
