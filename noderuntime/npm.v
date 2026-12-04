module noderuntime

import json2
import encoding.utf8

fn lossy_utf8(bytes &[]u8) string { return bytes.bytestr().runes().string() }
fn unicode_trim(text &string) string {
	runes := text.runes()
	mut first := 0; mut last := runes.len
	for first < last && utf8.is_space(runes[first]) { first++ }
	for last > first && utf8.is_space(runes[last - 1]) { last-- }
	return runes[first..last].string()
}

pub fn deserialize_npm_info_time(value &json2.Any) !map[string]string {
	if value !is map[string]json2.Any { return error('npm time must be an object') }
	mut result := map[string]string{}
	for key, entry in value { if entry is string { result[key] = entry.clone() } }
	return result
}

pub fn deserialize_npm_info_from_response(data &[]u8) !NpmInfo {
	mut value := json2.decode[json2.Any](data.bytestr())!
	if value is []json2.Any {
		if value.len == 1 { value = value[0] }
	}
	if value !is map[string]json2.Any { return error('npm info must be an object or a one-element object array') }
	object := value as map[string]json2.Any
	versions_value := object['versions'] or { return error('npm info missing versions') }
	if versions_value !is []json2.Any { return error('npm info versions must be an array') }
	mut versions := []Version{}
	for entry in versions_value {
		if entry !is string { return error('npm version must be a string') }
		versions << parse_version(&entry)!
	}
	mut latest := ?Version(none)
	if tags := object['dist-tags'] {
		if tags !is map[string]json2.Any { return error('npm dist-tags must be an object') }
		if tag := tags['latest'] {
			if tag is string { latest = parse_version(&tag)! }
			else if tag !is json2.Null { return error('npm latest dist-tag must be a version string or null') }
		}
	}
	mut times := map[string]string{}
	if time_value := object['time'] { times = deserialize_npm_info_time(&time_value)! }
	return NpmInfo{latest: latest, versions: versions, time: times}
}

pub fn npm_config_before(instance &RuntimeInstance, proxy ?&ProxyUrl, mut host Host) !OptionalString {
	args := ['list', '--json']
	command := 'config'
	output := instance.run_npm_subcommand(none, proxy, &command, &args, mut host)!
	value := json2.decode[json2.Any](output.stdout.bytestr())!
	if value !is map[string]json2.Any { return error('npm config must be an object') }
	if before := value['before'] {
		if before is string {
			if unicode_trim(&before) != '' && before != 'null' { return OptionalString{value: before.clone()} }
		} else if before !is json2.Null { return error('npm before config must be a string or null') }
	}
	return OptionalString{}
}

pub fn npm_version_was_published_before(version &Version, times &map[string]string, before &Timestamp, mut host Host) !bool {
	published := times[version.str()] or { return false }
	timestamp := host.parse_rfc3339(&published) or { return error('parsing npm release timestamp for version ${version}: ${err}') }
	return timestamp.before_or_equal(before)
}

pub fn is_allowed_npm_version_before(version &Version, latest ?&Version, times &map[string]string, before &Timestamp, allow_prereleases bool, mut host Host) !bool {
	if !allow_prereleases && version.pre != '' { return false }
	if ceiling := latest { if version.compare(ceiling) > 0 { return false } }
	return npm_version_was_published_before(version, times, before, mut host)
}

fn clone_latest(info &NpmInfo) ?Version { if latest := info.latest { return latest.clone() }; return none }
pub fn select_npm_package_version(name &string, info NpmInfo, before ?&string, requirement ?&VersionRequirement, mut host Host) !Version {
	mut versions := info.versions.clone()
	mut latest := clone_latest(&info)
	if required := requirement {
		mut matching := []Version{}
		for version in versions { if required.accepts(&version) { matching << version.clone() } }
		versions = matching.clone()
		versions.sort_with_compare(fn (a &Version, b &Version) int { return a.compare(b) })
		if current := clone_latest(&info) { if !required.accepts(&current) { latest = none } }
	}
	if cutoff := before {
		if info.time.len > 0 {
			timestamp := host.parse_rfc3339(cutoff) or { return error('parsing npm before config timestamp "${*cutoff}": ${err}') }
			if current := clone_optional_version(&latest) { if npm_version_was_published_before(&current, &info.time, &timestamp, mut host)! { return current } }
			for i := versions.len - 1; i >= 0; i-- {
				version := versions[i].clone()
				if is_allowed_npm_version_before(&version, &latest, &info.time, &timestamp, requirement != none, mut host)! { return versions[i].clone() }
			}
			return error('no version found for npm package ${*name} before ${*cutoff}')
		}
	}
	if current := clone_optional_version(&latest) { return current }
	if versions.len > 0 { return versions.pop() }
	return error('no version found for npm package ${*name}')
}
fn clone_optional_version(value ?&Version) ?Version { if version := value { return version.clone() }; return none }

