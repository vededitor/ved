module agentregistrystore

import json2
import encoding.utf8
import os
import sync.arc

pub fn parse_registry(bytes &[]u8) !RegistryIndex {
	text := bytes.bytestr()
	if !utf8.validate_str(text) { return error('registry JSON is not valid UTF-8') }
	return json2.decode[RegistryIndex](text, strict: true)!
}

pub fn fetch_registry_index(http arc.Arc[HttpClient], mut host Host) !RegistryFetchResult {
	response := fetch_url_body(http, &registry_url, registry_fetch_timeout_ms, mut host) or {
		return error('fetching ACP registry: ${err.msg()}')
	}
	if response.status >= 400 && response.status < 500 {
		text := lossy_utf8(&response.body)
		return error('registry status error ${response.status}, response: ${quoted_debug(&text)}')
	}
	index := parse_registry(&response.body) or { return error('parsing ACP registry: ${err.msg()}') }
	return RegistryFetchResult{index: index, raw_body: response.body}
}

pub fn build_registry_agents(fs arc.Arc[Fs], http arc.Arc[HttpClient], index RegistryIndex,
	raw_body []u8, update_cache bool, test_mode bool, mut host Host) ![]RegistryAgent {
	cache_dir := registry_cache_dir(mut host)!
	host.create_dir(fs.get(), &cache_dir)!
	cache_path := os.join_path(cache_dir, 'registry.json')
	if update_cache { host.write(fs.get(), &cache_path, &raw_body)! }
	icons_dir := os.join_path(cache_dir, 'icons')
	if update_cache { host.create_dir(fs.get(), &icons_dir)! }
	keys := current_platform_keys(test_mode, mut host)!
	icons := resolve_icon_paths(&index.agents, &icons_dir, update_cache, fs.clone(), http.clone(), mut host)
	mut result := []RegistryAgent{}
	for i, entry in index.agents {
		metadata := RegistryAgentMetadata{
			id: entry.id.clone()
			name: entry.name.clone()
			description: entry.description.clone()
			version: entry.version.clone()
			repository: optional_text(if value := entry.repository { value.clone() } else { none })
			website: optional_text(if value := entry.website { value.clone() } else { none })
			license_url: optional_text(if value := entry.license_url { value.clone() } else { none })
			icon_path: optional_text(if value := icons[i].value { value.clone() } else { none })
		}
		mut binary := ?RegistryBinaryAgent(none)
		if configurations := entry.distribution.binary {
			if configurations.len > 0 {
				mut targets := map[string]RegistryTargetConfig{}
				for platform, target in configurations {
					targets[platform] = RegistryTargetConfig{
						archive: target.archive.clone()
						cmd: target.cmd.clone()
						args: target.args.clone()
						sha256: if value := target.sha256 { value.clone() } else { none }
						env: target.env.clone()
					}
				}
				mut supported := false
				for key in keys { if key in targets { supported = true; break } }
				binary = RegistryBinaryAgent{metadata_value: metadata.clone(), targets: targets, supported: supported}
			}
		}
		mut npx := ?RegistryNpxAgent(none)
		if distribution := entry.distribution.npx {
			npx = RegistryNpxAgent{metadata_value: metadata.clone(), package: distribution.package.clone(),
				args: distribution.args.clone(), env: distribution.env.clone()}
		}
		if native := binary {
			if fallback := npx {
				if native.supported { result << RegistryAgent(native) }
				else { result << RegistryAgent(fallback) }
			} else { result << RegistryAgent(native) }
		} else if fallback := npx { result << RegistryAgent(fallback) }
	}
	return result
}

pub struct OptionalPath { pub: value ?string }

// Like join_all, create every independent future before awaiting the batch.
// Executor completions carry their original indices; completion order cannot
// attach an icon to a different registry entry.
pub fn resolve_icon_paths(entries &[]RegistryEntry, icons_dir &string, update_cache bool,
	fs arc.Arc[Fs], http arc.Arc[HttpClient], mut host Host) []OptionalPath {
	mut jobs := []IconJob{cap: entries.len}
	for index, entry in entries {
		jobs << IconJob{index: index, entry: entry.clone(), icons_dir: icons_dir.clone(),
			update_cache: update_cache, fs: fs.clone(), http: http.clone()}
	}
	mut result := []OptionalPath{len: entries.len}
	completed := host.join_icon_jobs(jobs) or { host.log(.error, err.msg()); return result }
	mut seen := []bool{len: entries.len}
	for item in completed {
		if item.index < 0 || item.index >= result.len || seen[item.index] {
			host.log(.error, 'invalid executor result for registry icon ${item.index}')
			continue
		}
		seen[item.index] = true
		if message := item.error_text { if !item.error_logged { host.log(.error, message) } }
		else { result[item.index] = OptionalPath{value: item.path} }
	}
	for index, present in seen {
		if !present { host.log(.error, 'missing executor result for registry icon ${index}') }
	}
	return result
}

pub fn run_icon_job(job IconJob, mut host Host) IconResult {
	// Keep the borrowed entry and directory backed by the intact job while the
	// worker owns its service handles. Only the Arc owners are cloned.
	resolved := resolve_icon_path(&job.entry, &job.icons_dir, job.update_cache, job.fs.clone(),
		job.http.clone(), mut host) or {
		host.log(.error, err.msg())
		return IconResult{index: job.index, error_text: err.msg(), error_logged: true}
	}
	return IconResult{index: job.index, path: resolved.value}
}

