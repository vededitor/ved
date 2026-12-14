module lspstore

import json2
import net.urllib

pub enum DocumentSelectorPathKind {
	unknown
	absent
	present
}

pub struct DocumentSelectorPath implements IClone {
pub mut:
	kind       DocumentSelectorPathKind
	path       string
	path_style PathStyle
}

pub struct DocumentSelectorContext implements IClone {
pub mut:
	language_id ?string
	scheme      string = 'file'
	path        DocumentSelectorPath
}

pub fn DocumentSelectorPath.for_file(file &BufferFile, cx &LspContext) DocumentSelectorPath {
	style := if worktree := cx.worktrees[file.worktree_id] {
		worktree.path_style
	} else {
		file.path_style
	}
	return DocumentSelectorPath.present(file.abs_path, style)
}

pub fn DocumentSelectorPath.present(path string, style PathStyle) DocumentSelectorPath {
	return DocumentSelectorPath{ kind: .present, path: path_with_slashes(path, style), path_style: style }
}

pub fn path_with_slashes(path string, style PathStyle) string {
	return if style == .windows { path.replace('\\', '/') } else { path.clone() }
}

pub fn document_selector_context_for_buffer(buffer &Buffer, adapter &CachedLspAdapter, cx &LspContext) DocumentSelectorContext {
	mut path := DocumentSelectorPath{ kind: .absent }
	if file := buffer.file_snapshot() { path = DocumentSelectorPath.for_file(file, cx) }
	mut language_id := ?string(none)
	if buffer.language_name != '' { language_id = adapter.language_id(buffer.language_name) }
	return DocumentSelectorContext{ language_id: language_id, path: path }
}

pub fn document_selector_context_for_language(language string, adapter &CachedLspAdapter) DocumentSelectorContext {
	return DocumentSelectorContext{ language_id: adapter.language_id(language), path: DocumentSelectorPath{ kind: .unknown } }
}

pub struct GlobPattern implements IClone {
pub mut:
	pattern                    string
	base_uri                   ?string
	base_workspace_folder_name ?string
}

pub struct DocumentFilter implements IClone {
pub mut:
	language ?string
	scheme   ?string
	pattern  ?GlobPattern
}

pub struct CompiledDocumentFilter implements IClone {
pub mut:
	filter  DocumentFilter
	pattern ?DocumentFilterPattern
}

pub struct CompiledDocumentSelector implements IClone {
pub mut:
	filters []CompiledDocumentFilter
}

pub fn CompiledDocumentSelector.new(filters []DocumentFilter) !CompiledDocumentSelector {
	mut compiled := []CompiledDocumentFilter{}
	for filter in filters { compiled << CompiledDocumentFilter.new(filter)! }
	return CompiledDocumentSelector{ filters: compiled }
}

pub fn CompiledDocumentFilter.new(filter DocumentFilter) !CompiledDocumentFilter {
	mut pattern := ?DocumentFilterPattern(none)
	if glob := filter.pattern { pattern = DocumentFilterPattern.new(glob)! }
	return CompiledDocumentFilter{ filter: filter, pattern: pattern }
}

pub fn (selector &CompiledDocumentSelector) equals(other &CompiledDocumentSelector) bool {
	if selector.filters.len != other.filters.len { return false }
	for i, filter in selector.filters {
		if filter.filter != other.filters[i].filter { return false }
	}
	return true
}

pub fn (selector &CompiledDocumentSelector) serialize() string {
	mut filters := []json2.Any{}
	for filter in selector.filters { filters << document_filter_to_wire(&filter.filter) }
	return json2.encode(filters)
}

