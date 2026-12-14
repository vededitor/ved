// SPDX-License-Identifier: Apache-2.0
module utilpaths

import encoding.utf8
import strings
import sync.arc

pub fn path(raw string, style PathStyle) Path { return Path{ raw: raw, style: style } }

pub fn clone_path(value &Path) Path { return Path{ raw: value.raw.clone(), style: value.style } }

pub fn local_style() PathStyle {
	$if windows {
		return .windows
	} $else {
		return .unix
	}
}

pub fn separator(style PathStyle) string { return if style == .windows { '\\' } else { '/' } }

fn is_separator(byte u8, style PathStyle) bool {
	return byte == `/` || (style == .windows && byte == `\\`)
}

fn ascii_alpha(byte u8) bool { return (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) }

fn ascii_digit(byte u8) bool { return byte >= `0` && byte <= `9` }

fn ascii_lower(byte u8) u8 { return if byte >= `A` && byte <= `Z` { byte + 32 } else { byte } }

fn ascii_only(text &string) bool {
	for byte in text.bytes() { if byte >= 128 { return false } }
	return true
}

pub fn ascii_equal(a &string, b &string) bool {
	if a.len != b.len { return false }
	for i in 0 .. a.len { if ascii_lower((*a)[i]) != ascii_lower((*b)[i]) { return false } }
	return true
}

pub enum ComponentKind {
	prefix
	root
	current
	parent
	normal
}

pub struct Component implements Copy {
pub:
	kind  ComponentKind
	start int
	end   int
}

pub enum PrefixKind {
	none
	disk
	verbatim_disk
	unc
	verbatim_unc
	device
	verbatim
}

pub struct Components implements Owned {
pub:
	values       []Component
	prefix_end   int
	prefix_kind  PrefixKind
	has_root     bool
	verbatim     bool
	unc          bool
	server_start int
	server_end   int
	share_start  int
	share_end    int
}

fn next_separator(raw &string, start int, style PathStyle, verbatim bool) int {
	mut i := start
	for i < raw.len && !(if verbatim { (*raw)[i] == `\\` } else { is_separator((*raw)[i], style) }) {
		i++
	}
	return i
}

// Portable lowering of the std::path component leaf, including Windows prefix
// recognition, verbatim separator behavior and leading-dot preservation.
pub fn components(value &Path) Components {
	raw := &value.raw
	mut items := []Component{}
	mut pos := 0
	mut prefix_end := 0
	mut prefix_kind := PrefixKind.none
	mut verbatim := false
	mut unc := false
	mut implicit_root := false
	mut server_start := 0
	mut server_end := 0
	mut share_start := 0
	mut share_end := 0
	if value.style == .windows {
		prefix_size := if raw.len < 8 { raw.len } else { 8 }
		normalized_prefix := (*raw)[..prefix_size].replace('/', '\\')
		if raw.starts_with('\\\\?\\') {
			verbatim = true
			if normalized_prefix.starts_with('\\\\?\\UNC\\') {
				server_start = 8
				server_end = next_separator(raw, server_start, .windows, true)
				share_start = if server_end < raw.len { server_end + 1 } else { raw.len }
				share_end = next_separator(raw, share_start, .windows, true)
				prefix_end = server_end + if share_end > share_start {
					1 + share_end - share_start
				} else {
					0
				}
				prefix_kind = .verbatim_unc
				unc = true
				implicit_root = true
			} else if raw.len >= 6 && ascii_alpha((*raw)[4]) && (*raw)[5] == `:` && (raw.len == 6 || (*raw)[6] == `\\`) {
				prefix_end = 6
				prefix_kind = .verbatim_disk
			} else {
				prefix_end = next_separator(raw, 4, .windows, true)
				implicit_root = true
				prefix_kind = .verbatim
			}
		} else if normalized_prefix.starts_with('\\\\.\\') {
			prefix_end = next_separator(raw, 4, .windows, false)
			implicit_root = true
			prefix_kind = .device
		} else if raw.len >= 2 && is_separator((*raw)[0], .windows) && is_separator((*raw)[1], .windows) {
			server_start = 2
			server_end = next_separator(raw, server_start, .windows, false)
			if server_end < raw.len {
				share_start = server_end + 1
				share_end = next_separator(raw, share_start, .windows, false)
				if server_end > server_start && share_end > share_start {
					prefix_end = share_end
					unc = true
					implicit_root = true
					prefix_kind = .unc
				}
			}
		} else if raw.len >= 2 && ascii_alpha((*raw)[0]) && (*raw)[1] == `:` {
			prefix_end = 2
			prefix_kind = .disk
		}
	}
	if prefix_end > 0 {
		items << Component{ kind: .prefix, start: 0, end: prefix_end }
		pos = prefix_end
	}
	physical_root := pos < raw.len && (if verbatim {
		(*raw)[pos] == `\\`
	} else {
		is_separator((*raw)[pos], value.style)
	})
	root := physical_root || implicit_root
	if physical_root {
		items << Component{ kind: .root, start: pos, end: pos + 1 }
		pos++
	} else if implicit_root && !verbatim {
		items << Component{ kind: .root, start: pos, end: pos }
	}
	for pos < raw.len {
		is_sep := if verbatim {
			(*raw)[pos] == `\\`
		} else {
			is_separator((*raw)[pos], value.style)
		}
		if is_sep {
			pos++
			continue
		}
		end := next_separator(raw, pos, value.style, verbatim)
		part := (*raw)[pos..end]
		if part == '..' {
			items << Component{ kind: .parent, start: pos, end: end }
		} else if part == '.' {
			if verbatim || (pos == prefix_end && !root) {
				items << Component{ kind: .current, start: pos, end: end }
			}
		} else {
			items << Component{ kind: .normal, start: pos, end: end }
		}
		pos = end
	}
	return Components{ values: items, prefix_end: prefix_end, prefix_kind: prefix_kind, has_root: root, verbatim: verbatim, unc: unc, server_start: server_start, server_end: server_end, share_start: share_start, share_end: share_end }
}

