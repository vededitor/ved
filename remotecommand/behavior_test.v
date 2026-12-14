// SPDX-License-Identifier: GPL-3.0-or-later
module remotecommand

import encoding.binary

struct Cursor {
	data []u8
	chunk int = max_int
mut:
	offset int
}

fn (mut cursor Cursor) read(mut dst []u8) !int {
	if cursor.offset == cursor.data.len { return error('end of input') }
	available := cursor.data.len - cursor.offset
	limit := if dst.len < cursor.chunk { dst.len } else { cursor.chunk }
	count := if available < limit { available } else { limit }
	copy(mut dst, cursor.data[cursor.offset..cursor.offset + count])
	cursor.offset += count
	return count
}

fn make_frame(body string) []u8 {
	mut bytes := binary.little_endian_get_u32(u32(body.len))
	bytes << body.bytes()
	return bytes
}

fn test_frame_preserves_unread_bytes() {
	body := r'{"program":"agent","args":["","--acp"],"env":{"TOKEN":"' + "'" + r'\"\n\r\t\\$()=secret\n"},"working_dir":"~/project with spaces"}'
	mut input := make_frame(body.clone())
	tail := '{"jsonrpc":"2.0","id":1}\n\x00\xff'.bytes()
	input << tail
	mut reader := Cursor{data: input, chunk: 3}
	command := read(mut reader)!
	assert command.program == 'agent'
	assert command.args == ['', '--acp']
	assert command.env['TOKEN'] == "'\"\n\r\t\\\$()=secret\n"
	assert command.working_dir? == '~/project with spaces'
	assert reader.data[reader.offset..] == tail
	assert command.encode()! == make_frame(body.clone())
	assert command.encode()! == make_frame(body.clone())
}

fn test_size_limit() {
	mut command := RemoteCommand{program: 'agent', args: [], env: {}}
	base := command.encode()!
	assert base[4..].bytestr() == r'{"program":"agent","args":[],"env":{},"working_dir":null}'
	command.program += 'a'.repeat(max_command_size - (base.len - 4))
	encoded := command.encode()!
	assert encoded.len == max_command_size + 4
	mut reader := Cursor{data: encoded}
	assert read(mut reader)!.program == command.program
	command.program += 'a'
	if _ := command.encode() { assert false } else { assert err.msg() == 'Remote command exceeds 16 MiB' }
	mut oversized := Cursor{data: binary.little_endian_get_u32(u32(max_command_size + 1))}
	if _ := read(mut oversized) { assert false } else { assert err.msg() == 'Remote command exceeds 16 MiB' }
	assert oversized.offset == 4
}

fn test_environment_names_only() {
	mut command := RemoteCommand{program: 'agent', args: [], env: {
		'': 'empty'
		'NAME=VALUE': 'equals'
		'NAME\x00NUL': 'nul'
		'LINE\nBREAK': 'kept'
		'TAB\tKEY': 'kept'
		'KEY-WITH-DASH': 'kept'
		'GH_TOKEN': 'a\x00b'
	}}
	command.retain_valid_env()
	assert command.env == {'LINE\nBREAK': 'kept', 'TAB\tKEY': 'kept', 'KEY-WITH-DASH': 'kept', 'GH_TOKEN': 'a\x00b'}
}

fn test_shell_launchers() {
	assert home_relative_path(.posix, none)! == r'"$HOME"'
	assert home_relative_path(.posix, 'a b/c')! == '"\$HOME"/\'a b/c\''
	assert home_relative_path(.tcsh, 'bang!')! == '"\$HOME"/\'bang\'\\!'
	assert home_relative_path(.nushell, none)! == r'$env.HOME'
	assert home_relative_path(.nushell, "a b/O'Brien")! == '(\$env.HOME | path join "a b/O\'Brien")'
	path := '.zed_server/server'
	assert home_stdio_launcher_command(.nushell, none, &path)! == r'exec ($env.HOME | path join .zed_server/server) exec'
	spaced := 'x y'
	assert home_stdio_launcher_command(.nushell, '/home/u///', &spaced)! == "exec '/home/u/x y' exec"
	assert home_stdio_launcher_command(.posix, none, &spaced)! == 'exec "\$HOME"/\'x y\' exec'
	invalid := 'x\x00y'
	if _ := stdio_launcher_command(.posix, &invalid) { assert false } else { assert err.msg() == 'shell quoting' }
}

fn test_invalid_input() {
	for bytes in [ []u8{}, [u8(1), 0, 0], [u8(1), 0, 0, 0] ] {
		mut short := Cursor{data: bytes.clone()}
		if _ := read(mut short) { assert false } else {
			assert err.msg() == if bytes.len < 4 { 'Failed to read remote command length' } else { 'Failed to read remote command' }
		}
	}
	for body in ['', '{}', '{"program":"agent","args":"secret"}',
		'{"program":"agent","args":[]}',
		'{"program":"agent","args":null,"env":{}}',
		'{"program":"agent","args":[],"env":null}',
		'{"program":"agent","args":[null],"env":{}}',
		'{"program":"agent","args":[],"env":{"x":null}}',
		r'{"program":"agent","args":[],"env":{},"progra\u006d":"again"}',
		'{"program":"agent","args":[],"env":{"a":false}}',
		'{"program":"agent","args":[1],"env":{}}',
		'{"program":"agent","args":[],"env":{},"working_dir":42}',
		'{"program":"agent","args":[],"env":{},"program":"again"}',
		'{"program":"\xff","args":[],"env":{}}'] {
		mut reader := Cursor{data: make_frame(body.clone())}
		if _ := read(mut reader) { assert false, body } else { assert err.msg() == 'Invalid remote command' }
	}
}

fn test_optional_directory_and_consecutive_frames() {
	mut data := make_frame('{"program":"α","args":[],"env":{"program":"value"},"extra":{"args":false}}')
	data << make_frame('{"program":"β","args":["a"],"env":{},"working_dir":""}')
	mut reader := Cursor{data: data, chunk: 1}
	first := read(mut reader)!
	assert first.program == 'α' && first.working_dir == none
	assert first.env['program'] == 'value'
	second := read(mut reader)!
	assert second.program == 'β' && second.working_dir == ?string('')
	assert reader.offset == reader.data.len
}
