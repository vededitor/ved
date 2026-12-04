// SPDX-License-Identifier: GPL-3.0-or-later
module remoteconnections

import sync.arc

pub enum OpenStage {
	find_existing reconnecting existing_connection resolve_existing opening_existing
	choose_window position attempt connecting resolve_new opening_new prompt_connect prompt_open done
}

pub struct OpenTask implements Drop {
mut:
	options RemoteConnectionOptions
	paths []Path
	app_state arc.Arc[Entity]
	open_options OpenOptions
	created_new_window bool
	stage OpenStage
	window Window
	existing []ExistingWorkspace
	initial_workspace []arc.Arc[Entity]
	delegates []arc.Arc[Entity]
	receivers []CancellationReceiver
	connections []arc.Arc[RemoteConnectionState]
	reconnect []ReconnectTask
	resolvers []DeterminePathsTask
	positions []PathWithPosition
	database []Job[WorkspacePosition]
	connecting []Job[Connected]
	opening_existing []Job[OpenItems]
	opening_new []Job[OpenedProject]
	prompts []Job[int]
}

pub fn open_remote_project(options RemoteConnectionOptions, paths []Path, app_state arc.Arc[Entity], open_options OpenOptions) OpenTask {
	created := open_options.requesting_window == none
	return OpenTask{ options: options, paths: paths, app_state: app_state, open_options: open_options, created_new_window: created }
}

pub fn (task &OpenTask) is_done() bool { return task.stage == .done }

fn (mut task OpenTask) fail(message string) Poll[Window] { task.stage = .done; return failed[Window](message) }
fn (mut task OpenTask) finish() Poll[Window] { task.stage = .done; return ready[Window](task.window) }

fn finish_modal(workspace &Entity, mut host Host) {
	if modal := host.active_connection_modal(workspace) { host.finish_modal(modal.get()) }
}

fn password(options &RemoteConnectionOptions, host &Host) ?EncryptedPassword {
	if options is SshConnectionOptions {
		if value := options.password { return host.try_encrypted_password(&value) }
	}
	return none
}

fn (mut task OpenTask) reset_attempt() {
	for task.connecting.len > 0 { drop_owned(task.connecting.pop()) }
	for task.opening_new.len > 0 { drop_owned(task.opening_new.pop()) }
	for task.prompts.len > 0 { drop_owned(task.prompts.pop()) }
	for task.resolvers.len > 0 { drop_owned(task.resolvers.pop()) }
	for task.connections.len > 0 { drop_owned(task.connections.pop()) }
	for task.delegates.len > 0 { drop_owned(task.delegates.pop()) }
	for task.receivers.len > 0 { drop_owned(task.receivers.pop()) }
	task.positions.clear()
}

fn (mut task OpenTask) prompt_failure(message string, opening bool, mut host Host) ! {
	finish_modal(task.initial_workspace[0].get(), mut host)
	host.log_error('Failed to open project: ${message}')
	request := host.critical_prompt(task.window, error_title(&task.options), message, ['Retry'.to_owned(), 'Cancel'.to_owned()])!
	task.prompts << request
	task.stage = if opening { .prompt_open } else { .prompt_connect }
}