pub fn is_absolute(value &Path) bool {
	c := components(value)
	return c.has_root && (value.style == .unix || c.prefix_end > 0)
}

fn component_text(value &Path, part Component) string {
	if part.kind == .root { return separator(value.style) }
	return value.raw[part.start..part.end]
}

fn component_equal(a &Path, ca Component, b &Path, cb Component) bool {
	if ca.kind != cb.kind { return false }
	if ca.kind in [.root, .current, .parent] { return true }
	if ca.kind == .prefix {
		ac := components(a)
		bc := components(b)
		if ac.prefix_kind != bc.prefix_kind { return false }
		match ac.prefix_kind {
			.disk { return ascii_lower(a.raw[0]) == ascii_lower(b.raw[0]) }
			.verbatim_disk { return ascii_lower(a.raw[4]) == ascii_lower(b.raw[4]) }
			.unc, .verbatim_unc {
				return a.raw[ac.server_start..ac.server_end] == b.raw[bc.server_start..bc.server_end] && a.raw[ac.share_start..ac.share_end] == b.raw[bc.share_start..bc.share_end]
			}
			.device, .verbatim { return a.raw[4..ca.end] == b.raw[4..cb.end] }
			.none { return false }
		}
	}
	return a.raw[ca.start..ca.end] == b.raw[cb.start..cb.end]
}

pub fn path_starts_with(value &Path, prefix &Path) bool {
	a := components(value)
	b := components(prefix)
	if b.values.len > a.values.len { return false }
	for i, part in b.values {
		if !component_equal(value, a.values[i], prefix, part) { return false }
	}
	return true
}

pub fn path_ends_with(value &Path, suffix &Path) bool {
	a := components(value)
	b := components(suffix)
	if b.values.len > a.values.len { return false }
	start := a.values.len - b.values.len
	for i, part in b.values {
		if !component_equal(value, a.values[start + i], suffix, part) { return false }
	}
	return true
}

pub fn file_name(value &Path) TextChoice {
	c := components(value)
	if c.values.len == 0 || c.values.last().kind != .normal { return TextChoice{} }
	part := c.values.last()
	return TextChoice{ found: true, text: value.raw[part.start..part.end] }
}

pub fn parent_path(value &Path) PathChoice {
	c := components(value)
	if c.values.len == 0 || c.values.last().kind in [.root, .prefix] { return PathChoice{} }
	if c.values.len == 1 { return PathChoice{ found: true, path: path('', value.style) } }
	part := c.values[c.values.len - 2]
	return PathChoice{ found: true, path: path(value.raw[..part.end], value.style) }
}

