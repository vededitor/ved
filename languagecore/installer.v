// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

fn debug_log(text string) {
	$if debug {
		eprintln(text)
	} $else {
		release_owned(text)
	}
}

fn into_optional[T](value ?T) OptionalValue[T] {
	if item := value { return some_value(item) }
	return OptionalValue[T]{}
}

pub fn try_fetch_server_binary(owner SharedAdapter, delegate SharedDelegate, container string, pre_release bool) Future[LanguageServerBinary] {
	return future[FetchServerTask, LanguageServerBinary](FetchServerTask{ owner: owner, delegate: delegate, container: container, pre_release: pre_release })
}

struct FetchServerTask implements Owned {
	owner       SharedAdapter
	delegate    SharedDelegate
	container   string
	pre_release bool
}

fn (mut task FetchServerTask) run(mut cx AsyncApp) !LanguageServerBinary {
	name := task.owner.get().name()
	defer { release_owned(name) }
	debug_log('fetching latest version of language server ${name.text}')
	task.delegate.get().update_status(name.clone(), BinaryStatus{ kind: .checking_for_update })
	mut version := some_value(task.owner.get().fetch_latest_server_version(&task.delegate, task.pre_release, mut cx).wait(mut cx)!)
	defer { version.drop() }
	check := task.owner.get().check_if_version_installed(&version.values[0], &task.container, &task.delegate)
	mut installed := await_background(check, &cx)!
	defer { installed.drop() }
	if installed.present() {
		debug_log('language server ${name.text} is already installed')
		task.delegate.get().update_status(name.clone(), BinaryStatus{ kind: .none })
		return installed.values.pop()
	}
	debug_log('downloading language server ${name.text}')
	task.delegate.get().update_status(name.clone(), BinaryStatus{ kind: .downloading })
	latest := version.values.pop()
	version.values = []ServerVersion{}
	download := task.owner.get().fetch_server_binary(latest, task.container.clone(), &task.delegate)
	binary := await_background(download, &cx) or {
		task.delegate.get().update_status(name.clone(), BinaryStatus{ kind: .none })
		return err
	}
	task.delegate.get().update_status(name.clone(), BinaryStatus{ kind: .none })
	return binary
}

pub fn get_language_server_command(owner SharedAdapter, delegate SharedDelegate, toolchain ?Toolchain, options LanguageServerBinaryOptions, cache CellGuard[BinaryCache], cx AsyncApp) Future[LanguageServerBinaryLocations] {
	return future[ServerCommandTask, LanguageServerBinaryLocations](ServerCommandTask{ owner: owner, delegate: delegate, toolchain: into_optional(toolchain), options: options, guards: [cache], context: cx })
}

struct ServerCommandTask implements Owned, Drop {
mut:
	owner     SharedAdapter
	delegate  SharedDelegate
	toolchain OptionalValue[Toolchain]
	options   LanguageServerBinaryOptions
	guards    []CellGuard[BinaryCache]
	context   AsyncApp
}

fn (mut task ServerCommandTask) run(mut _ AsyncApp) !LanguageServerBinaryLocations {
	if task.options.allow_path_lookup {
		mut toolchain := ?Toolchain(none)
		if task.toolchain.present() { toolchain = task.toolchain.values.pop() }
		mut found := task.owner.get().check_if_user_installed(&task.delegate, toolchain, &task.context).wait(mut task.context) or {
			return LanguageServerBinaryLocations{ binary: binary_failure(err) }
		}
		defer { found.drop() }
		if found.present() {
			binary := found.values.pop()
			name := task.owner.get().name()
			eprintln('found user-installed language server for ${name.text}. path: ${binary.path}, arguments: ${binary.arguments}')
			release_owned(name)
			return LanguageServerBinaryLocations{ binary: binary_success(binary) }
		}
	}
	if cached := task.guards[0].get().value.get() {
		if cached.pre_release == task.options.pre_release {
			return LanguageServerBinaryLocations{ binary: binary_success(cached.binary.clone()) }
		}
	}
	if !task.options.allow_binary_download {
		return LanguageServerBinaryLocations{ binary: binary_failure(error('downloading language servers disabled')) }
	}
	name := task.owner.get().name()
	mut directory := task.delegate.get().language_server_download_dir(&name).wait(mut task.context) or {
		release_owned(name)
		return LanguageServerBinaryLocations{ binary: binary_failure(err) }
	}
	release_owned(name)
	defer { directory.drop() }
	if !directory.present() {
		return LanguageServerBinaryLocations{ binary: binary_failure(error('no language server download dir defined')) }
	}
	container := directory.values.pop()
	mut cached := task.owner.get().cached_server_binary(container.clone(), &task.delegate).wait(mut task.context) or {
		release_owned(container)
		return LanguageServerBinaryLocations{ binary: binary_failure(err) }
	}
	defer { cached.drop() }
	mut previous := binary_failure(error('did not find existing language server binary, falling back to downloading'))
	if cached.present() {
		previous.drop()
		previous = binary_success(cached.values.pop())
	}
	guard := task.guards.pop()
	download := future[DownloadServerTask, LanguageServerBinary](DownloadServerTask{ owner: task.owner.clone(), delegate: task.delegate.clone(), container: container, pre_release: task.options.pre_release, guards: [guard], context: task.context.clone() })
	return LanguageServerBinaryLocations{ binary: previous, download: some_value(download) }
}

@[markused]
fn (mut task ServerCommandTask) drop() {
	for task.guards.len > 0 {
		mut guard := task.guards.pop()
		guard.drop()
	}
	task.guards = []CellGuard[BinaryCache]{}
	task.toolchain.drop()
	task.owner.drop()
	task.delegate.drop()
	task.context.drop()
}

struct DownloadServerTask implements Owned, Drop {
mut:
	owner       SharedAdapter
	delegate    SharedDelegate
	container   string
	pre_release bool
	guards      []CellGuard[BinaryCache]
	context     AsyncApp
}

fn (mut task DownloadServerTask) run(mut _ AsyncApp) !LanguageServerBinary {
	request := task.owner.get().try_fetch_server_binary(task.owner.clone(), &task.delegate, task.container.clone(), task.pre_release, mut task.context)
	mut outcome := BinaryResult{}
	if binary := request.wait(mut task.context) {
		outcome = binary_success(binary)
	} else {
		outcome = binary_failure(err)
	}
	if !outcome.is_ok() {
		mut previous := task.owner.get().cached_server_binary(task.container.clone(), &task.delegate).wait(mut task.context) or {
			outcome.drop()
			return err
		}
		defer { previous.drop() }
		message := outcome.error_message() or { '' }
		defer { release_owned(message) }
		if previous.present() {
			binary := previous.values.pop()
			name := task.owner.get().name()
			eprintln('failed to fetch newest version of language server ${name.text}. error: ${message}, falling back to using ${binary.path}')
			release_owned(name)
			outcome.drop()
			outcome = binary_success(binary)
		} else {
			task.delegate.get().update_status(task.owner.get().name(), BinaryStatus{ kind: .failed, error_message: message.clone() })
		}
	}
	if binary := outcome.get() {
		task.guards[0].replace(BinaryCache{ value: some_value(CachedBinary{ pre_release: task.pre_release, binary: binary.clone() }) })
	}
	return outcome.take()
}

@[markused]
fn (mut task DownloadServerTask) drop() {
	for task.guards.len > 0 {
		mut guard := task.guards.pop()
		guard.drop()
	}
	task.guards = []CellGuard[BinaryCache]{}
	task.owner.drop()
	task.delegate.drop()
	task.context.drop()
	task.container = ''
}
