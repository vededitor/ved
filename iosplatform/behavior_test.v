module iosplatform

import sync.arc

const fixture = arc.new(Fixture{})

struct Fixture {
	data shared FixtureData
}

struct FixtureData {
mut:
	next             u64 = 100
	drops            map[u64]int
	calls            []string
	logs             []string
	observers        []arc.Weak[Payload]
	display_tasks    []arc.Weak[Payload]
	background       []arc.Weak[Payload]
	scene            bool        = true
	windows          []u64       = [u64(10), 11]
	key              u64         = 11
	legacy           u64         = 10
	roots            map[u64]u64 = {
		u64(10): 20
		u64(11): 21
	}
	presented        map[u64]u64
	safari           []u64
	dark             bool
	valid_url        bool = true
	clipboard        []string
	replace_callback bool
	window_failure   bool
	keychain_failure bool
	credentials      []Credentials
}

fn reset_fixture() {
	f := fixture.get()
	lock f.data {
		for f.data.observers.len > 0 {
			mut weak := f.data.observers.pop()
			weak.drop()
		}
		for f.data.display_tasks.len > 0 {
			mut weak := f.data.display_tasks.pop()
			weak.drop()
		}
		for f.data.background.len > 0 {
			mut weak := f.data.background.pop()
			weak.drop()
		}
		f.data = FixtureData{}
	}
}

fn release_token(id u64) {
	f := fixture.get()
	lock f.data {
		f.data.drops[id]++
	}
}

fn token(id u64) Resource { return native_resource(id, unsafe { static_release(release_token) }) }

fn fresh_token() Resource {
	f := fixture.get()
	mut id := u64(0)
	lock f.data {
		id = f.data.next
		f.data.next++
	}
	return token(id)
}

fn record(value string) {
	f := fixture.get()
	lock f.data {
		f.data.calls << value
	}
}

fn calls() []string {
	f := fixture.get()
	rlock f.data {
		return f.data.calls.clone()
	}
	return []string{}
}

fn drops(id u64) int {
	f := fixture.get()
	rlock f.data {
		return f.data.drops[id]
	}
	return 0
}

fn create_resource(_ &Resource, kind ResourceKind, dependencies &NativeObjects) Resource {
	if kind == .background_executor || kind == .foreground_executor {
		assert dependencies.values.len == 1
		record('${kind}:${dependencies.values[0].id()}')
	}
	return fresh_token()
}

struct ObserverLease implements Owned, Drop {
	id u64
mut:
	notifier DisplayNotifier
}

fn (lease &ObserverLease) identity() u64 { return lease.id }

fn (mut lease ObserverLease) drop() {
	lease.notifier.drop()
	release_token(lease.id)
}

fn add_observer(_ &Resource, kind DisplayNotification, notifier DisplayNotifier) Resource {
	observer := unsafe { resource(ObserverLease{ id: u64(200) + u64(kind), notifier: notifier }) }
	weak := observer.downgrade()
	f := fixture.get()
	lock f.data {
		f.data.observers << weak
	}
	return observer
}

fn remove_observer(_ &Resource, observer &Resource) { record('remove:${observer.id()}') }

struct DisplayLease implements Owned, Drop {
	id u64
mut:
	task DisplayTask
}

fn (lease &DisplayLease) identity() u64 { return lease.id }

fn (mut lease DisplayLease) drop() {
	lease.task.drop()
	release_token(lease.id)
}

fn spawn_display(_ &Resource, _ &Resource, task DisplayTask) Resource {
	handle := unsafe { resource(DisplayLease{ id: 300, task: task }) }
	weak := handle.downgrade()
	f := fixture.get()
	lock f.data {
		f.data.display_tasks << weak
	}
	return handle
}

fn notify_display(index int) {
	f := fixture.get()
	mut refs := []arc.Weak[Payload]{}
	rlock f.data {
		refs << f.data.observers[index].clone()
	}
	mut weak := refs.pop()
	mut owner := weak.upgrade() or { panic('observer expired') }
	payload := owner.get()
	if payload is ObserverLease { payload.notifier.notify() } else { panic('wrong observer') }
	owner.drop()
	weak.drop()
}

