// Port of crates/http_client/src/async_body.rs (rank 1376).
module httpasyncbody

import json

// Based on the implementation of AsyncBody in
// https://github.com/sagebind/isahc/blob/5c533f1ef4d6bdf1fd291b5103c22110f41d0bf0/src/body/mod.rs.
pub struct AsyncBody {
mut:
	inner Inner
}

pub enum InnerKind {
	// An empty body.
	empty
	// A body stored in memory.
	bytes
	// An asynchronous reader.
	async_reader
}

pub interface AsyncReader {
mut:
	poll_read(mut buffer []u8) !ReadPoll
}

// Reader ownership stays in Inner. A default reader is only used for the
// empty and byte variants and cannot be polled accidentally.
struct MissingReader {}
fn (mut r MissingReader) poll_read(mut buffer []u8) !ReadPoll {
	return error('async reader not attached')
}

pub struct Inner {
mut:
	kind InnerKind
	bytes []u8
	cursor int
	reader AsyncReader = MissingReader{}
}

pub struct ReadPoll {
pub:
	pending bool
	count int
}

pub struct FramePoll {
pub:
	pending bool
	eof bool
	data []u8
}

// Create a new empty body.
//
// An empty body represents the absence of a body, which is semantically
// different than the presence of a body of zero length.
pub fn empty() AsyncBody {
	return AsyncBody{inner: Inner{kind: .empty}}
}

// Create a streaming body that reads from the given reader.
pub fn from_reader(reader AsyncReader) AsyncBody {
	return AsyncBody{inner: Inner{kind: .async_reader, reader: reader}}
}

pub fn from_bytes(bytes []u8) AsyncBody {
	return AsyncBody{inner: Inner{kind: .bytes, bytes: bytes}}
}

pub fn from_string(body string) AsyncBody {
	return from_bytes(body.bytes())
}

pub fn from_static_bytes(body &[]u8) AsyncBody {
	return from_bytes(body.clone())
}

pub fn from_static_str(body &string) AsyncBody {
	return from_bytes(body.bytes())
}

// Newtype wrapper that serializes a value as JSON into an AsyncBody.
pub struct Json[T] {
pub:
	value T
}

pub fn from_json[T](body &Json[T]) AsyncBody {
	encoded := json.encode(body.value)
	return from_bytes(encoded.bytes())
}

pub fn from_optional(body ?AsyncBody) AsyncBody {
	if value := body { return value }
	return empty()
}

pub fn (body &AsyncBody) kind() InnerKind {
	return body.inner.kind
}

pub fn (mut body AsyncBody) poll_read(mut buffer []u8) !ReadPoll {
	// SAFETY (Rust source): standard enum pin projection. V uses an exclusive
	// mutable borrow of Inner, with the owned reader behind its interface.
	match body.inner.kind {
		.empty { return ReadPoll{} }
		.bytes {
			// Blocking call is over an in-memory buffer.
			remaining := body.inner.bytes.len - body.inner.cursor
			count := if remaining < buffer.len { remaining } else { buffer.len }
			for i in 0 .. count {
				buffer[i] = body.inner.bytes[body.inner.cursor + i]
			}
			body.inner.cursor += count
			return ReadPoll{count: count}
		}
		.async_reader { return body.inner.reader.poll_read(mut buffer) }
	}
}

pub fn (mut body AsyncBody) poll_frame() !FramePoll {
	mut buffer := []u8{len: 8192}
	result := body.poll_read(mut buffer)!
	if result.pending { return FramePoll{pending: true} }
	if result.count == 0 { return FramePoll{eof: true} }
	if result.count < 0 || result.count > buffer.len {
		return error('invalid async reader count')
	}
	return FramePoll{data: buffer[..result.count].clone()}
}
