module main

import modules.collaboration.collabrpc
import sync.arc

__global released_services = 0
__global released_streams = 0

fn release_stream(_ u64, token u64) {
	assert token == 9
	released_streams++
}

fn release_services(_ u64) { released_services++ }

fn lifetime() arc.Weak[collabrpc.Services] {
	host := collabrpc.new_host(collabrpc.Services{ release: release_services, stream_close: release_stream })
	other := host.clone()
	assert host.services.strong_count() == 2
	session := collabrpc.new_session(collabrpc.Principal{ user: collabrpc.User{ id: 42 } }, 7, &host, none, none)
	assert session.user_id() == 42
	assert other.services.strong_count() == 3
	counter := collabrpc.new_connection_counter()
	guard := collabrpc.try_acquire_connection(&counter) or { panic(err) }
	assert counter.load() == 1
	collabrpc.release_connection_guard(guard)
	assert counter.load() == 0
	stream := collabrpc.ResponseStream{ host: host.clone(), token: 9, response_type: 'Ack' }
	collabrpc.close_response_stream(stream)
	assert released_streams == 1
	return host.services.downgrade()
}

fn main() {
	weak := lifetime()
	assert released_services == 1
	assert weak.upgrade() == none
	values := ['+7']
	assert collabrpc.protocol_version_decode(&values) or { panic(err) } == 7
	version_text := '0.204.1'
	version := collabrpc.parse_version(&version_text) or { panic(err) }
	assert collabrpc.can_collaborate(&version)
	assert collabrpc.registrations().len == 176
	println('collabrpc: 176 handlers; native guard/stream ownership lifetimes, protocol and version checks passed')
}
