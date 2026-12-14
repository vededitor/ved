// SPDX-License-Identifier: GPL-3.0-or-later
// Resumable translations of the async Docker implementation.
module devcontainerdocker

import sync.arc

enum TaskKind { discover pull inspect compose_config compose_build exec start find }

struct TaskCapture {
	cli string
	id string
	use_buildkit ?bool
	command Command
}

pub struct DockerCreated { pub: value Docker }
pub struct Inspection { pub: value DockerInspect }
pub struct ComposeConfiguration { pub: value ?DockerComposeConfig }
pub struct MatchingProcess { pub: value ?DockerPs }
pub struct OperationCompleted {}
pub type TaskResult = ComposeConfiguration | DockerCreated | Inspection | MatchingProcess | OperationCompleted

pub struct DockerTask implements Drop {
mut:
	kind TaskKind
	capture arc.Arc[TaskCapture]
	waits []arc.Arc[Ticket]
	results []TaskResult
	phase int
	dropped bool
}

fn task(kind TaskKind, capture TaskCapture) DockerTask {
	return DockerTask{kind: kind, capture: arc.new(capture)}
}

fn (mut operation DockerTask) release_wait() {
	for operation.waits.len > 0 {
		mut ticket := operation.waits.pop()
		ticket.drop()
	}
}

fn (mut operation DockerTask) complete(value TaskResult) bool {
	operation.release_wait()
	operation.results << value
	operation.phase = 100
	return true
}

pub fn (operation &DockerTask) is_ready() bool { return operation.phase == 100 }

pub fn (mut operation DockerTask) take_result() !TaskResult {
	if !operation.is_ready() || operation.results.len == 0 { return error('Docker task result is not available') }
	return operation.results.pop()
}

fn (mut operation DockerTask) discovered(has_buildx bool, mut host Host) bool {
	cli := operation.capture.get().cli.clone()
	if !has_buildx && cli != 'podman' {
		host.log(.info, 'Using the classic Docker builder for dev container builds (BuildKit unavailable or disabled)')
	}
	return operation.complete(DockerCreated{value: Docker{cli: cli, has_buildx: has_buildx}})
}

fn (operation &DockerTask) process_error(message &string, mut host Host) IError {
	match operation.kind {
		.pull {
			host.log(.error, 'Error pulling image: ${*message}')
			return DevContainerError{kind: .resource_fetch_failed}
		}
		.exec {
			host.log(.error, 'Error running command ${*message} in container exec')
			return DevContainerError{kind: .container_not_valid, detail: operation.capture.get().id.clone()}
		}
		.compose_build { host.log(.error, 'Error running docker compose up: ${*message}') }
		.start { host.log(.error, 'Error running docker start: ${*message}') }
		.find { host.log(.error, 'Error running command ${operation.capture.get().command}: ${*message}') }
		else {}
	}
	return DevContainerError{kind: .command_failed, detail: operation.capture.get().cli.clone()}
}

fn (mut operation DockerTask) process_completed(output &ProcessOutput, mut host Host) !bool {
	if operation.kind == .exec { host.log(.debug, 'Command output:\n ${output.stdout}') }
	if !output.success {
		match operation.kind {
			.pull {
				host.log(.error, 'Non-success result from docker pull: ${output.stderr}')
				return DevContainerError{kind: .resource_fetch_failed}
			}
			.exec {
				host.log(.error, 'Command produced a non-successful output. StdErr: ${output.stderr}')
				return DevContainerError{kind: .dev_container_scripts_failed}
			}
			.compose_build { host.log(.error, 'Non-success status from docker compose up: ${output.stderr}') }
			.start { host.log(.error, 'Non-success status from docker start: ${output.stderr}') }
			.find { host.log(.error, 'Non-success status from docker ps: ${output.stderr}') }
			else {}
		}
		return DevContainerError{kind: .command_failed, detail: operation.capture.get().cli.clone()}
	}
	if operation.kind == .find {
		found := parse_find_process_output(&output.stdout, mut host) or {
			// Preserve the dedicated multi-match error; log and re-wrap other parse failures.
			if err is DevContainerError {
				if err.kind == .multiple_matching_containers { return err }
			}
			host.log(.error, 'Error parsing docker ps output: ${err.msg()}')
			return DevContainerError{kind: .command_failed, detail: operation.capture.get().cli.clone()}
		}
		return operation.complete(MatchingProcess{value: found.value})
	}
	return operation.complete(OperationCompleted{})
}