pub fn path_strip_prefix(value &Path, prefix &Path) !Path {
	if !path_starts_with(value, prefix) { return error('prefix not found') }
	a := components(value)
	b := components(prefix)
	if a.values.len == b.values.len { return path('', value.style) }
	return path(value.raw[a.values[b.values.len].start..], value.style)
}

pub fn path_join(base &Path, child &Path) Path {
	c := components(child)
	if c.prefix_end > 0 || (c.has_root && child.style == .unix) { return clone_path(child) }
	if c.has_root {
		b := components(base)
		return path(base.raw[..b.prefix_end] + child.raw, base.style)
	}
	if base.raw.len == 0 { return path(child.raw.clone(), base.style) }
	b := components(base)
	needs_separator := !is_separator(base.raw[base.raw.len - 1], base.style) && !(b.prefix_end == base.raw.len && !b.has_root)
	joined := base.raw + if needs_separator { separator(base.style) } else { '' } + child.raw
	if b.verbatim && child.raw.len > 0 {
		temporary := path(joined, base.style)
		return normalize_path(&temporary)
	}
	return path(joined, base.style)
}

pub fn home_dir(context &Context) Path {
	if context.platform == .wasm { panic('home_dir is unavailable on wasm') }
	mut state := context.home.get()
	state.mutex.lock()
	defer { state.mutex.unlock() }
	if state.paths.len == 0 {
		if context.crate_test {
			text := match context.platform {
				.macos { '/Users/zed' }
				.windows { 'C:\\Users\\zed' }
				else { '/home/zed' }
			}
			state.paths << path(text.clone(), if context.platform == .windows {
				.windows
			} else {
				.unix
			})
		} else {
			value := context.hooks.home(context.owner.get(), context.platform) or { panic('failed to determine home directory: ${err}') }
			state.paths << value
		}
	}
	return clone_path(&state.paths[0])
}

pub fn compact(value &Path, context &Context) Path {
	if context.platform in [.linux, .freebsd, .macos] {
		home := home_dir(context)
		relative := path_strip_prefix(value, &home) or { return clone_path(value) }
		tilde := path('~', value.style)
		return path_join(&tilde, &relative)
	}
	return clone_path(value)
}

pub fn extension_or_hidden_file_name(value &Path) TextChoice {
	name := file_name(value)
	if !name.found || !utf8.validate_str(name.text) { return TextChoice{} }
	if name.text.starts_with('.') { return TextChoice{ found: true, text: name.text[1..] } }
	stem := stem_and_extension(&name.text)
	if stem.has_extension { return TextChoice{ found: true, text: stem.extension.clone() } }
	return TextChoice{ found: stem.has_stem, text: stem.stem.clone() }
}

pub fn try_from_bytes(bytes &[]u8, platform Platform) !Path {
	raw := bytes.bytestr()
	if platform == .wasm && !utf8.validate_str(raw) { return error('invalid UTF-8 path') }
	if platform == .windows && !valid_wtf8(&raw) {
		return error('Invalid WTF-8 sequence: ${bytes}')
	}
	return path(raw, if platform == .windows { .windows } else { .unix })
}

fn valid_wtf8(text &string) bool {
	mut i := 0
	mut previous_high := false
	for i < text.len {
		byte := (*text)[i]
		if byte < 128 {
			previous_high = false
			i++
			continue
		}
		mut n := 0
		mut cp := u32(0)
		if byte >= 0xc2 && byte <= 0xdf {
			n = 2
			cp = u32(byte & 0x1f)
		} else if byte >= 0xe0 && byte <= 0xef {
			n = 3
			cp = u32(byte & 0x0f)
		} else if byte >= 0xf0 && byte <= 0xf4 {
			n = 4
			cp = u32(byte & 7)
		} else {
			return false
		}
		if i + n > text.len { return false }
		for j in 1 .. n {
			if (*text)[i + j] & 0xc0 != 0x80 { return false }
			cp = (cp << 6) | u32((*text)[i + j] & 0x3f)
		}
		if (n == 2 && cp < 0x80) || (n == 3 && cp < 0x800) || (n == 4 && cp < 0x10000) || cp > 0x10ffff {
			return false
		}
		if previous_high && cp >= 0xdc00 && cp <= 0xdfff { return false }
		previous_high = cp >= 0xd800 && cp <= 0xdbff
		i += n
	}
	return true
}

