// SPDX-License-Identifier: GPL-3.0-or-later
module predictionsetup

pub struct KeyLoadTask implements Owned, Drop {
mut:
	operations []NativeLease
	pages      []WeakHandle
	completed  bool
}

pub fn (mut task KeyLoadTask) drop() {
	task.completed = true
	// Replacing these owners releases their elements and backing allocations.
	task.operations = []NativeLease{}
	task.pages = []WeakHandle{}
}

pub fn (mut task KeyLoadTask) poll(mut runtime Runtime) bool {
	if task.completed { return true }
	if runtime.poll_key_load(&task.operations[0]) == .pending {
		runtime.register_key_load_wait(&task.operations[0])
		return false
	}
	// task.await.ok(): both success and failure continue to the weak notification.
	task.operations = []NativeLease{}
	task.completed = true
	if mut page := task.pages[0].upgrade() {
		runtime.notify_page(&page)
		page.drop()
	}
	task.pages = []WeakHandle{}
	return true
}

pub struct KeyedLoad implements Owned, Drop {
pub mut:
	key string
mut:
	task          KeyLoadTask
	used_in_frame bool
}

pub fn (mut entry KeyedLoad) drop() {
	entry.key = ''
	entry.task.drop()
}

// A native window retains this state for the corresponding use_state scope.
// Discarding a keyed scope cancels its retained operation through Drop.
pub struct WindowState implements Owned, Drop {
mut:
	loads                 []KeyedLoad
	copilot               []Handle
	frame_active          bool
	copilot_used_in_frame bool
}

pub fn (mut window WindowState) drop() {
	window.loads = []KeyedLoad{}
	window.copilot = []Handle{}
}

pub fn (mut window WindowState) begin_frame() {
	assert !window.frame_active
	window.frame_active = true
	window.copilot_used_in_frame = false
	for index in 0 .. window.loads.len { window.loads[index].used_in_frame = false }
}

pub fn (mut window WindowState) end_frame() {
	assert window.frame_active
	mut retained := []KeyedLoad{}
	for window.loads.len > 0 {
		mut entry := window.loads.pop_left()
		if entry.used_in_frame {
			retained << entry
		} else {
			entry.drop()
		}
	}
	window.loads = retained
	if !window.copilot_used_in_frame { window.copilot = []Handle{} }
	window.frame_active = false
}

pub fn (window &WindowState) retained_load_count() int { return window.loads.len }

pub fn (mut window WindowState) poll_loads(mut runtime Runtime) {
	for index in 0 .. window.loads.len {
		window.loads[index].task.poll(mut runtime)
	}
}

pub fn (mut window WindowState) release_key(key &string) bool {
	mut kept := []KeyedLoad{}
	mut removed := false
	for window.loads.len > 0 {
		mut entry := window.loads.pop_left()
		if entry.key == *key {
			entry.drop()
			removed = true
		} else {
			kept << entry
		}
	}
	window.loads = kept
	return removed
}

fn (mut window WindowState) use_keyed_load(key string, state &Handle, current_url CurrentUrl,
	credentials &Handle, page WeakHandle, mut runtime Runtime) {
	mut capture := KeyedLoad{ key: key, task: KeyLoadTask{ pages: [page] }, used_in_frame: true }
	for index in 0 .. window.loads.len {
		if window.loads[index].key == capture.key {
			window.loads[index].used_in_frame = true
			capture.drop()
			return
		}
	}
	// The URL is evaluated again in the initializer, independently of the key.
	operation := runtime.load_key_if_needed(state, current_url(mut runtime), credentials.clone())
	capture.task.operations << operation
	window.loads << capture
	runtime.schedule_key_load_poll()
}

fn (mut window WindowState) copilot_view(mut runtime Runtime) Handle {
	window.copilot_used_in_frame = true
	if window.copilot.len == 0 {
		window.copilot << runtime.new_copilot_configuration(CopilotAuthentication{}, .edit_prediction)
	}
	return window.copilot[0].clone()
}

pub struct WriteKeyCallback implements Owned {
	state       Handle
	current_url CurrentUrl @[required]
}

pub fn new_key_writer(state Handle, current_url CurrentUrl) WriteKeyCallback {
	return WriteKeyCallback{ state: state, current_url: current_url }
}

pub fn (callback &WriteKeyCallback) write(value ?string, mut runtime Runtime) {
	credentials := runtime.global_credentials_provider()
	url := callback.current_url(mut runtime)
	task := runtime.store_key(&callback.state, url, value, credentials)
	runtime.detach_and_log_error(task)
}

pub fn (callback &WriteKeyCallback) confirm(value ?string, mut runtime Runtime) {
	mut input := KeyInput{}
	if key := value {
		input.values << key
	}
	if input.values.len > 0 && input.values[0].len > 0 {
		callback.write(input.values.pop(), mut runtime)
		return
	}
	callback.write(none, mut runtime)
}

struct KeyInput implements Owned {
mut:
	values []string
}
