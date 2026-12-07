module etwtracing

const rust_whitespace = ' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

pub fn send_json(writer &Resource, value &WireMessage) ! {
	runtime := writer.runtime()
	json := runtime.native_serialize(value) or { return error('Serialize message: ${err.msg()}') }
	line := '${json}\n'
	runtime.native_write_all(writer.id(), &line) or { return error('Write to socket: ${err.msg()}') }
	runtime.native_flush(writer.id()) or { return error('Flush socket: ${err.msg()}') }
}

pub fn recv_json(reader &Resource, domain MessageDomain) !WireMessage {
	runtime := reader.runtime()
	line := runtime.native_read_line(reader.id()) or { return error('Read from socket: ${err.msg()}') }
	if line.len == 0 { return error('Socket closed before a message was received') }
	trimmed := line.trim(rust_whitespace)
	return runtime.native_deserialize(&trimmed, domain) or { return error('Parse message: ${err.msg()}') }
}