fn pump_displays() {
	f := fixture.get()
	mut refs := []arc.Weak[Payload]{}
	rlock f.data {
		refs << f.data.display_tasks[0].clone()
	}
	mut weak := refs.pop()
	mut owner := weak.upgrade() or { panic('task expired') }
	payload := owner.get()
	if payload is DisplayLease { payload.task.pump() } else { panic('wrong task') }
	owner.drop()
	weak.drop()
}

fn main_thread(_ &Resource) bool { return true }

fn scene_windows(_ &Resource) SceneWindows {
	f := fixture.get()
	mut values := []Resource{}
	mut has_scene := false
	rlock f.data {
		has_scene = f.data.scene
		for id in f.data.windows { values << token(id) }
	}
	return SceneWindows{ has_scene: has_scene, windows: NativeObjects{ values: values } }
}

fn legacy_window(_ &Resource) NativeObjects {
	f := fixture.get()
	rlock f.data {
		return NativeObjects{
			values: if f.data.legacy == 0 {
				[]Resource{}
			} else {
				[token(f.data.legacy)]
			}
		}
	}
	return NativeObjects{}
}

fn is_key(_ &Resource, window &Resource) bool {
	f := fixture.get()
	rlock f.data {
		return window.id() == f.data.key
	}
	return false
}

fn root_controller(_ &Resource, window &Resource) NativeObjects {
	f := fixture.get()
	mut id := u64(0)
	rlock f.data {
		id = f.data.roots[window.id()]
	}
	return NativeObjects{ values: if id == 0 { []Resource{} } else { [token(id)] } }
}

fn presented_controller(_ &Resource, controller &Resource) NativeObjects {
	f := fixture.get()
	mut id := u64(0)
	rlock f.data {
		id = f.data.presented[controller.id()]
	}
	return NativeObjects{ values: if id == 0 { []Resource{} } else { [token(id)] } }
}

fn is_safari(_ &Resource, controller &Resource) bool {
	f := fixture.get()
	rlock f.data {
		return controller.id() in f.data.safari
	}
	return false
}

fn style(_ &Resource, _ &Resource) ControllerStyle {
	f := fixture.get()
	rlock f.data {
		return if f.data.dark { .dark } else { .unspecified }
	}
	return .unspecified
}

fn dismiss(_ &Resource, controller &Resource, animated bool) {
	record('dismiss:${controller.id()}:${animated}')
}

fn parse_url(_ &Resource, url &string) NativeObjects {
	record('parse:${*url}')
	f := fixture.get()
	mut valid := false
	rlock f.data {
		valid = f.data.valid_url
	}
	return NativeObjects{ values: if valid { [token(500)] } else { []Resource{} } }
}

fn make_safari(_ &Resource, url &Resource) Resource {
	assert url.id() == 500
	return token(501)
}

fn present(_ &Resource, host &Resource, browser &Resource, animated bool) {
	record('present:${host.id()}:${browser.id()}:${animated}')
}

fn system_open(_ &Resource, url &Resource) { record('system:${url.id()}') }

fn all_displays(_ &Resource) NativeObjects {
	return NativeObjects{ values: [token(601), token(602)] }
}

fn main_display(_ &Resource) Resource { return token(601) }

fn create_window(_ &Resource, handle u64, params WindowParams, _ &IosPlatform) !Resource {
	record('create:${handle}:${params.title}:${params.width}:${params.height}')
	f := fixture.get()
	rlock f.data {
		if f.data.window_failure { return error('window creation failed') }
	}
	return token(700)
}

fn register_window(_ &Resource, window &Resource) { record('register:${window.id()}') }

fn bundle_path(_ &Resource) string { return '/App/Zed.app' }

fn pasteboard_set(_ &Resource, text &string) {
	f := fixture.get()
	lock f.data {
		f.data.clipboard = [text.clone()]
	}
}

fn pasteboard_get(_ &Resource) ?string {
	f := fixture.get()
	rlock f.data {
		if f.data.clipboard.len > 0 { return f.data.clipboard[0].clone() }
	}
	return none
}

fn thermal(_ &Resource) ThermalState { return .serious }