pub fn CompiledDocumentSelector.deserialize(text string, mut cx LspContext) !CompiledDocumentSelector {
	value := json2.decode[json2.Any](text)!
	mut filters := []json2.Any{}
	if value is []json2.Any {
		filters = value.clone()
	} else if value is map[string]json2.Any {
		// Older normalized adapter snapshots contained compiled filters. Read only
		// their original DocumentFilter values and rebuild every matcher locally.
		entries := value['filters'] or { return error('document selector must be a filter array') }
		if entries !is []json2.Any { return error('document selector filters must be an array') }
		for entry in entries {
			if entry !is map[string]json2.Any {
				return error('compiled document filter must be an object')
			}
			filters << entry['filter'] or { return error('compiled document filter has no original filter') }
		}
	} else {
		return error('document selector must be a filter array')
	}
	mut compiled := []CompiledDocumentFilter{}
	// An unusable guest-side filter matches nothing; retain the other capabilities.
	for filter_value in filters {
		filter := document_filter_from_wire(filter_value)!
		entry := CompiledDocumentFilter.new(filter) or {
			cx.log(err.msg())
			continue
		}
		compiled << entry
	}
	return CompiledDocumentSelector{ filters: compiled }
}

fn document_filter_to_wire(filter &DocumentFilter) json2.Any {
	mut fields := map[string]json2.Any{}
	if language := filter.language { fields['language'] = json2.Any(language.clone()) }
	if scheme := filter.scheme { fields['scheme'] = json2.Any(scheme.clone()) }
	if pattern := filter.pattern {
		if base_uri := pattern.base_uri {
			base := if name := pattern.base_workspace_folder_name {
				json2.Any({
					'uri':  json2.Any(base_uri.clone())
					'name': json2.Any(name.clone())
				})
			} else {
				json2.Any(base_uri.clone())
			}
			fields['pattern'] = json2.Any({
				'baseUri': base
				'pattern': json2.Any(pattern.pattern.clone())
			})
		} else {
			fields['pattern'] = json2.Any(pattern.pattern.clone())
		}
	}
	return json2.Any(fields)
}

fn document_filter_optional_string(value json2.Any, field string) !Pending[string] {
	if value is json2.Null { return Pending[string]{} }
	if value is string { return Pending[string]{ value: value.clone() } }
	return error('document filter ${field} must be a string or null')
}

fn document_filter_from_wire(value json2.Any) !DocumentFilter {
	if value !is map[string]json2.Any { return error('document filter must be an object') }
	language := document_filter_optional_string(value['language'] or { json2.Any(json2.Null{}) }, 'language')!
	scheme := document_filter_optional_string(value['scheme'] or { json2.Any(json2.Null{}) }, 'scheme')!
	mut filter := DocumentFilter{ language: language.value, scheme: scheme.value }
	if pattern := value['pattern'] {
		if pattern !is json2.Null { filter.pattern = document_filter_pattern_from_wire(pattern)! }
	}
	return filter
}

fn document_filter_pattern_from_wire(value json2.Any) !GlobPattern {
	if value is string { return GlobPattern{ pattern: value.clone() } }
	if value !is map[string]json2.Any {
		return error('document filter pattern must be a string or relative pattern')
	}
	pattern := value['pattern'] or { return error('relative document filter has no pattern') }
	if pattern !is string { return error('relative document filter pattern must be a string') }
	mut result := GlobPattern{ pattern: pattern.clone() }
	if base := value['baseUri'] {
		if base is string {
			result.base_uri = base.clone()
		} else if base is map[string]json2.Any {
			uri := base['uri'] or { return error('relative document filter workspace folder has no URI') }
			name := base['name'] or { return error('relative document filter workspace folder has no name') }
			if uri !is string || name !is string {
				return error('relative document filter workspace folder URI and name must be strings')
			}
			result.base_uri = uri.clone()
			result.base_workspace_folder_name = name.clone()
		} else {
			return error('relative document filter baseUri must be a URI or workspace folder')
		}
	} else {
		// Accept the normalized GlobPattern snapshots used by external adapters,
		// while always emitting the LSP untagged string/relative-pattern shape.
		base := document_filter_optional_string(value['base_uri'] or { return error('relative document filter has no baseUri') }, 'base_uri')!
		name := document_filter_optional_string(value['base_workspace_folder_name'] or { json2.Any(json2.Null{}) }, 'base_workspace_folder_name')!
		result.base_uri = base.value
		result.base_workspace_folder_name = name.value
	}
	return result
}

