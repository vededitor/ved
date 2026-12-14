// vtest vflags: -ownership -enable-globals
module waylandclipboard

import modules.gpui.gpuiplatform
import modules.platform.linux.linuxplatform
import os

__global (
	pipe_mime string
	delivered bool
	writer_closed bool
	readers_closed int
	sends_closed int
)

fn release(id u64) {
	match id {
		1 { readers_closed++ }
		2 { writer_closed = true }
		else { sends_closed++ }
	}
}

fn resource(id u64) linuxplatform.Resource {
	return linuxplatform.new_resource(id, release)
}

fn invoke(_ &linuxplatform.NativeResource, call &linuxplatform.Call) !linuxplatform.Reply {
	match call.op {
		.fd_nonblocking { assert call.flag }
		.fd_poll {
			assert call.number == 4
			if pipe_mime == 'image/png' { return linuxplatform.Reply{} }
			return linuxplatform.Reply{ number: 1 }
		}
		.fd_read {
			if delivered { return linuxplatform.Reply{} }
			delivered = true
			return match pipe_mime {
				'UTF8_STRING' { linuxplatform.Reply{ bytes: 'line\r\nnext\r'.bytes() } }
				'text/plain;charset=utf-8' { linuxplatform.Reply{ bytes: [u8(255)] } }
				'image/jpeg' { linuxplatform.Reply{ bytes: 'jpeg'.bytes() } }
				else { return error('unexpected MIME') }
			}
		}
		.log { assert call.level == .error }
		else { return error('unexpected op') }
	}
	return linuxplatform.Reply{}
}

struct Fixture {
mut:
	fail_flush bool
	calls []string
	writes []PendingWrite
}

fn (mut _ Fixture) pipe() !Pipe {
	writer_closed = false
	delivered = false
	return Pipe{ reader: resource(1), writer: resource(2) }
}

fn (mut host Fixture) receive_data(selection Selection, id u64, mime &string, writer &linuxplatform.NativeResource) ! {
	assert writer.id == 2 && !writer_closed
	if id == 99 { return error('offer gone') }
	pipe_mime = mime.clone()
	host.calls << '${selection} ${id} ${*mime}'
}

fn (mut host Fixture) flush() ! {
	assert writer_closed
	if host.fail_flush { return error('flush failed') }
}

fn (mut host Fixture) insert_writable(source PendingWrite) ! {
	host.writes << source
}

fn offer(id u64, mimes []string) DataOffer {
	mut result := new_offer(id)
	for mime in mimes { result.add_mime_type(mime.clone()) }
	return result
}

fn test_self_offer_preserves_metadata_and_reads_live_contents() {
	mut host := Fixture{}
	mut cb := new(linuxplatform.Host{ invoke: invoke })
	assert cb.self_mime() == 'pid/${os.getpid()}'
	cb.set(gpuiplatform.clipboard_string_with_metadata('one', 'meta'))
	assert cb.read(mut host) == none
	cb.set_offer(offer(1, ['UTF8_STRING', cb.self_mime()]))
	cb.set_primary_offer(offer(2, [cb.self_mime()]))
	assert cb.read_primary(mut host) == none
	first := cb.read(mut host)?
	assert gpuiplatform.copy_clipboard_metadata(&first)? == 'meta'
	cb.set(gpuiplatform.clipboard_string('two'))
	cb.set_primary(gpuiplatform.clipboard_string('primary'))
	second := cb.read(mut host)?
	primary := cb.read_primary(mut host)?
	assert gpuiplatform.clipboard_text(&second)? == 'two'
	assert gpuiplatform.clipboard_text(&primary)? == 'primary'
	assert host.calls.len == 0
}

fn test_external_selection_order_fallback_and_cache_invalidation() {
	readers_closed = 0
	mut host := Fixture{}
	mut cb := new(linuxplatform.Host{ invoke: invoke })
	cb.set_offer(offer(7, ['image/jpeg', 'text/plain', 'UTF8_STRING', 'text/plain;charset=utf-8']))
	cb.set_primary_offer(offer(8, ['image/jpeg', 'image/png', 'text/plain;charset=utf-8']))
	for _ in 0 .. 2 {
		text := cb.read(mut host)?
		assert gpuiplatform.clipboard_text(&text)? == 'line\nnext\r'
		picture := cb.read_primary(mut host)?
		entry := &picture.entries[0]
		if entry is gpuiplatform.Image {
			assert entry.format == .jpeg
			assert entry.bytes == 'jpeg'.bytes()
			assert entry.id == gpuiplatform.image_bytes_hash(&entry.bytes)
		} else { assert false }
	}
	assert host.calls == ['regular 7 UTF8_STRING', 'primary 8 text/plain;charset=utf-8',
		'primary 8 image/png', 'primary 8 image/jpeg']
	assert readers_closed == 4
	cb.set_offer(none)
	assert cb.read(mut host) == none
	assert cb.read_primary(mut host) != none
	cb.set_offer(offer(9, ['text/plain']))
	assert cb.read(mut host) == none
	cb.set_primary_offer(offer(10, ['image/png']))
	assert cb.read_primary(mut host) == none
	assert cb.read_primary(mut host) == none
	assert host.calls.len == 6 && readers_closed == 6
}

struct Sink {
mut:
	offsets []int
}

fn (mut sink Sink) write(fd &linuxplatform.NativeResource, bytes &[]u8, offset int) !WriteResult {
	sink.offsets << offset
	if fd.id == 4 { return error('closed') }
	assert bytes.len == 5
	return match sink.offsets.len {
		1 { WriteResult{ count: 2 } }
		2 { WriteResult{ would_block: true } }
		else { WriteResult{ count: 3 } }
	}
}

fn test_sends_resume_after_would_block_and_stop_on_error() {
	mut cb := new(linuxplatform.Host{})
	mut host := Fixture{}
	sends_closed = 0
	cb.send('text/plain', resource(5), mut host)!
	assert host.writes.len == 0 && sends_closed == 1
	cb.set(gpuiplatform.clipboard_string('hello'))
	cb.set_primary(gpuiplatform.clipboard_string('world'))
	cb.send('UTF8_STRING', resource(3), mut host)!
	cb.send_primary('text/plain', resource(4), mut host)!
	assert host.writes[0].bytes == 'hello'.bytes()
	assert host.writes[1].bytes == 'world'.bytes()
	mut sink := Sink{}
	assert host.writes[0].writable(mut sink) == .keep
	assert host.writes[0].writable(mut sink) == .remove
	assert sink.offsets == [0, 2, 2]
	assert host.writes[1].writable(mut sink) == .remove
	host.writes.clear()
	assert sends_closed == 3
}

fn test_pipe_failure_releases_both_ends() {
	readers_closed = 0
	mut cb := new(linuxplatform.Host{ invoke: invoke })
	mut host := Fixture{}
	cb.set_offer(offer(99, ['UTF8_STRING']))
	assert cb.read(mut host) == none
	assert writer_closed && readers_closed == 1
	host.fail_flush = true
	cb.set_offer(offer(100, ['UTF8_STRING']))
	assert cb.read(mut host) == none
	assert writer_closed && readers_closed == 2
}