pub fn (mut operation DockerTask) poll(mut host Host) !bool {
	if operation.dropped { return error('Docker task was dropped') }
	if operation.phase == 100 { return true }
	for {
		if operation.kind == .discover {
			if operation.phase == 0 {
				if operation.capture.get().cli == 'podman' { return operation.discovered(false, mut host) }
				if setting := operation.capture.get().use_buildkit {
					// Honor the explicit `dev_container_use_buildkit` setting. Setting it
					// to `false` forces the classic Docker builder for Docker-compatible
					// engines that lack an integrated BuildKit (e.g. Apple Container via
					// a Docker-API bridge), where BuildKit builds cannot resolve
					// locally-built images. The classic builder builds the feature
					// content as an image and references it with an ordinary
					// multi-stage `FROM`.
					return operation.discovered(setting, mut host)
				}
				ticket := host.start_process(operation.capture.get().command.clone()) or {
					return operation.discovered(false, mut host)
				}
				operation.waits << ticket
				operation.phase = 1
			}
			result := host.poll_process(operation.waits[0].get().id) or {
				operation.release_wait()
				return operation.discovered(false, mut host)
			}
			if !result.ready { return false }
			operation.release_wait()
			return operation.discovered(result.output.success, mut host)
		}
		if operation.kind == .inspect {
			match operation.phase {
				0 {
					// Always try inspect first — avoid pulling unless necessary.
					ticket := host.start_inspect(operation.capture.get().command.clone()) or {
						operation.phase = 2
						continue
					}
					operation.waits << ticket
					operation.phase = 1
				}
				1 {
					result := host.poll_inspect(operation.waits[0].get().id) or {
						operation.release_wait()
						operation.phase = 2
						continue
					}
					if !result.ready { return false }
					operation.release_wait()
					if value := result.value { return operation.complete(Inspection{value: value}) }
					operation.phase = 2
				}
				2 {
					// Inspect failed — try pulling and retry.
					command := Command{program: operation.capture.get().cli.clone(), args: ['pull', '--', operation.capture.get().id.clone()]}
					ticket := host.start_process(command) or {
						host.log(.error, 'Error pulling image: ${err.msg()}')
						operation.phase = 4
						continue
					}
					operation.waits << ticket
					operation.phase = 3
				}
				3 {
					result := host.poll_process(operation.waits[0].get().id) or {
						host.log(.error, 'Error pulling image: ${err.msg()}')
						operation.release_wait()
						operation.phase = 4
						continue
					}
					if !result.ready { return false }
					if !result.output.success { host.log(.error, 'Non-success result from docker pull: ${result.output.stderr}') }
					operation.release_wait()
					operation.phase = 4
				}
				4 {
					ticket := host.start_inspect(operation.capture.get().command.clone())!
					operation.waits << ticket
					operation.phase = 5
				}
				5 {
					result := host.poll_inspect(operation.waits[0].get().id) or {
						operation.release_wait()
						return err
					}
					if !result.ready { return false }
					operation.release_wait()
					if value := result.value { return operation.complete(Inspection{value: value}) }
					host.log(.error, 'Docker inspect produced no deserializable output')
					return DevContainerError{kind: .command_failed, detail: operation.capture.get().cli.clone()}
				}
				else { return error('invalid inspect task state') }
			}
			continue
		}
		if operation.kind == .compose_config {
			if operation.phase == 0 {
				operation.waits << host.start_compose_config(operation.capture.get().command.clone())!
				operation.phase = 1
			}
			result := host.poll_compose_config(operation.waits[0].get().id) or {
				operation.release_wait()
				return err
			}
			if !result.ready { return false }
			return operation.complete(ComposeConfiguration{value: result.value})
		}
		if operation.phase == 0 {
			ticket := host.start_process(operation.capture.get().command.clone()) or {
				message := err.msg()
				return operation.process_error(&message, mut host)
			}
			operation.waits << ticket
			operation.phase = 1
		}
		result := host.poll_process(operation.waits[0].get().id) or {
			operation.release_wait()
			message := err.msg()
			return operation.process_error(&message, mut host)
		}
		if !result.ready { return false }
		operation.release_wait()
		return operation.process_completed(&result.output, mut host)!
	}
	return false
}

@[markused]
fn (mut operation DockerTask) drop() {
	if operation.dropped { return }
	operation.dropped = true
	operation.release_wait()
	operation.capture.drop()
	for operation.results.len > 0 {
		value := operation.results.pop()
		drop_owned(value)
	}
	unsafe { operation.waits.free(); operation.results.free() }
}
