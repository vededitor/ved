// Port of crates/rpc/src/message_stream.rs (rank 1325).
module rpcmessagestream

import time

pub const kib = 1024
pub const mib = kib * 1024
pub const max_buffer_len = mib

// Sibling proto Envelope placeholder: owned protobuf payload.
pub struct Envelope {
pub:
	payload []u8
}

pub struct Ping {}
pub struct Pong {}
pub type Message = Envelope | Ping | Pong

pub enum FrameKind {
	binary
	ping
	pong
	close
	other
}

pub struct Frame {
pub:
	kind FrameKind
	bytes []u8
}

// Adapter for the websocket sink/stream. Implementations own their socket
// and wait for readiness; an absent frame denotes EOF.
pub interface Transport {
mut:
	send(frame Frame) !
	next() !FrameResult
}

pub struct FrameResult {
pub:
	eof bool
	frame Frame
}

// Missing sibling protobuf and Zstandard services. No identity compression
// fallback: an unimplemented adapter must report an error.
pub interface Codec {
mut:
	encoded_size(message &Envelope) int
	encode_to_buffer(message &Envelope, mut buffer []u8) !
	decode_from_slice(buffer &[]u8) !Envelope
	compress(buffer &[]u8, level int) ![]u8
	decompress(buffer &[]u8, mut output []u8) !
}

// A stream of protobuf messages.
pub struct MessageStream {
mut:
	stream Transport
	codec Codec
	encoding_buffer []u8
	compression_level int
}

pub fn new(stream Transport, codec Codec, test_support bool) MessageStream {
	return MessageStream{stream: stream, codec: codec, compression_level: if test_support { -7 } else { 4 }}
}

fn (mut self MessageStream) clear_buffer() {
	if self.encoding_buffer.cap > max_buffer_len {
		self.encoding_buffer = []u8{cap: max_buffer_len}
	} else {
		self.encoding_buffer.clear()
	}
}

pub fn (mut self MessageStream) write(message Message) ! {
	match message {
		Envelope {
			size := self.codec.encoded_size(&message)
			if self.encoding_buffer.cap < size {
				self.encoding_buffer = []u8{cap: size}
			}
			self.codec.encode_to_buffer(&message, mut self.encoding_buffer)!
			buffer := self.codec.compress(&self.encoding_buffer, self.compression_level)!
			self.clear_buffer()
			self.stream.send(Frame{kind: .binary, bytes: buffer})!
		}
		Ping { self.stream.send(Frame{kind: .ping})! }
		Pong { self.stream.send(Frame{kind: .pong})! }
	}
}

pub struct ReceivedMessage {
pub:
	message Message
	received_at u64
}

pub fn (mut self MessageStream) read() !ReceivedMessage {
	for {
		incoming := self.stream.next()!
		if incoming.eof {
			break
		}
		received_at := time.sys_mono_now()
		frame := incoming.frame
		match frame.kind {
			.binary {
				self.codec.decompress(&frame.bytes, mut self.encoding_buffer)!
				envelope := self.codec.decode_from_slice(&self.encoding_buffer)!
				self.clear_buffer()
				return ReceivedMessage{message: envelope, received_at: received_at}
			}
			.ping { return ReceivedMessage{message: Ping{}, received_at: received_at} }
			.pong { return ReceivedMessage{message: Pong{}, received_at: received_at} }
			.close { break }
			.other {}
		}
	}
	return error('connection closed')
}

pub fn (self &MessageStream) buffer_capacity() int {
	return self.encoding_buffer.cap
}
