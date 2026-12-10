// vtest vflags: -ownership
module settingsfile

import sync.arc

__global (
	watch_release_count int
	receiver_release_count int
)
fn count_watch_release(_ u64) { watch_release_count++ }
fn count_receiver_release(_ u64) { receiver_release_count++ }

struct TestHost {
mut:
	files map[string]string
	canonical map[string]string
	messages []string
	watched []string
	tasks []WatchTask
	events []PathEvent
	poll_kind PollKind = .pending
	send_failed bool
	updates int
	json string
	watch_release fn (u64) = no_close
	receiver_release fn (u64) = no_close
}
fn (mut host TestHost) new_channel() SettingsReceiver { return SettingsReceiver{id: 7, close: host.receiver_release} }
fn (mut host TestHost) canonicalize(_ &FsIdentity, path &string) !string {
	if actual := host.canonical[*path] { return actual.clone() }
	return error('not canonicalized')
}
fn (mut host TestHost) load(_ &FsIdentity, path &string) !string {
	if value := host.files[*path] { return value.clone() }
	return error('missing file')
}
fn (mut host TestHost) metadata_exists(_ &FsIdentity, path &string) !bool { return *path in host.files }
fn (mut host TestHost) watch(_ &FsIdentity, path &string, latency int) WatchStream {
	assert latency == 100
	host.watched << path.clone()
	return WatchStream{id: 99, close: host.watch_release}
}
fn (mut host TestHost) next_events(_ u64) EventPoll { return EventPoll{host.poll_kind, host.events.clone()} }
fn (mut host TestHost) send(id u64, contents string) ! {
	assert id == 7
	if host.send_failed { return error('receiver closed') }
	host.messages << contents
}
fn (mut host TestHost) detach(task WatchTask) { host.tasks << task }
fn (mut host TestHost) update_global_settings(_ arc.Arc[FsIdentity], update SettingsUpdate) {
	mut content := SettingsContent{json: '{}'.to_owned()}
	app := Ui2App{1}
	update(mut content, &app)
	host.json = content.json
	host.updates++
}
fn (mut host TestHost) update_global_settings_with_completion(fs arc.Arc[FsIdentity], update SettingsUpdate) CompletionReceiver {
	host.update_global_settings(fs, update)
	return CompletionReceiver{id: 8}
}

fn test_file_initial_empty_canonical_watch_reload_and_stream_end() {
	fs := arc.new(FsIdentity{1})
	mut host := TestHost{canonical: {'link/settings': 'real/settings'}, files: {'real/settings': 'A'}}
	receiver, mut task := watch_config_file(fs.clone(), 'link/settings'.to_owned(), mut host)
	assert receiver.id == 7
	assert task.poll(mut host)
	assert host.watched == ['real/settings'] && host.messages == ['A']
	host.files['real/settings'] = 'B'
	host.poll_kind = .batch
	assert task.poll(mut host)
	assert host.messages == ['A', 'B']
	host.files.delete('real/settings')
	assert task.poll(mut host)
	assert host.messages.len == 2
	host.poll_kind = .end
	assert !task.poll(mut host) && task.is_finished()
	_, mut missing := watch_config_file(fs.clone(), 'missing'.to_owned(), mut host)
	assert missing.poll(mut host)
	assert host.messages.last() == ''
}

fn test_directory_rescan_removal_untracked_events_and_unique_paths() {
	fs := arc.new(FsIdentity{1})
	mut host := TestHost{files: {'/cfg/a': 'A', '/cfg/b': 'B'}}
	receiver := watch_config_dir(fs.clone(), '/cfg'.to_owned(), ['/cfg/a'.to_owned(), '/cfg/b'.to_owned(), '/cfg/a'.to_owned()], mut host)
	assert receiver.id == 7 && host.tasks.len == 1
	mut task := host.tasks.pop()
	assert task.poll(mut host)
	assert host.messages == ['A', 'B']
	host.files['/cfg/a'] = 'AA'
	host.poll_kind = .batch
	host.events = [PathEvent{'/cfg/a', .rescan}]
	assert task.poll(mut host)
	assert host.messages == ['A', 'B', 'AA', 'B']
	host.files['/cfg/b'] = 'BB'
	host.events = [PathEvent{'/cfg', .rescan}]
	assert task.poll(mut host)
	assert host.messages[4..] == ['AA', 'BB']
	host.events = [PathEvent{'/cfg/a', .removed}, PathEvent{'/elsewhere', .rescan}]
	assert task.poll(mut host)
	assert host.messages.last() == '' && host.messages.len == 7
	host.send_failed = true
	host.events = [PathEvent{'/cfg/b', .changed}]
	assert !task.poll(mut host)
}

fn test_channel_close_stops_before_directory_watch() {
	fs := arc.new(FsIdentity{1})
	mut host := TestHost{files: {'/cfg/a': 'A'}, send_failed: true}
	_ := watch_config_dir(fs.clone(), '/cfg'.to_owned(), ['/cfg/a'.to_owned()], mut host)
	mut task := host.tasks.pop()
	assert !task.poll(mut host)
	assert host.watched.len == 0
}

fn update_probe(mut content SettingsContent, app &Ui2App) {
	assert app.id == 1
	content.json = '{"theme":"dark"}'.to_owned()
}
fn test_settings_update_forwards_owned_service_and_completion() {
	fs := arc.new(FsIdentity{1})
	mut host := TestHost{}
	update_settings_file(fs.clone(), update_probe, mut host)
	completion := update_settings_file_with_completion(fs.clone(), update_probe, mut host)
	assert completion.id == 8 && host.updates == 2
	assert host.json == '{"theme":"dark"}'
}

fn watch_scope() arc.Weak[FsIdentity] {
	fs := arc.new(FsIdentity{1})
	mut host := TestHost{watch_release: count_watch_release, receiver_release: count_receiver_release}
	receiver, mut task := watch_config_file(fs.clone(), 'settings.json'.to_owned(), mut host)
	assert receiver.id == 7 && task.poll(mut host)
	return fs.downgrade()
}

fn test_scope_drops_channel_watch_and_final_fs_owner() {
	watch_release_count = 0
	receiver_release_count = 0
	weak := watch_scope()
	assert watch_release_count == 1
	assert receiver_release_count == 1
	assert weak.upgrade() == none
}