fn power(_ &Resource) PowerMode { return .low_power }

fn native_log(_ &Resource, level LogLevel, message &string) {
	f := fixture.get()
	lock f.data {
		f.data.logs << '${level}:${*message}'
	}
}

fn make_callback(id u64) Callback {
	return Callback{ capture: token(id), dispatch: unsafe { callback_dispatch(invoke_callback) } }
}

fn invoke_callback(capture &Resource, platform &IosPlatform, event CallbackEvent) bool {
	record('callback:${capture.id()}:${event.urls.join(',')}:${event.phase}')
	f := fixture.get()
	mut replace := false
	lock f.data {
		replace = f.data.replace_callback
		f.data.replace_callback = false
	}
	if replace { platform.on_displays_changed(make_callback(99)) }
	return false
}

fn run_application(_ &Resource, platform &IosPlatform, launch Callback) {
	launch.call_once(platform, CallbackEvent{ action: 'launch' })
}

struct ProcessLease implements Owned, Drop {
	id u64
mut:
	callback Callback
	executor Resource
}

fn (lease &ProcessLease) identity() u64 { return lease.id }

fn (mut lease ProcessLease) drop() {
	lease.callback.drop()
	lease.executor.drop()
	release_token(lease.id)
}

fn process_observer(_ &Resource, executor &Resource, callback Callback) Resource {
	id := callback.capture.id() + 1000
	return unsafe { resource(ProcessLease{ id: id, callback: callback, executor: executor.clone() }) }
}

fn mock_api() NativeApi {
	return unsafe {
		native_api(NativeApiDefinition{
			create_resource:         create_resource
			add_display_observer:    add_observer
			remove_display_observer: remove_observer
			spawn_display_task:      spawn_display
			run_application:         run_application
			is_main_thread:          main_thread
			scene_windows:           scene_windows
			legacy_key_window:       legacy_window
			is_key_window:           is_key
			root_controller:         root_controller
			presented_controller:    presented_controller
			is_safari_controller:    is_safari
			controller_style:        style
			dismiss_controller:      dismiss
			parse_url:               parse_url
			safari_init_with_url:    make_safari
			present_controller:      present
			open_url_system:         system_open
			all_displays:            all_displays
			main_display:            main_display
			create_window:           create_window
			register_window:         register_window
			bundle_path:             bundle_path
			set_pasteboard_string:   pasteboard_set
			pasteboard_string:       pasteboard_get
			thermal_state:           thermal
			power_mode:              power
			observe_thermal:         process_observer
			observe_power:           process_observer
			log:                     native_log
			spawn_background:        spawn_background
			keychain_write:          keychain_write
			keychain_read:           keychain_read
			keychain_delete:         keychain_delete
		})
	}
}

struct JobData {
mut:
	jobs    []CredentialJob
	senders []Sender
}

struct JobLease implements Owned, Drop {
	id   u64
	data shared JobData
}

fn (lease &JobLease) identity() u64 { return lease.id }

fn (mut lease JobLease) drop() {
	mut jobs := []CredentialJob{}
	mut senders := []Sender{}
	lock lease.data {
		for lease.data.jobs.len > 0 { jobs << lease.data.jobs.pop() }
		for lease.data.senders.len > 0 { senders << lease.data.senders.pop() }
	}
	for mut job in jobs { job.drop() }
	for mut sender in senders { sender.drop() }
	release_token(lease.id)
}

fn spawn_background(_ &Resource, _ &Resource, job CredentialJob) Task {
	sender, receiver := channel()
	handle := unsafe { resource(JobLease{ id: 800, data: JobData{ jobs: [job], senders: [sender] } }) }
	weak := handle.downgrade()
	f := fixture.get()
	lock f.data {
		f.data.background << weak
	}
	return Task{ receiver: receiver, native: [handle] }
}

