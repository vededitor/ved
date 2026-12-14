// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

fn path_join(parts []string, host &Host) string {
	reply := sync_call(host, Request{ op: .path_join, texts: parts.clone() })
	if reply.state == .failed { panic(reply.error) }
	return reply.result.clone()
}

fn launch_browser_state(mut state State, request LaunchBrowserParams, host &Host, target &WeakSession) {
	if state.remote_client.len == 0 {
		log_message(host, .error, "can't launch browser in companion for non-remote project")
		return
	}
	if state.http_client.len == 0 || state.node_runtime.len == 0 { return }
	sender := console_output_for(host, target)
	assert sender.values.len == 1
	task := new_task(TaskState{
		kind:     .launch_browser
		sessions: [target.clone()]
		launch:   [request.clone()]
		captures: [
			state.remote_client[0].clone(),
			state.http_client[0].clone(),
			state.node_runtime[0].clone(),
			sender.values[0].clone(),
		]
	}, host)
	outer := new_task(TaskState{ kind: .log_result, children: [task.clone()] }, host)
	state.background_tasks << outer.clone()
}

pub fn launch_browser_for_remote_server(session &Session, request LaunchBrowserParams) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		launch_browser_state(mut core.storage.values[0], request, &core.host, &target)
	}
}

fn kill_browser_state(state &State, request KillBrowserParams, host &Host) {
	if !state.companion_port.present {
		log_message(host, .error, 'received killCompanionBrowser but js-debug-companion is not running')
		return
	}
	if state.http_client.len == 0 { return }
	task := new_task(TaskState{ kind: .kill_browser, kill: [request], handles: state.http_client.clone(), numbers: [state.companion_port.value] }, host)
	detach_and_log_task(task)
}

pub fn kill_browser(session &Session, request KillBrowserParams) {
	core := session.core.get()
	rlock core.storage {
		kill_browser_state(&core.storage.values[0], request, &core.host)
	}
}

pub fn spawn_companion(node_runtime Native, host &Host) Task {
	return new_task(TaskState{ kind: .spawn_companion, captures: [retain_handle(&node_runtime, host)] }, host)
}

pub fn get_or_install_companion(node_runtime Native, host &Host) Task {
	return new_task(TaskState{ kind: .get_companion, captures: [retain_handle(&node_runtime, host)] }, host)
}

pub fn install_latest_version(dir string, node_runtime Native, host &Host) Task {
	return new_task(TaskState{ kind: .install_companion, texts: [dir.clone()], captures: [retain_handle(&node_runtime, host)] }, host)
}

fn poll_companion(mut data TaskState, host &Host) {
	match data.kind {
		.launch_browser { poll_launch_browser(mut data, host) }
		.kill_browser { poll_kill_browser(mut data, host) }
		.spawn_companion { poll_spawn_companion(mut data, host) }
		.get_companion { poll_get_companion(mut data, host) }
		.scan_companion { poll_scan_companion(mut data, host) }
		.log_result {
			result := await_child(mut data, 0)
			if !result.ready { return }
			if !result.ok { log_message(host, .error, result.error) }
			finish_ok(mut data, Reply{})
		}
		.install_companion { poll_install_companion(mut data, host) }
		.wait_process, .stderr_lines, .companion_status { poll_process_task(mut data, host) }
		else {}
	}
}

fn fail_launch_with_console(mut data TaskState, error_text string, console_text string) {
	data.texts = [error_text.clone(), console_text.clone()]
	data.phase = 90
}

fn create_process_watchers(mut data TaskState, host &Host) {
	if data.forward_process.len > 0 {
		data.background << new_task(TaskState{ kind: .wait_process, handles: data.forward_process.clone() }, host)
		data.forward_process.clear()
	}
	if data.companion_process.len > 0 {
		stderr := sync_call(host, Request{ op: .take_stderr, handles: data.companion_process.clone() })
		if stderr.handles.len > 0 {
			data.background << new_task(TaskState{ kind: .stderr_lines, handles: stderr.handles.clone(), captures: [data.captures[3].clone()] }, host)
		}
		data.background << new_task(TaskState{ kind: .companion_status, handles: data.companion_process.clone(), captures: [data.captures[3].clone()] }, host)
		data.companion_process.clear()
	}
}