// Each loop iteration advances synchronous source code to the next await.
// Pending branches retain all owners and return control to the native executor.
pub fn (mut task OpenTask) poll(mut host Host) Poll[Window] {
	for {
		match task.stage {
			.done { return pending[Window]() }
			.find_existing {
				if existing := host.find_existing_workspace(&task.paths, &task.open_options, &task.options) {
					task.window = existing.window
					task.existing << existing
					if client := host.remote_client(task.existing[0].workspace.get()) {
						if host.connection_state(client.get()) == .reconnecting {
							host.activate_workspace(task.window, task.existing[0].workspace.get()) or { return task.fail(err.msg()) }
							task.reconnect << wait_while_reconnecting(&client, mut host)
							task.stage = .reconnecting
							continue
						}
					}
					task.stage = .existing_connection
				} else { task.stage = .choose_window }
			}
			.reconnecting {
				if !task.reconnect[0].poll() { return pending[Window]() }
				for task.reconnect.len > 0 { drop_owned(task.reconnect.pop()) }
				task.stage = .existing_connection
			}
			.existing_connection {
				if client := host.remote_client(task.existing[0].workspace.get()) {
					if connection := host.remote_connection(client.get()) {
						task.resolvers << determine_paths_with_positions(&connection, take_paths(mut task.paths), mut host)
						task.stage = .resolve_existing
						continue
					}
				}
				// If the remote connection is dead (e.g. server not running after failed reconnect),
				// fall through to establish a fresh connection instead of showing an error.
				host.log_info('existing remote workspace found but connection is dead, starting fresh connection'.to_owned())
				task.stage = .choose_window
			}
			.resolve_existing {
				mut resolved := task.resolvers[0].poll(mut host) or { return pending[Window]() }
				for task.resolvers.len > 0 { drop_owned(task.resolvers.pop()) }
				task.positions = take_positions(mut resolved.positions)
				host.activate_workspace(task.window, task.existing[0].workspace.get()) or { return task.fail(err.msg()) }
				request := host.open_paths(task.window, task.existing[0].workspace.get(), take_paths(mut resolved.paths), OpenOptions{ visible: task.existing[0].visible }) or { return task.fail(err.msg()) }
				task.opening_existing << request
				task.stage = .opening_existing
			}
			.opening_existing {
				mut poll := task.opening_existing[0].poll()
				if poll.state == .pending { return pending[Window]() }
				if poll.state == .failed { return task.fail(poll.message.clone()) }
				mut results := poll.take()
				show_open_errors(task.window, &results, mut host)
				items := successful_items(mut results)
				navigate_to_positions(task.window, items, &task.positions, mut host)
				return task.finish()
			}
			.choose_window {
				if window := task.open_options.requesting_window {
					task.window = window
					workspace := host.current_workspace(window) or { return task.fail(err.msg()) }
					task.initial_workspace << workspace
					task.stage = .attempt
				} else {
					task.database << host.remote_workspace_position(clone_options(&task.options), &task.paths)
					task.stage = .position
				}
			}
			.position {
				mut poll := task.database[0].poll()
				if poll.state == .pending { return pending[Window]() }
				if poll.state == .failed { return task.fail('fetching remote workspace position from db: ${poll.message}') }
				position := poll.take()
				mut options := host.build_window_options(task.app_state.get(), position.display)
				options.bounds = position.window_bounds
				task.window = host.open_window(options, task.app_state.clone(), WorkspaceInitialization{ centered_layout: position.centered_layout, init_worktree_trust: false }) or { return task.fail(err.msg()) }
				workspace := host.current_workspace(task.window) or { return task.fail(err.msg()) }
				task.initial_workspace << workspace
				for task.database.len > 0 { drop_owned(task.database.pop()) }
				task.stage = .attempt
			}
			.attempt {
				task.reset_attempt()
				mut channel := cancellation_channel()
				mut modal := host.show_connection_modal(task.window, task.initial_workspace[0].get(), clone_options(&task.options), task.paths.clone()) or { return task.fail(err.msg()) }
				if modal.prompts.len == 0 { return task.finish() }
				prompt := modal.prompts.pop()
				host.modal_set_cancellation(prompt.get(), channel.senders.pop())
				delegate := host.new_delegate(task.window, prompt.downgrade(), password(&task.options, &host))
				task.receivers << channel.receivers.pop()
				task.connecting << host.connect(clone_options(&task.options), delegate.clone())
				task.delegates << delegate
				task.stage = .connecting
			}
			.connecting {
				// futures::select chooses a polling order. The executor supplies that
				// order so simultaneous readiness is not forced to one outcome.
				cancel_first := host.select_cancel_first()
				if cancel_first && task.receivers[0].is_ready() {
					finish_modal(task.initial_workspace[0].get(), mut host)
					return task.finish()
				}
				mut poll := task.connecting[0].poll()
				if poll.state == .pending {
					if task.receivers[0].is_ready() { finish_modal(task.initial_workspace[0].get(), mut host); return task.finish() }
					return pending[Window]()
				}
				for task.connecting.len > 0 { drop_owned(task.connecting.pop()) }
				if poll.state == .failed {
					task.prompt_failure(poll.message.clone(), false, mut host) or { return task.fail(err.msg()) }
					continue
				}
				mut connected := poll.take()
				connection := connected.connections.pop()
				task.resolvers << determine_paths_with_positions(&connection, task.paths.clone(), mut host)
				task.connections << connection
				task.stage = .resolve_new
			}
			.resolve_new {
				mut resolved := task.resolvers[0].poll(mut host) or { return pending[Window]() }
				for task.resolvers.len > 0 { drop_owned(task.resolvers.pop()) }
				task.positions = take_positions(mut resolved.positions)
				request := host.open_remote_project_with_new_connection(task.window, task.connections.pop(), task.receivers.pop(), task.delegates[0].clone(), task.app_state.clone(), resolved.paths.clone())
				task.opening_new << request
				task.stage = .opening_new
			}
			.opening_new {
				mut poll := task.opening_new[0].poll()
				if poll.state == .pending { return pending[Window]() }
				finish_modal(task.initial_workspace[0].get(), mut host)
				for task.opening_new.len > 0 { drop_owned(task.opening_new.pop()) }
				if poll.state == .failed {
					// The modal has already finished; the error prompt is identical.
					host.log_error('Failed to open project: ${poll.message}')
					request := host.critical_prompt(task.window, error_title(&task.options), poll.message.clone(), ['Retry'.to_owned(), 'Cancel'.to_owned()]) or { return task.fail(err.msg()) }
					task.prompts << request
					task.stage = .prompt_open
				} else {
					mut opened := poll.take()
					navigate_to_positions(task.window, take_item_slots(mut opened.items), &task.positions, mut host)
					return task.finish()
				}
			}
			.prompt_connect, .prompt_open {
				mut poll := task.prompts[0].poll()
				if poll.state == .pending { return pending[Window]() }
				if poll.state == .ready && poll.take() == 0 { task.stage = .attempt; continue }
				if task.created_new_window { host.remove_window(task.window) or {} }
				if task.stage == .prompt_open { host.track_worktree_trust(task.initial_workspace[0].get()) }
				return task.finish()
			}
		}
	}
	return pending[Window]()
}

