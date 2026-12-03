// SPDX-License-Identifier: GPL-3.0-or-later
module remotessh

import strconv

pub fn (host &SshConnectionHost) to_bracketed_string() string {
	if host.kind == .ipv6 { return '[${host.value}]' }
	return host.value.clone()
}

pub fn (host &SshConnectionHost) to_string() string { return host.value.clone() }

pub fn (host &'a SshConnectionHost) to_cow['a]() &'a SshConnectionHost {
	return host
}

pub fn host_from_str(value &string, support &Host) SshConnectionHost {
	core := support.core.get()
	if address := core.api().parse_ip(value) { return address }
	return SshConnectionHost{ kind: .hostname, value: value.clone() }
}

pub fn host_from_string(value string, support &Host) SshConnectionHost {
	core := support.core.get()
	if address := core.api().parse_ip(&value) { return address }
	return SshConnectionHost{ kind: .hostname, value: value }
}

pub fn default_host() SshConnectionHost { return SshConnectionHost{} }

pub fn bracket_ipv6(host &string) string {
	if host.contains(':') && !host.starts_with('[') { return '[${*host}]' }
	return host.clone()
}

// SFTP batch quoting escapes double quotes and doubles every backslash for the
// POSIX glob pass; Win32-OpenSSH accepts the same encoding.
// BEGIN ssh adapted L123
// Quote paths for sftp batch parsing and double backslashes for POSIX glob();
// END ssh adapted
// BEGIN ssh adapted L124
// Win32-OpenSSH accepts the same encoding.
// END ssh adapted
pub fn escape_sftp_path(path &string) string {
	mut escaped := '"'
	for character in path.runes() {
		if character == `"` || character == `\\` { escaped += '\\' }
		escaped += character.str()
	}
	escaped += '"'
	return escaped
}

pub fn sftp_put_command(source_path &string, destination_path &string) string {
	source := escape_sftp_path(source_path)
	destination := escape_sftp_path(destination_path)
	return 'put ${source} ${destination}\n'
}

pub fn options_from_settings(value SettingsConnection, support &Host) SshConnectionOptions {
	return SshConnectionOptions{
		host:                   host_from_str(&value.host, support)
		username:               value.username
		port:                   value.port
		args:                   Texts{ present: true, values: value.args }
		nickname:               value.nickname
		upload_binary_over_ssh: value.upload_binary_over_ssh
		port_forwards:          value.port_forwards
		connection_timeout:     value.connection_timeout
	}
}

pub fn parse_port_number(value &string) !u16 {
	mut digits := value.clone()
	if digits.starts_with('+') { digits = digits[1..] }
	if digits.len == 0 { return error('parsing port number: ${*value}') }
	for b in digits.bytes() {
		if b < `0` || b > `9` { return error('parsing port number: ${*value}') }
	}
	number := strconv.parse_uint(digits, 10, 16) or { return error('parsing port number: ${*value}') }
	return u16(number)
}

fn optional_port(value &string) Port {
	port := parse_port_number(value) or { return Port{} }
	return Port{true, port}
}

pub fn split_port_forward_tokens(spec &string) ![]string {
	mut tokens := []string{}
	mut cursor := 0
	for cursor < spec.len {
		if (*spec)[cursor] == `[` {
			cursor++
			start := cursor
			for cursor < spec.len && (*spec)[cursor] != `]` { cursor++ }
			if cursor == spec.len { return error("Unmatched '[' in port forward spec: ${*spec}") }
			tokens << (*spec)[start..cursor].clone()
			cursor++
			if cursor < spec.len && (*spec)[cursor] == `:` { cursor++ }
		} else {
			start := cursor
			for cursor < spec.len && (*spec)[cursor] != `:` { cursor++ }
			tokens << (*spec)[start..cursor].clone()
			if cursor < spec.len { cursor++ }
		}
	}
	return tokens
}

