// SPDX-License-Identifier: GPL-3.0-or-later
// Async filesystem/Node continuations; native calls retain cancellable requests.
module prettierstore

pub enum PackageStage {
	metadata
	create_directory
	install
	done
}

pub struct PackageTask {
mut:
	fs       Entity @[required]
	node     Entity @[required]
	config   Configuration
	packages []string
	request  ?Entity
	stage    PackageStage
	state    TaskState
	failure  string
}

pub fn install_prettier_packages(fs &Entity, plugins &[]string, node &Entity, config &Configuration, mut host Host) PackageTask {
	mut packages := plugins.clone()
	packages << 'prettier'
	return PackageTask{
		fs:       fs.clone()
		node:     node.clone()
		config:   config.clone()
		packages: packages
		request:  host.begin_metadata(fs, &config.default_dir)
	}
}

pub fn (task &PackageTask) error_message() string { return task.failure.clone() }

fn (mut task PackageTask) finish(state TaskState, message string) TaskState {
	task.state = state
	task.failure = message
	task.request = none
	task.stage = .done
	return state
}

fn (mut task PackageTask) install(mut host Host) {
	host.log('info', 'Installing default prettier and plugins: ${task.packages}')
	task.request = host.begin_npm_install_latest(&task.node, &task.config.default_dir, &task.packages)
	task.stage = .install
}

pub fn (mut task PackageTask) poll(mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.stage == .metadata {
		mut request := task.request_owner() or { return task.finish(.failed, 'metadata request missing') }
		defer { request.release() }
		result := host.poll_metadata(&request)
		if result.state == .pending { return .pending }
		if result.state == .failed {
			return task.finish(.failed, 'fetching FS metadata for default prettier dir ${debug_path(&task.config.default_dir)}: ${result.failure}')
		}
		if metadata := result.value {
			if !metadata.is_dir {
				return task.finish(.failed, 'default prettier dir ${debug_path(&task.config.default_dir)} is not a directory')
			}
			task.install(mut host)
		} else {
			task.request = host.begin_create_dir(&task.fs, &task.config.default_dir)
			task.stage = .create_directory
		}
	}
	if task.stage == .create_directory {
		mut request := task.request_owner() or { return task.finish(.failed, 'create directory request missing') }
		defer { request.release() }
		result := host.poll_void(&request)
		if result.state == .pending { return .pending }
		if result.state == .failed {
			return task.finish(.failed, 'creating default prettier dir ${debug_path(&task.config.default_dir)}: ${result.failure}')
		}
		task.install(mut host)
	}
	mut request := task.request_owner() or { return task.finish(.failed, 'package request missing') }
	defer { request.release() }
	result := host.poll_void(&request)
	if result.state == .pending { return .pending }
	if result.state == .failed {
		return task.finish(.failed, 'fetching formatter packages: ${result.failure}')
	}
	return task.finish(.ready, '')
}

pub struct SaveTask {
mut:
	fs        Entity @[required]
	path      string
	file_name string
	request   ?Entity
	state     TaskState
	failure   string
}

pub fn save_prettier_server_file(fs &Entity, config &Configuration, mut host Host) SaveTask {
	path := join_path(&config.default_dir, &config.server_file)
	return SaveTask{
		fs:        fs.clone()
		path:      path
		file_name: config.server_file.clone()
		request:   host.begin_save(fs, &path, &config.server_js, true)
	}
}

pub fn (task &SaveTask) error_message() string { return task.failure.clone() }

pub fn (mut task SaveTask) poll(mut host Host) TaskState {
	if task.state != .pending { return task.state }
	mut request := task.request_owner() or {
		task.failure = 'save request missing'
		task.state = .failed
		return .failed
	}
	defer { request.release() }
	result := host.poll_void(&request)
	if result.state == .pending { return .pending }
	task.state = result.state
	if result.state == .failed {
		task.failure = 'writing ${task.file_name} file at ${debug_path(&task.path)}: ${result.failure}'
	}
	task.request = none
	return task.state
}

pub enum ShouldWriteStage {
	is_file
	load
	done
}

pub struct ShouldWriteTask {
mut:
	fs      Entity @[required]
	path    string
	source  string
	request ?Entity
	stage   ShouldWriteStage
	state   TaskState
	result  bool
}

pub fn should_write_prettier_server_file(fs &Entity, config &Configuration, mut host Host) ShouldWriteTask {
	path := join_path(&config.default_dir, &config.server_file)
	return ShouldWriteTask{ fs: fs.clone(), path: path, source: config.server_js.clone(), request: host.begin_is_file(fs, &path) }
}

pub fn (task &ShouldWriteTask) should_write() bool { return task.result }

fn (mut task ShouldWriteTask) finish(value bool) TaskState {
	task.result = value
	task.request = none
	task.stage = .done
	task.state = .ready
	return .ready
}

pub fn (mut task ShouldWriteTask) poll(mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.stage == .is_file {
		mut request := task.request_owner() or { return task.finish(true) }
		defer { request.release() }
		result := host.poll_bool(&request)
		if result.state == .pending { return .pending }
		if result.state == .failed || !result.value { return task.finish(true) }
		task.request = host.begin_load(&task.fs, &task.path)
		task.stage = .load
	}
	mut request := task.request_owner() or { return task.finish(true) }
	defer { request.release() }
	result := host.poll_text(&request)
	if result.state == .pending { return .pending }
	if result.state == .failed { return task.finish(true) }
	return task.finish(result.value != task.source)
}

fn (value &PackageTask) request_owner() ?Entity {
	if request := value.request { return request.clone() }
	return none
}

fn (value &SaveTask) request_owner() ?Entity {
	if request := value.request { return request.clone() }
	return none
}

fn (value &ShouldWriteTask) request_owner() ?Entity {
	if request := value.request { return request.clone() }
	return none
}
