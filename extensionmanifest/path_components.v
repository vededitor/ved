// SPDX-License-Identifier: GPL-3.0-or-later
module extensionmanifest

import encoding.utf8

// std::path component comparisons ignore repeated separators and interior dots,
// retain parent components, and distinguish an initial relative current directory.
fn native_components(path &string) []string {
	mut text := path.clone()
	$if windows {
		text = text.replace('\\', '/')
	}
	mut result := []string{}
	$if windows {
		if text.len >= 2 && text[1] == `:` && ((text[0] >= `A` && text[0] <= `Z`) || (text[0] >= `a` && text[0] <= `z`)) {
			result << text[..2].to_upper()
			text = text[2..]
		} else if text.starts_with('//') {
			parts := text[2..].split('/').filter(it.len > 0)
			if parts.len >= 2 {
				result << '//${parts[0]}/${parts[1]}'
				text = '/' + parts[2..].join('/')
			}
		}
	}
	if text.starts_with('/') {
		result << '/'
	} else if text == '.' || text.starts_with('./') {
		result << '.'
	}
	for component in text.split('/') {
		if component !in ['', '.'] { result << component.clone() }
	}
	return result
}

fn native_file_name(path &string) ?string {
	components := native_components(path)
	if components.len == 0 { return none }
	last := components[components.len - 1]
	if last in ['/', '.', '..'] { return none }
	$if windows {
		if last.starts_with('//') || (last.len == 2 && last[1] == `:`) { return none }
	}
	return last.clone()
}

fn native_utf8_file_name(path &string) ?string {
	name := native_file_name(path)?
	if !utf8.validate_str(name) { return none }
	return name
}

fn native_extension(path &string) ?string {
	filename := native_file_name(path)?
	for index := filename.len - 1; index > 0; index-- {
		if filename[index] == `.` { return filename[index + 1..] }
	}
	return none
}

fn native_file_stem(path &string) ?string {
	filename := native_utf8_file_name(path)?
	for index := filename.len - 1; index > 0; index-- {
		if filename[index] == `.` { return filename[..index] }
	}
	return filename
}