pub fn parse_port_forward_spec(spec &string) !SshPortForwardOption {
	tokens := if spec.contains('[') { split_port_forward_tokens(spec)! } else { spec.split(':') }
	if tokens.len == 4 {
		return SshPortForwardOption{
			local_host:  text(tokens[0].clone())
			local_port:  parse_port_number(&tokens[1])!
			remote_host: text(tokens[2].clone())
			remote_port: parse_port_number(&tokens[3])!
		}
	}
	if tokens.len == 3 {
		return SshPortForwardOption{
			local_port:  parse_port_number(&tokens[0])!
			remote_host: text(tokens[1].clone())
			remote_port: parse_port_number(&tokens[2])!
		}
	}
	return error('Invalid port forward format: ${*spec}')
}

// Tokenization is the POSIX shlex sibling contract. Preserve the pinned parser's
// -L fallthrough, invalid-port-to-None behaviour and the explicit option lists.
// BEGIN ssh adapted L1899
// The source disallowed-options comment lists -F, but its actual ALLOWED_ARGS permits -F; retain the executable allowlist, including this pinned discrepancy.
// END ssh adapted
// BEGIN ssh adapted L1909
// The input may be a full command such as `ssh -p 2222 host`, possibly with
// END ssh adapted
// BEGIN ssh adapted L1910
// shell-quoted tokens. Strip the executable after tokenizing so that `'ssh'`
// END ssh adapted
// BEGIN ssh adapted L1911
// is recognized too, while a lone `ssh` is still treated as a hostname.
// END ssh adapted
// BEGIN ssh adapted L1966
// Destination might be: username1@username2@ip2@ip1
// END ssh adapted
// BEGIN ssh adapted L1972
// Handle port parsing, accounting for IPv6 addresses
// END ssh adapted
// BEGIN ssh adapted L1973
// IPv6 addresses can be: 2001:db8::1 or [2001:db8::1]:22
// END ssh adapted
pub fn parse_command_line(input &string, support &Host) !SshConnectionOptions {
	core := support.core.get()
	mut tokens := core.api().split_shell(input) or { return error('invalid input: ${err}') }
	if tokens.len > 1 && tokens[0] == 'ssh' { tokens.delete(0) }
	allowed_opts := ['-4', '-6', '-A', '-a', '-C', '-K', '-k', '-X', '-x', '-Y', '-y']
	allowed_args := ['-B', '-b', '-c', '-D', '-F', '-I', '-i', '-J', '-l', '-m', '-o', '-P', '-p',
		'-R', '-w']
	mut hostname := Text{}
	mut username := Text{}
	mut port := Port{}
	mut args := []string{}
	mut forwards := []SshPortForwardOption{}
	mut cursor := 0
	for cursor < tokens.len {
		arg := tokens[cursor].clone()
		cursor++
		if arg in allowed_opts {
			args << arg.clone()
			continue
		}
		if arg == '-p' {
			port = Port{}
			if cursor < tokens.len {
				value := tokens[cursor].clone()
				port = optional_port(&value)
				cursor++
			}
			continue
		} else if arg.starts_with('-p') {
			value := arg[2..]
			port = optional_port(&value)
			continue
		}
		if arg == '-l' {
			username = Text{}
			if cursor < tokens.len {
				username = text(tokens[cursor].clone())
				cursor++
			}
			continue
		} else if arg.starts_with('-l') {
			username = text(arg[2..].clone())
			continue
		}
		if arg.starts_with('-L') {
			mut spec := arg[2..].clone()
			if spec.len == 0 {
				if cursor >= tokens.len { return error('Missing port forward format') }
				spec = tokens[cursor].clone()
				cursor++
			}
			forwards << parse_port_forward_spec(&spec)!
			// Deliberately no continue: the source subsequently rejects this -L argument.
		}
		mut allowed := false
		for option in allowed_args {
			if arg == option {
				args << arg.clone()
				if cursor < tokens.len {
					args << tokens[cursor].clone()
					cursor++
				}
				allowed = true
				break
			} else if arg.starts_with(option) {
				args << arg.clone()
				allowed = true
				break
			}
		}
		if allowed { continue }
		if arg.starts_with('-') || hostname.present {
			return error('unsupported argument: "${arg}"')
		}
		mut destination := arg.clone()
		if at := destination.last_index('@') {
			username = text(destination[..at].clone())
			destination = destination[at + 1..].clone()
		}
		if destination.starts_with('[') {
			if separator := destination.last_index(']:') {
				p := destination[separator + 2..]
				port = optional_port(&p)
				destination = destination[1..separator].clone()
			} else if destination.ends_with(']') {
				destination = destination[1..destination.len - 1].clone()
			}
		} else if colon := destination.last_index(':') {
			rest := destination[..colon]
			if !rest.contains(':') {
				p := destination[colon + 1..]
				port = optional_port(&p)
				destination = rest.clone()
			}
		}
		hostname = text(destination)
	}
	if !hostname.present { return error('missing hostname') }
	forwards_present := forwards.len > 0
	return SshConnectionOptions{
		host:          host_from_string(hostname.value.clone(), support)
		username:      username
		port:          port
		port_forwards: Forwards{ present: forwards_present, values: forwards }
		args:          Texts{ present: true, values: args }
	}
}

