// vtest vflags: -ownership
module movetoapplications

fn no_release(_ u64) {}

struct FakeHost {
mut:
	preference ?string
	path string = '/Volumes/Zed/Zed.app'
	home ?string = '/Users/alice'
	system_exists bool
	user_exists bool
	fail_system bool
	fail_user bool
	allow_quit bool = true
	answer int
	observed []WorkspaceObserver
	prompts []PromptTask
	commands []Command
	created []string
	errors []string
	logs []string
	restarted string
	quit_windows []WindowHandle
	modal_opened int
	modal_finished int
	dismissed int
}
fn (host &FakeHost) read_kvp(_ &string) !OptionalString { if value := host.preference { return OptionalString{value:value.clone()} }; return OptionalString{} }
fn (host &FakeHost) app_path() !string { return host.path.clone() }
fn (mut host FakeHost) observe_workspaces(observer WorkspaceObserver) { host.observed << observer }
fn (mut host FakeHost) schedule_prompt(task PromptTask) { host.prompts << task }
fn (host &FakeHost) prompt_info(_ u64, message &string, _ &string, buttons &[]string) !int { assert message.starts_with('Move Zed'); assert buttons.len == 3; return host.answer }
fn (mut host FakeHost) toggle_installing_modal(_ u64) ! { host.modal_opened++ }
fn (mut host FakeHost) finish_installing_modal(_ u64) ! { host.modal_finished++ }
fn (mut host FakeHost) prompt_error(_ u64, _ &string, detail &string) ! { host.errors << detail.clone() }
fn (mut host FakeHost) write_kvp(key string, value string) ! { assert key == dont_ask_again_key; host.preference = value }
fn (host &FakeHost) path_exists(path &string) bool { return if path.starts_with('/Applications/') { host.system_exists } else { host.user_exists } }
fn (host &FakeHost) home_directory() ?string { if home := host.home { return home.clone() }; return none }
fn (mut host FakeHost) create_dir_all(path &string) ! { host.created << path.clone() }
fn (mut host FakeHost) run_command(command &Command) !CommandOutput {
	host.commands << command.clone()
	assert command.program == 'rsync'
	assert command.arguments[0..2] == ['-a','--delete']
	destination := command.arguments[3]
	failed := if destination.starts_with('/Applications/') { host.fail_system } else { host.fail_user }
	return CommandOutput{success:!failed,stderr:if failed { 'permission denied' } else { '' }}
}
fn (_ &FakeHost) windows() ![]WindowHandle { return [WindowHandle{id:1,is_multi_workspace:true},WindowHandle{id:2},WindowHandle{id:3,is_multi_workspace:true}] }
fn (mut host FakeHost) prepare_windows_to_quit(windows &[]WindowHandle) bool { host.quit_windows = windows.clone(); return host.allow_quit }
fn (mut host FakeHost) restart_at(path string) ! { host.restarted = path }
fn (mut host FakeHost) emit_dismiss() { host.dismissed++ }
fn (mut host FakeHost) log_error(message &string) { host.logs << message.clone() }

fn test_offer_path_components_and_session_prompt_once() {
	for path in ['/Volumes/Zed/Zed.app','/Volumes','//Volumes/Zed.app','/private/a/AppTranslocation/b/Zed.app'] { assert should_offer_to_move(&path) }
	for path in ['/VolumesFake/Zed.app','Volumes/Zed.app','/Applications/Zed.app','/'] { assert !should_offer_to_move(&path) }
	session := new_session()
	mut host := FakeHost{}
	init(&session,mut host)
	assert host.observed.len == 1
	observer := host.observed.pop()
	observer.workspace_created(1,false,mut host)
	assert host.prompts.len == 0
	observer.workspace_created(1,true,mut host)
	observer.workspace_created(2,true,mut host)
	assert host.prompts.len == 1
	task := host.prompts.pop()
	task.run(mut host)
	assert host.restarted == '/Applications/Zed.app'
	assert host.modal_opened == 1
	assert host.quit_windows.len == 2
	assert host.commands[0].arguments[2] == '/Volumes/Zed/Zed.app/'
}

fn test_existing_install_priorities_and_fallback() {
	app := '/Volumes/Zed/Zed.app'.to_owned()
	mut system := FakeHost{system_exists:true,user_exists:true,fail_system:true}
	if _ := install_destination(&app,mut system) { assert false } else { assert err.msg().contains('failed to replace existing app at /Applications/Zed.app') }
	assert system.commands.len == 1
	mut user := FakeHost{user_exists:true}
	assert install_destination(&app,mut user) or { panic(err) } == '/Users/alice/Applications/Zed.app'
	assert user.commands.len == 1
	mut fallback := FakeHost{fail_system:true}
	assert install_destination(&app,mut fallback) or { panic(err) } == '/Users/alice/Applications/Zed.app'
	assert fallback.commands.len == 2
	mut missing := FakeHost{fail_system:true,home:none}
	if _ := install_destination(&app,mut missing) { assert false } else { assert err.msg() == 'could not determine a writable Applications directory' }
	mut failed := FakeHost{fail_system:true,fail_user:true}
	if _ := install_destination(&app,mut failed) { assert false } else { assert err.msg().contains('after system Applications copy failed') }
}

fn test_prompt_choices_failure_and_quit_cancel() {
	mut host := FakeHost{answer:2}
	request := MoveToApplicationsRequest{app_path:'/Volumes/Zed/Zed.app'}
	request.prompt(1,mut host) or { panic(err) }
	assert host.preference? == 'true'
	assert host.commands.len == 0
	session := new_session()
	init(&session,mut host)
	assert host.observed.len == 0
	mut failure := FakeHost{system_exists:true,fail_system:true}
	MoveToApplicationsRequest{app_path:'/Volumes/Zed/Zed.app'}.prompt(1,mut failure) or { panic(err) }
	assert failure.modal_finished == 1
	assert failure.errors.len == 1
	assert failure.restarted == ''
	mut canceled := FakeHost{allow_quit:false}
	path := '/Volumes/Zed/Zed.app'
	move_to_applications(&path,mut canceled) or { panic(err) }
	assert canceled.commands.len == 1
	assert canceled.restarted == ''
	mut decline := FakeHost{answer:1}
	MoveToApplicationsRequest{app_path:'/Volumes/Zed/Zed.app'}.prompt(1,mut decline) or { panic(err) }
	assert decline.commands.len == 0
}

fn test_modal_render_and_dismissal() {
	mut host := FakeHost{}
	mut modal := new_modal(new_focus_handle(9, no_release))
	assert !modal.on_before_dismiss()
	assert modal.fade_out_background()
	assert modal.focus_handle().id() == 9
	view := modal.render()
	assert view.width_rem == 20
	assert view.children[0].children[0].text == 'Installing Zed…'
	assert view.children[1].children[0].rotation_seconds == 3
	modal.finished(mut host)
	assert modal.on_before_dismiss()
	assert host.dismissed == 1
}

__global focus_releases int
fn record_focus_release(_ u64) { unsafe { focus_releases++ } }

fn test_focus_handles_retain_native_owner_until_last_clone() {
	unsafe { focus_releases = 0 }
	mut modal := new_modal(new_focus_handle(17, record_focus_release))
	mut retained := modal.focus_handle()
	modal.drop()
	assert unsafe { focus_releases } == 0
	assert retained.id() == 17
	retained.drop()
	assert unsafe { focus_releases } == 1
}