pub fn local_to_wsl(value &Path, unicode UnicodeHooks) PathChoice {
	c := components(value)
	mut out := strings.new_builder(value.raw.len + 8)
	for part in c.values {
		s := component_text(value, part)
		match part.kind {
			.prefix {
				decoded := lossy_os(&s, value.style)
				lower := lowercase_text(&decoded, unicode)
				if !lower.ends_with(':') { return PathChoice{} }
				out.write_string('/mnt/')
				out.write_string(lower[..lower.len - 1])
			}
			.root {}
			.current { out.write_string('/.') }
			.parent { out.write_string('/..') }
			.normal {
				out.write_string('/')
				out.write_string(s)
			}
		}
	}
	return PathChoice{ found: true, path: path(out.str(), value.style) }
}

pub fn multiple_extensions(value &Path) TextChoice {
	name := file_name(value)
	if !name.found || !utf8.validate_str(name.text) { return TextChoice{} }
	parts := name.text.split('.')
	if parts.len < 3 { return TextChoice{} }
	return TextChoice{ found: true, text: parts[1..].join('.') }
}

pub fn try_shell_safe(value &Path, kind ShellKind, context &Context) !string {
	if !utf8.validate_str(value.raw) { return error('Path contains invalid UTF-8') }
	return context.hooks.quote(context.owner.get(), kind, &value.raw) or { return error('Failed to quote path: ${err}') }
}

pub fn component_matches_ignore_ascii_case(component &string, name &string) bool {
	return utf8.validate_str(*component) && ascii_equal(component, name)
}

pub fn strip_path_suffix(base &Path, suffix &Path) PathChoice {
	if !base.raw.ends_with(suffix.raw) { return PathChoice{} }
	remaining := base.raw.len - suffix.raw.len
	if remaining > 0 && !is_separator(base.raw[remaining - 1], base.style) { return PathChoice{} }
	end := if remaining > 0 { remaining - 1 } else { 0 }
	return PathChoice{ found: true, path: path(base.raw[..end], base.style) }
}

fn collect_components(value &Path, retained &[]Component) Path {
	mut out := strings.new_builder(value.raw.len)
	mut previous := ComponentKind.root
	for i, part in retained {
		if part.kind == .root {
			out.write_string(separator(value.style))
		} else {
			if i > 0 && previous != .root && !(previous == .prefix && i == 1) {
				out.write_string(separator(value.style))
			}
			out.write_string(value.raw[part.start..part.end])
		}
		previous = part.kind
	}
	return path(out.str(), value.style)
}

pub fn normalize_path(value &Path) Path {
	c := components(value)
	mut retained := []Component{}
	for part in c.values {
		match part.kind {
			.prefix, .root, .normal { retained << part }
			.current {}
			.parent {
				if retained.len > 0 && retained.last().kind !in [.root, .prefix] {
					retained.delete_last()
				}
			}
		}
	}
	return collect_components(value, &retained)
}

pub fn normalize_error_message(_ &NormalizeError) string {
	return 'parent reference `..` points outside of base directory'.clone()
}

pub fn normalize_lexically(value &Path) !Path {
	c := components(value)
	if c.values.len == 0 { return path('', value.style) }
	if c.values[0].kind == .parent { return NormalizeError{} }
	mut retained := []Component{}
	mut root := 0
	mut start := 0
	if c.values[0].kind in [.prefix, .root, .current] {
		retained << c.values[0]
		start = 1
		if c.values[0].kind == .prefix && c.values.len > 1 && c.values[1].kind == .root {
			retained << c.values[1]
			start = 2
		}
		root = retained.len
	}
	for i in start .. c.values.len {
		part := c.values[i]
		match part.kind {
			.prefix { return NormalizeError{} }
			.root { panic('unexpected RootDir after lexical root') }
			.current {}
			.parent {
				if retained.len == root { return NormalizeError{} }
				retained.delete_last()
			}
			.normal { retained << part }
		}
	}
	return collect_components(value, &retained)
}