fn finish_background(index int) {
	f := fixture.get()
	mut refs := []arc.Weak[Payload]{}
	rlock f.data {
		refs << f.data.background[index].clone()
	}
	mut weak := refs.pop()
	mut owner := weak.upgrade() or { panic('job cancelled') }
	payload := owner.get()
	if payload is JobLease {
		mut jobs := []CredentialJob{}
		mut senders := []Sender{}
		lock payload.data {
			if payload.data.jobs.len > 0 {
				jobs << payload.data.jobs.pop()
				senders << payload.data.senders.pop()
			}
		}
		if jobs.len > 0 {
			job := jobs.pop()
			mut sender := senders.pop()
			assert sender.send(job.execute())
			sender.drop()
		}
	} else {
		panic('wrong background job')
	}
	owner.drop()
	weak.drop()
}

fn keychain_write(_ &Resource, url &string, username &string, password &[]u8) ! {
	record('write:${*url}:${*username}:${password.hex()}')
	f := fixture.get()
	lock f.data {
		if f.data.keychain_failure { return error('keychain failure') }
		f.data.credentials = [Credentials{ username: username.clone(), password: password.clone() }]
	}
}

fn keychain_read(_ &Resource, url &string) !CredentialResult {
	record('read:${*url}')
	f := fixture.get()
	rlock f.data {
		if f.data.keychain_failure { return error('keychain failure') }
		return CredentialResult{ credentials: f.data.credentials.clone() }
	}
	return CredentialResult{}
}

fn keychain_delete(_ &Resource, url &string) ! {
	record('delete:${*url}')
	f := fixture.get()
	lock f.data {
		if f.data.keychain_failure { return error('keychain failure') }
		f.data.credentials = []Credentials{}
	}
}

fn test_shared_state_display_queue_and_final_release() {
	reset_fixture()
	mut platform := new_platform(token(1), mock_api())
	mut second := platform.clone()
	mut weak := platform.downgrade()
	platform.on_displays_changed(make_callback(70))
	notify_display(0)
	notify_display(1)
	notify_display(2)
	assert calls().filter(it.starts_with('callback:')).len == 0
	pump_displays()
	assert calls().filter(it.starts_with('callback:70:')).len == 3
	mut text1 := platform.text_system()
	mut text2 := second.text_system()
	assert text1.id() == text2.id()
	assert text1.inner.strong_count() == 3
	text1.drop()
	text2.drop()
	platform.drop()
	assert second.inner.strong_count() == 1
	second.on_displays_changed(make_callback(71))
	assert drops(70) == 1
	second.drop()
	assert weak.upgrade() == none
	weak.drop()
	assert calls().filter(it.starts_with('remove:')) == ['remove:200', 'remove:201', 'remove:202']
	assert drops(200) == 1 && drops(201) == 1 && drops(202) == 1 && drops(300) == 1
	assert drops(71) == 1 && drops(1) == 1
	reset_fixture()
}

fn test_reentrant_callback_replacement_and_non_vetoing_quit() {
	reset_fixture()
	mut platform := new_platform(token(1), mock_api())
	platform.on_displays_changed(make_callback(80))
	f := fixture.get()
	lock f.data {
		f.data.replace_callback = true
	}
	notify_display(0)
	pump_displays()
	assert drops(80) == 1
	notify_display(0)
	pump_displays()
	assert calls().filter(it.starts_with('callback:99:')).len == 1
	platform.on_quit(make_callback(81))
	assert platform.deliver(.quit, CallbackEvent{})
	platform.on_open_urls(make_callback(82))
	platform.deliver(.open_urls, CallbackEvent{ urls: ['zed://file'] })
	platform.on_app_lifecycle(make_callback(83))
	platform.deliver(.lifecycle, CallbackEvent{ phase: .background })
	platform.on_memory_warning(make_callback(84))
	platform.deliver(.memory_warning, CallbackEvent{})
	assert 'callback:82:zed://file:foreground' in calls()
	assert 'callback:83::background' in calls()
	platform.drop()
	for id in [u64(99), 81, 82, 83, 84] {
		assert drops(id) == 1
	}
	reset_fixture()
}