pub fn read_package_installed_version(node_modules string, name &string, mut host Host) !OptionalVersion {
	platform := host.platform()!
	package_directory := native_join(&node_modules, name, &platform)
	package_json := native_join(&package_directory, &literal_package_json, &platform)
	contents := host.read_file(&package_json) or {
		if err is FileError { if err.kind == .not_found { return OptionalVersion{} } }
		return err
	}
	value := json2.decode[json2.Any](contents)!
	if value !is map[string]json2.Any { return error('package.json must be an object') }
	version := value['version'] or { return error('package.json missing version') }
	if version !is string { return error('package.json version must be a string') }
	return OptionalVersion{value: parse_version(&version)!}
}

pub fn read_package_executable(node_modules string, name &string, mut host Host) !string {
	platform := host.platform()!
	directory := native_join(&node_modules, name, &platform)
	path := native_join(&directory, &literal_package_json, &platform)
	contents := host.read_file(&path) or { return error('opening ${path}: ${err}') }
	value := json2.decode[json2.Any](contents) or { return error('parsing ${path}: ${err}') }
	if value !is map[string]json2.Any { return error('parsing ${path}: package.json must be an object') }
	bin := value['bin'] or { return error('npm package ${*name} declares no executable') }
	mut relative := ''
	if bin is string { relative = bin.clone() }
	else if bin is map[string]json2.Any {
		mut bins := map[string]string{}
		for key, entry in bin {
			if entry !is string { return error('parsing ${path}: executable map values must be strings') }
			bins[key] = entry.clone()
		}
		parts := name.split('/')
		unscoped := parts.last()
		if bins.len == 1 { relative = bins.values()[0].clone() }
		else { relative = bins[unscoped] or { return error('npm package ${*name} declares no executable named ${unscoped}') } }
	} else if bin is json2.Null { return error('npm package ${*name} declares no executable') }
	else { return error('parsing ${path}: bin must be a string, string map, or null') }
	return native_join(&directory, &relative, &platform)
}

pub fn proxy_argument(proxy ?&ProxyUrl, mut host Host) !OptionalString {
	value := proxy or { return OptionalString{} }
	if value.host_is_domain && value.host.to_lower() == 'localhost' {
		address := '127.0.0.1'
		return OptionalString{value: host.proxy_with_ipv4(value, &address)!}
	}
	return OptionalString{value: value.serialized.clone()}
}

pub fn npm_command_directory(directory ?&string, runtime_directory &string, platform &Platform, mut host Host) !string {
	if explicit := directory { return explicit.clone() }
	working := native_join(runtime_directory, &literal_npm_work, platform)
	host.create_directory(&working, true) or { return error('creating npm working directory ${working}: ${err}') }
	return working
}

pub fn build_npm_command_args(entrypoint ?&string, prefix ?&string, cache &string, user_config ?&string, global_config ?&string, proxy ?&ProxyUrl, subcommand &string, args &[]string, mut host Host) ![]string {
	mut result := []string{}
	if entry := entrypoint { result << entry.clone() }
	if directory := prefix { result << '--prefix'; result << directory.clone() }
	result << subcommand.clone()
	result << '--cache=${*cache}'
	if config := user_config { result << '--userconfig'; result << config.clone() }
	if config := global_config { result << '--globalconfig'; result << config.clone() }
	proxy_value := proxy_argument(proxy, mut host)!
	if argument := proxy_value.value { result << '--proxy'; result << argument }
	result << args.clone()
	return result
}