pub fn resolve_icon_path(entry &RegistryEntry, icons_dir &string, update_cache bool,
	fs arc.Arc[Fs], http arc.Arc[HttpClient], mut host Host) !OptionalPath {
	url := resolve_icon_url(entry) or { return OptionalPath{} }
	icon_path := os.join_path(*icons_dir, '${entry.id}.svg')
	if update_cache && !host.is_file(fs.get(), &icon_path)! {
		download_icon(fs.clone(), http, &url, entry, mut host) or {
			host.log(.warn, 'Failed to download ACP registry icon for ${entry.id}: ${err.msg()}')
		}
	}
	if host.is_file(fs.get(), &icon_path)! { return OptionalPath{value: icon_path} }
	return OptionalPath{}
}

pub fn download_icon(fs arc.Arc[Fs], http arc.Arc[HttpClient], url &string,
	entry &RegistryEntry, mut host Host) ! {
	response := fetch_url_body(http, url, registry_icon_fetch_timeout_ms, mut host) or {
		return error('fetching icon for ${entry.id}: ${err.msg()}')
	}
	if response.status >= 400 && response.status < 500 {
		text := lossy_utf8(&response.body)
		return error('icon status error ${response.status}, response: ${quoted_debug(&text)}')
	}
	cache_dir := registry_cache_dir(mut host)!
	path := os.join_path(cache_dir, 'icons', '${entry.id}.svg')
	host.write(fs.get(), &path, &response.body)!
}

pub fn fetch_url_body(http arc.Arc[HttpClient], url &string, timeout_ms i64,
	mut host Host) !HttpBody {
	deadline := host.now_ms() + timeout_ms
	response := host.get(http.get(), url, true, deadline) or {
		if host.now_ms() >= deadline { return timeout_error(url, timeout_ms) }
		return error('requesting ${*url}: ${err.msg()}')
	}
	if host.now_ms() >= deadline { return timeout_error(url, timeout_ms) }
	status := response.status
	body := host.read_body(response, deadline) or {
		if host.now_ms() >= deadline { return timeout_error(url, timeout_ms) }
		return error('reading response from ${*url}: ${err.msg()}')
	}
	if host.now_ms() >= deadline { return timeout_error(url, timeout_ms) }
	return HttpBody{status: status, body: body}
}

fn timeout_error(url &string, timeout_ms i64) IError {
	return error('timed out after ${timeout_ms / 1000}s while fetching ${*url}')
}

pub fn resolve_icon_url(entry &RegistryEntry) ?string {
	icon := entry.icon or { return none }
	if icon.starts_with('https://') || icon.starts_with('http://') { return icon.clone() }
	mut relative := icon.clone()
	for relative.starts_with('./') { relative = relative[2..].clone() }
	return 'https://raw.githubusercontent.com/agentclientprotocol/registry/main/${entry.id}/${relative}'
}

/// Registry platform keys for the current host, in order of preference.
pub fn current_platform_keys(test_mode bool, mut host Host) ![]string {
	// The probe spawns a process and reads the real filesystem, which the
	// deterministic test scheduler can't drive, so tests assume glibc.
	platform := host.platform()!
	prefers_musl := if platform.os == 'linux' && !test_mode { host.is_musl()! } else { false }
	return platform_keys(&platform.os, &platform.arch, prefers_musl)
}

pub fn platform_keys(operating_system &string, arch &string, prefers_musl bool) []string {
	if *arch != 'aarch64' && *arch != 'x86_64' { return []string{} }
	match *operating_system {
		'macos' { return ['darwin-${*arch}'] }
		'windows' { return ['windows-${*arch}'] }
		'linux' {
			// Not every agent publishes a musl build, and the glibc one may still
			// run through a compatibility layer, so keep it as a fallback.
			if prefers_musl { return ['linux-${*arch}-musl', 'linux-${*arch}'] }
			return ['linux-${*arch}']
		}
		else { return []string{} }
	}
}

pub fn registry_cache_dir(mut host Host) !string {
	base := host.external_agents_dir()!
	return os.join_path(base, 'registry')
}

pub fn registry_cache_path(mut host Host) !string {
	base := registry_cache_dir(mut host)!
	return os.join_path(base, 'registry.json')
}

// Rust String::from_utf8_lossy replaces each maximal invalid sequence once.
fn lossy_utf8(bytes &[]u8) string {
	mut result := []u8{cap: bytes.len}
	mut index := 0
	for index < bytes.len {
		first := (*bytes)[index]
		if first < 0x80 { result << first; index++; continue }
		length := if first >= 0xc2 && first <= 0xdf { 2 } else if first >= 0xe0 && first <= 0xef { 3 }
			else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		if length == 0 { result << [u8(0xef), 0xbf, 0xbd]; index++; continue }
		mut valid := 1
		for valid < length && index + valid < bytes.len {
			byte := (*bytes)[index + valid]
			if byte < 0x80 || byte > 0xbf { break }
			if valid == 1 && ((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte >= 0xa0)
				|| (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte > 0x8f)) { break }
			valid++
		}
		if valid == length { for offset in 0 .. length { result << (*bytes)[index + offset] } }
		else { result << [u8(0xef), 0xbf, 0xbd] }
		index += valid
	}
	return result.bytestr()
}
