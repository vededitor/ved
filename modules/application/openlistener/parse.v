// SPDX-License-Identifier: GPL-3.0-or-later
module openlistener

import encoding.utf8
import strconv

pub fn new_open_request() OpenRequest { return OpenRequest{} }
pub fn new_raw_request() RawOpenRequest { return RawOpenRequest{} }
pub fn (request &OpenRequest) debug_string() string {
	kind := if request.kind.tag == .none { 'None'.to_owned() } else { 'Some(${request.kind.debug_string()})' }
	join := if request.join_channel_present { 'Some(${request.join_channel})' } else { 'None'.to_owned() }
	remote := if request.remote_connection.kind == .none { 'None'.to_owned() } else { 'Some(${request.remote_connection})' }
	behavior := if request.open_behavior.present { 'Some(${request.open_behavior.value})' } else { 'None'.to_owned() }
	return 'OpenRequest { kind: ${kind}, open_paths: ${request.open_paths}, diff_paths: ${request.diff_paths}, diff_all: ${request.diff_all}, dev_container: ${request.dev_container}, open_channel_notes: ${request.open_channel_notes}, join_channel: ${join}, remote_connection: ${remote}, open_behavior: ${behavior} }'
}

pub fn (kind &OpenKind) debug_string() string {
	return match kind.tag {
		.none { 'None' }
		.cli_connection { 'CliConnection(..)' }
		.focus_app { 'FocusApp' }
		.extension { 'Extension { extension_id: ${debug_text(&kind.text)} }' }
		.agent_panel { 'AgentPanel { external_source_prompt: ${debug_optional_text(&kind.optional_text)} }' }
		.install_skill { 'InstallSkill { content_len: ${kind.text.len} }' }
		.dock_menu_action { 'DockMenuAction { index: ${kind.index} }' }
		.builtin_json_schema { 'BuiltinJsonSchema { schema_path: ${debug_text(&kind.text)} }' }
		.setting { 'Setting { setting_path: ${debug_optional_text(&kind.optional_text)} }' }
		.git_clone { 'GitClone { repo_url: ${debug_text(&kind.text)} }' }
		.git_commit { 'GitCommit { sha: ${debug_text(&kind.text)} }' }
	}
}
fn debug_optional_text(value &Text) string {
	if !value.present { return 'None' }
	return 'Some(${debug_text(&value.value)})'
}
fn debug_text(value &string) string {
	mut result := '"'.to_owned()
	for byte in value.bytes() {
		match byte {
			`"` { result += '\\"' }
			`\\` { result += '\\\\' }
			`\n` { result += '\\n' }
			`\r` { result += '\\r' }
			`\t` { result += '\\t' }
			0 { result += '\\0' }
			else {
				if byte < 0x20 || byte == 0x7f {
					digits := '0123456789abcdef'
					hex_text := if byte < 16 { digits[int(byte)..int(byte)+1] } else { digits[int(byte >> 4)..int(byte >> 4)+1] + digits[int(byte & 15)..int(byte & 15)+1] }
					result += '\\u{${hex_text}}'
				} else { result += byte.ascii_str() }
			}
		}
	}
	return result + '"'
}
pub fn (request &OpenRequest) is_focus_app_only() bool {
	return request.kind.tag == .focus_app && request.open_paths.len == 0
		&& request.diff_paths.len == 0 && request.remote_connection.kind == .none
		&& !request.join_channel_present && request.open_channel_notes.len == 0
}