fn poll_launch_browser(mut data TaskState, host &Host) {
	for {
		match data.phase {
			0 {
				shares := sync_call(host, Request{ op: .remote_shares_network, handles: [data.captures[0].clone()] })
				if shares.state == .failed {
					finish_error(mut data, shares.error.clone())
					return
				}
				if shares.flags.len > 0 && shares.flags[0] {
					data.launch[0].other['proxyUri'] = json_string_value('127.0.0.1:${data.launch[0].server_port}', host)
					data.phase = 3
				} else {
					data.phase = 1
				}
			}
			1 {
				port := await_request(mut data, host, Request{ op: .unused_port, texts: ['127.0.0.1'] })
				if port.state == .pending { return }
				if port.state == .failed {
					finish_error(mut data, 'getting port for DAP: ${port.error}')
					return
				}
				assert port.numbers.len == 1 && port.numbers[0] <= 65535
				data.launch[0].other['proxyUri'] = json_string_value('127.0.0.1:${port.numbers[0]}', host)
				data.forwards = [PortForward{ local_port: u16(port.numbers[0]), host: 'localhost', remote_port: data.launch[0].server_port }]
				if 'url' in data.launch[0].params {
					url := json_decode_value(data.launch[0].params['url'], host) or { JsonValue{ kind: .null_value } }
					if url.kind == .string_value {
						parsed := sync_call(host, Request{ op: .url_explicit_port, texts: [url.text.clone()] })
						if parsed.numbers.len > 0 {
							assert parsed.numbers[0] <= 65535
							frontend := u16(parsed.numbers[0])
							data.forwards << PortForward{ local_port: frontend, host: 'localhost', remote_port: frontend }
						}
					}
				}
				command := sync_call(host, Request{ op: .forward_command, handles: [data.captures[0].clone()], forwards: data.forwards.clone() })
				if command.state == .failed {
					finish_error(mut data, command.error.clone())
					return
				}
				data.handles = command.handles.clone()
				data.phase = 2
			}
			2 {
				process := sync_call(host, Request{ op: .spawn_forward_process, handles: data.handles.clone() })
				if process.state == .pending { return }
				if process.state == .failed {
					finish_error(mut data, 'spawning port forwarding process: ${process.error}')
					return
				}
				data.forward_process = process.handles.clone()
				data.handles.clear()
				data.phase = 3
			}
			3 {
				targets := upgrade_session(&data.sessions[0])
				if targets.values.len == 0 {
					finish_error(mut data, 'session was released')
					return
				}
				state := state_snapshot(&targets.values[0])
				if state.companion_port.present {
					data.numbers = [state.companion_port.value]
					data.phase = 5
				} else {
					data.children = [spawn_companion(data.captures[2].clone(), host)]
					data.phase = 4
				}
			}
			4 {
				result := await_child(mut data, 0)
				if !result.ready { return }
				if !result.ok {
					fail_launch_with_console(mut data, result.error, 'Failed to launch browser companion process: ${result.error}')
					continue
				}
				data.numbers = result.reply.numbers.clone()
				data.companion_process = result.reply.handles.clone()
				data.children.clear()
				data.phase = 5
			}
			5 {
				create_process_watchers(mut data, host)
				// session.rs:L3168
				// TODO: Pass wslInfo to the companion when required.
				data.index = 0
				data.phase = 6
			}
			6 {
				connected := await_request(mut data, host, Request{ op: .tcp_connect, texts: ['127.0.0.1:${data.numbers[0]}'] })
				if connected.state == .pending { return }
				if connected.state == .ready { data.phase = 8 } else { data.phase = 7 }
			}
			7 {
				timer := await_request(mut data, host, Request{ op: .timer, numbers: [u64(100)] })
				if timer.state == .pending { return }
				if timer.state == .failed {
					finish_error(mut data, timer.error.clone())
					return
				}
				data.index++
				if data.index == 10 {
					fail_launch_with_console(mut data, 'Browser companion failed to start', 'Browser companion failed to start')
				} else {
					data.phase = 6
				}
			}
			8 {
				if data.texts.len == 0 {
					body := serialize_launch_browser(&data.launch[0], host) or {
						finish_error(mut data, 'serializing request: ${err.msg()}')
						return
					}
					data.texts = [body.clone()]
				}
				response := await_request(mut data, host, Request{
					op:      .http_post
					handles: [data.captures[1].clone()]
					texts:   [
						'http://127.0.0.1:${data.numbers[0]}/launch-and-attach',
						data.texts[0].clone(),
					]
				})
				if response.state == .pending { return }
				if response.state == .failed {
					fail_launch_with_console(mut data, response.error, 'Failed to read response from companion')
					continue
				}
				assert response.numbers.len > 0
				if response.numbers[0] < 200 || response.numbers[0] >= 300 {
					fail_launch_with_console(mut data, 'launch request failed', 'Launch request to companion failed')
					continue
				}
				targets := upgrade_session(&data.sessions[0])
				if targets.values.len == 0 {
					finish_error(mut data, 'session was released')
					return
				}
				core := targets.values[0].core.get()
				lock core.storage {
					core.storage.values[0].background_tasks << data.background.clone()
					core.storage.values[0].companion_port = OptU64{ present: true, value: data.numbers[0] }
				}
				finish_ok(mut data, Reply{})
				return
			}
			90 {
				sent := await_request(mut data, host, Request{ op: .send_console, handles: [data.captures[3].clone()], texts: [data.texts[1].clone()] })
				if sent.state == .pending { return }
				finish_error(mut data, data.texts[0].clone())
				return
			}
			else { panic('invalid launch continuation') }
		}
	}
}