pub fn insert_subtree(mut subtrees Paths, value Path) {
	for existing in subtrees.values {
		if path_starts_with(&value, &existing) {
			drop_owned(value)
			return
		}
	}
	mut i := subtrees.values.len - 1
	for i >= 0 {
		if path_starts_with(&subtrees.values[i], &value) { subtrees.values.delete(i) }
		i--
	}
	subtrees.values << value
}

pub fn path_within_subtree(value &Path, subtrees &Paths) bool {
	for existing in subtrees.values { if path_starts_with(value, &existing) { return true } }
	return false
}

pub fn shared_path(value Path) SharedPath {
	return SharedPath{ storage: arc.new(PathStorage{ path: value }) }
}

pub fn clone_shared_path(value &SharedPath) SharedPath {
	return SharedPath{ storage: value.storage.clone() }
}

pub fn sanitized_unchecked_new(value &Path) SanitizedPath {
	return SanitizedPath{ shared: shared_path(clone_path(value)) }
}

pub fn sanitized_new(value &Path, context &Context) !SanitizedPath {
	if context.platform != .windows { return sanitized_unchecked_new(value) }
	simplified := context.hooks.simplify(context.owner.get(), value)!
	return sanitized_unchecked_new(&simplified)
}

pub fn sanitized_from_arc(value SharedPath, context &Context) !SanitizedPath {
	if context.platform != .windows { return SanitizedPath{ shared: clone_shared_path(&value) } }
	p := value.storage.get()
	if utf8.validate_str(p.path.raw) && p.path.raw.starts_with('\\\\?\\UNC\\') {
		replaced := path('\\\\' + p.path.raw[8..], .windows)
		return sanitized_new(&replaced, context)
	}
	simplified := context.hooks.simplify(context.owner.get(), &p.path)!
	if path_equal(&simplified, &p.path) {
		return SanitizedPath{ shared: clone_shared_path(&value) }
	}
	return sanitized_unchecked_new(&simplified)
}

pub fn sanitized_new_arc(value &Path, context &Context) !SanitizedPath {
	return sanitized_new(value, context)
}

pub fn sanitized_cast_arc(value SanitizedPath) SharedPath {
	return clone_shared_path(&value.shared)
}

pub fn sanitized_cast_arc_ref(value &SanitizedPath) SharedPath {
	return clone_shared_path(&value.shared)
}

pub fn sanitized_starts_with(value &SanitizedPath, prefix &SanitizedPath) bool {
	return path_starts_with(&value.shared.storage.get().path, &prefix.shared.storage.get().path)
}

pub fn sanitized_as_path(value &SanitizedPath) Path {
	return clone_path(&value.shared.storage.get().path)
}

pub fn sanitized_file_name(value &SanitizedPath) TextChoice {
	return file_name(&value.shared.storage.get().path)
}

pub fn sanitized_extension(value &SanitizedPath) TextChoice {
	name := sanitized_file_name(value)
	if !name.found { return TextChoice{} }
	split := stem_and_extension(&name.text)
	return TextChoice{ found: split.has_extension, text: split.extension.clone() }
}

pub fn sanitized_join(value &SanitizedPath, other &Path) Path {
	return path_join(&value.shared.storage.get().path, other)
}

pub fn sanitized_parent(value &SanitizedPath) PathChoice {
	return parent_path(&value.shared.storage.get().path)
}

pub fn sanitized_strip_prefix(value &SanitizedPath, base &SanitizedPath) !Path {
	return path_strip_prefix(&value.shared.storage.get().path, &base.shared.storage.get().path)
}

pub fn sanitized_to_str(value &SanitizedPath) TextChoice {
	raw := &value.shared.storage.get().path.raw
	if !utf8.validate_str(*raw) { return TextChoice{} }
	return TextChoice{ found: true, text: raw.clone() }
}

pub fn sanitized_to_path_buf(value &SanitizedPath) Path { return sanitized_as_path(value) }

pub fn sanitized_debug(value &SanitizedPath, unicode UnicodeHooks) string {
	p := &value.shared.storage.get().path
	return debug_os_string(&p.raw, p.style, unicode)
}

pub fn sanitized_display(value &SanitizedPath) string {
	p := &value.shared.storage.get().path
	return lossy_os(&p.raw, p.style)
}

pub fn sanitized_into_arc(value &SanitizedPath) SanitizedPath {
	return sanitized_unchecked_new(&value.shared.storage.get().path)
}

