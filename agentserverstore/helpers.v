// SPDX-License-Identifier: GPL-3.0-or-later
module agentserverstore

import crypto.sha256
import encoding.utf8

pub fn (command &AgentServerCommand) debug(host &Host) !string {
	path := host.call(&Call{ op: .debug_path, path: command.path.clone() })!.text.clone()
	mut args := []string{}
	for arg in command.args { args << rust_debug_string(host, &arg)! }
	mut environment := 'None'.to_owned()
	if command.has_env {
		mut entries := []string{}
		for key, value in command.env {
			redact := host.call(&Call{ op: .should_redact, text: key.clone() })!.flag
			shown := if redact { '[REDACTED]'.to_owned() } else { value.clone() }
			entries << '(' + rust_debug_string(host, &key)! + ', ' + rust_debug_string(host, &shown)! + ')'
		}
		environment = 'Some([' + entries.join(', ') + '])'
	}
	return 'AgentServerCommand { path: ${path}, args: [' + args.join(', ') + '], env: ${environment} }'
}

fn rust_debug_string(host &Host, text &string) !string {
	return host.call(&Call{ op: .debug_string, text: text.clone() })!.text.clone()
}

fn rust_debug_path(host &Host, path &string) string {
	// Native Path::Debug is infallible. A missing formatting dependency must be
	// explicit rather than silently replacing quoted paths with pointer text.
	reply := host.call(&Call{ op: .debug_path, path: path.clone() }) or { panic(err) }
	return reply.text.clone()
}

// The Rust percent decoder leaves malformed percent triplets untouched. Valid
// triplets decode bytes, and malformed UTF-8 is rejected rather than replaced.
pub fn decode_path_segment(segment &string) !string {
	mut bytes := []u8{}
	mut i := 0
	for i < segment.len {
		if (*segment)[i] == `%` && i + 2 < segment.len {
			a := hex_digit((*segment)[i + 1])
			b := hex_digit((*segment)[i + 2])
			if a >= 0 && b >= 0 {
				bytes << u8(a * 16 + b)
				i += 3
				continue
			}
		}
		bytes << (*segment)[i]
		i++
	}
	decoded := bytes.bytestr()
	if !utf8.validate_str(decoded.clone()) { return error('file name is not valid UTF-8') }
	return decoded
}

fn hex_digit(value u8) int {
	if value >= `0` && value <= `9` { return int(value - `0`) }
	if value >= `a` && value <= `f` { return int(value - `a`) + 10 }
	if value >= `A` && value <= `F` { return int(value - `A`) + 10 }
	return -1
}

pub fn raw_binary_file_name(path &string) !string {
	segments := path.split('/')
	if segments.len == 0 || segments.last().len == 0 { return error('URL has no file name') }
	name := decode_path_segment(&segments[segments.len - 1])!
	if name.len == 0 || name == '.' || name == '..' || name.contains('/') || name.contains('\\') || name.contains('\x00') {
		return error('invalid binary file name: ${name}')
	}
	return name
}

