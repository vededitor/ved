module windowsplatform

import sync.arc

fn ready_task(environment &Environment, value TaskResult) Task {
	owner := new_result()
	mut guard := owner.get().borrow_mut()
	guard.data.complete = true
	guard.data.results << value
	drop_owned(guard)
	return Task{ result: owner, cancel: new_flag(false), backend: environment.clone() }
}

fn failed_task(environment &Environment, message string) Task {
	owner := new_result()
	mut guard := owner.get().borrow_mut()
	guard.data.complete = true
	guard.data.errors << message
	drop_owned(guard)
	return Task{ result: owner, cancel: new_flag(false), backend: environment.clone() }
}

fn queue_job(environment &Environment, queue QueueKind, payload JobPayload) Task {
	result := new_result()
	cancel := new_flag(false)
	owner := arc.new(JobCell{ backend: environment.clone(), result: result.clone(), cancel: cancel.clone(), data: JobData{ payloads: [payload] } })
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	job := Job{ owner: owner }
	lease := environment.owner.get().schedule(&environment.owner.get().resource, queue, job.downgrade()) or {
		mut guard := result.get().borrow_mut()
		guard.data.complete = true
		guard.data.errors << err.msg()
		drop_owned(guard)
		drop_owned(job)
		return Task{ result: result, cancel: cancel, backend: environment.clone() }
	}
	return Task{ jobs: [job], result: result, cancel: cancel, leases: [lease], backend: environment.clone() }
}

pub fn (task &Task) is_complete() bool {
	guard := task.result.get().borrow_mut()
	complete := guard.data.complete
	drop_owned(guard)
	return complete
}

pub fn (mut task Task) take_result() !TaskPoll {
	mut guard := task.result.get().borrow_mut()
	if !guard.data.complete {
		drop_owned(guard)
		return TaskPoll{}
	}
	if guard.data.errors.len > 0 {
		message := guard.data.errors.pop()
		drop_owned(guard)
		return error(message)
	}
	if guard.data.results.len == 0 {
		drop_owned(guard)
		return error('task result was already taken')
	}
	result := guard.data.results.pop()
	drop_owned(guard)
	return TaskPoll{ ready: true, results: [result] }
}

pub fn (value Task) detach() {
	mut task := value
	task.detach_inner()
	task.drop()
}

fn (mut task Task) detach_inner() {
	task.detached = true
	if task.jobs.len == 0 {
		if task.is_complete() {
			result := task.take_result() or {
				task.backend.log(.error, err.msg())
				TaskPoll{}
			}
			drop_owned(result)
		}
		return
	}
	job := task.jobs.pop()
	lease := if task.leases.len > 0 { task.leases.pop() } else { NativeResource{} }
	task.backend.owner.get().detach(&task.backend.owner.get().resource, job, lease) or { task.backend.log(.error, err.msg()) }
}

@[markused]
fn (mut task Task) drop() {
	if task.released { return }
	task.released = true
	if !task.detached { task.cancel.store(true) }
	for task.jobs.len > 0 { drop_owned(task.jobs.pop()) }
	for task.leases.len > 0 { drop_owned(task.leases.pop()) }
	unsafe {
		task.jobs.free()
		task.leases.free()
	}
	task.result.drop()
	task.cancel.drop()
	task.backend.drop()
}

pub fn (job &Job) cancelled() bool { return job.owner.get().cancel.load() }

pub fn (job &Job) execute() {
	mut guard := job.owner.get().borrow_mut()
	if job.cancelled() || guard.data.running || guard.data.payloads.len == 0 {
		drop_owned(guard)
		return
	}
	payload := guard.data.payloads.pop()
	defer { drop_owned(payload) }
	guard.data.running = true
	drop_owned(guard)
	result := execute_payload(&job.owner.get().backend, &payload) or {
		job.finish_error(err.msg())
		return
	}
	mut output := job.owner.get().result.get().borrow_mut()
	output.data.complete = true
	if !job.cancelled() { output.data.results << result } else { drop_owned(result) }
	drop_owned(output)
}

fn (job &Job) finish_error(message string) {
	mut guard := job.owner.get().result.get().borrow_mut()
	guard.data.complete = true
	if !job.cancelled() { guard.data.errors << message }
	drop_owned(guard)
}