pub fn sanitized_into_path_buf(value &SanitizedPath) Path { return sanitized_as_path(value) }

pub fn sanitized_as_ref(value &SanitizedPath) Path { return sanitized_as_path(value) }

pub fn path_equal(a &Path, b &Path) bool {
	ac := components(a)
	bc := components(b)
	if ac.values.len != bc.values.len { return false }
	for i, c in ac.values { if !component_equal(a, c, b, bc.values[i]) { return false } }
	return true
}

pub fn remote_path_new(text string, style PathStyle) RemotePathBuf {
	return RemotePathBuf{ style: style, text: text }
}

pub fn remote_path_from_str(text &string, style PathStyle) RemotePathBuf {
	return remote_path_new(text.clone(), style)
}

pub fn remote_path_style(value &RemotePathBuf) PathStyle { return value.style }

pub fn remote_path_to_proto(value RemotePathBuf) string { return value.text.clone() }

pub fn remote_path_display(value &RemotePathBuf) string { return value.text.clone() }

struct DecodedScalar implements Copy {
	r         rune
	size      int
	valid     bool
	surrogate bool
}

fn decode_os_scalar(raw &string, start int, style PathStyle) DecodedScalar {
	b := (*raw)[start]
	if b < 128 { return DecodedScalar{ r: rune(b), size: 1, valid: true } }
	mut width := 0
	mut cp := u32(0)
	if b >= 0xc2 && b <= 0xdf {
		width = 2
		cp = u32(b & 0x1f)
	} else if b >= 0xe0 && b <= 0xef {
		width = 3
		cp = u32(b & 0x0f)
	} else if b >= 0xf0 && b <= 0xf4 {
		width = 4
		cp = u32(b & 7)
	} else {
		return DecodedScalar{ r: rune(0xfffd), size: 1 }
	}
	mut size := 1
	for size < width {
		if start + size >= raw.len { return DecodedScalar{ r: rune(0xfffd), size: size } }
		next := (*raw)[start + size]
		if next & 0xc0 != 0x80 { return DecodedScalar{ r: rune(0xfffd), size: size } }
		if size == 1 && ((b == 0xe0 && next < 0xa0) || (b == 0xed && next >= 0xa0 && style != .windows) || (b == 0xf0 && next < 0x90) || (b == 0xf4 && next > 0x8f)) {
			return DecodedScalar{ r: rune(0xfffd), size: 1 }
		}
		cp = (cp << 6) | u32(next & 0x3f)
		size++
	}
	return DecodedScalar{ r: rune(cp), size: size, valid: true, surrogate: cp >= 0xd800 && cp <= 0xdfff }
}

pub fn lossy(raw &string) string { return lossy_os(raw, .unix) }

pub fn lossy_os(raw &string, style PathStyle) string {
	if utf8.validate_str(*raw) { return raw.clone() }
	mut result := strings.new_builder(raw.len)
	mut i := 0
	for i < raw.len {
		decoded := decode_os_scalar(raw, i, style)
		result.write_rune(if decoded.surrogate { rune(0xfffd) } else { decoded.r })
		i += decoded.size
	}
	return result.str()
}

pub fn debug_os_string(raw &string, style PathStyle, unicode UnicodeHooks) string {
	mut output := strings.new_builder(raw.len + 2)
	output.write_u8(`"`)
	mut i := 0
	for i < raw.len {
		decoded := decode_os_scalar(raw, i, style)
		if !decoded.valid {
			for j in 0 .. decoded.size { output.write_string('\\x${(*raw)[i + j]:02X}') }
		} else {
			match decoded.r {
				`"` { output.write_string('\\"') }
				`\\` { output.write_string('\\\\') }
				`\n` { output.write_string('\\n') }
				`\r` { output.write_string('\\r') }
				`\t` { output.write_string('\\t') }
				0 { output.write_string('\\0') }
				else {
					printable := !decoded.surrogate && (if decoded.r < 128 {
						decoded.r >= 32 && decoded.r != 127
					} else {
						unicode.is_printable(decoded.r)
					})
					if printable {
						output.write_rune(decoded.r)
					} else {
						output.write_string('\\u{${u32(decoded.r):x}}')
					}
				}
			}
		}
		i += decoded.size
	}
	output.write_u8(`"`)
	return output.str()
}