pub fn document_selector_matches(selector ?CompiledDocumentSelector, context &DocumentSelectorContext) bool {
	selected := selector or { return true }
	for item in selected.filters {
		if language := item.filter.language {
			actual := context.language_id or { continue }
			if language != actual { continue }
		}
		if scheme := item.filter.scheme {
			if scheme.to_lower_ascii() != context.scheme.to_lower_ascii() { continue }
		}
		if pattern := item.pattern {
			if context.path.kind == .absent { continue }
			if context.path.kind == .present && !pattern.matches(context.path.path, context.path.path_style) {
				continue
			}
		}
		return true
	}
	return false
}

pub fn document_filter_glob(pattern &GlobPattern) (?string, string) {
	return pattern.base_uri, pattern.pattern.clone()
}

pub const document_filter_glob_max_alternatives = 256
pub const document_filter_glob_max_bytes = 1024 * 1024

pub struct GlobBraceAlternatives implements IClone {
pub mut:
	group        OffsetRange
	alternatives []string
}

pub enum GlobTokenKind {
	literal
	any
	star
	character_class
}

pub struct GlobToken implements IClone {
pub mut:
	kind    GlobTokenKind
	literal rune
	members []rune
	negated bool
}

pub struct GlobSegment implements IClone {
pub mut:
	globstar bool
	tokens   []GlobToken
}

pub struct GlobBranch implements IClone {
pub mut:
	segments      []GlobSegment
	root_globstar bool
}

// Rust's regex crate is external. This compiled Unicode token automaton executes
// the exact glob subset used here, including slash-excluding negated classes.
pub struct CompiledGlob implements IClone {
pub mut:
	alternatives []GlobBranch
	expression   string
}

pub fn compile_document_filter_glob(glob string, normalize_drive_letters bool) !CompiledGlob {
	mut expression := '^(?:'
	mut alternatives := []GlobBranch{}
	for index, expanded in expand_glob_braces(glob)! {
		alternative := if normalize_drive_letters {
			normalize_document_filter_drive_letter(expanded)
		} else {
			expanded.clone()
		}
		branch_expression := glob_regex(alternative.clone())!
		if expression.len + branch_expression.len + 3 > document_filter_glob_max_bytes {
			return error('document filter glob exceeds the compiled pattern size limit')
		}
		if index > 0 { expression += '|' }
		expression += branch_expression
		mut segments := []GlobSegment{}
		for segment in split_glob(alternative.clone(), `/`)! {
			if segment == '**' {
				if segments.len > 0 && segments.last().globstar { continue }
				segments << GlobSegment{ globstar: true }
			} else {
				segments << GlobSegment{ tokens: compile_glob_segment(segment)! }
			}
		}
		root_globstar := segments.len == 2 && !segments[0].globstar && segments[0].tokens.len == 0 && segments[1].globstar
		alternatives << GlobBranch{ segments: segments, root_globstar: root_globstar }
	}
	expression += ')\$'
	return CompiledGlob{ alternatives: alternatives, expression: expression }
}

pub fn expand_glob_braces(glob string) ![]string {
	mut remaining_bytes := document_filter_glob_max_bytes - glob.len
	if remaining_bytes < 0 { return error('document filter glob exceeds the expansion size limit') }
	mut pending := [glob.clone()]
	mut expanded := []string{}
	for pending.len > 0 {
		pattern := pending.pop()
		group_result := glob_brace_alternatives(pattern.clone())!
		group := group_result.value or {
			expanded << pattern.clone()
			continue
		}
		if expanded.len + pending.len + group.alternatives.len > document_filter_glob_max_alternatives {
			return error('document filter glob exceeds the alternative count limit')
		}
		prefix := pattern[..group.group.start]
		suffix := pattern[group.group.end..]
		for i := group.alternatives.len - 1; i >= 0; i-- {
			alternative := group.alternatives[i]
			remaining_bytes -= prefix.len + alternative.len + suffix.len
			if remaining_bytes < 0 {
				return error('document filter glob exceeds the expansion size limit')
			}
			pending << prefix + alternative + suffix
		}
	}
	return expanded
}

