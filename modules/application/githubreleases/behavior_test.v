// vtest vflags: -ownership
module githubreleases

import os
import modules.network.httpclientcore

struct StaticClient { status int bytes []u8 }
fn (client &StaticClient) user_agent() ?string { return none }
fn (client &StaticClient) proxy() ?httpclientcore.Url { return none }
fn (client &StaticClient) send(request httpclientcore.Request) !httpclientcore.Response {
	assert request.redirects.kind == .follow_all
	return httpclientcore.Response{status: client.status, body: httpclientcore.AsyncBody{bytes: client.bytes.clone()}}
}
struct PartialWriter { mut: data []u8 max_write int flushed bool closed bool }
fn (mut writer PartialWriter) write(bytes &[]u8) !int {
	count := if bytes.len < writer.max_write { bytes.len } else { writer.max_write }
	writer.data << (*bytes)[..count]
	return count
}
fn (mut writer PartialWriter) flush() ! { writer.flushed = true }
fn (mut writer PartialWriter) close() ! { writer.closed = true }

fn test_hashing_counts_only_successful_partial_writes() {
	mut writer := PartialWriter{max_write: 2}
	body := 'abc'.bytes()
	url := 'https://example.test/asset'
	digest := 'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD'
	download_to_writer(&body, mut writer, digest, &url) or { panic(err) }
	assert writer.data == body
	hash := new_hashing_writer() or { panic(err) }
	part := 'xyz'.bytes()
	assert hash.poll_write(mut writer, &part) or { panic(err) } == 2
	hash.poll_flush(mut writer) or { panic(err) }
	hash.poll_close(mut writer) or { panic(err) }
	assert writer.flushed && writer.closed
	mut zero := PartialWriter{}
	if _ := download_to_writer(&body, mut zero, none, &url) { assert false }
}

fn test_metadata_json_round_trip_and_parse_errors() {
	root := os.join_path(os.temp_dir(), 'github-metadata-${os.getpid()}')
	os.mkdir_all(root) or { panic(err) }
	defer { os.rmdir_all(root) or {} }
	path := os.join_path(root, 'metadata.json')
	metadata := GithubBinaryMetadata{metadata_version: 3, digest: 'aabb'}
	metadata.write_to_file(&path) or { panic(err) }
	read := read_from_file(&path) or { panic(err) }
	assert read.metadata_version == 3 && read.digest == ?string('aabb')
	os.write_file(path, '{bad') or { panic(err) }
	if _ := read_from_file(&path) { assert false }
}

fn test_raw_download_checksum_and_atomic_install() {
	root := os.join_path(os.temp_dir(), 'github-download-${os.getpid()}')
	os.mkdir_all(root) or { panic(err) }
	defer { os.rmdir_all(root) or {} }
	destination := os.join_path(root, 'installed')
	os.mkdir_all(destination) or { panic(err) }
	os.write_file(os.join_path(destination, 'old'), 'old') or { panic(err) }
	services := new_services(httpclientcore.new_client(StaticClient{status: 200, bytes: 'abc'.bytes()}), UnavailableArchive{})
	url := 'https://example.test/download'
	name := 'server'
	wrong := download_server_raw_binary(services.clone(), &url, 'wrong', &destination, &name)
	if _ := wrong.run() { assert false }
	assert os.exists(os.join_path(destination, 'old'))
	digest := 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
	task := download_server_raw_binary(services.clone(), &url, digest, &destination, &name)
	task.run() or { panic(err) }
	assert !os.exists(os.join_path(destination, 'old'))
	assert os.read_file(os.join_path(destination, 'server')) or { panic(err) } == 'abc'
	assert (os.ls(root) or { panic(err) }).len == 1
	archive := download_server_binary(services.clone(), &url, none, &destination, .tar_gz)
	if _ := archive.run() { assert false }
	assert os.exists(os.join_path(destination, 'server'))
	bad_services := new_services(httpclientcore.new_client(StaticClient{status: 404}), UnavailableArchive{})
	bad := download_server_raw_binary(bad_services, &url, none, &destination, &name)
	if _ := bad.run() { assert false }
}
