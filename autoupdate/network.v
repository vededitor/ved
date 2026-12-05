// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdate

import json2

// A request remains an owning future across individual body reads. Dropping it
// cancels its native response and releases the captured client.
pub struct AssetRequest implements Drop {
	client Handle @[required]
mut:
	url       string
	responses []HttpResponse
	body      []u8
	assets    []ReleaseAsset
	done      bool
}

fn new_asset_request(client &Handle, channel ReleaseChannel, version ?Version, asset string, os string, arch string, mut host Host) !AssetRequest {
	telemetry := host.telemetry(client)
	mut metrics_id := ?string(none)
	mut system_id := ?string(none)
	mut is_staff := ?bool(none)
	// The telemetry strings outlive the borrowed query and URL builder call.
	if telemetry.enabled {
		metrics_id = clone_string_option(telemetry.metrics_id)
		system_id = clone_string_option(telemetry.system_id)
		is_staff = telemetry.is_staff
	}
	mut version_name := 'latest'
	if specified := version { version_name = specified.release().str() }
	path := '/releases/${channel.dev_name()}/${version_name}/asset'
	url := host.build_cloud_url(client, path, &AssetQuery{ asset: &asset, os: &os, arch: &arch, metrics_id: metrics_id, system_id: system_id, is_staff: is_staff })!
	return AssetRequest{ client: client.clone(), url: url }
}

pub fn (mut request AssetRequest) step(mut host Host) !bool {
	if request.done { return true }
	if request.responses.len == 0 {
		request.responses << host.get(&request.client, request.url)!
		return false
	}
	chunk := host.read(&request.responses[0], 8192)!
	if chunk.len > 0 {
		request.body << chunk
		return false
	}
	text := request.body.bytestr()
	if !request.responses[0].is_success() { return error('failed to fetch release: ${text}') }
	asset := json2.decode_standard[ReleaseAsset](text, strict: true) or { return error('error deserializing release ${text}: ${err.msg()}') }
	reject_duplicate_release_fields(&text) or { return error('error deserializing release ${text}: ${err.msg()}') }
	request.assets << asset
	request.done = true
	return true
}

fn (mut request AssetRequest) take() !ReleaseAsset {
	if request.assets.len == 0 { return error('release request has not completed') }
	return request.assets.pop()
}

@[markused]
pub fn (mut request AssetRequest) drop() {
	request.responses = []HttpResponse{}
	request.client.drop()
	request.body = []u8{}
	request.assets = []ReleaseAsset{}
	request.url = ''
}

// serde-derived structs reject a repeated known field. JSON is already fully
// validated; this pass counts only root keys, including escaped spellings.
fn reject_duplicate_release_fields(text &string) ! {
	mut depth := 0
	mut expecting_key := false
	mut seen_version := false
	mut seen_url := false
	mut index := 0
	for index < text.len {
		byte := (*text)[index]
		if byte == `"` {
			start := index
			index++
			for index < text.len {
				if (*text)[index] == `\\` {
					index += 2
					continue
				}
				if (*text)[index] == `"` { break }
				index++
			}
			if depth == 1 && expecting_key {
				key := json2.decode_standard[string]((*text)[start..index + 1], strict: true)!
				if key == 'version' {
					if seen_version { return error('duplicate field version') }
					seen_version = true
				}
				if key == 'url' {
					if seen_url { return error('duplicate field url') }
					seen_url = true
				}
				expecting_key = false
			}
		} else if byte == `{` || byte == `[` {
			depth++
			if depth == 1 { expecting_key = true }
		} else if byte == `}` || byte == `]` {
			depth--
		} else if byte == `,` && depth == 1 {
			expecting_key = true
		}
		index++
	}
}

pub fn get_release_asset(updater &AutoUpdater, channel ReleaseChannel, version ?Version, asset string, os string, arch string, mut host Host) !ReleaseAsset {
	mut request := new_asset_request(&updater.client, channel, version, asset, os, arch, mut host)!
	defer { drop_owned(request) }
	for !request.step(mut host)! {
	}
	return request.take()!
}

pub struct DownloadTick implements IClone {
pub:
	done     bool
	progress []f32
}

pub struct DownloadTask implements Drop {
	client Handle @[required]
mut:
	target       string
	url          string
	files        []NativeFile
	responses    []HttpResponse
	total        ?u64
	downloaded   u64
	last_percent ?u8
	done         bool
}