// Installer formats and unsupported compression formats must not be mistaken
// for executable raw binaries: that would leave an unusable installation.
// BEGIN agent_server_store comment L968
// The archive URL points directly at an executable, per the ACP registry
// END agent_server_store comment
// BEGIN agent_server_store comment L969
// schema: "URL to download archive (.zip, .tar.gz, .tgz, .tar.bz2, .tbz2,
// END agent_server_store comment
// BEGIN agent_server_store comment L970
// or raw binary)".
// END agent_server_store comment
// BEGIN agent_server_store comment L978
// Installer formats explicitly rejected by the registry schema.
// END agent_server_store comment
// BEGIN agent_server_store comment L985
// Archive formats we cannot extract; treating them as raw binaries
// END agent_server_store comment
// BEGIN agent_server_store comment L986
// would produce a broken install.
// END agent_server_store comment
pub fn registry_archive_kind_for_url(host &Host, url &string) !RegistryArchiveKind {
	mut path := url.clone()
	core := host.core.get()
	if parsed := core.api.parse_url(core.id, url) { path = parsed.path.clone() }
	// Rust's Unicode lowercase expands U+0130 to i plus combining dot; V's
	// scalar lowercase cannot express that expansion. Preserve it before the
	// ASCII suffix checks, including when URL parsing falls back to raw text.
	lower := path.replace('\u0130', 'i\u0307').to_lower()
	if lower.ends_with('.zip') { return RegistryArchiveKind{ kind: .zip } }
	if lower.ends_with('.tar.gz') || lower.ends_with('.tgz') {
		return RegistryArchiveKind{ kind: .tar_gz }
	}
	if lower.ends_with('.tar.bz2') || lower.ends_with('.tbz2') {
		return RegistryArchiveKind{ kind: .tar_bz2 }
	}
	for suffix in ['.dmg', '.pkg', '.deb', '.rpm', '.msi', '.appimage', '.tar.xz', '.txz', '.tar',
		'.gz', '.bz2', '.xz', '.7z'] {
		if lower.ends_with(suffix) {
			return error('unsupported archive type ${suffix} in URL: ${*url}')
		}
	}
	name := raw_binary_file_name(&path) or { return error('determining binary file name from URL: ${*url}: ${err}') }
	return RegistryArchiveKind{ kind: .raw_binary, file_name: name }
}

pub fn github_release_archive_from_url(host &Host, url &string) ?GithubReleaseArchive {
	core := host.core.get()
	parsed := core.api.parse_url(core.id, url) or { return none }
	if parsed.scheme != 'https' || parsed.host != 'github.com' || !parsed.has_path_segments {
		return none
	}
	path := parsed.path.clone()
	// Remove exactly the root slash; empty segments after it are significant.
	segments := if path.starts_with('/') { path[1..].split('/') } else { path.split('/') }
	if segments.len < 6 || segments[2] != 'releases' || segments[3] != 'download' { return none }
	tag := decode_path_segment(&segments[4]) or { return none }
	mut assets := []string{}
	for segment in segments[5..] { assets << decode_path_segment(&segment) or { return none } }
	return GithubReleaseArchive{ repo_name_with_owner: '${segments[0]}/${segments[1]}', tag: tag, asset_name: assets.join('/') }
}

// A missing release, matching asset, or digest means no published checksum.
// BEGIN agent_server_store comment L1076
// The checksum that GitHub published for a release archive, if it published one.
// END agent_server_store comment
pub fn github_release_asset_sha256(host &Host, http &Native, url &string) OptionalString {
	archive := github_release_archive_from_url(host, url) or { return OptionalString{} }
	reply := host.call(&Call{ op: .github_release, resource: http.id(), text: archive.repo_name_with_owner.clone(), second_text: archive.tag.clone() }) or { return OptionalString{} }
	for asset in reply.assets {
		if asset.name == archive.asset_name {
			if !asset.digest.present { return OptionalString{} }
			value := if asset.digest.value.starts_with('sha256:') {
				asset.digest.value[7..].clone()
			} else {
				asset.digest.value.clone()
			}
			return some_string(value)
		}
	}
	return OptionalString{}
}

pub fn sanitize_path_component(input &string) string {
	mut output := []u8{}
	for character in input.runes() {
		if (character >= `a` && character <= `z`) || (character >= `A` && character <= `Z`) || (character >= `0` && character <= `9`) || character == `.` || character == `_` || character == `-` {
			output << u8(character)
		} else {
			output << `-`
		}
	}
	return if output.len == 0 { 'unknown'.to_owned() } else { output.bytestr() }
}

// BEGIN agent_server_store comment L1141
// The `v_` prefix here must stay in sync with `versioned_archive_cache_dir`,
// END agent_server_store comment
// BEGIN agent_server_store comment L1142
// so we only ever remove directories that we created ourselves.
// END agent_server_store comment
pub fn versioned_archive_cache_dir(host &Host, base_dir &string, version &OptionalString, url &string, checksum &OptionalString) string {
	value := if version.present { version.value.clone() } else { ''.to_owned() }
	sanitized := sanitize_path_component(&value)
	version_hash := sha256.hexhash(value.clone())
	mut archive_input := url.clone()
	if checksum.present { archive_input += '\x00sha256:' + checksum.value.to_lower_ascii() }
	archive_hash := sha256.hexhash(archive_input)
	return path_join(host, [base_dir.clone(),
		'v_${sanitized}_${version_hash[..16]}_${archive_hash[..16]}'])
}

