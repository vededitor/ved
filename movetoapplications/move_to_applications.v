// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/zed/src/zed/move_to_applications.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module movetoapplications

import sync.arc

pub const dont_ask_again_key = 'move_to_applications_dont_ask_again'

pub struct Session {
	prompted arc.Atomic[bool]
}
pub fn new_session() Session { return Session{prompted: arc.new_atomic(false)} }

pub struct OptionalString {
pub:
	value ?string
}

pub struct MoveToApplicationsRequest implements IClone {
pub:
	app_path string
}

pub struct WorkspaceObserver {
	request MoveToApplicationsRequest
	prompted arc.Atomic[bool]
}

pub struct PromptTask {
	request MoveToApplicationsRequest
pub:
	workspace u64
}

pub fn init(session &Session, mut host Host) {
	stored := host.read_kvp(&dont_ask_again_key) or { OptionalString{} }
	if value := stored.value { if value == 'true' { return } }
	request := new_request(mut host) or { return }
	host.observe_workspaces(WorkspaceObserver{request: request, prompted: session.prompted.clone()})
}

pub fn (observer &WorkspaceObserver) workspace_created(workspace u64, has_window bool, mut host Host) {
	if !has_window { return }
	if observer.prompted.swap(true) { return }
	host.schedule_prompt(PromptTask{request: observer.request.clone(), workspace: workspace})
}

pub fn (task PromptTask) run(mut host Host) {
	task.request.prompt(task.workspace, mut host) or { message := err.msg(); host.log_error(&message) }
}

pub fn new_request(mut host Host) ?MoveToApplicationsRequest {
	path := host.app_path() or { return none }
	if !should_offer_to_move(&path) { return none }
	return MoveToApplicationsRequest{app_path: path}
}

pub fn (request MoveToApplicationsRequest) prompt(workspace u64, mut host Host) ! {
	message := 'Move Zed to Applications?'
	detail := 'Zed is running from a temporary location. Move it to Applications to finish installing it.'
	buttons := ['Yes', 'No', "Don't ask me again"]
	response := host.prompt_info(workspace, &message, &detail, &buttons)!
	match response {
		0 {
			host.toggle_installing_modal(workspace) or {}
			move_to_applications(&request.app_path, mut host) or {
				host.finish_installing_modal(workspace) or {}
				title := 'Failed to move Zed to Applications'
				failure := err.msg()
				host.prompt_error(workspace, &title, &failure) or { log_message := err.msg(); host.log_error(&log_message) }
			}
		}
		2 { host.write_kvp(dont_ask_again_key, 'true')! }
		else {}
	}
}

struct FocusResource implements Drop {
	id u64
	release fn (u64) @[required]
}
fn (mut resource FocusResource) drop() { resource.release(resource.id) }

pub struct FocusHandle implements IClone, Drop {
	owner arc.Arc[FocusResource]
mut:
	dropped bool
}

pub fn new_focus_handle(id u64, release fn (u64)) FocusHandle {
	return FocusHandle{owner:arc.new(FocusResource{id:id,release:release})}
}

pub fn (handle &FocusHandle) clone() FocusHandle { return FocusHandle{owner:handle.owner.clone()} }
pub fn (handle &FocusHandle) id() u64 { return handle.owner.get().id }
pub fn (mut handle FocusHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	handle.owner.drop()
}

pub struct InstallingZedModal implements Drop {
	focus FocusHandle
mut:
	is_finished bool
	dropped bool
}

pub fn new_modal(focus_handle FocusHandle) InstallingZedModal { return InstallingZedModal{focus: focus_handle} }

pub fn (mut modal InstallingZedModal) drop() {
	if modal.dropped { return }
	modal.dropped = true
	modal.focus.drop()
}

pub fn (mut modal InstallingZedModal) finished(mut host Host) {
	modal.is_finished = true
	host.emit_dismiss()
}

pub fn (modal &InstallingZedModal) on_before_dismiss() bool { return modal.is_finished }
pub fn (_ &InstallingZedModal) fade_out_background() bool { return true }
pub fn (modal &InstallingZedModal) focus_handle() FocusHandle { return modal.focus.clone() }

pub struct Element {
pub:
	kind string
	text string
	width_rem f32
	elevation int
	overflow_hidden bool
	full_width bool
	padding_x int
	padding_y int
	gap int
	bottom_border int
	border_color string
	background string
	color string
	size string
	rotation_seconds int
	children []Element
}

