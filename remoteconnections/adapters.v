// SPDX-License-Identifier: GPL-3.0-or-later
module remoteconnections

import sync.arc

pub struct WorkspaceInitialization implements Copy {
pub:
	centered_layout bool
	init_worktree_trust bool
}
pub struct ModalResult { pub mut: prompts []arc.Arc[Entity] }

// GPUI/native sibling services. All returned jobs own their captured state;
// all synchronous borrowed arguments remain borrowed only for the call.
pub interface Host {
	path_to_utf8(&Path) ?string
	path_to_lossy(&Path) string
	path_from_text(string) Path
	parse_path_position(&string) PathWithPosition
	url_path_to_path(&string, PathStyle) string
	find_existing_workspace(&[]Path, &OpenOptions, &RemoteConnectionOptions) ?ExistingWorkspace
	remote_client(&Entity) ?arc.Arc[Entity]
	connection_state(&Entity) ConnectionState
	remote_connection(&Entity) ?arc.Arc[RemoteConnectionState]
	try_encrypted_password(&string) ?EncryptedPassword
	singleton_buffer(&Item) ?arc.Arc[Entity]
	point_from_external_input(&Entity, u32, u32) Point
	select_cancel_first() bool
mut:
	activate_workspace(Window, &Entity) !
	current_workspace(Window) !arc.Arc[Entity]
	open_paths(Window, &Entity, []Path, OpenOptions) !Job[OpenItems]
	show_error(&Entity, &string)
	remote_workspace_position(RemoteConnectionOptions, &[]Path) Job[WorkspacePosition]
	build_window_options(&Entity, ?u64) WindowOptions
	open_window(WindowOptions, arc.Arc[Entity], WorkspaceInitialization) !Window
	show_connection_modal(Window, &Entity, RemoteConnectionOptions, []Path) !ModalResult
	modal_set_cancellation(&Entity, CancellationSender)
	new_delegate(Window, arc.Weak[Entity], ?EncryptedPassword) arc.Arc[Entity]
	connect(RemoteConnectionOptions, arc.Arc[Entity]) Job[Connected]
	active_connection_modal(&Entity) ?arc.Arc[Entity]
	finish_modal(&Entity)
	critical_prompt(Window, string, string, []string) !Job[int]
	remove_window(Window) !
	open_remote_project_with_new_connection(Window, arc.Arc[RemoteConnectionState], CancellationReceiver, arc.Arc[Entity], arc.Arc[Entity], []Path) Job[OpenedProject]
	track_worktree_trust(&Entity)
	go_to_singleton_buffer_point(Window, &Item, Point) !
	spawn_command(Command) !Job[ExitStatus]
	observe_remote_client(arc.Arc[Entity], ReconnectObserver) NativeOwner
	log_info(string)
	log_error(string)
}

struct HostPaths { host &Host }
fn (paths &HostPaths) path_to_utf8(path &Path) ?string { return paths.host.path_to_utf8(path) }
fn (paths &HostPaths) path_to_lossy(path &Path) string { return paths.host.path_to_lossy(path) }
fn (paths &HostPaths) path_from_text(text string) Path { return paths.host.path_from_text(text) }
fn (paths &HostPaths) parse_path_position(text &string) PathWithPosition { return paths.host.parse_path_position(text) }
fn (paths &HostPaths) url_path_to_path(text &string, style PathStyle) string { return paths.host.url_path_to_path(text, style) }