pub fn parse(request RawOpenRequest, host &Host) !OpenRequest {
	mut result := OpenRequest{ diff_paths: request.diff_paths.clone(), diff_all: request.diff_all,
		dev_container: request.dev_container, open_behavior: request.open_behavior }
	if request.wsl.present {
		wsl := request.wsl.value.clone()
		if at := wsl.index('@') {
			if at == 0 { return error('user is empty in wsl argument') }
			result.remote_connection = RemoteConnection{kind: .wsl, distro_name: wsl[at+1..], username: Text{present: true, value: wsl[..at]}}
		} else { result.remote_connection = RemoteConnection{kind: .wsl, distro_name: wsl.clone()} }
	}
	for url in request.urls {
		if url.starts_with('zed-cli://') {
			name := url[10..]
			connection := connect_to_cli(&name, host)!
			result.kind = OpenKind{tag: .cli_connection, connections: [connection]}
		} else if url.starts_with('zed-dock-action://') {
			index_text := url[18..]
			index := parse_index(&index_text)!
			result.kind = OpenKind{tag: .dock_menu_action, index: index}
		} else if url.starts_with('file://') {
			file := url[7..]
			result.parse_local_file_path(&file, host)!
		} else if url.starts_with('zed://file') {
			file := url[10..]
			result.parse_local_file_path(&file, host)!
		} else if url.starts_with('zed://ssh') {
			file := 'ssh:/' + url[9..]
			result.parse_ssh_file_path(&file, host)!
		} else if url.starts_with('zed://extension/') {
			result.kind = OpenKind{tag: .extension, text: url[16..]}
		} else if url.starts_with('zed://skill') {
			result.parse_skill_install_url(&url, host)!
		} else if url.starts_with('zed://agent') {
			path := url[11..]
			result.parse_agent_url(&path, host)!
		} else if url in ['zed://', 'zed://open', 'zed://open/'] {
			result.kind = OpenKind{tag: .focus_app}
		} else if url.starts_with('zed://schemas/') {
			result.kind = OpenKind{tag: .builtin_json_schema, text: url[14..]}
		} else if url in ['zed://settings', 'zed://settings/'] {
			result.kind = OpenKind{tag: .setting}
		} else if url.starts_with('zed://settings/') {
			result.kind = OpenKind{tag: .setting, optional_text: Text{present: true, value: url[15..]}}
		} else if url.starts_with('zed://git/clone') {
			path := url[15..]
			result.parse_git_clone_url(&path)!
		} else if url.starts_with('zed://git/commit/') {
			path := url[17..]
			result.parse_git_commit_url(&path)!
		} else if url.starts_with('ssh://') {
			result.parse_ssh_file_path(&url, host)!
		} else {
			link := call(host, HostRequest{op: .parse_zed_link, text: url.clone()})!
			match link.tag {
				1 { result.join_channel_present = true; result.join_channel = link.channel_id }
				2 { result.open_channel_notes << ChannelNotes{channel_id: link.channel_id, heading: link.heading.clone()} }
				else { log_error(host, 'unhandled url: ${url}') }
			}
		}
	}
	return result
}
fn parse_index(value &string) !u64 {
	mut text := value.clone()
	if text.starts_with('+') { text = text[1..] }
	if text.len == 0 { return error('cannot parse integer from empty string') }
	for byte in text.bytes() { if byte < `0` || byte > `9` { return error('invalid digit found in string') } }
	return strconv.parse_uint(text, 10, 64)!
}
pub fn (mut request OpenRequest) parse_file_path(file &string, host &Host) {
	decoded := percent_decode(file, false, false) or { log_error(host, err.msg()); return }
	request.open_paths << decoded
}
pub fn (mut request OpenRequest) parse_local_file_path(file &string, host &Host) ! {
	decoded := percent_decode(file, false, false) or { log_error(host, err.msg()); return }
	converted := call(host, HostRequest{op: .url_path_to_path, text: decoded})!
	request.open_paths << converted.text.clone()
}
pub fn (mut request OpenRequest) parse_agent_url(agent_path &string, host &Host) ! {
	// Format: "" or "?prompt=<text>".
	path := trim_one_slash(agent_path)
	mut prompt := Text{}
	if path.starts_with('?') {
		query := path[1..]
		candidate := first_query_parameter(&query, 'prompt')
		if candidate.present {
			reply := call(host, HostRequest{op: .external_prompt, text: candidate.value.clone()})!
			if reply.available { prompt = Text{present: true, value: reply.text.clone()} }
		}
	}
	request.kind = OpenKind{tag: .agent_panel, optional_text: prompt}
}
pub fn (mut request OpenRequest) parse_skill_install_url(url &string, host &Host) ! {
	// Format: zed://skill?data=<base64url of SKILL.md contents>
	reply := call(host, HostRequest{op: .decode_skill, text: url.clone()})!
	request.kind = OpenKind{tag: .install_skill, text: reply.text.clone()}
}
pub fn (mut request OpenRequest) parse_git_clone_url(clone_path &string) ! {
	// Format: /?repo=<url> or ?repo=<url>
	path := trim_one_slash(clone_path)
	if !path.starts_with('?') { return error('invalid git clone url: missing query string') }
	query := path[1..]
	repo := first_query_parameter(&query, 'repo')
	if !repo.present || repo.value.len == 0 { return error('invalid git clone url: missing repo query parameter') }
	request.kind = OpenKind{tag: .git_clone, text: repo.value.clone()}
}
pub fn (mut request OpenRequest) parse_git_commit_url(commit_path &string) ! {
	// Format: <sha>?repo=<path>
	separator := commit_path.index('?') or { return error('invalid git commit url: missing query string') }
	if separator == 0 { return error('invalid git commit url: missing sha') }
	query := (*commit_path)[separator+1..]
	repo := first_query_parameter(&query, 'repo')
	if !repo.present || repo.value.len == 0 { return error('invalid git commit url: missing repo query parameter') }
	request.open_paths << repo.value.clone()
	request.kind = OpenKind{tag: .git_commit, text: (*commit_path)[..separator]}
}
pub fn (mut request OpenRequest) parse_ssh_file_path(file &string, host &Host) ! {
	url := parse_ssh_url(file, host)!
	if !url.host_present { return error('missing host in ssh url: ${url.serialized}') }
	mut username := Text{}
	if url.username.len != 0 { username = Text{present: true, value: percent_decode(&url.username, false, false)!} }
	// Refuse earlier local paths; earlier ssh paths are left to the connection check below.
	if request.open_paths.len != 0 && request.remote_connection.kind == .none { return error('cannot open both local and ssh paths') }
	reply := call(host, HostRequest{op: .connection_options, connection: RemoteConnection{kind: .ssh, host: url.host.clone(), port: url.port, username: username}})!
	mut connection := reply.connection.clone()
	connection.kind = .ssh
	if url.password.present { connection.password = Text{present: true, value: percent_decode(&url.password.value, false, false)!} }
	if request.remote_connection.kind != .none && !same_remote(&request.remote_connection, &connection) { return error('cannot open multiple different remote connections') }
	request.remote_connection = connection
	request.parse_file_path(&url.path, host)
}
fn same_remote(left &RemoteConnection, right &RemoteConnection) bool {
	return left.kind == right.kind && left.host == right.host && left.port == right.port
		&& same_text(&left.username, &right.username) && same_text(&left.password, &right.password)
		&& left.distro_name == right.distro_name && left.settings == right.settings
}
fn same_text(left &Text, right &Text) bool { return left.present == right.present && (!left.present || left.value == right.value) }
pub fn parse_ssh_url(url &string, host &Host) !ParsedUrl {
	if reply := call(host, HostRequest{op: .parse_url, text: url.clone()}) { return reply.url.clone() }
	// SCP/git style urls use ':' to separate from Authority and Path.
	// They are unsupported by Url::parse, but can be normalized into a Url.
	//   SCPUrl("ssh://user@host:~/relpath") => Url("ssh://user@host/~/relpath")
	//   SCPUrl("ssh://user@host:/abs/path") => Url("ssh://user@host/abs/path")
	//   SCPUrl("ssh://[2600::]:~/foo") => Url("ssh://[2600::]/~/foo")
	if !url.starts_with('ssh://') { return error('invalid ssh url: ${url}') }
	target := (*url)[6..]
	mut authority := ''.to_owned()
	mut path := ''.to_owned()
	if colon := target.last_index(':~/') { authority = target[..colon]; path = '/~/' + target[colon+3..] }
	else if colon := target.last_index(':/') { authority = target[..colon]; path = '/' + target[colon+2..] }
	else { return error('invalid ssh url: ${url}') }
	mut userinfo := Text{}
	mut host_name := authority.clone()
	if at := authority.last_index('@') { userinfo = Text{present: true, value: authority[..at]}; host_name = authority[at+1..] }
	if host_name.len == 0 { return error('invalid ssh url: ${url}') }
	valid := call(host, HostRequest{op: .valid_url_host, text: host_name.clone()})!
	if !valid.boolean { return error('invalid ssh url: ${url}') }
	mut normalized := authority.clone()
	if userinfo.present {
		encoded := encode_userinfo(&userinfo.value)!
		normalized = '${encoded}@${host_name}'
	}
	reply := call(host, HostRequest{op: .parse_url, text: 'ssh://${normalized}${path}'})!
	return reply.url.clone()
}

