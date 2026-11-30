// SPDX-License-Identifier: Apache-2.0
module utilpaths

import encoding.utf8
import strings
import sync.arc

pub fn clone_glob_service(value &GlobService) GlobService {
	return GlobService{ owner: value.owner.clone(), hooks: value.hooks }
}

fn compile_glob(pattern &string, style PathStyle, service &GlobService) !CompiledGlob {
	owner := service.hooks.compile(service.owner.get(), pattern, style == .unix)!
	return CompiledGlob{ pattern: pattern.clone(), owner: owner }
}

pub fn matcher_new(patterns &Texts, style PathStyle, service &GlobService) !PathMatcher {
	mut globs := GlobList{}
	for pattern in patterns.values { globs.values << compile_glob(&pattern, style, service)! }
	return matcher_from_globs(globs, style, service)
}

pub fn matcher_new_lenient(patterns &Texts, style PathStyle, service &GlobService, on_error fn (string)) PathMatcher {
	mut globs := GlobList{}
	for pattern in patterns.values {
		compiled := compile_glob(&pattern, style, service) or {
			on_error(err.msg())
			continue
		}
		globs.values << compiled
	}
	return matcher_from_globs(globs, style, service) or {
		on_error(err.msg())
		return matcher_default(style)
	}
}

pub fn relative_path(raw &string, style PathStyle) !string {
	if !utf8.validate_str(*raw) { return error('non utf-8 path') }
	mut start := 0
	mut end := raw.len
	for start + 1 < end && (*raw)[start] == `.` && is_separator((*raw)[start + 1], style) {
		start += 2
	}
	for end > start + 1 && is_separator((*raw)[end - 1], style) { end-- }
	stripped := path((*raw)[start..end], style)
	c := components(&stripped)
	if c.has_root { return error('absolute path not allowed: ${*raw}') }
	text := if style == .windows { stripped.raw.replace('\\', '/') } else { stripped.raw.clone() }
	mut parts := []string{}
	for part in text.split('/') {
		if part.len == 0 || part == '.' { continue }
		if part == '..' {
			if parts.len == 0 { return error('path is not relative: ${*raw}') }
			parts.delete_last()
		} else {
			parts << part.clone()
		}
	}
	return parts.join('/')
}

pub fn matcher_from_globs(globs GlobList, style PathStyle, service &GlobService) !PathMatcher {
	mut sources := []MatcherSource{}
	for glob in globs.values {
		relative := relative_path(&glob.pattern, style) or { continue }
		trailing := glob.pattern.len > 0 && is_separator(glob.pattern[glob.pattern.len - 1], style)
		sources << MatcherSource{ pattern: glob.pattern.clone(), relative: relative, trailing_separator: trailing }
	}
	set := service.hooks.combine(service.owner.get(), &globs.values)!
	return PathMatcher{ sources: sources, sets: [set], service: [clone_glob_service(service)], path_style: style }
}

pub fn matcher_sources(matcher &PathMatcher) Texts {
	mut values := []string{}
	for source in matcher.sources { values << source.pattern.clone() }
	return Texts{ values: values }
}

fn relative_starts_with(value &string, prefix &string) bool {
	return prefix.len == 0 || *value == *prefix || value.starts_with(*prefix + '/')
}

fn relative_ends_with(value &string, suffix &string) bool {
	return suffix.len == 0 || *value == *suffix || value.ends_with('/' + *suffix)
}

fn glob_set_is_match(matcher &PathMatcher, other &Path) bool {
	if matcher.sets.len == 0 { return false }
	service := &matcher.service[0]
	return service.hooks.matches(service.owner.get(), matcher.sets[0].get(), other)
}

pub fn matcher_is_match(matcher &PathMatcher, relative &string) bool {
	for source in matcher.sources {
		if relative_starts_with(relative, &source.relative) || relative_ends_with(relative, &source.relative) {
			return true
		}
	}
	display := if matcher.path_style == .windows {
		relative.replace('/', '\\')
	} else {
		relative.clone()
	}
	other := path(display.clone(), matcher.path_style)
	if glob_set_is_match(matcher, &other) { return true }
	trailing := path(display + separator(matcher.path_style), matcher.path_style)
	return glob_set_is_match(matcher, &trailing)
}

pub fn matcher_is_match_std_path(matcher &PathMatcher, other &Path) bool {
	for source in matcher.sources {
		// RelPath::as_std_path uses stored Unix separators on the host.
		std_path := path(source.relative.clone(), other.style)
		if path_starts_with(other, &std_path) || path_ends_with(other, &std_path) { return true }
	}
	return glob_set_is_match(matcher, other)
}

pub fn matcher_default(style PathStyle) PathMatcher { return PathMatcher{ path_style: style } }

pub fn matcher_equal(a &PathMatcher, b &PathMatcher) bool {
	if a.sources.len != b.sources.len { return false }
	for i, source in a.sources {
		other := &b.sources[i]
		if source.pattern != other.pattern || source.relative != other.relative || source.trailing_separator != other.trailing_separator {
			return false
		}
	}
	return true
}

pub fn matcher_debug(matcher &PathMatcher, unicode UnicodeHooks) string {
	mut out := strings.new_builder(64)
	out.write_string('PathMatcher { sources: [')
	for i, source in matcher.sources {
		if i > 0 { out.write_string(', ') }
		out.write_string('(' + debug_os_string(&source.pattern, .unix, unicode) + ', ' + debug_os_string(&source.relative, .unix, unicode) + ', ${source.trailing_separator})')
	}
	style := if matcher.path_style == .unix { 'Unix' } else { 'Windows' }
	out.write_string('], path_style: ${style} }')
	return out.str()
}

pub fn clone_matcher(value &PathMatcher) PathMatcher {
	mut sources := []MatcherSource{}
	for source in value.sources {
		sources << MatcherSource{ pattern: source.pattern.clone(), relative: source.relative.clone(), trailing_separator: source.trailing_separator }
	}
	mut sets := []arc.Arc[NativeLease]{}
	for set in value.sets { sets << set.clone() }
	mut services := []GlobService{}
	for service in value.service { services << clone_glob_service(&service) }
	return PathMatcher{ sources: sources, sets: sets, service: services, path_style: value.path_style }
}