pub fn file_name(host &Host, path &string) OptionalString {
	core := host.core.get()
	return core.api.path_file_name(core.id, path)
}

fn path_with_file_name(host &Host, path &string, name &string) !string {
	if !file_name(host, path).present {
		return error('${rust_debug_path(host, path)} has no directory name')
	}
	core := host.core.get()
	return core.api.path_with_file_name(core.id, path, name)
}

fn parent_path(host &Host, path &string) !string {
	core := host.core.get()
	parent := core.api.path_parent(core.id, path)
	if !parent.present { return error('${rust_debug_path(host, path)} has no parent directory') }
	return parent.value.clone()
}

pub fn path_join(host &Host, parts []string) string {
	core := host.core.get()
	return core.api.path_join(core.id, &parts)
}

pub fn installation_lease_path(host &Host, version_dir &string) !string {
	name := file_name(host, version_dir)
	if !name.present { return error('${rust_debug_path(host, version_dir)} has no directory name') }
	lease_name := name.value + installation_lease_file_suffix
	return path_with_file_name(host, version_dir, &lease_name)
}

pub fn leased_version_dir(host &Host, lease_path &string) OptionalString {
	name := file_name(host, lease_path)
	if !name.present || !utf8.validate_str(name.value.clone()) || !name.value.ends_with(installation_lease_file_suffix) {
		return OptionalString{}
	}
	stripped := name.value[..name.value.len - installation_lease_file_suffix.len].clone()
	path := path_with_file_name(host, lease_path, &stripped) or { return OptionalString{} }
	return some_string(path)
}

// Keep retired_ distinct from v_: interruption must never leave a partially
// deleted directory whose name still advertises a usable installed version.
// BEGIN agent_server_store comment L1151
// A stale version is renamed with this prefix before it is deleted, so that a version
// END agent_server_store comment
// BEGIN agent_server_store comment L1152
// is never left half-deleted under a name that still looks installed.
// END agent_server_store comment
pub fn retired_archive_cache_dir(host &Host, version_dir &string) !string {
	name := file_name(host, version_dir)
	if !name.present { return error('${rust_debug_path(host, version_dir)} has no directory name') }
	retired := retired_archive_cache_dir_prefix + name.value
	return path_with_file_name(host, version_dir, &retired)
}

// semver::Version accepts exactly three decimal u64 components; prerelease
// numeric identifiers cannot have leading zeroes, but build identifiers may.
pub fn valid_semver(version &string) bool {
	if version.len == 0 { return false }
	mut core := version.clone()
	if at := core.index('+') {
		build := core[at + 1..].clone()
		if !valid_semver_identifiers(&build, false) { return false }
		core = core[..at].clone()
	}
	if at := core.index('-') {
		pre := core[at + 1..].clone()
		if !valid_semver_identifiers(&pre, true) { return false }
		core = core[..at].clone()
	}
	components := core.split('.')
	if components.len != 3 { return false }
	for component in components {
		if component.len == 0 || (component.len > 1 && component[0] == `0`) { return false }
		mut value := u64(0)
		for character in component {
			if character < `0` || character > `9` { return false }
			digit := u64(character - `0`)
			if value > (u64(0xffffffffffffffff) - digit) / 10 { return false }
			value = value * 10 + digit
		}
	}
	return true
}

fn valid_semver_identifiers(value &string, prerelease bool) bool {
	for part in value.split('.') {
		if part.len == 0 { return false }
		mut numeric := true
		for character in part {
			if character >= `0` && character <= `9` { continue }
			numeric = false
			if !((character >= `a` && character <= `z`) || (character >= `A` && character <= `Z`) || character == `-`) {
				return false
			}
		}
		if prerelease && numeric && part.len > 1 && part[0] == `0` { return false }
	}
	return true
}

