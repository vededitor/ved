// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import net.urllib
import strconv

// Shared, cloneable handle for resolving inline markdown code spans like
// `src/main.rs:42` to clickable workspace file links.
pub struct AgentCodeSpanResolver implements IClone {
pub mut:
	inner &CodeSpanResolverInner = &CodeSpanResolverInner{}
}

// Maximum number of memoized code-span resolutions kept in the cache.
pub const code_span_cache_capacity = 2048

@[heap]
pub struct CodeSpanResolverInner {
pub mut:
	project &CodeSpanProject = &CodeSpanProject{}
	cache   map[string]CachedCodeSpan
	lru     []string
}

pub struct CachedCodeSpan implements IClone {
pub mut:
	value ?string
}

// These snapshots are supplied by the external project/worktree adapter. A false
// file flag is a directory; absent paths are not invented or read from disk.
@[heap]
pub struct CodeSpanProject {
pub mut:
	available bool
	worktrees []CodeSpanWorktree
}

pub struct CodeSpanWorktree implements IClone {
pub mut:
	id             string
	abs_path       string
	path_style     acpthread.PathStyle
	visible        bool = true
	is_single_file bool
	root_name      string
	entries        map[string]bool
}

pub struct PathWithPosition implements IClone {
pub mut:
	path   string
	row    ?u32
	column ?u32
}

pub fn new_agent_code_span_resolver(project &CodeSpanProject) AgentCodeSpanResolver {
	return AgentCodeSpanResolver{ inner: &CodeSpanResolverInner{ project: project } }
}

pub fn (resolver &AgentCodeSpanResolver) clear_cache() {
	mut inner := resolver.inner
	inner.cache.clear()
	inner.lru.clear()
}

// Absolute paths of every current worktree.
// Used by the markdown image resolver, which needs the same set of roots.
pub fn (resolver &AgentCodeSpanResolver) worktree_roots(cx &ViewContext) []string {
	if !resolver.inner.project.available { return []string{} }
	mut roots := []string{}
	for worktree in resolver.inner.project.worktrees {
		if worktree.visible { roots << worktree.abs_path.clone() }
	}
	return roots
}

pub fn (resolver &AgentCodeSpanResolver) try_resolve(text string, cx &ViewContext) ?string {
	trimmed := sanitize_code_span_path(text.trim_space())
	if !code_span_is_path_like(trimmed.clone()) { return none }
	mut inner := resolver.inner
	if cached := inner.cache[trimmed] {
		inner.touch(trimmed.clone())
		if value := cached.value { return value.clone() }
		return none
	}
	resolved := resolver.resolve_uncached(trimmed.clone(), cx)
	inner.cache[trimmed] = CachedCodeSpan{ value: resolved }
	inner.touch(trimmed.clone())
	if inner.lru.len > code_span_cache_capacity {
		oldest := inner.lru[0].clone()
		inner.lru.delete(0)
		inner.cache.delete(oldest)
	}
	if value := resolved { return value.clone() }
	return none
}

fn (mut inner CodeSpanResolverInner) touch(key string) {
	mut order := []string{cap: inner.lru.len + 1}
	for existing in inner.lru {
		if existing != key { order << existing.clone() }
	}
	order << key.clone()
	inner.lru = order
}

pub fn (resolver &AgentCodeSpanResolver) resolve_uncached(trimmed string, cx &ViewContext) ?string {
	position := parse_code_span_path_position(trimmed)
	if position.path == '' { return none }
	project := resolver.inner.project
	if !project.available { return none }
	for worktree in project.worktrees {
		if !worktree.visible { continue }
		for relative in candidate_relative_paths(position.path, worktree.abs_path, worktree.path_style) {
			is_file := worktree.entries[relative] or { continue }
			if !is_file { continue }
			separator := if worktree.path_style == .windows { '\\' } else { '/' }
			absolute := worktree.abs_path.trim_right('/\\') + separator + relative.replace('/', separator)
			mut uri := file_mention_uri(absolute)
			if row := position.row {
				if row > 0 {
					line := row - 1
					if column := position.column {
						zero_column := if column > 0 { column - 1 } else { u32(0) }
						uri += '?column=${zero_column + 1}'
					}
					uri += '#L${line + 1}:${line + 1}'
				}
			}
			return uri
		}
	}
	return none
}