fn encode_userinfo(value &string) !string {
	separator := value.index(':') or { -1 }
	if separator >= 0 { return encode_user_and_password(value, separator)! }
	user := percent_decode(value, false, false)!
	return percent_encode(&user)
}
fn encode_user_and_password(value &string, separator int) !string {
	user_part := (*value)[..separator]
	password_part := (*value)[separator+1..]
	user := percent_decode(&user_part, false, false)!
	password := percent_decode(&password_part, false, false)!
	return '${percent_encode(&user)}:${percent_encode(&password)}'
}

fn trim_one_slash(value &string) string { if value.starts_with('/') { return (*value)[1..] }; return value.clone() }
fn first_query_parameter(query &string, name string) Text {
	for pair in query.split('&') {
		if pair.len == 0 { continue }
		separator := pair.index('=') or { pair.len }
		key_raw := pair[..separator]
		value_raw := if separator < pair.len { pair[separator+1..] } else { ''.to_owned() }
		key := percent_decode(&key_raw, true, true) or { continue }
		if key == name {
			value := percent_decode(&value_raw, true, true) or { ''.to_owned() }
			return Text{present: true, value: value}
		}
	}
	return Text{}
}
fn hex(byte u8) int {
	if byte >= `0` && byte <= `9` { return int(byte - `0`) }
	if byte >= `a` && byte <= `f` { return int(byte - `a`) + 10 }
	if byte >= `A` && byte <= `F` { return int(byte - `A`) + 10 }
	return -1
}
fn percent_decode(value &string, plus bool, lossy bool) !string {
	mut bytes := []u8{cap: value.len}
	mut index := 0
	for index < value.len {
		byte := (*value)[index]
		if byte == `%` && index + 2 < value.len && hex((*value)[index+1]) >= 0 && hex((*value)[index+2]) >= 0 {
			bytes << u8(hex((*value)[index+1]) * 16 + hex((*value)[index+2])); index += 3
		} else { bytes << if plus && byte == `+` { u8(` `) } else { byte }; index++ }
	}
	if view := utf8.view(&bytes) { return view.str() }
	if !lossy { return error('invalid UTF-8 in percent-decoded URL') }
	return utf8_lossy(&bytes)
}
fn utf8_lossy(bytes &[]u8) string {
	mut result := []u8{}
	mut index := 0
	for index < bytes.len {
		start := index
		first := bytes[index]
		if first < 0x80 { result << first; index++; continue }
		length := if first >= 0xc2 && first <= 0xdf { 2 } else if first >= 0xe0 && first <= 0xef { 3 } else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		index++
		mut valid := length > 0
		for offset in 1 .. length {
			if index >= bytes.len { valid = false; break }
			next := bytes[index]
			if next < 0x80 || next > 0xbf || (offset == 1 && ((first == 0xe0 && next < 0xa0) || (first == 0xed && next > 0x9f) || (first == 0xf0 && next < 0x90) || (first == 0xf4 && next > 0x8f))) { valid = false; break }
			index++
		}
		if valid { for byte in bytes[start..index] { result << byte } }
		else { result << [u8(0xef), 0xbf, 0xbd] }
	}
	return result.bytestr()
}
fn percent_encode(value &string) string {
	digits := '0123456789ABCDEF'
	mut bytes := []u8{}
	for byte in value.bytes() {
		if (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) || (byte >= `0` && byte <= `9`) || byte in [u8(`-`), `_`, `.`, `~`] { bytes << byte }
		else { bytes << [u8(`%`), digits[int(byte >> 4)], digits[int(byte & 15)]] }
	}
	return bytes.bytestr()
}
