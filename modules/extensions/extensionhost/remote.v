// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

import sync.arc

#include "@VMODROOT/modules/extensions/extensionhost/nonce.h"

fn C.zed_v_extensionhost_next_upload_nonce() u64

fn next_upload_nonce() u64 { return unsafe { C.zed_v_extensionhost_next_upload_nonce() } }

struct WeakService implements Owned, IClone, Drop {
	owner arc.Weak[ServiceResource]
}

fn (value &WeakService) clone() WeakService { return WeakService{ owner: value.owner.clone() } }

fn (value &WeakService) upgrade() ?Service {
	if owner := value.owner.upgrade() { return Service{ owner: owner } }
	return none
}

@[markused]
fn (mut value WeakService) drop() { value.owner.drop() }

enum ReconcilePhase {
	initial
	ready
	waiting_connection
	waiting_change
	backoff
	syncing
	stopped
}

struct RemoteClientState implements Owned, IClone, Drop {
mut:
	client          WeakService
	subscriptions   []Service
	signals         []RemoteSignal
	phase           ReconcilePhase
	failed_attempts int
	deadline        u64
	active          []Task
	closed          bool
}

@[markused]
fn (mut remote RemoteClientState) drop() {
	if remote.closed { return }
	remote.closed = true
	remote.client.drop()
	remote.subscriptions = []Service{}
	remote.signals = []RemoteSignal{}
	remote.active = []Task{}
}

pub fn (mut store ExtensionStore) register_remote_client(id u64, client_value Service, host &Host) {
	mut client := client_value
	defer { client.drop() }
	if id in store.remote_clients { return }
	mut subscriptions := []Service{}
	for kind in [NativeKind.subscribe_remote, .observe_remote_release] {
		if results := block_native(host, &store.dependencies, [NativeRequest{ kind: kind, client_id: id, resources: [client.clone()] }]) {
			mut replies := ReplyBatch{ values: results }
			defer { replies.drop() }
			for i in 0 .. replies.values.len {
				subscriptions << replies.values[i].resources.clone()
			}
		} else {
			message := err.msg()
			host.log(&message)
		}
	}
	store.remote_clients[id] = RemoteClientState{ client: WeakService{ owner: client.owner.downgrade() }, subscriptions: subscriptions }
}

pub fn (mut store ExtensionStore) remote_reconnected(id u64) {
	if id in store.remote_clients { store.remote_clients[id].signals << RemoteSignal.reconnected }
}

pub fn (mut store ExtensionStore) remote_client_released(id u64) {
	store.remote_clients.delete(id)
	mut index := store.jobs.len
	for index > 0 {
		index--
		if store.jobs[index].kind == .remote_sync && store.jobs[index].client_id == id {
			store.jobs.delete(index)
		}
	}
}

pub fn (mut store ExtensionStore) sync_remote_clients() {
	for id in store.remote_clients.keys() {
		store.remote_clients[id].signals << RemoteSignal.index_changed
	}
}

// One iteration of the source receive/select loop. A reconnect wins the biased
// retry timer; an index change during backoff does not reset its deadline.
fn (mut remote RemoteClientState) prepare_reconciliation(initial_ready bool, now u64) bool {
	if remote.phase == .initial {
		if !initial_ready { return false }
		remote.phase = .ready
	}
	if remote.phase == .stopped || remote.phase == .syncing { return false }
	if remote.phase in [.waiting_change, .waiting_connection] {
		if remote.signals.len == 0 { return false }
		signal := remote.signals.pop_left()
		if signal == .reconnected { remote.failed_attempts = 0 }
		remote.phase = .ready
	}
	if remote.phase == .backoff {
		for remote.signals.len > 0 {
			signal := remote.signals.pop_left()
			if signal == .reconnected {
				remote.failed_attempts = 0
				remote.phase = .ready
				break
			}
		}
		if remote.phase == .backoff {
			if now < remote.deadline { return false }
			remote.phase = .ready
		}
	}
	for remote.signals.len > 0 {
		if remote.signals.pop_left() == .reconnected { remote.failed_attempts = 0 }
	}
	return true
}