pub fn glob_brace_alternatives(glob string) !Pending[GlobBraceAlternatives] {
	mut depth := 0
	mut group_start := 0
	mut alternative_start := 0
	mut alternatives := []string{}
	mut index := 0
	for index < glob.len {
		match glob[index] {
			`[` {
				index = glob_character_class_end(glob, index + 1)!
				continue
			}
			`{` {
				if depth == 0 {
					group_start = index
					alternative_start = index + 1
				}
				depth++
			}
			`,` {
				if depth == 1 {
					if alternatives.len + 1 >= document_filter_glob_max_alternatives {
						return error('document filter glob exceeds the alternative count limit')
					}
					alternatives << glob[alternative_start..index].clone()
					alternative_start = index + 1
				}
			}
			`}` {
				if depth > 0 {
					depth--
					if depth == 0 {
						alternatives << glob[alternative_start..index].clone()
						return Pending[GlobBraceAlternatives]{ value: GlobBraceAlternatives{ group: OffsetRange{ start: group_start, end: index + 1 }, alternatives: alternatives } }
					}
				}
			}
			else {}
		}
		index++
	}
	if depth != 0 { return error('unclosed brace in glob pattern ${glob}') }
	return Pending[GlobBraceAlternatives]{}
}

pub fn glob_character_class_end(glob string, start int) !int {
	mut first := true
	mut has_member := false
	for index := start; index < glob.len; index++ {
		character := glob[index]
		if character == `]` && has_member { return index + 1 }
		if !first || (character != `!` && character != `^`) { has_member = true }
		first = false
	}
	return error('unclosed character class in glob pattern ${glob}')
}

fn escape_regex(text string) string {
	mut result := ''
	for ch in text.runes() {
		if ch in [`\\`, `.`, `+`, `*`, `?`, `(`, `)`, `|`, `[`, `]`, `{`, `}`, `^`, `$`, `-`, `&`,
			`~`, `#`, ` `] {
			result += '\\'
		}
		result += ch.str()
	}
	return result
}

pub fn glob_regex(glob string) !string {
	mut segments := []string{}
	for segment in split_glob(glob, `/`)! {
		if segment == '**' && segments.len > 0 && segments.last() == '**' { continue }
		segments << segment.clone()
	}
	if segments.len == 0 { return '' }
	if segments.all(it == '**') { return '(?s:.*)' }
	if segments.len == 2 && segments[0] == '' && segments[1] == '**' { return '/(?s:.*)' }
	mut result := ''
	for index, segment in segments {
		last := index + 1 == segments.len
		if segment == '**' {
			result += if last { '(?:/(?s:.*))?' } else { '(?:/|[^/]+/)*?' }
			continue
		}
		mut at := 0
		for at < segment.len {
			if segment[at] == `[` {
				end := glob_character_class_end(segment.clone(), at + 1)!
				result += glob_character_class_regex(segment[at + 1..end - 1])
				at = end
				continue
			}
			ch := segment[at..].runes()[0]
			result += match ch {
				`?` { '[^/]' }
				`*` { '[^/]*?' }
				else { escape_regex(ch.str()) }
			}
			at += ch.str().len
		}
		next_terminal_globstar := index + 2 == segments.len && segments[index + 1] == '**'
		if !last && !next_terminal_globstar { result += '/' }
	}
	return result
}

pub fn glob_character_class_regex(text string) string {
	mut members := text.runes()
	mut result := ''
	if members.len > 0 && members[0] in [`!`, `^`] {
		result = '^'
		members = members[1..].clone()
	}
	mut i := 0
	for i < members.len {
		result += escape_regex(members[i].str())
		if i + 2 < members.len && members[i + 1] == `-` {
			result += '-' + escape_regex(members[i + 2].str())
			i += 3
		} else {
			i++
		}
	}
	return '[[${result}]&&[^/]]'
}