fn poll_kill_browser(mut data TaskState, host &Host) {
	if data.phase == 0 {
		body := serialize_kill_browser(data.kill[0], host) or {
			finish_error(mut data, 'serializing request: ${err.msg()}')
			return
		}
		data.texts = [body.clone()]
		data.phase = 1
	}
	result := await_request(mut data, host, Request{
		op:      .http_post
		handles: data.handles.clone()
		texts:   [
			'http://127.0.0.1:${data.numbers[0]}/kill',
			data.texts[0].clone(),
		]
	})
	if result.state == .pending { return }
	if result.state == .failed {
		finish_error(mut data, result.error.clone())
	} else {
		finish_ok(mut data, Reply{})
	}
}

fn poll_process_task(mut data TaskState, host &Host) {
	for {
		if data.phase == 1 {
			sent := await_request(mut data, host, Request{ op: .send_console, handles: data.captures.clone(), texts: [data.texts[0].clone()] })
			if sent.state == .pending { return }
			if data.kind == .companion_status {
				finish_ok(mut data, Reply{})
				return
			}
			data.texts.clear()
			data.phase = 0
		}
		mut op := NativeOp.process_status
		if data.kind == .stderr_lines { op = .read_line }
		result := await_request(mut data, host, Request{ op: op, handles: data.handles.clone() })
		if result.state == .pending { return }
		if data.kind == .wait_process {
			if result.state == .failed { log_message(host, .error, result.error) }
			finish_ok(mut data, Reply{})
			return
		}
		if data.kind == .stderr_lines {
			if result.state != .ready || result.numbers.len == 0 || result.numbers[0] == 0 {
				finish_ok(mut data, Reply{})
				return
			}
			data.texts = ['companion stderr: ${result.result}']
		} else {
			if result.state == .failed {
				data.texts = ['Failed to join companion process: ${result.error}']
			} else if result.flags.len > 0 && result.flags[0] {
				data.texts = ['Companion process exited normally']
			} else {
				status := sync_call(host, Request{ op: .debug_format, texts: ['exit_status'], replies: [result.clone()] })
				data.texts = ['Companion process exited abnormally with ${status.result}']
			}
		}
		data.phase = 1
	}
}

