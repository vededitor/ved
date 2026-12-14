// SPDX-License-Identifier: Apache-2.0
module utilpaths

import encoding.utf8
import strings

pub fn wsl_path_from_path(value &Path, platform Platform) WslPathChoice {
	if platform != .windows { return WslPathChoice{} }
	c := components(value)
	if c.values.len < 2 || c.values[0].kind != .prefix || !c.unc || c.values[1].kind != .root {
		return WslPathChoice{}
	}
	server_raw := value.raw[c.server_start..c.server_end]
	server := lossy_os(&server_raw, .windows)
	if server != 'wsl.localhost' && server != 'wsl$' { return WslPathChoice{} }
	distro_raw := value.raw[c.share_start..c.share_end]
	mut result := strings.new_builder(value.raw.len)
	for i in 2 .. c.values.len {
		part := c.values[i]
		match part.kind {
			.prefix { panic('got prefix, but already stripped prefix') }
			.root { panic('got root dir, but already stripped root') }
			.current {}
			.parent { result.write_string('/..') }
			.normal {
				result.write_string('/')
				result.write_string(value.raw[part.start..part.end])
			}
		}
	}
	if result.len == 0 { result.write_string('/') }
	return WslPathChoice{ found: true, value: WslPath{ distro: lossy_os(&distro_raw, .windows), path: result.str() } }
}

fn hex_digit(byte u8) int {
	return if byte >= `0` && byte <= `9` {
		int(byte - `0`)
	} else if byte >= `a` && byte <= `f` {
		int(byte - `a`) + 10
	} else if byte >= `A` && byte <= `F` {
		int(byte - `A`) + 10
	} else {
		-1
	}
}

pub fn percent_decode(text &string) string {
	mut out := strings.new_builder(text.len)
	mut index := 0
	for index < text.len {
		if (*text)[index] == `%` && index + 2 < text.len {
			hi := hex_digit((*text)[index + 1])
			lo := hex_digit((*text)[index + 2])
			if hi >= 0 && lo >= 0 {
				out.write_u8(u8(hi * 16 + lo))
				index += 3
				continue
			}
		}
		out.write_u8((*text)[index])
		index++
	}
	return out.str()
}

pub fn file_url_segments_to_pathbuf_posix(estimated_capacity int, host_present bool, segments &[]string, reserve fn (int) !ByteBuffer) !Path {
	if host_present { return error('URL host is not supported on Unix') }
	mut out := reserve(estimated_capacity)!
	for segment in segments {
		buffer_push(mut out, `/`)
		decoded := percent_decode(segment)
		buffer_write(mut out, &decoded)
	}
	mut raw := buffer_finish(out)
	if raw.len > 2 && ascii_alpha(raw[raw.len - 2]) && raw[raw.len - 1] in [`:`, `|`] { raw += '/' }
	if !utf8.validate_str(raw) { return error('URL path is not UTF-8') }
	result := path(raw, .unix)
	$if debug {
		assert is_absolute(&result), 'to_file_path() failed to produce an absolute Path'
	}
	return result
}

pub fn file_url_segments_to_pathbuf_windows(estimated_capacity int, host_present bool, host &string, segments &[]string, reserve fn (int) !ByteBuffer) !Path {
	mut out := reserve(estimated_capacity)!
	mut start := 0
	if host_present {
		unc_prefix := '\\\\'
		buffer_write(mut out, &unc_prefix)
		buffer_write(mut out, host)
	} else {
		if segments.len == 0 { return error('URL has no drive letter') }
		first := &(*segments)[0]
		if first.len == 2 {
			if !ascii_alpha((*first)[0]) || (*first)[1] != `:` {
				return error('invalid URL drive letter')
			}
			buffer_write(mut out, first)
		} else if first.len == 4 {
			if !ascii_alpha((*first)[0]) || (*first)[1] != `%` || (*first)[2] != `3` || (*first)[3] !in [
				`a`,
				`A`,
			] {
				return error('invalid encoded URL drive letter')
			}
			buffer_push(mut out, (*first)[0])
			buffer_push(mut out, `:`)
		} else {
			return error('invalid URL drive letter')
		}
		start = 1
	}
	for i in start .. segments.len {
		buffer_push(mut out, `\\`)
		decoded := percent_decode(&(*segments)[i])
		if !utf8.validate_str(decoded) { return error('URL path is not UTF-8') }
		buffer_write(mut out, &decoded)
	}
	result := path(buffer_finish(out), .windows)
	$if debug {
		assert is_absolute(&result), 'to_file_path() failed to produce an absolute Path'
		$if test {
			assert result.raw.len <= estimated_capacity, 'len: ${result.raw.len}, capacity: ${estimated_capacity}'
		}
	}
	return result
}

pub fn url_to_file_path_ext(url &Url, style PathStyle) !Path {
	if !url.path_segments_present { return error('URL cannot be a base') }
	mut host_present := false
	if url.host_present && !(url.host_is_domain && url.host == 'localhost') {
		if style != .windows || url.scheme != 'file' { return error('URL host is not supported') }
		host_present = true
	}
	removed := url.scheme.len + if style == .windows { 1 } else { 3 }
	capacity := if url.text.len >= removed { url.text.len - removed } else { 0 }
	if style == .unix {
		return file_url_segments_to_pathbuf_posix(capacity, host_present, &url.segments, url.reserve)
	}
	return file_url_segments_to_pathbuf_windows(capacity, host_present, &url.host, &url.segments, url.reserve)
}

pub fn url_path_to_path(value &string, style PathStyle) string {
	if style == .windows && value.starts_with('/') {
		stripped := path((*value)[1..], .windows)
		if is_absolute(&stripped) { return stripped.raw.clone() }
	}
	return value.clone()
}

pub fn example_summary() string {
	input := path('/project/a/../b.rs', .unix)
	normalized := normalize_lexically(&input) or { panic(err) }
	text := 'src/main.rs:22:5'
	parsed := parse_position(&text, .unix, UnicodeHooks{})
	assert (parsed.row or { 0 }) == u32(22) && (parsed.column or { 0 }) == u32(5)
	return 'utilpaths: ${normalized.raw}; ${position_to_string(&parsed, path_lossy)}; ownership enabled'
}

fn buffer_push(mut buffer ByteBuffer, byte u8) { buffer.data << byte }

fn buffer_write(mut buffer ByteBuffer, text &string) {
	for byte in text.bytes() { buffer.data << byte }
}

fn buffer_finish(buffer ByteBuffer) string { return buffer.data.bytestr() }