pub fn split_glob(glob string, separator rune) ![]string {
	if glob == '' { return []string{} }
	mut parts := []string{}
	mut start := 0
	mut index := 0
	for index < glob.len {
		if glob[index] == `[` {
			index = glob_character_class_end(glob, index + 1)!
			continue
		}
		ch := glob[index..].runes()[0]
		if ch == separator {
			parts << glob[start..index].clone()
			start = index + ch.str().len
		}
		index += ch.str().len
	}
	parts << glob[start..].clone()
	return parts
}

pub fn normalize_document_filter_drive_letter(path string) string {
	if path.len >= 3 && path[0] >= `A` && path[0] <= `Z` && path[1] == `:` && path[2] == `/` {
		return path[..1].to_lower() + path[1..]
	}
	return path.clone()
}

fn compile_glob_segment(segment string) ![]GlobToken {
	mut tokens := []GlobToken{}
	mut index := 0
	for index < segment.len {
		ch := segment[index..].runes()[0]
		if ch == `[` {
			end := glob_character_class_end(segment.clone(), index + 1)!
			mut members := segment[index + 1..end - 1].runes()
			negated := members.len > 0 && members[0] in [`!`, `^`]
			if negated { members = members[1..].clone() }
			mut i := 0
			for i < members.len {
				if i + 2 < members.len && members[i + 1] == `-` {
					if members[i] > members[i + 2] { return error('invalid character class range') }
					i += 3
				} else {
					i++
				}
			}
			tokens << GlobToken{ kind: .character_class, members: members, negated: negated }
			index = end
			continue
		}
		tokens << GlobToken{
			kind:    match ch {
				`*` { .star }
				`?` { .any }
				else { .literal }
			}
			literal: ch
		}
		index += ch.str().len
	}
	return tokens
}

fn glob_token_matches(token &GlobToken, ch rune) bool {
	if ch == `/` { return false }
	if token.kind == .any { return true }
	if token.kind == .literal { return token.literal == ch }
	mut member := false
	mut i := 0
	for i < token.members.len {
		if i + 2 < token.members.len && token.members[i + 1] == `-` {
			member = member || (ch >= token.members[i] && ch <= token.members[i + 2])
			i += 3
		} else {
			member = member || token.members[i] == ch
			i++
		}
	}
	return if token.negated { !member } else { member }
}

fn glob_segment_matches(segment &GlobSegment, text string) bool {
	runes := text.runes()
	mut reachable := []bool{len: runes.len + 1}
	reachable[0] = true
	for token in segment.tokens {
		mut next := []bool{len: runes.len + 1}
		if token.kind == .star {
			mut active := false
			for i in 0 .. reachable.len {
				active = active || reachable[i]
				next[i] = active
			}
		} else {
			for i in 0 .. runes.len {
				if reachable[i] && glob_token_matches(token, runes[i]) { next[i + 1] = true }
			}
		}
		reachable = next.clone()
	}
	return reachable[runes.len]
}

pub fn (compiled &CompiledGlob) is_match(path string) bool {
	for branch in compiled.alternatives {
		if branch.root_globstar {
			if path.starts_with('/') { return true }
			continue
		}
		if branch.segments.len == 0 {
			if path == '' { return true }
			continue
		}
		if branch.segments.len == 1 && branch.segments[0].globstar { return true }
		parts := path.split('/')
		mut reachable := []bool{len: parts.len + 1}
		reachable[0] = true
		for segment in branch.segments {
			mut next := []bool{len: parts.len + 1}
			if segment.globstar {
				mut active := false
				for i in 0 .. reachable.len {
					active = active || reachable[i]
					next[i] = active
				}
			} else {
				for i in 0 .. parts.len {
					if reachable[i] && glob_segment_matches(segment, parts[i]) {
						next[i + 1] = true
					}
				}
			}
			reachable = next.clone()
		}
		if reachable[parts.len] { return true }
	}
	return false
}