pub fn (_ &InstallingZedModal) render() Element {
	return Element{kind:'v_flex',elevation:3,width_rem:20,overflow_hidden:true,children:[
		Element{kind:'div',padding_x:4,padding_y:3,bottom_border:1,border_color:'border_variant',children:[Element{kind:'label',text:'Installing Zed…'}]},
		Element{kind:'h_flex',full_width:true,gap:3,padding_x:4,padding_y:3,background:'editor_background',children:[
			Element{kind:'icon',text:'ArrowCircle',size:'Medium',color:'Accent',rotation_seconds:3},
			Element{kind:'v_flex',gap:1,children:[Element{kind:'label',text:'Moving Zed to Applications'},Element{kind:'label',text:'Zed will reopen when installation is complete.',size:'Small',color:'Muted'}]}
		]}
	]}
}

pub fn should_offer_to_move(app_path &string) bool {
	if app_path.contains('/AppTranslocation/') { return true }
	if !app_path.starts_with('/') { return false }
	for component in app_path.split('/') {
		if component == '' || component == '.' { continue }
		return component == 'Volumes'
	}
	return false
}

pub fn move_to_applications(app_path &string, mut host Host) ! {
	destination := install_destination(app_path, mut host)!
	restart_into(destination, mut host)!
}

fn bundle_name(path &string) !string {
	mut components := path.split('/')
	for components.len > 0 {
		last := components.pop()
		if last == '' || last == '.' { continue }
		if last == '..' { break }
		return last
	}
	return error('invalid app path: missing app bundle name')
}

fn join_path(parent &string, name &string) string { return parent.trim_right('/') + '/' + *name }

pub fn install_destination(app_path &string, mut host Host) !string {
	name := bundle_name(app_path)!
	system_path := '/Applications/${name}'
	if host.path_exists(&system_path) {
		copy_app_bundle(app_path, &system_path, mut host) or { return error('failed to replace existing app at ${system_path}: ${err}') }
		return system_path
	}
	if user_directory := user_applications_directory(mut host) {
		user_path := join_path(&user_directory, &name)
		if host.path_exists(&user_path) {
			copy_app_bundle(app_path, &user_path, mut host) or { return error('failed to replace existing app at ${user_path}: ${err}') }
			return user_path
		}
	}
	copy_app_bundle(app_path, &system_path, mut host) or {
		system_error := err.msg()
		user_directory := user_applications_directory(mut host) or { return error('could not determine a writable Applications directory') }
		host.create_dir_all(&user_directory) or { return error('failed to create ${user_directory}: ${err}') }
		user_path := join_path(&user_directory, &name)
		copy_app_bundle(app_path, &user_path, mut host) or { return error('failed to copy app to ${user_path} after system Applications copy failed: ${system_error}: ${err}') }
		return user_path
	}
	return system_path
}

pub struct Command implements IClone {
pub:
	program string
	arguments []string
}

pub struct CommandOutput {
pub:
	success bool
	stderr string
}

pub fn copy_app_bundle(source &string, destination &string, mut host Host) ! {
	trimmed := destination.trim_right('/')
	if trimmed == '' { return error('invalid destination path: missing parent directory') }
	position := trimmed.last_index('/') or { -1 }
	parent := if position < 0 { '' } else if position == 0 { '/' } else { trimmed[..position].clone() }
	host.create_dir_all(&parent) or { return error('failed to create ${parent}: ${err}') }
	command := Command{program:'rsync',arguments:['-a','--delete',*source + '/',*destination + '/']}
	output := host.run_command(&command) or { return error('failed to run rsync for ${source}: ${err}') }
	if !output.success { return error('failed to copy app bundle: ${output.stderr}') }
}

pub struct WindowHandle {
pub:
	id u64
	is_multi_workspace bool
}

pub fn restart_into(app_path string, mut host Host) ! {
	windows := host.windows() or { return error('collecting workspace windows before restarting: ${err}') }
	mut workspaces := []WindowHandle{}
	for window in windows { if window.is_multi_workspace { workspaces << window } }
	if !host.prepare_windows_to_quit(&workspaces) { return }
	host.restart_at(app_path)!
}

pub fn user_applications_directory(mut host Host) ?string {
	home := host.home_directory()?
	applications := 'Applications'
	if home == '' { return applications }
	return join_path(&home, &applications)
}

pub interface Host {
mut:
	read_kvp(key &string) !OptionalString
	app_path() !string
	observe_workspaces(observer WorkspaceObserver)
	schedule_prompt(task PromptTask)
	prompt_info(workspace u64, message &string, detail &string, buttons &[]string) !int
	toggle_installing_modal(workspace u64) !
	finish_installing_modal(workspace u64) !
	prompt_error(workspace u64, title &string, detail &string) !
	write_kvp(key string, value string) !
	path_exists(path &string) bool
	home_directory() ?string
	create_dir_all(path &string) !
	run_command(command &Command) !CommandOutput
	windows() ![]WindowHandle
	prepare_windows_to_quit(windows &[]WindowHandle) bool
	restart_at(path string) !
	emit_dismiss()
	log_error(message &string)
}