fn poll_spawn_companion(mut data TaskState, host &Host) {
	for {
		match data.phase {
			0 {
				binary := await_request(mut data, host, Request{ op: .node_binary_path, handles: data.captures.clone() })
				if binary.state == .pending { return }
				if binary.state == .failed {
					finish_error(mut data, 'getting node path: ${binary.error}')
					return
				}
				data.texts = [binary.result.clone()]
				data.children = [get_or_install_companion(data.captures[0].clone(), host)]
				data.phase = 1
			}
			1 {
				path := await_child(mut data, 0)
				if !path.ready { return }
				if !path.ok {
					finish_error(mut data, path.error.clone())
					return
				}
				data.texts << path.reply.result.clone()
				data.children.clear()
				debug := sync_call(host, Request{
					op:    .debug_format
					texts: ['path', path.reply.result.clone()]
				})
				log_message(host, .info, 'will launch js-debug-companion version ${debug.result}')
				data.phase = 2
			}
			2 {
				listener := await_request(mut data, host, Request{ op: .bind_listener, texts: ['127.0.0.1:0'] })
				if listener.state == .pending { return }
				if listener.state == .failed {
					finish_error(mut data, 'getting port for companion: ${listener.error}')
					return
				}
				port := sync_call(host, Request{ op: .listener_port, handles: listener.handles.clone() })
				if port.state == .failed {
					finish_error(mut data, port.error.clone())
					return
				}
				assert port.numbers.len == 1 && port.numbers[0] <= 65535
				data.numbers = port.numbers.clone()
				data.phase = 3
				// listener's last owner drops at this branch's scope boundary, before spawn.
			}
			3 {
				root := sync_call(host, Request{ op: .data_dir })
				dir := path_join([root.result.clone(), 'js_debug_companion_state'], host)
				result := sync_call(host, Request{
					op:    .spawn_companion_process
					texts: [
						data.texts[0].clone(),
						data.texts[1].clone(),
						'--listen=127.0.0.1:${data.numbers[0]}',
						'--state=${dir}',
					]
					flags: [true, true, true]
				})
				if result.state == .pending { return }
				if result.state == .failed {
					finish_error(mut data, 'spawning companion child process: ${result.error}')
					return
				}
				finish_ok(mut data, Reply{ numbers: data.numbers.clone(), handles: result.handles.clone() })
				return
			}
			else { panic('invalid spawn continuation') }
		}
	}
}

fn select_installed_version(mut data TaskState, entries &Reply, host &Host) {
	for entry in entries.versions {
		if !entry.valid { continue }
		parsed := sync_call(host, Request{ op: .semver_parse, texts: [entry.version.clone()] })
		if parsed.state != .ready { continue }
		candidate := VersionPath{ path: entry.path.clone(), version: parsed.result.clone(), valid: true }
		if data.versions.len == 0 {
			data.versions = [candidate.clone()]
			continue
		}
		comparison := sync_call(host, Request{
			op:    .semver_compare
			texts: [
				candidate.version.clone(),
				data.versions[0].version.clone(),
			]
		})
		assert comparison.signed.len == 1
		// Iterator::max_by_key selects the last member of an equal maximum.
		if comparison.signed[0] >= 0 { data.versions[0] = candidate.clone() }
	}
}

fn finish_companion_path(mut data TaskState, path string, host &Host) {
	full := path_join([path.clone(), 'node_modules', companion_package, 'out', 'cli.js'], host)
	finish_ok(mut data, Reply{ result: full })
}

fn poll_get_companion(mut data TaskState, host &Host) {
	if data.phase == 0 {
		root := sync_call(host, Request{ op: .debug_adapters_dir })
		data.texts = [path_join([root.result.clone(), 'js-debug-companion'], host)]
		data.children = [new_task(TaskState{ kind: .scan_companion, texts: data.texts.clone(), captures: data.captures.clone() }, host)]
		data.phase = 1
	}
	result := await_child(mut data, 0)
	if !result.ready { return }
	if !result.ok {
		finish_error(mut data, result.error.clone())
		return
	}
	if data.phase == 2 {
		finish_companion_path(mut data, result.reply.result.clone(), host)
		return
	}
	if result.reply.versions.len > 0 {
		installed := result.reply.versions[0].clone()
		if result.reply.texts.len > 0 {
			equal := sync_call(host, Request{
				op:    .semver_equal
				texts: [
					result.reply.texts[0].clone(),
					installed.version.clone(),
				]
			})
			if equal.flags.len > 0 && !equal.flags[0] {
				task := install_latest_version(data.texts[0].clone(), data.captures[0].clone(), host)
				detach_task(task)
			}
		}
		finish_companion_path(mut data, installed.path.clone(), host)
		return
	}
	data.children = [install_latest_version(data.texts[0].clone(), data.captures[0].clone(), host)]
	data.phase = 2
}

