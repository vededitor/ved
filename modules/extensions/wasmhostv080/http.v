// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhostv080

pub fn convert_request(request &HttpRequest, mut host Host) !Handle {
	body := if bytes := request.body { bytes.clone() } else { []u8{} }
	return host.build_http_request(NativeHttpRequest{
		method:          method_name(request.method)
		url:             request.url.clone()
		headers:         request.headers.clone()
		body:            body
		redirect_policy: match request.redirect_policy.kind {
			.no_follow { RedirectPolicy{ kind: .no_follow } }
			.follow_limit {
				RedirectPolicy{ kind: .follow_limit, limit: request.redirect_policy.limit }
			}
			.follow_all { RedirectPolicy{ kind: .follow_all } }
		}
	})!
}

pub struct ResponseTask implements Owned {
mut:
	responses []Handle
	reads     []Job[[]u8]
	headers   []Header
	done      bool
}

pub fn convert_response(response Handle, mut host Host) ResponseTask {
	native_headers := host.response_headers(&response)
	mut headers := []Header{cap: native_headers.len}
	for i in 0 .. native_headers.len {
		value := if text := native_headers[i].utf8_value { text.clone() } else { '' }
		headers << Header{ name: native_headers[i].name.clone(), value: value }
	}
	pending := host.begin_read_response(response.clone())
	return ResponseTask{ responses: [response], reads: [pending], headers: headers }
}

pub fn (mut task ResponseTask) poll() CallPoll[HttpResponse] {
	assert !task.done
	mut result := task.reads[0].poll()
	if result.state == .pending { return call_pending[HttpResponse]() }
	task.done = true
	task.reads = []Job[[]u8]{}
	task.responses = []Handle{}
	if result.state == .failed {
		task.headers = []Header{}
		return call_error[HttpResponse](result.take_error(), false, false)
	}
	mut headers := []Header{cap: task.headers.len}
	for task.headers.len > 0 { headers << task.headers.pop() }
	headers.reverse_in_place()
	task.headers = []Header{}
	return call_ready[HttpResponse](HttpResponse{ body: result.take(), headers: headers })
}

pub struct FetchTask implements Owned {
mut:
	owners    []Handle
	sends     []Job[Handle]
	responses []ResponseTask
	errors    []Failure
	url       string
	done      bool
}

pub fn fetch(state &WasmState, request HttpRequest, mut host Host) FetchTask {
	native := convert_request(&request, mut host) or {
		return FetchTask{ owners: [state.native.clone()], errors: [failure_from(err)] }
	}
	pending := host.begin_send_http(&state.native, native)
	return FetchTask{ owners: [state.native.clone()], sends: [pending], url: request.url.clone() }
}

fn (mut task FetchTask) finish() {
	task.done = true
	task.sends = []Job[Handle]{}
	task.responses = []ResponseTask{}
	task.owners = []Handle{}
	task.errors = []Failure{}
	task.url = ''
}

pub fn (mut task FetchTask) poll(mut host Host) CallPoll[HttpResponse] {
	assert !task.done
	if task.errors.len > 0 {
		problem := task.errors.pop()
		task.finish()
		return call_error[HttpResponse](problem, false, false)
	}
	if task.sends.len > 0 {
		mut sent := task.sends[0].poll()
		if sent.state == .pending { return call_pending[HttpResponse]() }
		task.sends = []Job[Handle]{}
		if sent.state == .failed {
			problem := sent.take_error()
			task.finish()
			return call_error[HttpResponse](problem, false, false)
		}
		mut response := sent.take()
		status := host.response_status(&response)
		if status.code >= 400 && status.code < 600 {
			problem := failure("failed to fetch '${task.url}': status code ${status.display}")
			response.drop()
			task.finish()
			return call_error[HttpResponse](problem, false, false)
		}
		task.responses << convert_response(response, mut host)
	}
	result := task.responses[0].poll()
	if result.state != .pending { task.finish() }
	return result
}

