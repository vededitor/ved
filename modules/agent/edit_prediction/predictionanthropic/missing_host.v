// SPDX-License-Identifier: GPL-3.0-or-later
module predictionanthropic

import modules.llm.providers.anthropicclient as wire
import os
import sync.arc

pub struct MissingHost {}

fn missing() IError { return error('Anthropic HTTP/batches/serde/sqlez adapter is not connected') }

pub fn (_ &MissingHost) new_http_client() !arc.Arc[ClientResource] { return missing() }

pub fn (_ &MissingHost) environment(name &string) ?string { return os.getenv_opt(*name) }

pub fn (_ &MissingHost) open_database(path &string) !arc.Arc[ClientResource] {
	_ = path.len
	return missing()
}

pub fn (_ &MissingHost) execute(connection &ClientResource, query &string, params &[]?string) ! {
	_ = connection.id
	_ = query.len
	_ = params.len
	return missing()
}

pub fn (_ &MissingHost) select(connection &ClientResource, query &string, params &[]?string) ![]SqlRow {
	_ = connection.id
	_ = query.len
	_ = params.len
	return missing()
}

pub fn (_ &MissingHost) begin_savepoint(connection &ClientResource, name &string) ! {
	_ = connection.id
	_ = name.len
	return missing()
}

pub fn (_ &MissingHost) release_savepoint(connection &ClientResource, name &string) ! {
	_ = connection.id
	_ = name.len
	return missing()
}

pub fn (_ &MissingHost) rollback_savepoint(connection &ClientResource, name &string) ! {
	_ = connection.id
	_ = name.len
	return missing()
}

pub fn (_ &MissingHost) bind_text(statement &ClientResource, index int, value ?string) !int {
	_ = statement.id
	_ = index
	_ = value
	return missing()
}

pub fn (_ &MissingHost) non_streaming(http &ClientResource, url &string, key &string, request &wire.Request) !wire.Response {
	_ = http.id
	_ = url.len
	_ = key.len
	_ = request.model.len
	return missing()
}

pub fn (_ &MissingHost) stream_open(http &ClientResource, url &string, key &string, request &wire.Request) !arc.Arc[ClientResource] {
	_ = http.id
	_ = url.len
	_ = key.len
	_ = request.model.len
	return missing()
}

pub fn (_ &MissingHost) stream_next(stream &ClientResource) !StreamItem {
	_ = stream.id
	return missing()
}

pub fn (_ &MissingHost) parse_response(text &string) !wire.Response {
	_ = text.len
	return missing()
}

pub fn (_ &MissingHost) serialize_response(response &wire.Response) !string {
	_ = response.id.len
	return missing()
}

pub fn (_ &MissingHost) serialize_batch_request(request &BatchRequest) !string {
	_ = request.custom_id.len
	return missing()
}

pub fn (_ &MissingHost) retrieve_batch(http &ClientResource, url &string, key &string, id &string) !BatchStatus {
	_ = http.id
	_ = url.len
	_ = key.len
	_ = id.len
	return missing()
}

pub fn (_ &MissingHost) retrieve_batch_results(http &ClientResource, url &string, key &string, id &string) ![]BatchResult {
	_ = http.id
	_ = url.len
	_ = key.len
	_ = id.len
	return missing()
}

pub fn (_ &MissingHost) create_batch(http &ClientResource, url &string, key &string, requests &[]BatchRequest) !BatchStatus {
	_ = http.id
	_ = url.len
	_ = key.len
	_ = requests.len
	return missing()
}

pub fn (_ &MissingHost) log(level &string, message &string) {
	_ = level.len
	_ = message.len
}