pub struct RelativePatternBase implements IClone {
pub mut:
	unix_path    ?string
	windows_path ?string
}

pub struct DocumentFilterPattern implements IClone {
pub mut:
	base    ?RelativePatternBase
	matcher CompiledGlob
}

pub fn DocumentFilterPattern.new(pattern GlobPattern) !DocumentFilterPattern {
	base_uri, glob := document_filter_glob(pattern)
	mut base := ?RelativePatternBase(none)
	if uri := base_uri {
		if !uri.to_lower().starts_with('file:') {
			return error('relative pattern base URI ${uri} is not a file URI')
		}
		unix_path := if value := uri_to_file_path(uri, .unix) {
			?string(path_with_slashes(value, .unix).trim_right('/'))
		} else {
			?string(none)
		}
		windows_path := if value := uri_to_file_path(uri, .windows) {
			?string(path_with_slashes(value, .windows).trim_right('/'))
		} else {
			?string(none)
		}
		base = RelativePatternBase{ unix_path: unix_path, windows_path: windows_path }
	}
	return DocumentFilterPattern{ base: base, matcher: compile_document_filter_glob(glob, base_uri == none)! }
}

pub fn (pattern &DocumentFilterPattern) matches(path string, style PathStyle) bool {
	if base := pattern.base {
		base_path := if style == .windows { base.windows_path } else { base.unix_path }
		prefix := base_path or { return false }
		mut relative_path := path.clone()
		for component in prefix.split('/') {
			at := relative_path.index('/') or { relative_path.len }
			candidate := relative_path[..at]
			if candidate != component && !(style == .windows && candidate.to_lower() == component.to_lower()) {
				return false
			}
			relative_path = if at < relative_path.len {
				relative_path[at + 1..].clone()
			} else {
				''
			}
		}
		return pattern.matcher.is_match(relative_path)
	}
	return pattern.matcher.is_match(if style == .windows {
		normalize_document_filter_drive_letter(path)
	} else {
		path.clone()
	})
}

pub fn uri_to_file_path(uri string, style PathStyle) !string {
	parsed := urllib.parse(uri.clone())!
	if parsed.scheme.to_lower() != 'file' { return error('URI is not a file URI: ${uri}') }
	path := parsed.path
	if style == .unix {
		if parsed.host != '' && parsed.host.to_lower() != 'localhost' {
			return error('file URI has a nonlocal host')
		}
		if !path.starts_with('/') { return error('file URI is not absolute') }
		return path.clone()
	}
	if parsed.host != '' && parsed.host.to_lower() != 'localhost' {
		return ('//' + parsed.host + path).replace('/', '\\')
	}
	if path.len >= 4 && path[0] == `/` && path[2] == `:` && path[3] == `/` {
		return path[1..].replace('/', '\\')
	}
	return error('file URI does not have a Windows drive or UNC host')
}

pub fn lsp_uri_to_path(uri string) !string {
	parsed := urllib.parse(uri.clone())!
	style := if parsed.path.len >= 4 && parsed.path[0] == `/` && parsed.path[2] == `:` {
		PathStyle.windows
	} else {
		PathStyle.unix
	}
	return uri_to_file_path(uri, style)
}

pub fn file_path_to_lsp_url(path string) !string {
	mut normalized := path.clone()
	mut prefix := 'file://'
	if path.len >= 3 && path[1] == `:` {
		normalized = '/' + path.replace('\\', '/')
	} else if path.starts_with('\\\\') {
		normalized = path[2..].replace('\\', '/')
		prefix = 'file://'
	} else if !path.starts_with('/') {
		return error('file path is not absolute: ${path}')
	}
	mut encoded := []string{}
	for component in normalized.split('/') { encoded << urllib.path_escape(component) }
	return prefix + encoded.join('/')
}