pub struct FetchStreamTask implements Owned {
mut:
	owners []Handle
	sends  []Job[Handle]
	errors []Failure
	done   bool
}

pub fn fetch_stream(state &WasmState, request HttpRequest, mut host Host) FetchStreamTask {
	native := convert_request(&request, mut host) or {
		return FetchStreamTask{ owners: [state.native.clone()], errors: [failure_from(err)] }
	}
	pending := host.begin_send_http(&state.native, native)
	return FetchStreamTask{ owners: [state.native.clone()], sends: [pending] }
}

fn (mut task FetchStreamTask) finish() {
	task.done = true
	task.sends = []Job[Handle]{}
	task.owners = []Handle{}
	task.errors = []Failure{}
}

pub fn (mut task FetchStreamTask) poll(mut host Host) CallPoll[Resource] {
	assert !task.done
	if task.errors.len > 0 {
		problem := task.errors.pop()
		task.finish()
		return call_error[Resource](problem, true, false)
	}
	mut sent := task.sends[0].poll()
	if sent.state == .pending { return call_pending[Resource]() }
	if sent.state == .failed {
		problem := sent.take_error()
		task.finish()
		return call_error[Resource](problem, false, false)
	}
	stream := host.response_stream(sent.take())
	resource := host.push_stream(&task.owners[0], stream) or {
		problem := failure_from(err)
		task.finish()
		return call_error[Resource](problem, false, false)
	}
	task.finish()
	return call_ready[Resource](resource)
}

pub struct NextChunkTask implements Owned {
mut:
	owners  []Handle
	streams []Handle
	guards  []Handle
	locks   []Job[Handle]
	reads   []Job[ChunkRead]
	errors  []Failure
	done    bool
}

pub fn next_chunk(state &WasmState, resource Resource, mut host Host) NextChunkTask {
	stream := host.resource(&state.native, resource, .response_stream) or {
		return NextChunkTask{ owners: [state.native.clone()], errors: [failure_from(err)] }
	}
	pending := host.begin_lock_stream(stream.clone())
	return NextChunkTask{ owners: [state.native.clone()], streams: [stream], locks: [pending] }
}

fn (mut task NextChunkTask) finish() {
	task.done = true
	task.reads = []Job[ChunkRead]{}
	task.locks = []Job[Handle]{}
	task.guards = []Handle{}
	task.streams = []Handle{}
	task.owners = []Handle{}
	task.errors = []Failure{}
}

pub fn (mut task NextChunkTask) poll(mut host Host) CallPoll[OptionalBytes] {
	assert !task.done
	if task.errors.len > 0 {
		problem := task.errors.pop()
		task.finish()
		return call_error[OptionalBytes](problem, true, false)
	}
	if task.locks.len > 0 {
		mut locked := task.locks[0].poll()
		if locked.state == .pending { return call_pending[OptionalBytes]() }
		task.locks = []Job[Handle]{}
		if locked.state == .failed {
			problem := locked.take_error()
			task.finish()
			return call_error[OptionalBytes](problem, false, false)
		}
		guard := locked.take()
		buffer := []u8{len: 8192} // 8KB buffer
		pending := host.begin_read_chunk(guard.clone(), buffer)
		task.guards << guard
		task.reads << pending
	}
	mut read := task.reads[0].poll()
	if read.state == .pending { return call_pending[OptionalBytes]() }
	if read.state == .failed {
		problem := read.take_error()
		task.finish()
		return call_error[OptionalBytes](problem, false, false)
	}
	mut chunk := read.take()
	assert chunk.bytes_read >= 0 && chunk.bytes_read <= chunk.buffer.len, 'native reader returned an invalid length'
	task.finish()
	if chunk.bytes_read == 0 { return call_ready[OptionalBytes](OptionalBytes{}) }
	chunk.buffer.trim(chunk.bytes_read)
	return call_ready[OptionalBytes](OptionalBytes{ values: [chunk.buffer] })
}