fn show_open_errors(window Window, results &OpenItems, mut host Host) {
	workspace := host.current_workspace(window) or { return }
	for index in 0 .. results.values.len {
		if results.values[index].status == .failed { host.show_error(workspace.get(), &results.values[index].message) }
	}
}

fn successful_items(mut results OpenItems) []ItemSlot {
	mut items := []ItemSlot{}
	for results.values.len > 0 {
		mut value := results.values.pop()
		if value.status == .opened && value.items.len > 0 { items << ItemSlot{ items: [value.items.pop()] } }
		else { items << ItemSlot{} }
	}
	items.reverse_in_place()
	return items
}

fn take_item_slots(mut values []ItemSlot) []ItemSlot {
	mut result := []ItemSlot{}
	for values.len > 0 { result << values.pop() }
	result.reverse_in_place()
	return result
}

pub fn navigate_to_positions(window Window, items []ItemSlot, positions &[]PathWithPosition, mut host Host) {
	mut owner := NavigationItems{ values: items }
	navigate_items(window, mut owner, positions, mut host)
	drop_owned(owner)
}

struct NavigationItems implements Drop { mut: values []ItemSlot }
@[markused]
fn (mut owner NavigationItems) drop() {
	for owner.values.len > 0 { drop_owned(owner.values.pop()) }
	unsafe { owner.values.free() }
}

fn navigate_items(window Window, mut owner NavigationItems, positions &[]PathWithPosition, mut host Host) {
	owner.values.reverse_in_place()
	count := if owner.values.len < positions.len { owner.values.len } else { positions.len }
	for index in 0 .. count {
		slot := owner.values.pop()
		if slot.items.len == 0 { continue }
		path := unsafe { &positions[index] }
		row := path.row or { continue }
		item := &slot.items[0]
		if !item.is_editor { continue }
		column := path.column or { u32(0) }
		buffer := host.singleton_buffer(item) or { continue }
		point := host.point_from_external_input(buffer.get(), if row > 0 { row - 1 } else { u32(0) }, if column > 0 { column - 1 } else { u32(0) })
		host.go_to_singleton_buffer_point(window, item, point) or {}
	}
}

@[markused]
pub fn (mut task OpenTask) drop() {
	task.reset_attempt()
	for task.reconnect.len > 0 { drop_owned(task.reconnect.pop()) }
	for task.database.len > 0 { drop_owned(task.database.pop()) }
	for task.opening_existing.len > 0 { drop_owned(task.opening_existing.pop()) }
	for task.existing.len > 0 { drop_owned(task.existing.pop()) }
	for task.initial_workspace.len > 0 { drop_owned(task.initial_workspace.pop()) }
	for task.paths.len > 0 { drop_owned(task.paths.pop()) }
	task.app_state.drop()
	unsafe {
		task.reconnect.free(); task.database.free(); task.opening_existing.free(); task.existing.free(); task.initial_workspace.free(); task.paths.free()
		task.delegates.free(); task.receivers.free(); task.connections.free(); task.resolvers.free(); task.positions.free(); task.connecting.free(); task.opening_new.free(); task.prompts.free()
		task.open_options.native.free()
	}
	drop_owned(task.options)
}
