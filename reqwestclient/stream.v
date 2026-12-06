// SPDX-License-Identifier: Apache-2.0
module reqwestclient

pub const default_capacity = 4096

pub enum PollState {
	pending
	ready
}

pub struct ReadPoll {
pub:
	state PollState
	count int
}

pub struct AsyncReader implements Drop {
	native NativeHandle
	poll   fn (u64, mut []u8) !ReadPoll @[required]
}

pub fn async_reader(native NativeHandle, poll fn (u64, mut []u8) !ReadPoll) AsyncReader {
	return AsyncReader{native, poll}
}

pub fn (mut reader AsyncReader) drop() { reader.native.drop() }

pub enum StreamState {
	pending
	data
	eof
}

pub struct StreamPoll {
pub:
	state StreamState
	bytes []u8
}

// This struct is essentially a re-implementation of
// https://docs.rs/tokio-util/0.7.12/tokio_util/io/struct.ReaderStream.html
// except outside of Tokio's aegis
pub struct StreamReader implements Drop {
mut:
	reader   []AsyncReader
	buf      []u8
	capacity int = default_capacity
}

pub fn new_stream_reader(reader AsyncReader) StreamReader {
	return StreamReader{ reader: [reader] }
}

pub fn (mut stream StreamReader) drop() {
	for stream.reader.len > 0 {
		mut reader := stream.reader.pop()
		reader.drop()
	}
	unsafe {
		stream.reader.free()
		stream.buf.free()
	}
}

pub fn (mut stream StreamReader) poll_next() !StreamPoll {
	if stream.reader.len == 0 { return StreamPoll{ state: .eof } }
	mut reader := stream.reader.pop()
	if stream.buf.cap == 0 { stream.buf = []u8{cap: stream.capacity} }
	result := poll_read_buf(mut reader, mut stream.buf) or {
		reader.drop()
		return err
	}
	if result.state == .pending {
		stream.reader << reader
		return StreamPoll{ state: .pending }
	}
	if result.count == 0 {
		reader.drop()
		return StreamPoll{ state: .eof }
	}
	bytes := stream.buf.clone()
	remaining_capacity := stream.buf.cap - stream.buf.len
	unsafe { stream.buf.free() }
	stream.buf = []u8{cap: remaining_capacity}
	stream.reader << reader
	return StreamPoll{ state: .data, bytes: bytes }
}

/// Implementation from <https://docs.rs/tokio-util/0.7.12/src/tokio_util/util/poll_buf.rs.html>
/// Specialized for this use case
pub fn poll_read_buf(mut reader AsyncReader, mut buf []u8) !ReadPoll {
	remaining := buf.cap - buf.len
	if remaining == 0 { return ReadPoll{ state: .ready } }
	// Safety: `chunk_mut()` returns a `&mut UninitSlice`, and `UninitSlice` is a
	// transparent wrapper around `[std::mem::MaybeUninit<u8>]`.
	mut destination := []u8{len: remaining, init: 0}
	// SAFETY: Pin projection
	result := reader.poll(reader.native.id(), mut destination)!
	if result.state == .pending { return result }
	// `futures::AsyncRead` reports the byte count as the poll's return
	// value; `read_buf.filled()` stays empty because the reader writes
	// through the initialized slice without advancing the `ReadBuf`.
	// Safety: `initialize_unfilled()` zero-initialized the entire spare
	// capacity, so the first `n` bytes are initialized no matter how many the
	// reader actually wrote, and `advance_mut` panics rather than exceeding
	// the capacity if `n` overstates the slice length.
	if result.count < 0 || result.count > remaining || result.count > destination.len {
		return error('AsyncRead byte count exceeds initialized spare capacity')
	}
	buf << destination[..result.count]
	return result
}

pub enum BodyKind {
	empty
	bytes
	reader
}

pub struct Body implements Drop {
pub:
	kind BodyKind
mut:
	bytes    []u8
	readers  []AsyncReader
	position int
}

pub fn empty_body() Body { return Body{} }

pub fn bytes_body(bytes []u8) Body { return Body{ kind: .bytes, bytes: bytes } }

pub fn reader_body(reader AsyncReader) Body { return Body{ kind: .reader, readers: [reader] } }

pub fn (mut body Body) drop() {
	for body.readers.len > 0 {
		mut reader := body.readers.pop()
		reader.drop()
	}
	unsafe {
		body.readers.free()
		body.bytes.free()
	}
}

// Functional AsyncBody boundary: callers read either a cursor over owned bytes
// or the owned asynchronous reader without taking a borrowed native handle out.
pub fn (mut body Body) poll_read(mut destination []u8) !ReadPoll {
	match body.kind {
		.empty { return ReadPoll{ state: .ready } }
		.bytes {
			remaining := body.bytes.len - body.position
			count := if remaining < destination.len { remaining } else { destination.len }
			for i in 0 .. count { destination[i] = body.bytes[body.position + i] }
			body.position += count
			return ReadPoll{ state: .ready, count: count }
		}
		.reader {
			if body.readers.len != 1 { return error('AsyncBody reader ownership slot is empty') }
			return body.readers[0].poll(body.readers[0].native.id(), mut destination)
		}
	}
}

pub struct OutgoingBody implements Drop {
pub:
	kind  BodyKind
	bytes []u8
mut:
	streams []StreamReader
}

pub fn (mut body OutgoingBody) drop() {
	for body.streams.len > 0 {
		mut stream := body.streams.pop()
		stream.drop()
	}
	unsafe {
		body.streams.free()
		body.bytes.free()
	}
}

pub fn (mut body OutgoingBody) poll_stream() !StreamPoll {
	if body.streams.len == 0 { return StreamPoll{ state: .eof } }
	return body.streams[0].poll_next()
}
