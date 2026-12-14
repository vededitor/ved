// SPDX-License-Identifier: Apache-2.0
// Port of crates/path/src/path.rs at 1ee5d079.
module pathcore

import modules.foundation.pathcomponents
import encoding.utf8
import sync.arc

pub enum PathStyle {
	unix
	windows
}

// Retained immutable views keep Rust's source storage alive even though the
// current compiler cannot reject every move through an optional borrowed view.
pub struct PathBuffer implements IClone, Drop {
	storage arc.Arc[string]
}

pub struct PathView implements IClone, Drop {
	storage arc.Arc[string]
	start   int
	end     int
}

pub struct ByteBuffer implements Drop {
	storage arc.Arc[[]u8]
}

pub struct BytesPath implements Drop {
	storage arc.Arc[[]u8]
}

pub fn new_path(value string) PathBuffer { return PathBuffer{arc.new(value)} }

pub fn new_bytes(data []u8) ByteBuffer { return ByteBuffer{arc.new(data)} }

pub fn (path &PathBuffer) clone() PathBuffer { return PathBuffer{path.storage.clone()} }

pub fn (path &PathBuffer) text() string { return path.storage.get().clone() }

pub fn (view &PathView) clone() PathView {
	return PathView{view.storage.clone(), view.start, view.end}
}

pub fn (view &PathView) text() string { return view.storage.get()[view.start..view.end] }

pub fn (view &BytesPath) as_bytes() []u8 { return view.storage.get().clone() }

pub fn (view &BytesPath) to_owned() PathBuffer { return new_path(view.storage.get().bytestr()) }

pub fn (mut path PathBuffer) drop() { path.storage.drop() }

pub fn (mut view PathView) drop() { view.storage.drop() }

pub fn (mut bytes ByteBuffer) drop() { bytes.storage.drop() }

pub fn (mut view BytesPath) drop() { view.storage.drop() }

fn valid_wtf8(bytes &[]u8) bool {
	mut i := 0
	mut previous_lead := false
	for i < bytes.len {
		first := (*bytes)[i]
		if first < 0x80 {
			i++
			previous_lead = false
			continue
		}
		count := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			return false
		}
		if i + count > bytes.len { return false }
		mut codepoint := u32(first & u8(if count == 2 {
			0x1f
		} else if count == 3 {
			0x0f
		} else {
			0x07
		}))
		for j in 1 .. count {
			byte := (*bytes)[i + j]
			if byte & 0xc0 != 0x80 { return false }
			codepoint = (codepoint << 6) | u32(byte & 0x3f)
		}
		if (count == 2 && codepoint < 0x80) || (count == 3 && codepoint < 0x800) || (count == 4 && codepoint < 0x10000) || codepoint > 0x10ffff {
			return false
		}
		if previous_lead && codepoint >= 0xdc00 && codepoint <= 0xdfff { return false }
		previous_lead = codepoint >= 0xd800 && codepoint <= 0xdbff
		i += count
	}
	return true
}

pub fn try_from_bytes(bytes &ByteBuffer) !BytesPath {
	data := bytes.storage.get()
	$if wasm32 || wasm32_emscripten {
		if !utf8.validate(data.data, data.len) { return error('invalid UTF-8 sequence') }
	}
	$if windows {
		if !valid_wtf8(data) { return error('Invalid WTF-8 sequence: ${data}') }
	}
	// Unix OsStr accepts arbitrary bytes; the returned view retains their owner.
	return BytesPath{bytes.storage.clone()}
}

pub fn local() PathStyle {
	$if windows {
		return .windows
	} $else {
		return .unix
	}
}

fn (style PathStyle) component_style() pathcomponents.PathStyle {
	return if style == .windows { .windows } else { .unix }
}

pub fn (style PathStyle) primary_separator() string {
	return if style == .windows { '\\' } else { '/' }
}

pub fn (style PathStyle) separators() []string {
	return if style == .windows { ['\\', '/'] } else { ['/'] }
}

pub fn (style PathStyle) separators_ch() []rune {
	return if style == .windows { [`\\`, `/`] } else { [`/`] }
}

pub fn (style PathStyle) is_absolute(path &string) bool {
	components := style.components(path)
	return components.has_root() && (style == .unix || components.prefix() != none)
}

pub fn (style PathStyle) has_root(path &string) bool {
	components := style.components(path)
	return components.has_root()
}

pub fn (style PathStyle) is_windows() bool { return style == .windows }

pub fn (style PathStyle) is_posix() bool { return style == .unix }

pub fn (style PathStyle) join(left &string, right &string) string {
	return pathcomponents.styled_push(left, right, style.component_style())
}

pub fn (style PathStyle) normalize_separators(path &string) string {
	mut iterator := style.components(path)
	mut values := []pathcomponents.Component{}
	for {
		component := iterator.next() or { break }
		values << component
	}
	return style.collect_components(values)
}