fn (mut remote RemoteClientState) reconcile_remote_client(connection ConnectionState, initial_ready bool, now u64) bool {
	if !remote.prepare_reconciliation(initial_ready, now) { return false }
	if connection in [.disconnected, .reconnecting] {
		remote.failed_attempts = 0
		remote.phase = .waiting_connection
		return false
	}
	remote.phase = .syncing
	return true
}

fn (mut store ExtensionStore) poll_remotes(host &Host) {
	initial_ready := store.initial_index_load.poll() != none
	ids := store.remote_clients.keys()
	for id in ids {
		mut remote := store.remote_clients[id].clone()
		if remote.phase == .syncing {
			if result := remote.active[0].poll() {
				remote.active = []Task{}
				if result.failure.len == 0 {
					remote.failed_attempts = 0
					remote.phase = .waiting_change
				} else {
					remote.failed_attempts++
					if remote.failed_attempts >= max_remote_sync_attempts {
						message := 'Failed to sync extensions to a remote client ${remote.failed_attempts} times, waiting for an extension or connection change before retrying: ${result.failure}'
						host.log(&message)
						remote.phase = .waiting_change
					} else {
						delay := remote_sync_retry_delay(u64(remote.failed_attempts - 1))
						remote.deadline = host.monotonic_ms() + delay
						remote.phase = .backoff
						message := 'Failed to sync extensions to a remote client (attempt ${remote.failed_attempts}), will retry in ${duration_debug(delay)}: ${result.failure}'
						host.log(&message)
					}
				}
			} else {
				store.remote_clients[id] = remote
				continue
			}
		}
		if !remote.prepare_reconciliation(initial_ready, host.monotonic_ms()) {
			store.remote_clients[id] = remote
			continue
		}
		mut client := remote.client.upgrade() or {
			remote.phase = .stopped
			store.remote_clients[id] = remote
			continue
		}
		defer { client.drop() }
		values := block_native(host, &store.dependencies, [NativeRequest{ kind: .remote_connection_state, client_id: id, resources: [client.clone()] }]) or {
			remote.phase = .stopped
			store.remote_clients[id] = remote
			continue
		}
		if values.len != 1 || values[0].failure.len > 0 {
			remote.phase = .stopped
			store.remote_clients[id] = remote
			continue
		}
		if remote.reconcile_remote_client(values[0].connection_state, initial_ready, host.monotonic_ms()) {
			mut job := store.job(.remote_sync)
			job.client_id = id
			remote.active = [store.spawn(job)]
		}
		store.remote_clients[id] = remote
	}
}

struct PreparedPayload implements IClone {
	path           string
	fingerprint    u64
	resource_start int
	resource_end   int
}

fn prepare_dev_extension_payload(mut run Runner, store &ExtensionStore, id &string, host &Host) !PreparedPayload {
	start := run.cursor
	temporary := run.require(NativeRequest{ kind: .create_temp_dir }, host)!
	current := run.snapshot(store)
	loaded := current.extensions[*id] or { return error('extension no longer installed') }
	prepare_remote_extension(mut run, &store.installed_dir, id, true, &temporary.text, &loaded, store.path_style, host)!
	fingerprint := run.require(NativeRequest{ kind: .hash_directory, path: temporary.text.clone() }, host)!
	return PreparedPayload{ path: temporary.text.clone(), fingerprint: fingerprint.fingerprint, resource_start: start, resource_end: run.cursor }
}