// A ceiling lets npm honor min-release-age. The whitespace in the hyphen range
// also keeps Windows npm.cmd from interpreting an unquoted '<' as redirection.
// BEGIN agent_server_store comment L1782
// People are using min-release-age more frequently. Which means a fresh registry will likely have
// END agent_server_store comment
// BEGIN agent_server_store comment L1783
// new package versions than the user can install.
// END agent_server_store comment
// BEGIN agent_server_store comment L1784
// We set the version to now be a ceiling and not an exact pin instead. This allows npm to resolve
// END agent_server_store comment
// BEGIN agent_server_store comment L1785
// the latest version it can find that satisfies the constraint. npm seems to check regularly enough
// END agent_server_store comment
// BEGIN agent_server_store comment L1786
// that new versions are available. This does have a few downsides:
// END agent_server_store comment
// BEGIN agent_server_store comment L1787
// - The user might have an older cached version of the package that satisfies the constraint, until
// END agent_server_store comment
// BEGIN agent_server_store comment L1788
//   npm checks for updates again.
// END agent_server_store comment
// BEGIN agent_server_store comment L1789
// - The registry args/env may not be valid for the resolved version.
// END agent_server_store comment
// BEGIN agent_server_store comment L1790
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1791
// This is a best-effort attempt to install a version that works without overriding the user's
// END agent_server_store comment
// BEGIN agent_server_store comment L1792
// security settings, as the args don't change often. The registry will need to support this better
// END agent_server_store comment
// BEGIN agent_server_store comment L1793
// at some point, but until then, this is a best-effort workaround that hopefully solves the issue
// END agent_server_store comment
// BEGIN agent_server_store comment L1794
// for most users.
// END agent_server_store comment
// BEGIN agent_server_store comment L1795
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1796
// We use npm's hyphen-range syntax (`0.0.0 - <version>`, equivalent to `<=<version>`) instead of
// END agent_server_store comment
// BEGIN agent_server_store comment L1797
// the more compact `<=<version>` form because on Windows, `npm` is `npm.cmd` (a batch file run by
// END agent_server_store comment
// BEGIN agent_server_store comment L1798
// cmd.exe), and the quotes our shell builder emits are PowerShell string-literal syntax that PS
// END agent_server_store comment
// BEGIN agent_server_store comment L1799
// strips during parsing. PS only re-adds CRT-style transport quotes around native command args
// END agent_server_store comment
// BEGIN agent_server_store comment L1800
// containing whitespace, so `package@<=0.25.3` reaches cmd.exe bare and the unquoted `<` is
// END agent_server_store comment
// BEGIN agent_server_store comment L1801
// interpreted as input redirection. See zed-industries/zed#55921.
// END agent_server_store comment
pub fn bounded_npm_package_spec(spec &string) NpmPackageSpec {
	index := spec.last_index('@') or { return NpmPackageSpec{ package_name: spec.clone(), package_spec: spec.clone() } }
	if index == 0 {
		return NpmPackageSpec{ package_name: spec.clone(), package_spec: spec.clone() }
	}
	name := (*spec)[..index].clone()
	version := (*spec)[index + 1..].clone()
	if !valid_semver(&version) {
		return NpmPackageSpec{ package_name: name, package_spec: spec.clone() }
	}
	return NpmPackageSpec{ package_name: name.clone(), package_spec: '${name}@0.0.0 - ${version}' }
}

// BEGIN agent_server_store comment L261
// Unmaintained
// END agent_server_store comment
// BEGIN agent_server_store comment L262
// ("qqcode", ""),
// END agent_server_store comment
pub fn extension_registry_id(name &string) OptionalString {
	return match *name {
		'opencode', 'mistral-vibe', 'auggie', 'stakpak', 'corust-agent', 'factory-droid' {
			some_string(name.clone())
		}
		'codebuddy' { some_string('codebuddy-code') }
		'autohand-acp' { some_string('autohand') }
		// qqcode is unmaintained and deliberately has no replacement mapping.
		else { OptionalString{} }
	}
}

pub fn (settings &AllAgentServersSettings) has_registry_agents() bool {
	for _, value in settings.values { if value.source == .registry { return true } }
	return false
}