pub fn (style PathStyle) normalize_lexically(path &string) string {
	mut iterator := style.components(path)
	mut normalized := []pathcomponents.Component{}
	for {
		component := iterator.next() or { break }
		match component.kind {
			.cur_dir {}
			.parent_dir {
				if normalized.len > 0 && normalized[normalized.len - 1].kind == .normal {
					normalized.delete_last()
				}
				// There is no parent above a root, so discard the attempt.
				else if normalized.len > 0 && normalized[normalized.len - 1].kind == .root_dir {
				} else {
					normalized << component
				}
			}
			else { normalized << component }
		}
	}
	if normalized.len == 0 && path.len > 0 { return '.' }
	return style.collect_components(normalized)
}

pub fn (path &PathBuffer) file_name(style PathStyle) ?PathView {
	mut iterator := style.components(path.storage.get())
	component := iterator.next_back() or { return none }
	if component.kind != .normal { return none }
	return PathView{path.storage.clone(), component.start, component.end}
}

pub fn (path &PathBuffer) parent(style PathStyle) ?PathView {
	mut iterator := style.components(path.storage.get())
	component := iterator.next_back() or { return none }
	if component.kind !in [.normal, .cur_dir, .parent_dir] { return none }
	remaining := iterator.as_path()
	return PathView{path.storage.clone(), 0, remaining.len}
}

pub fn (style PathStyle) starts_with(path &string, prefix &string) bool {
	return pathcomponents.iter_after(style.components(path), style.components(prefix)) != none
}

pub fn (path &PathBuffer) strip_prefix(style PathStyle, prefix &string) !PathView {
	remainder := pathcomponents.iter_after(style.components(path.storage.get()), style.components(prefix)) or { return error('prefix not found') }
	text := remainder.as_path()
	source := path.storage.get()
	if text.len == 0 { return PathView{path.storage.clone(), source.len, source.len} }
	start := source.last_index(*text) or { return error('component boundary not found') }
	return PathView{path.storage.clone(), start, start + text.len}
}

pub fn (path &PathBuffer) file_stem(style PathStyle) ?PathView {
	name := path.file_name(style) or { return none }
	text := name.text()
	dot := text.last_index('.') or { return name }
	if dot == 0 { return name }
	return PathView{name.storage.clone(), name.start, name.start + dot}
}

pub fn (path &PathBuffer) extension(style PathStyle) ?PathView {
	name := path.file_name(style) or { return none }
	text := name.text()
	dot := text.last_index('.') or { return none }
	if dot == 0 { return none }
	return PathView{name.storage.clone(), name.start + dot + 1, name.end}
}

pub fn (style PathStyle) components(path &string) pathcomponents.Components {
	return pathcomponents.new_components(style.component_style(), path)
}

pub fn (style PathStyle) parse_prefix(path &string) ?pathcomponents.Prefix {
	return pathcomponents.parse_prefix(style.component_style(), path)
}

pub fn (style PathStyle) has_prefixes() bool { return style == .windows }

pub fn (style PathStyle) is_sep_byte(value u8) bool {
	return value == `/` || (style == .windows && value == `\\`)
}

pub fn (style PathStyle) is_verbatim_sep(value u8) bool {
	return if style == .windows { value == `\\` } else { style.is_sep_byte(value) }
}

pub fn (style PathStyle) has_physical_root(bytes &[]u8, prefix ?pathcomponents.Prefix) bool {
	offset := if value := prefix { value.len() } else { 0 }
	return offset < bytes.len && style.is_sep_byte((*bytes)[offset])
}

pub fn (style PathStyle) collect_components(components []pathcomponents.Component) string {
	mut result := ''
	mut need_sep := false
	for i in 0 .. components.len {
		component := &components[i]
		match component.kind {
			.prefix, .root_dir {
				result += component.as_os_str(style.component_style())
				need_sep = false
			}
			else {
				if need_sep { result += style.primary_separator() }
				result += component.as_os_str(style.component_style())
				need_sep = true
			}
		}
	}
	return result
}

// Narrow native-free adapter for the sibling RelPath::new validation. Unlike a
// general absolute path normalizer it rejects traversal above its relative root.
pub fn to_rel_path_buf(path &string, style PathStyle) !PathBuffer {
	if !utf8.validate_str(*path) { return error('non utf-8 path') }
	// RelPath::new removes leading current-directory components and trailing
	// separators before checking the root. A final separator is retained so
	// roots such as '/' cannot become empty relative paths.
	mut start := 0
	for start + 1 < path.len && (*path)[start] == `.` && style.is_sep_byte((*path)[start + 1]) {
		start += 2
	}
	mut end := path.len
	for end - start > 1 && style.is_sep_byte((*path)[end - 1]) {
		end--
	}
	trimmed := path[start..end]
	if style.has_root(&trimmed) { return error('absolute path not allowed: ${trimmed}') }
	normalized := if style == .windows { trimmed.replace('\\', '/') } else { trimmed.clone() }
	mut parts := []string{}
	for part in normalized.split('/') {
		if part.len == 0 || part == '.' { continue }
		if part == '..' {
			if parts.len == 0 { return error('path is not relative: ${normalized}') }
			parts.delete_last()
		} else {
			parts << part.clone()
		}
	}
	return new_path(parts.join('/'))
}

pub fn (path &PathBuffer) to_rel_path_buf() !PathBuffer {
	return to_rel_path_buf(path.storage.get(), local())
}