pub fn candidate_relative_paths(path string, worktree_abs_path string, path_style acpthread.PathStyle) []string {
	mut candidate := path.clone()
	mut root := worktree_abs_path.clone()
	if path_style == .windows {
		candidate = candidate.replace('\\', '/')
		root = root.replace('\\', '/')
	}
	if path_style.is_absolute(path) {
		root = root.trim_right('/')
		if candidate == root {
			candidate = ''
		} else if candidate.starts_with(root + '/') {
			candidate = candidate[root.len + 1..].clone()
		} else {
			return []string{}
		}
	}
	relative := normalize_relative_path(candidate, path_style) or { return []string{} }
	mut paths := [relative.clone()]
	root_name := root.trim_right('/').all_after_last('/')
	if root_name != '' && relative.starts_with(root_name + '/') {
		stripped := relative[root_name.len + 1..].clone()
		if stripped != '' { paths << stripped }
	}
	return paths
}

pub fn code_span_is_path_like(text string) bool {
	if text.len < 3 || text.contains('://') || text.contains('|') { return false }
	mut all_digits := true
	for character in text.runes() {
		if character < 32 || (character >= 127 && character <= 159) { return false }
		if character < `0` || character > `9` { all_digits = false }
	}
	if all_digits { return false }
	path := parse_code_span_path_position(text).path
	if path.contains('/') || path.contains('\\') { return true }
	last_dot := path.last_index('.') or { return false }
	return last_dot > 0 && last_dot < path.len - 1
}

// Adapter equivalents of workspace::sanitize_path_text and util::PathWithPosition.
// Hosts can supply richer project snapshots without changing resolution order.
fn sanitize_code_span_path(text string) string {
	mut balance := 0
	mut first_unmatched := 0
	for index, character in text {
		if character == `(` {
			if balance == 0 { first_unmatched = index + 1 }
			balance++
		} else if character == `)` {
			balance--
			if balance <= 0 {
				balance = 0
				first_unmatched = 0
			}
		}
	}
	mut result := if balance > 0 { text[first_unmatched..].clone() } else { text.clone() }
	mut opens := 0
	mut closes := 0
	for character in result {
		if character == `(` { opens++ }
		if character == `)` { closes++ }
	}
	for result.len > 0 {
		last := result[result.len - 1]
		if last in [`.`, `,`, `:`, `;`, `(`] {
			result = result[..result.len - 1].clone()
		} else if last == `)` && closes > opens {
			closes--
			result = result[..result.len - 1].clone()
		} else {
			break
		}
	}
	return result
}

fn parse_code_span_number(value string) ?u32 {
	if value == '' { return none }
	for byte in value { if byte < `0` || byte > `9` { return none } }
	parsed := strconv.parse_uint(value, 10, 32) or { return none }
	return u32(parsed)
}

fn parse_code_span_path_position(text string) PathWithPosition {
	trimmed := text.trim_space().trim_right(':')
	if trimmed.ends_with(')') {
		if open := trimmed.last_index('(') {
			inner := trimmed[open + 1..trimmed.len - 1]
			parts := inner.replace(',', ':').split(':')
			if parts.len in [1, 2] {
				if row := parse_code_span_number(parts[0]) {
					mut column := ?u32(none)
					if parts.len == 2 { column = parse_code_span_number(parts[1]) }
					return PathWithPosition{ path: trimmed[..open].trim_right(':').clone(), row: row, column: column }
				}
			}
		}
	}
	if colon := trimmed.last_index(':') {
		if last := parse_code_span_number(trimmed[colon + 1..]) {
			prefix := trimmed[..colon].clone()
			if previous := prefix.last_index(':') {
				if row := parse_code_span_number(prefix[previous + 1..]) {
					return PathWithPosition{ path: prefix[..previous].trim_right(':').clone(), row: row, column: last }
				}
			}
			return PathWithPosition{ path: prefix.trim_right(':').clone(), row: last }
		}
		prefix := trimmed[..colon]
		if previous := prefix.last_index(':') {
			if row := parse_code_span_number(prefix[previous + 1..]) {
				return PathWithPosition{ path: prefix[..previous].clone(), row: row }
			}
		}
	}
	return PathWithPosition{ path: trimmed.clone() }
}

fn normalize_relative_path(path string, style acpthread.PathStyle) ?string {
	if style.is_absolute(path.clone()) || path.contains('\x00') { return none }
	mut normalized := []string{}
	for part in path.split('/') {
		if part == '' || part == '.' { continue }
		if part == '..' {
			if normalized.len == 0 { return none }
			normalized.delete(normalized.len - 1)
			continue
		}
		if style == .windows && part.contains(':') { return none }
		normalized << part.clone()
	}
	return normalized.join('/')
}

fn file_mention_uri(path string) string {
	mut encoded := urllib.path_escape(path.replace('\\', '/')).replace('%2F', '/').replace('%3A', ':')
	if !encoded.starts_with('/') { encoded = '/' + encoded }
	return 'file://' + encoded
}