fn sync_extensions_to_remote(mut run Runner, mut store ExtensionStore, client_id u64, host &Host) ! {
	index := run.snapshot(store)
	sync_entries := index.extensions_to_sync_to_remote().into_entries()
	mut prepared := map[string]PreparedPayload{}
	mut extensions := []RemoteExtension{}
	for id in sorted_strings(&sync_entries) {
		entry := sync_entries[id] or { continue }
		mut fingerprint := ?u64(none)
		if entry.dev {
			if payload := prepare_dev_extension_payload(mut run, store, &id, host) {
				fingerprint = payload.fingerprint
				prepared[id.clone()] = payload
			} else {
				if is_yield(err) { return err }
				run.log('failed to prepare dev extension ${id} for a remote sync: ${err.msg()}', host)
			}
		}
		extensions << RemoteExtension{ id: id.clone(), version: entry.manifest.get().version.clone(), dev: entry.dev, content_fingerprint: fingerprint }
	}
	response := run.require(NativeRequest{ kind: .remote_sync, client_id: client_id, remote_extensions: extensions, timeout_ms: remote_sync_timeout_ms, timeout_description: 'requesting the remote extension list' }, host)!
	remote_info := run.require(NativeRequest{ kind: .remote_connection_state, client_id: client_id }, host)!
	mut failed := []string{}
	for missing in response.remote_extensions {
		mut payloads := []PreparedPayload{}
		if missing.id in prepared {
			payloads = [prepared[missing.id].clone()]
			prepared.delete(missing.id)
		}
		install_extension_on_remote(mut run, store, client_id, &missing, &response.text, remote_info.path_style, &payloads, host) or {
			if is_yield(err) { return err }
			run.log('Failed to install extension ${missing.id} on the remote: ${err.msg()}', host)
			failed << missing.id.clone()
		}
	}
	// Unused prepared payload owners are released on the background cleanup
	// callback supplied by their concrete TempDir resource.
	for id in sorted_strings(&prepared) {
		run.release_resource_range(prepared[id].resource_start, prepared[id].resource_end)
	}
	if failed.len > 0 { return error('failed to install extensions on the remote: ${failed}') }
}

fn install_extension_on_remote(mut run Runner, store &ExtensionStore, client_id u64, missing &RemoteExtension, remote_tmp &string, style PathStyle, payloads &[]PreparedPayload, host &Host) ! {
	resource_start := run.cursor
	already_prepared := payloads.len > 0
	path := if already_prepared {
		payloads[0].path.clone()
	} else {
		temporary := run.require(NativeRequest{ kind: .create_temp_dir }, host)!
		temporary.text.clone()
	}
	upload_extension_to_remote(mut run, store, client_id, missing, remote_tmp, style, &path, already_prepared, host) or {
		if is_yield(err) { return err }
		run.release_resources_since(resource_start)
		if already_prepared {
			run.release_resource_range(payloads[0].resource_start, payloads[0].resource_end)
		}
		return err
	}
	run.release_resources_since(resource_start)
	if already_prepared {
		run.release_resource_range(payloads[0].resource_start, payloads[0].resource_end)
	}
}

fn (mut run Runner) upload_name(id &string, host &Host) string {
	if cached := run.cached() { return cached.replies[0].text.clone() }
	value := '${*id}-${host.process_id()}-${next_upload_nonce()}-${host.unix_nanos()}'
	run.remember(Memo{ replies: [Reply{ text: value.clone() }] })
	return value
}

fn upload_extension_to_remote(mut run Runner, store &ExtensionStore, client_id u64, missing &RemoteExtension, remote_tmp &string, style PathStyle, local &string, already_prepared bool, host &Host) ! {
	components := native_path_components(&missing.id, style == .windows)
	if components.rooted {
		return error('extension id must not be rooted: ${debug_string(&missing.id)}')
	}
	if !already_prepared {
		prepare_current_remote_payload(mut run, store, &missing.id, missing.dev, local, host)!
	}
	name := run.upload_name(&missing.id, host)
	destination := joined(style, remote_tmp, &name)
	run.log('Uploading extension ${missing.id} to ${debug_string(&destination)}', host)
	_ = run.require(NativeRequest{ kind: .remote_upload, client_id: client_id, path: local.clone(), other_path: destination.clone(), path_style: style, timeout_ms: remote_sync_timeout_ms, timeout_description: 'uploading an extension' }, host)!
	run.log('Finished uploading extension ${missing.id}', host)
	_ = run.require(NativeRequest{ kind: .remote_install, client_id: client_id, path: destination, path_style: style, remote_extensions: [missing.clone()], timeout_ms: remote_sync_timeout_ms, timeout_description: 'installing an extension' }, host)!
}

fn prepare_current_remote_payload(mut run Runner, store &ExtensionStore, id &string, dev bool, local &string, host &Host) ! {
	current := run.snapshot(store)
	if *id !in current.extensions { return error('extension no longer installed') }
	loaded := current.extensions[*id].clone()
	prepare_remote_extension(mut run, &store.installed_dir, id, dev, local, &loaded, store.path_style, host)!
}