pub fn new_download_task(target string, release &ReleaseAsset, client &Handle, mut host Host) !DownloadTask {
	file := host.create_file(target)!
	return DownloadTask{ client: client.clone(), target: target.clone(), url: release.url.clone(), files: [file] }
}

fn content_length(text string) ?u64 {
	value_text := if text.starts_with('+') { text[1..].clone() } else { text.clone() }
	number := decimal(value_text, true) or { return none }
	if number == 0 { return none }
	return number
}

pub fn (mut download DownloadTask) step(mut host Host) !DownloadTick {
	if download.done { return DownloadTick{ done: true } }
	if download.responses.len == 0 {
		response := host.get(&download.client, download.url)!
		if !response.is_success() {
			status_code := response.status
			drop_owned(response)
			return error('failed to download update: ${status_code}')
		}
		download.total = content_length(response.content_length)
		download.responses << response
		return DownloadTick{}
	}
	chunk := host.read(&download.responses[0], 8192)!
	if chunk.len > 0 {
		host.write(&download.files[0], &chunk)!
		download.downloaded += u64(chunk.len)
		if total := download.total {
			fraction := f32(download.downloaded) / f32(total)
			clamped := if fraction > 1.0 {
				f32(1.0)
			} else if fraction < 0.0 {
				f32(0.0)
			} else {
				fraction
			}
			percent := u8(clamped * 100.0)
			if download.last_percent == none || download.last_percent or { u8(0) } != percent {
				download.last_percent = percent
				return DownloadTick{ progress: [clamped] }
			}
		}
		return DownloadTick{}
	}
	host.flush(&download.files[0])!
	download.done = true
	host.log(.info, 'downloaded update. path:${download.target}')
	if download.total != none && (download.last_percent == none || download.last_percent or { u8(0) } != 100) {
		return DownloadTick{ done: true, progress: [f32(1.0)] }
	}
	return DownloadTick{ done: true }
}

@[markused]
pub fn (mut download DownloadTask) drop() {
	download.responses = []HttpResponse{}
	download.files = []NativeFile{}
	download.client.drop()
	download.target = ''
	download.url = ''
}

pub fn download_release(target string, release &ReleaseAsset, client &Handle, on_progress ProgressCallback, mut host Host) ! {
	if _ := download_release_borrowed(target, release, client, &on_progress, mut host) {
		drop_owned(on_progress)
	} else {
		drop_owned(on_progress)
		return err
	}
}

fn download_release_borrowed(target string, release &ReleaseAsset, client &Handle, on_progress &ProgressCallback, mut host Host) !bool {
	mut download := new_download_task(target, release, client, mut host)!
	defer { drop_owned(download) }
	for {
		tick := download.step(mut host)!
		for fraction in tick.progress { on_progress.report(fraction) }
		if tick.done { break }
	}
	return true
}

pub fn download_remote_server_binary(target string, release &ReleaseAsset, client &Handle, mut host Host) ! {
	config := host.config()
	temporary := host.temporary_file(config.remote_servers_dir.clone())!
	file := host.create_file(temporary.path_value.clone())!
	response := host.get(client, release.url)!
	if !response.is_success() {
		return error('failed to download remote server release: ${response.status}')
	}
	for {
		chunk := host.read(&response, 8192)!
		if chunk.len == 0 { break }
		host.write(&file, &chunk)!
	}
	host.rename(temporary.path_value.clone(), target)!
}

struct CacheEntry implements IClone {
	path     string
	modified Timestamp
}

pub fn cleanup_remote_server_cache(platform_dir string, keep string, limit int, mut host Host) ! {
	if limit == 0 { return }
	entries := host.read_dir(platform_dir)!
	now := host.now()
	mut candidates := []CacheEntry{}
	for entry in entries {
		if entry.error.len > 0 { return error(entry.error) }
		if path_extension(entry.path) != 'gz' { continue }
		mut modified := Timestamp{}
		if entry.path == keep {
			modified = now
		} else if metadata := host.metadata(entry.path) {
			modified = metadata.modified or { Timestamp{} }
		}
		candidates << CacheEntry{entry.path.clone(), modified}
	}
	if candidates.len <= limit { return }
	candidates.sort_with_compare(fn (a &CacheEntry, b &CacheEntry) int {
		comparison := a.modified.compare(b.modified)
		if comparison != 0 { return -comparison }
		return if a.path < b.path {
			-1
		} else if a.path > b.path {
			1
		} else {
			0
		}
	})
	for index, entry in candidates {
		if index < limit || entry.path == keep { continue }
		host.remove(entry.path, .file) or { host.log(.warning, 'Failed to remove old remote server archive ${entry.path}: ${err.msg()}') }
	}
}