fn execute_payload(environment &Environment, payload &JobPayload) !TaskResult {
	match payload.kind {
		.quit { _ := environment.call(NativeCall{ op: .post_quit, values: [u64(0)] })! }
		.restart {
			flag := '-command'
			pid := payload.pid.str()
			command := CommandSpec{
				program:     payload.paths[0].clone()
				arguments:   [native_string(&flag), native_string(&restart_script)]
				environment: {
					'ZED_RESTART_PID':        native_string(&pid)
					'ZED_RESTART_EXECUTABLE': payload.paths[1].clone()
					'ZED_RESTART_ARGUMENTS':  encode_restart_arguments(&payload.arguments)
				}
			}
			_ := environment.call(NativeCall{ op: .spawn_process, commands: [command] }) or {
				environment.log(.error, 'failed to spawn restart script: ${err.msg()}')
				return TaskResult{}
			}
			_ := environment.call(NativeCall{ op: .post_quit, values: [u64(0)] })!
		}
		.open_url {
			open_target(environment, &payload.paths[0]) or { environment.log(.error, 'Opening url: ${payload.text}: ${err.msg()}') }
		}
		.reveal_path {
			open_target_in_explorer(environment, &payload.paths[0]) or { environment.log(.error, 'Revealing path ${payload.paths[0].lossy()} in explorer: ${err.msg()}') }
		}
		.open_with_system {
			open_target(environment, &payload.paths[0]) or { environment.log(.error, 'Opening ${payload.paths[0].lossy()} with system: ${err.msg()}') }
		}
		.jump_list {
			reply := environment.call(NativeCall{ op: .update_jump_list, entries: payload.entries.clone(), dock: payload.dock.clone() }) or {
				environment.log(.error, err.msg())
				return TaskResult{}
			}
			return TaskResult{ entries: reply.entries.clone() }
		}
		.write_credentials {
			time := environment.call(NativeCall{ op: .system_time_filetime })!.number
			write := CredentialsWrite{
				username:        payload.writes[0].username.clone()
				target_name:     payload.writes[0].target_name.clone()
				password:        payload.writes[0].password.clone()
				last_written:    time
				flags:           payload.writes[0].flags
				credential_type: payload.writes[0].credential_type
				persist:         payload.writes[0].persist
			}
			_ := environment.call(NativeCall{ op: .credential_write, credentials: [write], values: [u64(0)] }) or {
				return error('Failed to write credentials to Windows Credential Manager: ${err.msg()}')
			}
		}
		.read_credentials {
			reply := environment.call(NativeCall{
				op:     .credential_read
				paths:  [payload.paths[0].clone()]
				values: [
					u64(1),
					u64(0),
				]
			}) or {
				if failure_is(err, .not_found_hresult) { return TaskResult{} }
				return err
			}
			defer { drop_owned(reply) }
			if reply.credentials.len == 0 { return TaskResult{} }
			value := username_and_password(&reply.credentials[0])!
			return TaskResult{ present: true, credentials: [value] }
		}
		.delete_credentials {
			_ := environment.call(NativeCall{
				op:     .credential_delete
				paths:  [payload.paths[0].clone()]
				values: [
					u64(1),
					u64(0),
				]
			})!
		}
		.open_dialog, .save_dialog {
			return environment.owner.get().show_dialog(&environment.owner.get().resource, environment, &payload.dialogs[0])
		}
	}
	return TaskResult{}
}

pub fn (platform &Platform) write_credentials(url &string, username &string, password &[]u8) Task {
	environment := &platform.owner.get().backend
	if password.len > credential_blob_limit {
		return failed_task(environment, 'credential for ${*url} is ${password.len} bytes, which exceeds the Windows Credential Manager limit of ${credential_blob_limit} bytes')
	}
	target := environment.call(NativeCall{ op: .credentials_target_name, strings: [url.clone()] }) or { return failed_task(environment, err.msg()) }
	write := CredentialsWrite{ username: nul_terminated(username), target_name: nul_terminated(&target.text), password: password.clone() }
	return queue_job(environment, .background, JobPayload{ kind: .write_credentials, writes: [write] })
}

pub fn (platform &Platform) read_credentials(url &string) Task {
	environment := &platform.owner.get().backend
	target := environment.call(NativeCall{ op: .credentials_target_name, strings: [url.clone()] }) or { return failed_task(environment, err.msg()) }
	return queue_job(environment, .background, JobPayload{ kind: .read_credentials, paths: [NativeString{ units: nul_terminated(&target.text) }] })
}