pub fn (settings &AllAgentServersSettings) deref() map[string]CustomAgentServerSettings {
	return settings.values.clone()
}

// The capture-free callback is the exclusive-borrow scope and cannot retain
// this map. A raw returned pointer could otherwise outlive the settings owner.
pub fn (mut settings AllAgentServersSettings) deref_mut(update fn (mut map[string]CustomAgentServerSettings)) {
	update(mut settings.values)
}

pub fn (settings &CustomAgentServerSettings) command() ?AgentServerCommand {
	if settings.source == .custom { return settings.custom_command.clone() }
	return none
}

// BEGIN agent_server_store comment L1884
// The default mode to use for this agent.
// END agent_server_store comment
// BEGIN agent_server_store comment L1885
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1886
// Note: Not all agents support modes.
// END agent_server_store comment
// BEGIN agent_server_store comment L1887
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1888
// Default: None
// END agent_server_store comment
// BEGIN agent_server_store comment L1908
// The default mode to use for this agent.
// END agent_server_store comment
// BEGIN agent_server_store comment L1909
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1910
// Note: Not all agents support modes.
// END agent_server_store comment
// BEGIN agent_server_store comment L1911
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1912
// Default: None
// END agent_server_store comment
pub fn (settings &CustomAgentServerSettings) default_mode() OptionalString {
	return settings.mode.clone()
}

pub fn (settings &CustomAgentServerSettings) default_config_option(id &string) ?ConfigOptionValue {
	if value := settings.config_options[*id] { return value.clone() }
	return none
}

// BEGIN agent_server_store comment L1890
// Default values for session config options.
// END agent_server_store comment
// BEGIN agent_server_store comment L1891
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1892
// This is a map from config option ID to the default value for that option.
// END agent_server_store comment
// BEGIN agent_server_store comment L1893
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1894
// Default: {}
// END agent_server_store comment
// BEGIN agent_server_store comment L1914
// Default values for session config options.
// END agent_server_store comment
// BEGIN agent_server_store comment L1915
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1916
// This is a map from config option ID to the default value for that option.
// END agent_server_store comment
// BEGIN agent_server_store comment L1917
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1918
// Default: {}
// END agent_server_store comment
pub fn (settings &CustomAgentServerSettings) default_config_options() map[string]ConfigOptionValue {
	return settings.config_options.clone()
}

// BEGIN agent_server_store comment L1896
// Favorited values for session config options.
// END agent_server_store comment
// BEGIN agent_server_store comment L1897
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1898
// This is a map from config option ID to a list of favorited value IDs.
// END agent_server_store comment
// BEGIN agent_server_store comment L1899
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1900
// Default: {}
// END agent_server_store comment
// BEGIN agent_server_store comment L1920
// Favorited values for session config options.
// END agent_server_store comment
// BEGIN agent_server_store comment L1921
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1922
// This is a map from config option ID to a list of favorited value IDs.
// END agent_server_store comment
// BEGIN agent_server_store comment L1923
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1924
// Default: {}
// END agent_server_store comment
pub fn (settings &CustomAgentServerSettings) favorite_config_option_values(id &string) ?[]string {
	if values := settings.favorite_values[*id] { return values.clone() }
	return none
}

pub fn settings_from_content(host &Host, entries []SettingsEntry) !AllAgentServersSettings {
	mut settings := AllAgentServersSettings{}
	for entry in entries {
		mapped := extension_registry_id(&entry.name)
		name := if mapped.present { mapped.value.clone() } else { entry.name.clone() }
		settings.values[name] = convert_settings(host, &entry.settings)!
	}
	return settings
}

pub fn convert_settings(host &Host, settings &CustomAgentServerSettings) !CustomAgentServerSettings {
	if settings.source == .registry { return settings.clone() }
	mut command := settings.custom_command.clone()
	command.path = host.call(&Call{ op: .expand_tilde, path: command.path.clone() })!.text.clone()
	command.has_env = true
	return CustomAgentServerSettings{ source: .custom, custom_command: command, mode: settings.mode.clone(), config_options: settings.config_options.clone(), favorite_values: settings.favorite_values.clone() }
}