fn test_controller_selection_traversal_browser_dismissal_and_appearance() {
	reset_fixture()
	mut platform := new_platform(token(1), mock_api())
	f := fixture.get()
	mut root := platform.root_view_controller()
	assert root.values[0].id() == 21
	root.drop()
	lock f.data {
		f.data.key = 0
	}
	root = platform.root_view_controller()
	assert root.values[0].id() == 20
	root.drop()
	lock f.data {
		f.data.scene = false
		f.data.legacy = 11
		f.data.presented = {
			u64(21): 30
			u64(30): 31
		}
		f.data.safari = [u64(31)]
		f.data.dark = true
	}
	root = platform.presented_view_controller()
	assert root.values[0].id() == 31
	root.drop()
	assert platform.window_appearance() == .dark
	platform.activate(true)
	assert 'dismiss:31:true' in calls()
	lock f.data {
		f.data.safari = [u64(21)]
		f.data.presented = map[u64]u64{}
		f.data.dark = false
	}
	platform.dismiss_presented_browser()
	assert calls().filter(it.starts_with('dismiss:')).len == 1
	assert platform.window_appearance() == .light
	lock f.data {
		f.data.legacy = 0
	}
	assert platform.window_appearance() == .light
	root = platform.root_view_controller()
	assert root.values.len == 0
	root.drop()
	platform.drop()
	reset_fixture()
}

fn test_url_routing_and_parse_failure() {
	reset_fixture()
	mut platform := new_platform(token(1), mock_api())
	f := fixture.get()
	lock f.data {
		f.data.presented = {
			u64(21): 30
		}
	}
	open_test_url(&platform, 'https://zed.dev')
	assert 'present:30:501:true' in calls()
	open_test_url(&platform, 'mailto:contact@zed.dev')
	assert calls().filter(it == 'system:500').len == 1
	lock f.data {
		f.data.windows = []u64{}
	}
	open_test_url(&platform, 'http://example.test')
	assert calls().filter(it == 'system:500').len == 2
	lock f.data {
		f.data.valid_url = false
	}
	open_test_url(&platform, 'invalid')
	assert calls().filter(it == 'system:500').len == 2
	rlock f.data {
		assert f.data.logs.any(it.contains('Could not parse URL: invalid'))
	}
	platform.drop()
	reset_fixture()
}

fn test_window_display_layout_and_bundle_paths() {
	reset_fixture()
	mut platform := new_platform(token(1), mock_api())
	f := fixture.get()
	mut window := platform.open_window(9, WindowParams{ title: 'Zed', width: 800, height: 600 }) or { panic(err) }
	assert window.id() == 700
	window.drop()
	assert calls().filter(it.starts_with('register:')) == ['register:700']
	lock f.data {
		f.data.window_failure = true
	}
	if mut unexpected := platform.open_window(10, WindowParams{}) {
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == 'window creation failed'
	}
	assert calls().filter(it.starts_with('register:')).len == 1
	mut displays := platform.displays()
	assert displays.values.len == 2
	displays.drop()
	mut primary := platform.primary_display()
	assert primary.values[0].id() == 601
	primary.drop()
	assert platform.active_window() == none
	assert platform.platform_info().os == .ios
	assert platform.keyboard_layout().id() == 'ios-default' && platform.keyboard_layout().name() == 'iOS Default'
	assert platform.app_path() or { panic(err) } == '/App/Zed.app'
	name := 'cli'
	assert platform.path_for_auxiliary_executable(&name) or { panic(err) } == '/App/Zed.app/cli'
	absolute := '/absolute/cli'
	assert platform.path_for_auxiliary_executable(&absolute) or { panic(err) } == '/absolute/cli'
	platform.drop()
	reset_fixture()
}

fn test_clipboard_and_process_subscription_replacement() {
	reset_fixture()
	mut platform := new_platform(token(1), mock_api())
	assert platform.read_from_clipboard() == none
	platform.write_to_clipboard(ClipboardItem{ bytes: [u8(1), 2] })
	assert platform.read_from_clipboard() == none
	platform.write_to_clipboard(ClipboardItem{ text: 'text', bytes: [u8(9)] })
	item := platform.read_from_clipboard() or { panic('missing clipboard text') }
	assert item.text or { '' } == 'text'
	assert platform.thermal_state() == .serious && platform.power_mode() == .low_power
	platform.on_thermal_state_change(make_callback(50))
	platform.on_thermal_state_change(make_callback(51))
	platform.on_power_mode_change(make_callback(52))
	platform.on_power_mode_change(make_callback(53))
	assert drops(50) == 1 && drops(1050) == 1 && drops(52) == 1 && drops(1052) == 1
	platform.drop()
	assert drops(51) == 1 && drops(1051) == 1 && drops(53) == 1 && drops(1053) == 1
	reset_fixture()
}

