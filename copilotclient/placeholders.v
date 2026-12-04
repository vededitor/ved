// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import sync.arc

fn default_settings() Settings { return Settings{} }

fn absent_env(_ &string) ?string { return none }

fn default_editor_version() string { return 'unknown' }

fn default_platform() string {
	$if windows {
		return 'windows'
	} $else $if macos {
		return 'macos'
	} $else $if linux {
		return 'linux'
	} $else {
		return 'unsupported'
	}
}

fn default_architecture() string {
	$if amd64 {
		return 'x86_64'
	} $else $if arm64 {
		return 'aarch64'
	} $else {
		return 'unsupported'
	}
}

fn missing_directory() string { panic('native Copilot directory adapter is not installed') }

fn zero_id() u64 { return 0 }

fn no_event(_ u64, _ Event) {}

fn ignore_log(_ &string) {}

fn ignore_visibility(_ bool) {}

fn ignore_action() {}

fn absent_global() ?arc.Arc[copilotclient.ClientCell] { return none }

fn missing_global(owner arc.Arc[copilotclient.ClientCell]) { drop_owned(owner) }

fn missing_subscription(spec SubscriptionSpec) !Resource {
	drop_owned(spec)
	return error('native GPUI subscription adapter is not installed')
}

fn missing_detach_subscription(resource Resource) { drop_owned(resource) }

fn missing_enqueue(job Job) !Resource {
	drop_owned(job)
	return error('native GPUI job scheduler is not installed')
}

fn missing_detach_task(task ClientTask) { drop_owned(task) }

fn missing_wait() ! { return error('native asynchronous wait adapter is not installed') }

fn missing_npm_latest(_ &Resource, _ &string) !string {
	return error('native npm version adapter is not installed')
}

fn missing_npm_should_install(_ &Resource, _ &string, _ &string, _ &string, _ &string) bool {
	return true
}

fn missing_npm_install(_ &Resource, _ &string, _ &[]string) ! {
	return error('native npm installation adapter is not installed')
}

fn missing_create_dir(_ &Resource, _ &string) ! {
	return error('native filesystem directory adapter is not installed')
}

fn missing_is_file(_ &Resource, _ &string) bool { return false }

fn missing_remove_all(_ &string) { panic('native directory cleanup adapter is not installed') }

fn missing_server(_ u64, _ &string, binary LanguageServerBinary, _ &string) !arc.Arc[copilotclient.Resource] {
	drop_owned(binary)
	return error('native language server construction is not installed')
}

fn missing_initialize(server arc.Arc[copilotclient.Resource], options Initialization, _ u64) !arc.Arc[copilotclient.Resource] {
	drop_owned(server)
	drop_owned(options)
	return error('native LSP initialize adapter is not installed')
}

fn missing_request(_ &Resource, request LspRequest, _ u64) !Resource {
	drop_owned(request)
	return error('native LSP request adapter is not installed')
}

fn missing_poll(_ &Resource) !ResponsePoll {
	return error('native LSP response adapter is not installed')
}

fn missing_notification(_ &Resource, message Notification) ! {
	drop_owned(message)
	return error('native LSP notification adapter is not installed')
}

fn missing_shutdown(_ &Resource, _ bool) ! {
	return error('native language server shutdown adapter is not installed')
}

fn missing_focus_path(_ u64, _ u64) ?string { return none }

fn missing_uri(_ &string) !string { return error('native LSP URI adapter is not installed') }

fn missing_buffer_info(_ &Resource) !BufferInfo {
	return error('native buffer metadata adapter is not installed')
}

fn missing_snapshot(_ &Resource) !BufferSnapshot {
	return error('native buffer snapshot adapter is not installed')
}

fn missing_edits(_ &BufferSnapshot, _ u64) ![]Edit {
	return error('native buffer edit iterator adapter is not installed')
}

fn default_buffer_settings(_ &BufferSnapshot) BufferSettings { return BufferSettings{} }

fn missing_point(_ &BufferSnapshot, _ Anchor) Point {
	panic('native anchor conversion adapter is not installed')
}

fn missing_clip(_ &BufferSnapshot, _ Point) Point {
	panic('native UTF-16 clipping adapter is not installed')
}

fn missing_anchor(_ &BufferSnapshot, _ Point) Anchor {
	panic('native snapshot anchor adapter is not installed')
}
