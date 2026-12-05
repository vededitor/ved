// SPDX-License-Identifier: GPL-3.0-or-later
module proxyconnection

pub struct PumpCounts {
pub:
	to_remote   u64
	from_remote u64
}

pub fn pump_bidir(client Stream, upstream Stream, mut host Host) PumpCounts {
	/// Bidirectional byte pump.
	///
	/// The client→remote direction runs on a spawned thread; remote→client runs
	/// on the current (connection) thread, halving the thread count per
	/// connection. Each direction reads from one socket and writes to the other
	/// in a tight loop with a fixed-size buffer. When one direction reaches EOF
	/// (peer closed write-half), the receiving side shuts down the other side's
	/// write-half so the partner eventually sees EOF too. This mirrors what
	/// `tokio::io::copy_bidirectional` does, with explicit thread join.
	///
	/// Returns `(client→remote bytes, remote→client bytes)`. Errors are
	/// swallowed — partial transfer is fine, the caller just emits whatever
	/// totals we got.
	// Two clones per direction so each side owns the half it touches.
	// `try_clone` dups the underlying fd, so reads/writes on the two
	// halves don't contend for the same kernel state.
	// Returning drops all stream handles, closing both sockets.

	mut streams := [client, upstream]
	client_read := streams[0].try_clone() or {
		message := '[http_proxy] failed to clone client socket for bidir pump: ${err.msg()}'
		host.log_debug(&message)
		return PumpCounts{}
	}
	upstream_read := streams[1].try_clone() or {
		message := '[http_proxy] failed to clone upstream socket for bidir pump: ${err.msg()}'
		host.log_debug(&message)
		return PumpCounts{}
	}
	upstream_write := streams.pop()
	job := PumpJob{ streams: [client_read, upstream_write] }
	name := 'http-proxy-pump-out'
	mut task := host.spawn_pump(job, &name, 128 * 1024) or {
		message := '[http_proxy] failed to spawn pump thread: ${err.msg()}'
		host.log_warning(&message)
		return PumpCounts{}
	}
	from_remote := copy_one_way(upstream_read, streams.pop())
	to_remote := task.join() or {
		message := '[http_proxy] pump thread panicked'
		host.log_warning(&message)
		u64(0)
	}
	return PumpCounts{ to_remote: to_remote, from_remote: from_remote }
}

pub fn copy_one_way(from Stream, to Stream) u64 {
	/// Copy bytes from `from` to `to` until EOF on the read side or write
	/// failure. Half-closes `to` for writes when done so the partner sees EOF.
	// Half-close the write side. Mirrors what tokio's copy_bidirectional
	// does on EOF: the partner's read returns EOF eventually, completing
	// the other direction.

	mut source := move_stream(from)
	mut destination := move_stream(to)
	mut total := u64(0)
	mut buffer := []u8{len: pump_buffer_size}
	for {
		count := source.read(mut buffer) or { break }
		if count == 0 { break }
		data := buffer[..count].clone()
		destination.write_all(&data) or { break }
		total += u64(count)
	}
	destination.shutdown(.write) or {}
	return total
}