// Keep the username verbatim as -l's value and place -- before the hostname.
pub fn (options &SshConnectionOptions) ssh_destination_args() []string {
	return ssh_connection_options_ssh_destination_args(options)
}

// BEGIN ssh adapted L2013
// Arguments identifying the remote for `ssh`, which must come after all other options.
// END ssh adapted
// BEGIN ssh adapted L2014
// Continue the explanation below.
// END ssh adapted
// BEGIN ssh adapted L2015
// The username is passed via `-l` and the host after `--` so that neither is parsed as
// END ssh adapted
// BEGIN ssh adapted L2016
// an option when it begins with `-`.
// END ssh adapted
fn ssh_connection_options_ssh_destination_args(options &SshConnectionOptions) []string {
	mut args := []string{}
	if options.username.present {
		args << '-l'
		args << options.username.value.clone()
	}
	args << '--'
	args << options.host.to_string()
	return args
}

pub fn (options &SshConnectionOptions) additional_args_for_scp() []string {
	return ssh_connection_options_additional_args_for_scp(options)
}

fn ssh_connection_options_additional_args_for_scp(options &SshConnectionOptions) []string {
	if options.args.present { return options.args.values.clone() }
	return []string{}
}

pub fn (options &SshConnectionOptions) additional_args() []string {
	return ssh_connection_options_additional_args(options)
}

fn ssh_connection_options_additional_args(options &SshConnectionOptions) []string {
	mut args := options.additional_args_for_scp()
	if options.connection_timeout.present {
		args << '-o'
		args << 'ConnectTimeout=${options.connection_timeout.value}'
	}
	if options.port.present {
		args << '-p'
		args << options.port.value.str()
	}
	if options.port_forwards.present {
		for forward in options.port_forwards.values {
			local_host := if forward.local_host.present {
				forward.local_host.value.clone()
			} else {
				'localhost'
			}
			remote_host := if forward.remote_host.present {
				forward.remote_host.value.clone()
			} else {
				'localhost'
			}
			args << '-L${bracket_ipv6(&local_host)}:${forward.local_port}:${bracket_ipv6(&remote_host)}:${forward.remote_port}'
		}
	}
	return args
}

pub fn (options &SshConnectionOptions) scp_destination() string {
	return ssh_connection_options_scp_destination(options)
}

fn ssh_connection_options_scp_destination(options &SshConnectionOptions) string {
	if options.username.present {
		return '${options.username.value}@${options.host.to_bracketed_string()}'
	}
	return options.host.to_string()
}

pub fn (options &SshConnectionOptions) connection_string() string {
	return ssh_connection_options_connection_string(options)
}

fn ssh_connection_options_connection_string(options &SshConnectionOptions) string {
	host := if options.port.present {
		'${options.host.to_bracketed_string()}:${options.port.value}'
	} else {
		options.host.to_string()
	}
	if options.username.present { return '${options.username.value}@${host}' }
	return host
}