fn test_deferred_owned_credential_jobs_and_cancellation() {
	reset_fixture()
	mut platform := new_platform(token(1), mock_api())
	f := fixture.get()
	mut url := 'service'
	mut user := 'alice'
	mut password := [u8(1), 2]
	mut write := platform.write_credentials(&url, &user, &password)
	url = 'changed'
	user = 'changed'
	password[0] = 9
	assert write.try_receive() == none
	finish_background(0)
	result := write.try_receive() or { panic('missing write') }
	result.ensure() or { panic(err) }
	assert 'write:service:alice:0102' in calls()
	write.drop()
	service := 'service'
	mut read := platform.read_credentials(&service)
	finish_background(1)
	read_result := read.try_receive() or { panic('missing read') }
	assert read_result.credentials[0].username == 'alice' && read_result.credentials[0].password == [
		u8(1),
		2,
	]
	read.drop()
	mut delete := platform.delete_credentials(&service)
	finish_background(2)
	delete_result := delete.try_receive() or { panic('missing delete') }
	delete_result.ensure() or { panic(err) }
	delete.drop()
	lock f.data {
		f.data.keychain_failure = true
	}
	bad := 'bad'
	mut failed := platform.read_credentials(&bad)
	finish_background(3)
	failed_result := failed.try_receive() or { panic('missing failure') }
	assert failed_result.errors == ['keychain failure']
	failed.drop()
	cancel_url := 'cancelled'
	mut cancelled := platform.read_credentials(&cancel_url)
	cancelled.drop()
	assert calls().filter(it == 'read:cancelled').len == 0
	assert drops(800) == 5
	platform.drop()
	assert drops(1) == 1
	reset_fixture()
}

fn test_launch_unsupported_operations_ready_tasks_and_receiver_drop() {
	reset_fixture()
	mut platform := new_platform(token(1), mock_api())
	platform.run(make_callback(40))
	assert drops(40) == 1
	platform.on_reopen(make_callback(41))
	platform.on_system_wake(make_callback(42))
	platform.on_system_sleep(make_callback(43))
	platform.on_app_menu_action(make_callback(44))
	platform.on_will_open_app_menu(make_callback(45))
	platform.on_validate_app_menu_command(make_callback(46))
	platform.on_keyboard_layout_change(make_callback(47))
	for id in [u64(41), 42, 43, 44, 45, 46, 47] {
		assert drops(id) == 1
	}
	assert !platform.is_cursor_visible() && platform.should_auto_hide_scrollbars() && !platform.can_select_mixed_files_and_dirs()
	scheme := 'zed'
	mut registration := platform.register_url_scheme(&scheme)
	registered := registration.try_receive() or { panic('scheme pending') }
	registered.ensure() or { panic(err) }
	registration.drop()
	mut paths := platform.prompt_for_paths(PathPromptOptions{})
	path_result := paths.try_receive() or { panic('paths pending') }
	assert path_result.errors == ['File picker not yet implemented for iOS']
	paths.drop()
	directory := '/tmp'
	mut save := platform.prompt_for_new_path(&directory, none)
	save_result := save.try_receive() or { panic('save pending') }
	assert save_result.errors == ['Save dialog not yet implemented for iOS']
	save.drop()
	reason := 'work'
	mut idle := platform.prevent_idle_sleep(&reason)
	idle_result := idle.try_receive() or { panic('idle pending') }
	assert idle_result.errors.len == 1
	idle.drop()
	mut sender, mut receiver := channel()
	receiver.drop()
	assert !sender.send(TaskResult{})
	sender.drop()
	platform.quit()
	platform.restart(none, []string{})
	platform.hide()
	platform.hide_other_apps()
	platform.unhide_other_apps()
	platform.drop()
	reset_fixture()
}

fn open_test_url(platform &IosPlatform, url string) { platform.open_url(&url) }