// Owned remote downloads carry the callback's native context across deferral.
pub struct RemoteDownload implements Drop {
	entity   Handle         @[required]
	client   Handle         @[required]
	callback StatusCallback @[required]
mut:
	channel ReleaseChannel
	version ?Version
	os      string
	arch    string
}

pub fn download_remote_server_release(app &Application, channel ReleaseChannel, version ?Version, os string, arch string, set_status StatusCallback) !RemoteDownload {
	if app.updaters.len == 0 {
		drop_owned(set_status)
		return error('auto-update not initialized')
	}
	return RemoteDownload{ entity: app.updaters[0].entity.clone(), client: app.updaters[0].client.clone(), callback: set_status, channel: channel, version: version, os: os.clone(), arch: arch.clone() }
}

pub fn (task RemoteDownload) run(mut host Host) !string {
	defer { drop_owned(task) }
	return task.run_borrowed(mut host)!
}

fn (task &RemoteDownload) run_borrowed(mut host Host) !string {
	task.callback.report('Fetching remote server release')
	mut request := new_asset_request(&task.client, task.channel, clone_version_option(task.version), 'zed-remote-server', task.os, task.arch, mut host)!
	defer { drop_owned(request) }
	for !request.step(mut host)! {
	}
	release := request.take()!
	config := host.config()
	platform_dir := join_path(join_path(config.remote_servers_dir, task.channel.dev_name()), '${task.os}-${task.arch}')
	version_path := join_path(platform_dir.clone(), '${release.version}.gz')
	host.create_dir(platform_dir.clone(), true) or {}
	if _ := host.metadata(version_path.clone()) {
	} else {
		host.log(.info, 'downloading zed-remote-server ${task.os} ${task.arch} version ${release.version}')
		task.callback.report('Downloading remote server')
		download_remote_server_binary(version_path.clone(), &release, &task.client, mut host)!
	}
	cleanup_remote_server_cache(platform_dir.clone(), version_path.clone(), remote_server_cache_limit, mut host) or { host.log(.warning, 'Failed to clean up remote server cache in ${platform_dir}: ${err.msg()}') }
	return version_path
}

@[markused]
pub fn (mut task RemoteDownload) drop() {
	task.callback.drop()
	task.client.drop()
	task.entity.drop()
	task.version = none
	task.os = ''
	task.arch = ''
}

pub fn get_remote_server_release_url(app &Application, channel ReleaseChannel, version ?Version, os string, arch string, mut host Host) !OptionalString {
	if app.updaters.len == 0 { return error('auto-update not initialized') }
	release := get_release_asset(&app.updaters[0], channel, version, 'zed-remote-server', os, arch, mut host)!
	return OptionalString{ value: release.url.clone() }
}

pub enum NotificationOperation {
	show
	hide
	read
}

pub struct NotificationTask implements Drop {
	store     Handle @[required]
	operation NotificationOperation
}

pub fn (updater &AutoUpdater) set_should_show_update_notification(show bool, mut host Host) NotificationTask {
	return NotificationTask{host.kvp_store(), if show {
		NotificationOperation.show
	} else {
		NotificationOperation.hide
	}}
}

pub fn (updater &AutoUpdater) should_show_update_notification(mut host Host) NotificationTask {
	return NotificationTask{host.kvp_store(), .read}
}

pub fn (task NotificationTask) run(mut host Host) !bool {
	defer { drop_owned(task) }
	return task.run_borrowed(mut host)!
}

fn (task &NotificationTask) run_borrowed(mut host Host) !bool {
	match task.operation {
		.show {
			host.kvp_write(&task.store, should_show_update_notification_key, '')!
			return true
		}
		.hide {
			host.kvp_delete(&task.store, should_show_update_notification_key)!
			return false
		}
		.read {
			value := host.kvp_get(&task.store, should_show_update_notification_key)!
			return value.value != none
		}
	}
}

@[markused]
pub fn (mut task NotificationTask) drop() { task.store.drop() }
