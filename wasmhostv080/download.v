// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhostv080

enum DownloadStage {
	directory
	destination
	response
	tar_bytes
	extract
}

pub struct DownloadTask implements Owned {
mut:
	owners          []Handle
	units           []Job[Unit]
	paths           []Job[NativePath]
	responses       []Job[Handle]
	reads           []Job[[]u8]
	response_owners []Handle
	errors          []Failure
	destination     []NativePath
	path            NativePath
	url             string
	file_type       DownloadedFileType
	stage           DownloadStage
	done            bool
}

pub fn download_file(state &WasmState, url string, path string, file_type DownloadedFileType, mut host Host) DownloadTask {
	mut parsed := host.parse_url(url.clone()) or {
		return DownloadTask{ owners: [state.native.clone()], errors: [failure_from(err)] }
	}
	defer { parsed.drop() }
	host.grant_download(&state.native, &parsed) or {
		return DownloadTask{ owners: [state.native.clone()], errors: [failure_from(err)] }
	}
	directory := host.work_dir(&state.native)
	pending := host.begin_create_dir(&state.native, directory)
	return DownloadTask{ owners: [state.native.clone()], units: [pending], path: native_path(path), url: url, file_type: file_type }
}

fn (mut task DownloadTask) finish() {
	task.done = true
	task.units = []Job[Unit]{}
	task.paths = []Job[NativePath]{}
	task.responses = []Job[Handle]{}
	task.reads = []Job[[]u8]{}
	task.response_owners = []Handle{}
	task.owners = []Handle{}
	task.errors = []Failure{}
	task.destination = []NativePath{}
	task.path = NativePath{}
	task.url = ''
}

fn (mut task DownloadTask) fail(problem Failure) CallPoll[Unit] {
	task.finish()
	return call_error[Unit](problem, false, false)
}

pub fn (mut task DownloadTask) poll(mut host Host) CallPoll[Unit] {
	assert !task.done
	if task.errors.len > 0 { return task.fail(task.errors.pop()) }
	for {
		match task.stage {
			.directory {
				mut result := task.units[0].poll()
				if result.state == .pending { return call_pending[Unit]() }
				task.units = []Job[Unit]{}
				if result.state == .failed { return task.fail(result.take_error()) }
				pending := host.begin_writeable_path(&task.owners[0], task.path.clone())
				task.paths << pending
				task.stage = .destination
			}
			.destination {
				mut result := task.paths[0].poll()
				if result.state == .pending { return call_pending[Unit]() }
				task.paths = []Job[NativePath]{}
				if result.state == .failed { return task.fail(result.take_error()) }
				task.destination << result.take()
				pending := host.begin_get(&task.owners[0], task.url.clone(), []Header{}, true)
				task.responses << pending
				task.stage = .response
			}
			.response {
				mut result := task.responses[0].poll()
				if result.state == .pending { return call_pending[Unit]() }
				task.responses = []Job[Handle]{}
				if result.state == .failed {
					return task.fail(host.with_error_context(result.take_error(), 'downloading release'))
				}
				mut response := result.take()
				status := host.response_status(&response)
				if status.code < 200 || status.code >= 300 {
					response.drop()
					return task.fail(failure('download failed with status ${status.display}'))
				}
				reader := host.buffered_response_body(response.clone())
				task.response_owners << response
				match task.file_type {
					.gzip_tar, .bzip2_tar {
						pending := host.begin_read_all(reader)
						task.reads << pending
						task.stage = .tar_bytes
					}
					.uncompressed {
						pending := host.begin_create_file(&task.owners[0], task.destination[0].clone(), reader)
						task.units << pending
						task.stage = .extract
					}
					.gzip {
						decoder := host.gzip_decoder(reader)
						pending := host.begin_create_file(&task.owners[0], task.destination[0].clone(), decoder)
						task.units << pending
						task.stage = .extract
					}
					.bzip2 {
						decoder := host.bzip2_decoder(reader)
						pending := host.begin_create_file(&task.owners[0], task.destination[0].clone(), decoder)
						task.units << pending
						task.stage = .extract
					}
					.zip {
						pending := host.begin_extract_zip(task.destination[0].clone(), reader)
						task.units << pending
						task.stage = .extract
					}
				}
			}
			.tar_bytes {
				mut result := task.reads[0].poll()
				if result.state == .pending { return call_pending[Unit]() }
				task.reads = []Job[[]u8]{}
				if result.state == .failed { return task.fail(result.take_error()) }
				reader := host.buffered_bytes(result.take())
				decoder := if task.file_type == .gzip_tar {
					host.gzip_decoder(reader)
				} else {
					host.bzip2_decoder(reader)
				}
				archive := host.archive(decoder)
				pending := host.begin_extract_tar(&task.owners[0], task.destination[0].clone(), archive)
				task.units << pending
				task.stage = .extract
			}
			.extract {
				mut result := task.units[0].poll()
				if result.state == .pending { return call_pending[Unit]() }
				if result.state == .failed {
					problem := result.take_error()
					if task.file_type == .zip {
						context := 'unzipping ${host.path_debug(&task.path)} archive'
						return task.fail(host.with_error_context(problem, context))
					}
					return task.fail(problem)
				}
				task.finish()
				return call_ready[Unit](Unit{})
			}
		}
	}
	return call_pending[Unit]()
}

pub struct ExecutableTask implements Owned {
mut:
	owners      []Handle
	paths       []Job[NativePath]
	modes       []Job[Unit]
	destination []NativePath
	done        bool
}

pub fn make_file_executable(state &WasmState, path string, mut host Host) ExecutableTask {
	pending := host.begin_writeable_path(&state.native, native_path(path))
	return ExecutableTask{ owners: [state.native.clone()], paths: [pending] }
}

fn (mut task ExecutableTask) finish() {
	task.done = true
	task.paths = []Job[NativePath]{}
	task.modes = []Job[Unit]{}
	task.owners = []Handle{}
	task.destination = []NativePath{}
}

pub fn (mut task ExecutableTask) poll(mut host Host) CallPoll[Unit] {
	assert !task.done
	if task.paths.len > 0 {
		mut result := task.paths[0].poll()
		if result.state == .pending { return call_pending[Unit]() }
		task.paths = []Job[NativePath]{}
		if result.state == .failed {
			problem := result.take_error()
			task.finish()
			return call_error[Unit](problem, true, false)
		}
		path := result.take()
		pending := host.begin_make_executable(path.clone())
		task.destination << path
		task.modes << pending
	}
	mut result := task.modes[0].poll()
	if result.state == .pending { return call_pending[Unit]() }
	if result.state == .failed {
		context := 'setting permissions for path ${host.path_debug(&task.destination[0])}'
		problem := host.with_error_context(result.take_error(), context)
		task.finish()
		return call_error[Unit](problem, false, false)
	}
	task.finish()
	return call_ready[Unit](Unit{})
}