pub fn (platform &Platform) delete_credentials(url &string) Task {
	environment := &platform.owner.get().backend
	target := environment.call(NativeCall{ op: .credentials_target_name, strings: [url.clone()] }) or { return failed_task(environment, err.msg()) }
	return queue_job(environment, .background, JobPayload{ kind: .delete_credentials, paths: [NativeString{ units: nul_terminated(&target.text) }] })
}

pub fn (platform &Platform) quit() {
	mut task := queue_job(&platform.owner.get().backend, .foreground, JobPayload{ kind: .quit })
	task.detach()
}

pub fn (platform &Platform) restart(binary_path ?NativeString, arguments []NativeString) {
	environment := &platform.owner.get().backend
	pid := environment.call(NativeCall{ op: .process_id }) or {
		environment.log(.error, err.msg())
		return
	}
	// Option.or is eager in Rust: current_exe is queried even with an override.
	mut detected := []NativeString{}
	path := platform.app_path() or {
		environment.log(.error, err.msg())
		NativeString{}
	}
	if path.units.len > 0 { detected << path }
	mut executable := []NativeString{}
	if binary := binary_path {
		executable << binary
	} else if detected.len > 0 {
		executable << detected.pop()
	} else {
		return
	}
	powershell := environment.call(NativeCall{ op: .powershell }) or {
		environment.log(.error, err.msg())
		NativeReply{}
	}
	if powershell.native_strings.len == 0 {
		environment.log(.error, 'failed to restart: PowerShell is unavailable')
		return
	}
	mut task := queue_job(environment, .foreground, JobPayload{
		kind:      .restart
		pid:       pid.number
		paths:     [
			powershell.native_strings[0].clone(),
			executable.pop(),
		]
		arguments: arguments
	})
	task.detach()
}

pub fn (platform &Platform) open_url(url &string) {
	if url.len == 0 { return }
	mut task := queue_job(&platform.owner.get().backend, .background, JobPayload{ kind: .open_url, text: url.clone(), paths: [native_string(url)] })
	task.detach()
}

pub fn (platform &Platform) reveal_path(path &NativeString) {
	if path.units.len == 0 { return }
	mut task := queue_job(&platform.owner.get().backend, .background, JobPayload{ kind: .reveal_path, paths: [path.clone()] })
	task.detach()
}

pub fn (platform &Platform) open_with_system(path &NativeString) {
	if path.units.len == 0 { return }
	mut task := queue_job(&platform.owner.get().backend, .background, JobPayload{ kind: .open_with_system, paths: [path.clone()] })
	task.detach()
}

fn (platform &Platform) dialog_owners() []Object {
	if hwnd := platform.find_current_active_window() {
		if window := platform.window_from_hwnd(hwnd) {
			defer { drop_owned(window) }
			return window.dialog_owners.clone()
		}
	}
	return []Object{}
}

pub fn (platform &Platform) prompt_for_paths(options PathPromptOptions) Task {
	request := DialogRequest{ options: options, owners: platform.dialog_owners() }
	return queue_job(&platform.owner.get().backend, .foreground, JobPayload{ kind: .open_dialog, dialogs: [request] })
}

pub fn (platform &Platform) prompt_for_new_path(directory &NativeString, suggested_name ?&string) Task {
	name := if borrowed := suggested_name { ?string(borrowed.clone()) } else { ?string(none) }
	request := DialogRequest{ save: true, directory: directory.clone(), suggested_name: name, owners: platform.dialog_owners() }
	return queue_job(&platform.owner.get().backend, .foreground, JobPayload{ kind: .save_dialog, dialogs: [request] })
}

const restart_script = r'
            $pidToWaitFor = $env:ZED_RESTART_PID
            $exePath = $env:ZED_RESTART_EXECUTABLE
            $argumentList = $env:ZED_RESTART_ARGUMENTS

            [Environment]::SetEnvironmentVariable("ZED_RESTART_PID", $null)
            [Environment]::SetEnvironmentVariable("ZED_RESTART_EXECUTABLE", $null)
            [Environment]::SetEnvironmentVariable("ZED_RESTART_ARGUMENTS", $null)

            while ($true) {
                $process = Get-Process -Id $pidToWaitFor -ErrorAction SilentlyContinue
                if (-not $process) {
                    if ([string]::IsNullOrEmpty($argumentList)) {
                        Start-Process -FilePath $exePath
                    } else {
                        Start-Process -FilePath $exePath -ArgumentList $argumentList
                    }
                    break
                }
                Start-Sleep -Seconds 0.1
            }
            '