fn poll_scan_companion(mut data TaskState, host &Host) {
	for {
		match data.phase {
			0 {
				created := await_request(mut data, host, Request{ op: .create_dir_all, texts: [data.texts[0].clone()] })
				if created.state == .pending { return }
				if created.state == .failed {
					finish_error(mut data, 'creating companion installation directory: ${created.error}')
					return
				}
				data.phase = 1
			}
			1 {
				reader := await_request(mut data, host, Request{ op: .read_dir, texts: [data.texts[0].clone()] })
				if reader.state == .pending { return }
				if reader.state == .failed {
					finish_error(mut data, 'reading companion installation directory: ${reader.error}')
					return
				}
				data.handles = reader.handles.clone()
				data.phase = 2
			}
			2 {
				entries := await_request(mut data, host, Request{ op: .read_dir_entries, handles: data.handles.clone() })
				if entries.state == .pending { return }
				if entries.state == .failed {
					finish_error(mut data, 'reading companion installation directory entries: ${entries.error}')
					return
				}
				select_installed_version(mut data, &entries, host)
				data.handles.clear()
				data.phase = 3
			}
			else {
				latest := await_request(mut data, host, Request{ op: .latest_version, handles: data.captures.clone(), texts: [companion_package] })
				if latest.state == .pending { return }
				if latest.state == .failed { log_message(host, .error, latest.error) }
				mut versions := []string{}
				if latest.state == .ready { versions = latest.texts.clone() }
				finish_ok(mut data, Reply{ versions: data.versions.clone(), texts: versions.clone() })
				return
			}
		}
	}
}

fn poll_install_companion(mut data TaskState, host &Host) {
	for {
		match data.phase {
			0 {
				temporary := sync_call(host, Request{ op: .temp_dir })
				if temporary.state == .failed {
					finish_error(mut data, 'creating temporary directory: ${temporary.error}')
					return
				}
				data.handles = temporary.handles.clone()
				data.texts << temporary.result.clone()
				data.phase = 1
			}
			1 {
				installed := await_request(mut data, host, Request{
					op:      .install_latest
					handles: data.captures.clone()
					texts:   [
						data.texts[1].clone(),
						companion_package,
					]
					args:    Arguments{ opaque: data.handles.clone() }
				})
				if installed.state == .pending { return }
				if installed.state == .failed {
					finish_error(mut data, 'installing latest companion package: ${installed.error}')
					return
				}
				data.phase = 2
			}
			2 {
				version := await_request(mut data, host, Request{
					op:      .installed_version
					handles: data.captures.clone()
					texts:   [
						data.texts[1].clone(),
						companion_package,
					]
					args:    Arguments{ opaque: data.handles.clone() }
				})
				if version.state == .pending { return }
				if version.state == .failed {
					finish_error(mut data, 'getting installed companion version: ${version.error}')
					return
				}
				if version.texts.len == 0 {
					finish_error(mut data, 'companion was not installed')
					return
				}
				data.texts << path_join([data.texts[0].clone(), version.texts[0].clone()], host)
				data.phase = 3
			}
			else {
				moved := await_request(mut data, host, Request{
					op:      .rename_path
					handles: data.handles.clone()
					texts:   [
						data.texts[1].clone(),
						data.texts[2].clone(),
					]
				})
				if moved.state == .pending { return }
				if moved.state == .failed {
					finish_error(mut data, 'moving companion package into place: ${moved.error}')
					return
				}
				finish_ok(mut data, Reply{ result: data.texts[2].clone() })
				return
			}
		}
	}
}
